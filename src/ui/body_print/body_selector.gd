extends Control
## Выбор оболочки на мониторе Вейла. В карточке — базовые данные тела. [[Интерфейс]]

signal chosen(accepted: bool)

@export var body: PackedScene
@export var sample: PackedScene

@onready var _model: Node3D = %Stage.get_node("Model")
@onready var _print: Button = %Print


func _ready() -> void:
	%Pose.play(&"human/idle")
	%PortraitPose.play(&"human/idle")
	%PortraitPose.advance(0.0)
	%PortraitPose.pause()
	%Portrait.texture = %PortraitView.get_texture()
	%Preview.gui_input.connect(_rotate)
	%Card.pressed.connect(_print.grab_focus)
	_print.pressed.connect(_choose.bind(true))
	_print.grab_focus()
	var path := body.resource_path
	%BodyName.text = E_Body.name_key_of_scene(path)
	%Grade.text = "L%d" % E_Body.class_of_scene(path)
	var abilities := PackedStringArray()
	for trait_data in E_Body.traits_of_scene(path):
		if trait_data is C_Health:
			%Health.text = str(int(trait_data.maximum))
		elif trait_data is C_BodyDecay:
			%Lifetime.text = tr("PRINT_SECONDS") % trait_data.maximum
		elif trait_data is C_Walk:
			%Speed.text = tr("PRINT_MPS") % trait_data.speed
		elif trait_data is C_Attack:
			%Damage.text = str(int(trait_data.damage))
		elif trait_data is C_Ability and not trait_data.name_key.is_empty():
			abilities.append(tr(trait_data.name_key))
	%Actions.visible = not abilities.is_empty()
	%Actions.text = "   /   ".join(abilities)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _print.disabled or UIManager.has_screens():
		return
	if not event.is_action_pressed("ui_cancel") or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	if await UIManager.confirm("CONFIRM_QUESTION", "CONFIRM_CANCEL", "CONFIRM_CONTINUE"):
		_choose(false)


func _choose(accepted: bool) -> void:
	_print.disabled = true
	chosen.emit(accepted)


func _rotate(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_model.rotate_y(event.relative.x * 0.012)
