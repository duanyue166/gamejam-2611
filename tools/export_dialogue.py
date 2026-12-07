"""Excel 填写规则（两个子表均使用第一行作为表头）

角色注册表
  character_id   角色 ID，可使用立绘文件夹名。同一角色的各张立绘使用相同的角色 ID。
  display_name   游戏里显示的角色名。同一角色的各行必须一致，可留空。
  portrait_id    立绘 ID，可使用图片文件名（不含扩展名）。无立绘的角色可留空。
  texture_path   表情的 Texture2D 路径，以 res:// 开头。登记表情时必填。
  atlas_region   可选的图集裁切区域。格式为 x, y, width, height，单位为像素。
  is_default     可选列。每个角色的默认立绘行填「是」。旧表可继续使用 default 作为默认立绘 ID。

对话表
  dialogue_id    段落 ID。相同 ID 的台词生成同一个 DialogueData。
  line_order     段落内的播放顺序，填写不重复的正整数。
  speaker_id     引用 character_id。留空表示旁白。
  portrait_id    引用该角色的表情。留空使用默认肖像，旁白此列留空。
  portrait_side  可选列。填写「左」或「右」，旁白留空。缺列或留空时，立绘沿用左侧位置。
  text           台词正文，支持单元格内换行。

ID 以汉字或小写英文字母开头，可包含汉字、小写字母、数字、下划线和连字符。
输出文件为 characters/<character_id>.tres 和 dialogues/<dialogue_id>.tres。
重复导出会更新同名文件，表中删掉的 ID 对应的旧文件可手动清理。
"""

import argparse
import json
import re
from dataclasses import dataclass, field
from hashlib import sha256
from pathlib import Path
from shutil import rmtree
from uuid import uuid4
from xml.etree.ElementTree import ParseError
from zipfile import BadZipFile


CHARACTER_COLUMNS = ('character_id', 'display_name', 'portrait_id', 'texture_path', 'atlas_region')
DIALOGUE_COLUMNS = ('dialogue_id', 'line_order', 'speaker_id', 'portrait_id', 'text')
# Keep these values in sync with DialogueLine.PortraitSide.
PORTRAIT_SIDES = {'左': 0, '右': 1}
ID_PATTERN = re.compile(r'[a-z\u3400-\u4dbf\u4e00-\u9fff][a-z0-9_\u3400-\u4dbf\u4e00-\u9fff-]*')
RESERVED_FILENAMES = {'con', 'prn', 'aux', 'nul'} | {
    f'{prefix}{number}' for prefix in ('com', 'lpt') for number in range(1, 10)
}
SCRIPT_DIR = 'resources/dialogue'
UID_ALPHABET = 'abcdefghijklmnopqrstuvwxy012345678'
EXTERNAL_UID = re.compile(
    r'^(\[ext_resource type="[^"]+")(?: uid="(uid://[a-y0-8]{1,13})")?'
    r' path=("(?:[^"\\]|\\.)*")', re.MULTILINE,
)


@dataclass
class Portrait:
    texture_path: str
    region: tuple[int, int, int, int] | None


@dataclass
class Character:
    display_name: str
    portraits: dict[str, Portrait] = field(default_factory=dict)
    default_portrait_id: str = ''


@dataclass
class Line:
    speaker_id: str
    portrait_id: str
    text: str
    portrait_side: int | None = None


def rows(workbook, sheet_name, columns, *, optional_columns=()):
    if sheet_name not in workbook.sheetnames:
        raise ValueError(f'缺少子表「{sheet_name}」')

    worksheet = workbook[sheet_name]
    header_cells = next(worksheet.iter_rows(max_row=1), ())
    header = [str(cell.value or '').strip() for cell in header_cells]
    for column in columns:
        if header.count(column) != 1:
            raise ValueError(f'「{sheet_name}」第 1 行必须包含且只包含一个 {column} 列')
    for column in optional_columns:
        if header.count(column) > 1:
            raise ValueError(f'「{sheet_name}」第 1 行重复填写了 {column} 列')
        if column in header:
            columns += (column,)
    indices = {column: header.index(column) for column in columns}

    worksheet_rows = worksheet.iter_rows(min_row=2, max_col=len(header))
    for row_number, cells in enumerate(worksheet_rows, start=2):
        location = f'「{sheet_name}」第 {row_number} 行'
        values = {}
        for column, index in indices.items():
            cell = cells[index]
            if cell.data_type in ('f', 'e'):
                raise ValueError(f'{location}的 {column} 需要填写普通值')
            values[column] = cell.value
        if any(value is not None and str(value).strip() for value in values.values()):
            yield location, values


def read_text(value, location, column):
    if value is None:
        return ''
    if not isinstance(value, str):
        raise ValueError(f'{location}的 {column} 需要填写文本')
    return value


def read_id(row, location, column, *, optional=False, filename=False):
    value = read_text(row[column], location, column).strip()
    if not value and optional:
        return ''
    if not ID_PATTERN.fullmatch(value):
        raise ValueError(f'{location}的 {column} 必须以汉字或小写英文字母开头，仅可包含汉字、小写字母、数字、下划线和连字符')
    if filename and value in RESERVED_FILENAMES:
        raise ValueError(f'{location}的 {column}「{value}」是系统保留的文件名')
    return value


def read_portrait(texture_path, region_text, location, project_root):
    parts = texture_path.removeprefix('res://').split('/')
    if (
        not texture_path.startswith('res://')
        or any(part in ('', '.', '..') for part in parts)
        or any(char in texture_path[6:] for char in '\\:')
    ):
        raise ValueError(f'{location}的 texture_path 需要填写 res:// 开头的项目资源路径')
    texture_file = project_root.joinpath(*parts).resolve()
    if not texture_file.is_relative_to(project_root) or not texture_file.is_file():
        raise ValueError(f'{location}找不到纹理文件 {texture_path}')

    region = None
    if region_text:
        if not re.fullmatch(r'[0-9]+(?:\s*,\s*[0-9]+){3}', region_text):
            raise ValueError(f'{location}的 atlas_region 需要填写四个非负整数 x, y, width, height')
        x, y, width, height = map(int, region_text.split(','))
        if width == 0 or height == 0:
            raise ValueError(f'{location}的 atlas_region 宽高必须大于 0')
        region = (x, y, width, height)
    return Portrait(texture_path, region)


def read_characters(workbook, project_root):
    characters = {}
    for location, row in rows(workbook, '角色注册表', CHARACTER_COLUMNS, optional_columns=('is_default',)):
        character_id = read_id(row, location, 'character_id', filename=True)
        display_name = read_text(row['display_name'], location, 'display_name').strip()
        character = characters.setdefault(character_id, Character(display_name))
        if character.display_name != display_name:
            raise ValueError(f'{location}的角色 {character_id} 与前面登记的显示名不一致')

        portrait_id = read_id(row, location, 'portrait_id', optional=True)
        texture_path = read_text(row['texture_path'], location, 'texture_path').strip()
        region = read_text(row['atlas_region'], location, 'atlas_region').strip()
        default_marker = read_text(row.get('is_default'), location, 'is_default').strip()
        if default_marker not in ('', '是'):
            raise ValueError(f'{location}的 is_default 只能填写「是」或留空')
        if default_marker:
            if not portrait_id:
                raise ValueError(f'{location}需要为默认立绘填写 portrait_id')
            if character.default_portrait_id:
                raise ValueError(f'{location}的角色 {character_id} 已登记默认立绘')
            character.default_portrait_id = portrait_id
        if portrait_id:
            if portrait_id in character.portraits:
                raise ValueError(f'{location}重复登记了角色 {character_id} 的表情 {portrait_id}')
            character.portraits[portrait_id] = read_portrait(texture_path, region, location, project_root)
        elif texture_path or region:
            raise ValueError(f'{location}需要为肖像填写 portrait_id')
    return characters


def read_dialogues(workbook, characters):
    dialogues = {}
    for location, row in rows(workbook, '对话表', DIALOGUE_COLUMNS, optional_columns=('portrait_side',)):
        dialogue_id = read_id(row, location, 'dialogue_id', filename=True)
        order = row['line_order']
        if type(order) not in (int, float) or order <= 0 or order % 1 != 0:
            raise ValueError(f'{location}的 line_order 必须是正整数')
        order = int(order)
        lines = dialogues.setdefault(dialogue_id, {})
        if order in lines:
            raise ValueError(f'{location}的段落 {dialogue_id} 已有序号 {order}')

        speaker_id = read_id(row, location, 'speaker_id', optional=True)
        portrait_id = read_id(row, location, 'portrait_id', optional=True)
        if speaker_id and speaker_id not in characters:
            raise ValueError(f'{location}引用了未登记的角色 {speaker_id}')
        if portrait_id:
            if not speaker_id:
                raise ValueError(f'{location}是旁白，portrait_id 应留空')
            if portrait_id not in characters[speaker_id].portraits:
                raise ValueError(f'{location}引用了角色 {speaker_id} 未登记的表情 {portrait_id}')

        side_text = read_text(row.get('portrait_side'), location, 'portrait_side').strip()
        portrait_side = PORTRAIT_SIDES.get(side_text)
        if side_text and portrait_side is None:
            raise ValueError(f'{location}的 portrait_side 只能填写「左」或「右」')
        if portrait_side is not None and not speaker_id:
            raise ValueError(f'{location}是旁白，portrait_side 应留空')

        text = read_text(row['text'], location, 'text')
        if not text.strip():
            raise ValueError(f'{location}的 text 不能为空')
        lines[order] = Line(speaker_id, portrait_id, text, portrait_side)

    return dialogues


def quote(value):
    # Godot 的文本资源使用双引号和反斜杠转义，直接保留 UTF-8 字符。
    return json.dumps(value, ensure_ascii=False)


def external(resource_type, path, resource_id):
    return f'[ext_resource type="{resource_type}" path={quote(path)} id="{resource_id}"]'


def preserve_external_uids(contents, previous_contents):
    uids = {path: uid for _, uid, path in EXTERNAL_UID.findall(previous_contents) if uid}

    def add_uid(match):
        resource_type, uid, path = match.groups()
        uid = uid or uids.get(path)
        if uid:
            return f'{resource_type} uid="{uid}" path={path}'
        return match.group()

    return EXTERNAL_UID.sub(add_uid, contents)


def resource_uid(path, project_root):
    try:
        with path.open(encoding='utf-8-sig') as resource:
            existing_uid = re.search(r'\buid="(uid://[a-y0-8]{1,13})"', resource.readline())
        if existing_uid:
            return existing_uid[1]
    except FileNotFoundError:
        pass

    # Godot 的 UID 是用固定字母表编码的非负 63 位整数。
    relative_path = path.relative_to(project_root).as_posix()
    digest = sha256(relative_path.encode('utf-8')).digest()
    identifier = int.from_bytes(digest[:8], 'big') >> 1
    digits = [UID_ALPHABET[identifier % len(UID_ALPHABET)]]
    identifier //= len(UID_ALPHABET)
    while identifier:
        identifier, remainder = divmod(identifier, len(UID_ALPHABET))
        digits.append(UID_ALPHABET[remainder])
    return 'uid://' + ''.join(reversed(digits))


def render_character(character_id, character, uid):
    sections = [f'[gd_resource type="Resource" script_class="DialogueCharacter" format=3 uid="{uid}"]']
    externals = [external('Script', f'res://{SCRIPT_DIR}/dialogue_character.gd', 'character')]
    textures = {}
    entries = []
    atlases = []

    for index, (portrait_id, portrait) in enumerate(character.portraits.items(), start=1):
        texture_id = textures.get(portrait.texture_path)
        if texture_id is None:
            texture_id = f'texture_{index}'
            textures[portrait.texture_path] = texture_id
            externals.append(external('Texture2D', portrait.texture_path, texture_id))
        texture_ref = f'ExtResource("{texture_id}")'
        if portrait.region is not None:
            atlas_id = f'AtlasTexture_{index}'
            rect = ', '.join(map(str, portrait.region))
            atlases.append(
                f'[sub_resource type="AtlasTexture" id="{atlas_id}"]\n'
                f'atlas = {texture_ref}\nregion = Rect2({rect})\nfilter_clip = true'
            )
            texture_ref = f'SubResource("{atlas_id}")'
        entries.append(f'&{quote(portrait_id)}: {texture_ref}')

    sections.append('\n'.join(externals))
    sections.extend(atlases)
    resource = [
        '[resource]', 'script = ExtResource("character")',
        f'id = &{quote(character_id)}', f'display_name = {quote(character.display_name)}',
    ]
    if character.default_portrait_id:
        resource.append(f'default_portrait_id = &{quote(character.default_portrait_id)}')
    if entries:
        portraits = ',\n'.join(entries)
        resource.append(f'portraits = Dictionary[StringName, Texture2D]({{\n{portraits}\n}})')
    sections.append('\n'.join(resource))
    return '\n\n'.join(sections) + '\n'


def render_dialogue(dialogue_id, lines, characters_path, uid):
    sections = [f'[gd_resource type="Resource" script_class="DialogueData" format=3 uid="{uid}"]']
    externals = [
        external('Script', f'res://{SCRIPT_DIR}/dialogue_data.gd', 'dialogue'),
        external('Script', f'res://{SCRIPT_DIR}/dialogue_line.gd', 'line'),
    ]
    speakers = {}
    line_refs = []
    line_sections = []
    for index, order in enumerate(sorted(lines), start=1):
        line = lines[order]
        resource_id = f'DialogueLine_{index}'
        line_fields = [f'[sub_resource type="Resource" id="{resource_id}"]', 'script = ExtResource("line")']
        if line.speaker_id:
            speaker_ref = speakers.get(line.speaker_id)
            if speaker_ref is None:
                speaker_ref = f'speaker_{index}'
                speakers[line.speaker_id] = speaker_ref
                externals.append(external('Resource', f'{characters_path}/{line.speaker_id}.tres', speaker_ref))
            line_fields.append(f'speaker = ExtResource("{speaker_ref}")')
        line_fields.append(f'text = {quote(line.text)}')
        if line.portrait_id:
            line_fields.append(f'portrait_id = &{quote(line.portrait_id)}')
        if line.portrait_side is not None:
            line_fields.append(f'portrait_side = {line.portrait_side}')
        line_sections.append('\n'.join(line_fields))
        line_refs.append(f'SubResource("{resource_id}")')

    sections.append('\n'.join(externals))
    sections.extend(line_sections)
    line_array = ', '.join(line_refs)
    sections.append(
        f'[resource]\nscript = ExtResource("dialogue")\nid = &{quote(dialogue_id)}\n'
        f'lines = Array[ExtResource("line")]([{line_array}])'
    )
    return '\n\n'.join(sections) + '\n'


def write_resources(output_dir, resources):
    output_dir.mkdir(parents=True, exist_ok=True)
    # 先写完整批文件，再逐个替换。角色先发布，对话才能引用到它们。
    # 使用普通目录继承项目权限。Windows 上移动文件时会保留原有权限。
    staging = output_dir / f'.dialogue-{uuid4().hex}'
    staging.mkdir()
    try:
        for path, contents in resources.items():
            if path.is_dir():
                raise ValueError(f'输出文件路径已被文件夹占用：{path}')
            path.parent.mkdir(parents=True, exist_ok=True)
            if path.is_file():
                contents = preserve_external_uids(contents, path.read_text(encoding='utf-8-sig'))
            staged_path = staging / path.relative_to(output_dir)
            staged_path.parent.mkdir(exist_ok=True)
            staged_path.write_text(contents, encoding='utf-8', newline='\n')
        for path in resources:
            (staging / path.relative_to(output_dir)).replace(path)
    finally:
        rmtree(staging)


def main():
    parser = argparse.ArgumentParser(
        description='将 Excel 对话工作簿转换成 Godot .tres 资源。',
        epilog=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument('-i', '--input', required=True, type=Path, help='输入的 .xlsx 文件')
    parser.add_argument('-o', '--output-dir', required=True, type=Path, help='Godot 项目内的输出文件夹')
    parser.add_argument('--project-root', type=Path, default=Path(__file__).resolve().parents[1],
                        help='project.godot 所在文件夹，默认为脚本所在 tools 文件夹的上一级')
    args = parser.parse_args()

    try:
        from openpyxl import load_workbook
        from openpyxl.utils.exceptions import InvalidFileException
    except ModuleNotFoundError:
        parser.exit(1, '缺少 Excel 读取依赖。请运行 python -m pip install openpyxl\n')

    try:
        project_root = args.project_root.resolve()
        output_dir = args.output_dir.resolve()
        if not (project_root / 'project.godot').is_file():
            raise ValueError(f'找不到 {project_root / "project.godot"}')
        if not output_dir.is_relative_to(project_root):
            raise ValueError('输出文件夹必须位于 Godot 项目内，以便对话能引用角色资源')
        if args.input.suffix.lower() != '.xlsx':
            raise ValueError('输入文件需要使用 .xlsx 格式')

        workbook = load_workbook(args.input, read_only=True)
        try:
            characters = read_characters(workbook, project_root)
            dialogues = read_dialogues(workbook, characters)
        finally:
            workbook.close()

        character_dir = output_dir / 'characters'
        characters_path = f'res://{character_dir.relative_to(project_root).as_posix()}'
        resources = {}
        for character_id, character in characters.items():
            path = character_dir / f'{character_id}.tres'
            resources[path] = render_character(character_id, character, resource_uid(path, project_root))
        for dialogue_id, lines in dialogues.items():
            path = output_dir / 'dialogues' / f'{dialogue_id}.tres'
            resources[path] = render_dialogue(dialogue_id, lines, characters_path, resource_uid(path, project_root))
        write_resources(output_dir, resources)
    except (ValueError, OSError, BadZipFile, ParseError, InvalidFileException) as error:
        parser.exit(1, f'转换失败：{error}\n')

    print(f'已导出 {len(characters)} 个角色和 {len(dialogues)} 个对话段落至 {output_dir}')


if __name__ == '__main__':
    main()
