"""Build a four-sided 47-tile terrain atlas from the authored terrain art."""
from pathlib import Path
from PIL import Image
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
TILE_DIR = ROOT / 'resources/tileset'
SIZE = 224
CELL = (214, 217)
COLUMNS = 12
ROWS = 4
THEMES = ('forest', 'cave', 'battlefield', 'altar', 'castle')
# Bit order follows clockwise sides and corners, starting at the top.
NEIGHBORS = ((0, -1), (1, -1), (1, 0), (1, 1), (0, 1),
             (-1, 1), (-1, 0), (-1, -1))
PEERING = ('top_side', 'top_right_corner', 'right_side', 'bottom_right_corner',
           'bottom_side', 'bottom_left_corner', 'left_side', 'top_left_corner')


def normalize(mask):
    for corner in (1, 3, 5, 7):
        if not (mask & (1 << (corner - 1)) and mask & (1 << ((corner + 1) % 8))):
            mask &= ~(1 << corner)
    return mask


MASKS = sorted({normalize(mask) for mask in range(256)})
assert len(MASKS) == 47


def source(atlas, col, row):
    return atlas.crop((col * 320, row * 248, (col + 1) * 320, (row + 1) * 248))


def build_theme(atlas, theme):
    core = np.asarray(source(atlas, 5, theme).crop((48, 24, 272, 248)), dtype=float).copy()
    surface = source(atlas, 2, theme)
    top = surface.getbbox()[1]
    edge = np.asarray(surface.crop((48, top, 272, top + SIZE)), dtype=float)
    # A mirrored edge repeats continuously across cells and between the two halves.
    edge = np.concatenate((edge[:, :SIZE // 2], edge[:, :SIZE // 2][:, ::-1]), axis=1)
    # Keep the deep soil from the original fill, feathering only the base of the trim.
    half = SIZE // 2
    y, x = np.mgrid[:half, :half]
    trim = (57, 69, 63, 69, 39)[theme]
    fade = lambda distance: np.clip((trim - distance) / 12, 0, 1)[..., None]
    horizontal = edge[:half, :half]
    vertical = horizontal.transpose(1, 0, 2)
    # Miter the turf on the outside corner, following the two straight edges.
    weight = np.clip((x - y + 4) / 8, 0, 1)[..., None]
    outer = horizontal * weight + vertical * (1 - weight)
    # Bend the original edge strip into a quarter circle on an inside corner.
    # The strip's endpoints use the same source pixels as the straight sides.
    radius = np.hypot(x, y)
    angle = np.arctan2(y, x)
    u = np.rint(np.sin(2 * angle) * (half - 1) * 0.66).astype(int)
    v = np.minimum(radius.astype(int), SIZE - 1)
    inner = edge[v, u]
    options = [(None, None), (horizontal, y), (vertical, x),
               (outer, np.minimum(x, y)), (inner, radius)]
    result = {}
    for mask in MASKS:
        pixels = core.copy()
        for top_bit, side_bit, corner_bit, flip_x, flip_y in (
            (0, 6, 7, False, False), (0, 2, 1, True, False),
            (4, 6, 5, False, True), (4, 2, 3, True, True),
        ):
            a = not bool(mask & (1 << top_bit))
            b = not bool(mask & (1 << side_bit))
            kind = int(a) + 2 * int(b)
            if kind == 0 and not mask & (1 << corner_bit):
                kind = 4
            if kind == 0:
                continue
            art, distance = options[kind]
            blend = fade(distance)
            if flip_x:
                art, blend = art[:, ::-1], blend[:, ::-1]
            if flip_y:
                art, blend = art[::-1], blend[::-1]
            ys = slice(half, SIZE) if flip_y else slice(0, half)
            xs = slice(half, SIZE) if flip_x else slice(0, half)
            pixels[ys, xs] = pixels[ys, xs] * (1 - blend) + art * blend
        result[mask] = Image.fromarray(np.rint(pixels).astype('uint8')).resize(CELL, Image.Resampling.LANCZOS)
    return result


def write_tileset():
    path = TILE_DIR / 'terrain.tres'
    text = path.read_text(encoding='utf-8')
    marker = '[ext_resource type="Texture2D" path="res://resources/tileset/terrain_four_sided.png" id="5_four_sided"]'
    if marker not in text:
        text = text.replace('[sub_resource type="TileSetAtlasSource"', marker + '\n\n[sub_resource type="TileSetAtlasSource"', 1)
    start = '[sub_resource type="TileSetAtlasSource" id="TileSetAtlasSource_four_sided"]'
    if start in text:
        text = text[:text.index(start)] + text[text.index('[resource]', text.index(start)):]
    section = [start, 'resource_name = "Four-sided terrain"', 'texture = ExtResource("5_four_sided")',
               'texture_region_size = Vector2i(214, 217)']
    for theme, name in enumerate(THEMES):
        for index, mask in enumerate(MASKS):
            cell = f'{index % COLUMNS}:{theme * ROWS + index // COLUMNS}/0'
            section.extend((f'{cell} = 0', f'{cell}/terrain_set = 0', f'{cell}/terrain = {theme}'))
            section.extend(f'{cell}/terrains_peering_bit/{bit} = {theme}' for i, bit in enumerate(PEERING) if mask & (1 << i))
            section.extend((f'{cell}/physics_layer_0/polygon_0/points = PackedVector2Array(-107, -108.5, 107, -108.5, 107, 108.5, -107, 108.5)',
                            f'{cell}/custom_data_0 = "{name}"'))
    text = text.replace('[resource]', '\n'.join(section) + '\n\n[resource]', 1)
    if 'terrain_set_0/mode' not in text:
        terrain = ['terrain_set_0/mode = 0']
        for i, (name, color) in enumerate(zip(('Forest', 'Cave', 'Old battlefield', 'Altar', 'Castle'),
                                              ('0.3, 0.7, 0.2', '0.5, 0.7, 0.5', '0.6, 0.5, 0.7', '0.8, 0.4, 0.4', '0.5, 0.5, 0.5'))):
            terrain.extend((f'terrain_set_0/terrain_{i}/name = "{name}"', f'terrain_set_0/terrain_{i}/color = Color({color}, 1)'))
        text = text.replace('physics_layer_0/collision_layer = 1', '\n'.join(terrain) + '\nphysics_layer_0/collision_layer = 1', 1)
    if 'sources/4 =' not in text:
        text += 'sources/4 = SubResource("TileSetAtlasSource_four_sided")\n'
    path.write_text(text, encoding='utf-8')


def main():
    atlas = Image.open(TILE_DIR / 'terrain_atlas.png').convert('RGBA')
    output = Image.new('RGBA', (CELL[0] * COLUMNS, CELL[1] * ROWS * len(THEMES)))
    themes = []
    for theme in range(len(THEMES)):
        tiles = build_theme(atlas, theme)
        themes.append(tiles)
        for i, mask in enumerate(MASKS):
            output.paste(tiles[mask], ((i % COLUMNS) * CELL[0], (theme * ROWS + i // COLUMNS) * CELL[1]))
    output.save(TILE_DIR / 'terrain_four_sided.png')
    write_tileset()
    return themes


if __name__ == '__main__':
    main()
