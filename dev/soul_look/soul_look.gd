extends Node3D
## Витрина игрового облика души. [[Облик БФЖ]]

const SoulMover := preload("res://dev/soul_look/soul_mover.gd")
const SoulVisual := preload("res://src/entities/player/soul_visual.gd")

var _decay := 0.0
var _yaw := -0.2
var _pitch := -0.4
var _distance := 3.6
var _distance_goal := 3.6
var _orbiting := false

@onready var _mover: SoulMover = $Mover
@onready var _visual: SoulVisual = $Mover/SoulCloud
@onready var _camera: Camera3D = %SideCamera
@onready var _hud: Label = %Hud


func _ready() -> void:
	_mover.paused = false
	_visual.reset_at(_mover.blob.global_position)


func _process(delta: float) -> void:
	var center := _mover.blob.global_position
	_visual.update_visual(center, delta, _decay, 0.0)
	_distance = lerpf(_distance, _distance_goal, 1.0 - exp(-6.0 * delta))
	var direction := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch))
	_camera.look_at_from_position(center + direction * _distance, center)
	_hud.text = "Марево + Нити · Кость\nЛКМ орбита · колесо зум · F движение %s · [ ] распад %.1f" % [
		"стоит" if _mover.paused else "идёт", _decay]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F:
				_mover.paused = not _mover.paused
			KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
				var step := 0.1 if event.physical_keycode == KEY_BRACKETRIGHT else -0.1
				_decay = clampf(snappedf(_decay + step, 0.1), 0.0, 1.0)
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_orbiting = event.pressed
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					var zoom := 0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1
					_distance_goal = clampf(_distance_goal * zoom, 1.2, 6.0)
	elif event is InputEventMouseMotion and _orbiting:
		_yaw -= event.relative.x * 0.003
		_pitch = clampf(_pitch - event.relative.y * 0.003, -1.4, 1.2)
