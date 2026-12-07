class_name DialogueLine
extends Resource

enum PortraitSide { LEFT = 0, RIGHT = 1 }

## Leave empty for narration.
@export var speaker: DialogueCharacter
@export_multiline var text: String
## Leave empty to use the character's default portrait.
@export var portrait_id: StringName
## Which side displays the speaker's portrait for this line.
@export var portrait_side: PortraitSide = PortraitSide.LEFT
