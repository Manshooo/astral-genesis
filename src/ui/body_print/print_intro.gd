extends Node3D
## Пролёт от монитора Вейла и первое вселение в камере биопринтера. [[Цикл забега]]

const FLIGHT := 3.35
const TRANSFER := 3.2
const HOLD_AT := 13.42

@onready var _desk: Node3D = $"../Workstation"
@onready var _printer: Node3D = $"../Bioprinter"
@onready var _cycle: Node3D = $"../Bioprinter/PrintCycle"
@onready var _brain: MeshInstance3D = $"../Bioprinter/Model/printer_mount/brain_specimen"
@onready var _camera: Camera3D = $Camera
@onready var _monitor: MeshInstance3D = $Monitor
@onready var _menu: Control = $Over/Selector
@onready var _spirit: Node3D = $Spirit
@onready var _pulse: OmniLight3D = $Pulse

var _skip := false
var _complete := false
var _playing := false


func _input(event: InputEvent) -> void:
	if _playing and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_skip = true
		get_viewport().set_input_as_handled()


func _ready() -> void:
	_monitor.global_transform = _desk.global_transform.translated_local(Vector3(0.025, 1.064, -0.129))
	_fly(0.0)


func play() -> String:
	var accepted: bool = await _menu.chosen
	if not accepted:
		return ""
	_playing = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Один снимок уже показанного меню остаётся на стекле при отъезде камеры.
	if DisplayServer.get_name() != "headless":
		var frame := get_viewport().get_texture().get_image()
		_monitor.material_override.albedo_texture = ImageTexture.create_from_image(frame)
		_monitor.show()
	var path: String = _menu.body.resource_path
	var sample_scene: PackedScene = _menu.sample
	_menu.hide()
	_menu.queue_free()
	$Over/Skip.show()
	var time := 0.0
	while time < FLIGHT and not _skip:
		await get_tree().process_frame
		time += get_process_delta_time()
		_fly(minf(time, FLIGHT))
	var sample := sample_scene.instantiate() as Node3D
	_cycle.completed.connect(func() -> void: _complete = true, CONNECT_ONE_SHOT)
	_cycle.print_for_player(sample)
	var contact := 0.0
	while not _complete and not _skip:
		await get_tree().process_frame
		var delta := get_process_delta_time()
		var t: float = _cycle.elapsed
		if t >= HOLD_AT and contact < TRANSFER:
			# Приостанавливаем привод перед открытием дверцы, пока БФЖ входит в оболочку.
			_cycle.set_physics_process(false)
			contact = minf(TRANSFER, contact + delta)
			_inhabit(sample, contact / TRANSFER, delta)
			if contact >= TRANSFER:
				_cycle.set_physics_process(true)
		_watch(t, contact / TRANSFER)
	$Over/Skip.hide()
	await UIManager.fade_to_black(0.08 if _skip else 0.22)
	_spirit.hide()
	_pulse.light_energy = 0.0
	_cycle.release_player()
	_camera.clear_current()
	return path


func _fly(t: float) -> void:
	var screen := _monitor.global_transform
	var panel := _monitor.mesh as QuadMesh
	var offset := panel.size.y * 0.5 / tan(deg_to_rad(_camera.fov * 0.5))
	var back := smoothstep(0.0, 1.95, t)
	var pan := smoothstep(1.05, FLIGHT, t)
	var eye := screen * Vector3(-0.22 * back, 0.55 * back, offset + 1.72 * back)
	var focus := screen * Vector3(0.0, 0.06 * back, 0.0)
	_camera.global_position = eye.lerp(_printer.to_global(Vector3(-0.75, 1.6, 4.05)), pan)
	_camera.look_at(focus.lerp(_printer.to_global(Vector3(0, 1.38, 0)), pan))


func _watch(t: float, contact: float) -> void:
	var build := smoothstep(0.0, 10.8, t)
	var widen := smoothstep(10.1, HOLD_AT, t)
	var close := smoothstep(0.38, 1.0, contact)
	var release := smoothstep(13.6, 16.2, t)
	var eye := Vector3(-0.75, 1.6, 4.05).lerp(Vector3(0.58, 1.45, 3.0), build)
	var focus := Vector3(0, 1.38 - 0.55 * sin(PI * build), 0)
	eye = eye.lerp(Vector3(-1.5, 1.84, 3.15), widen)
	focus = focus.lerp(Vector3(-1.16, 1.64, 0.0), widen)
	eye = eye.lerp(Vector3(-0.29, 1.66, 2.08), close)
	focus = focus.lerp(Vector3(0, 1.63, 0), close)
	eye = eye.lerp(Vector3(0.5, 1.48, 3.25), release)
	focus.y = lerpf(focus.y, 1.2, release)
	_camera.global_position = _printer.to_global(eye)
	_camera.look_at(_printer.to_global(focus))


func _inhabit(sample: Node3D, t: float, delta: float) -> void:
	var source := _brain.to_global(_brain.get_aabb().get_center())
	var chest := sample.to_global(Vector3(0, sample.height * 0.72, 0.09))
	if not _spirit.visible:
		_spirit.reset_at(source)
		_spirit.show()
	var move := smoothstep(0.11, 0.86, t)
	var arch := _printer.global_basis * Vector3(0, 0.54, 1.08)
	var center := source.lerp(chest, move) + arch * sin(PI * move)
	var absorb := smoothstep(0.72, 1.0, t)
	var strength := smoothstep(0.0, 0.16, t) * (1.0 - absorb)
	_spirit.scale = Vector3.ONE * lerpf(1.0, 0.08, absorb)
	_spirit.update_visual(center, delta, 0.0, 1.0 - strength)
	var targets: Dictionary[int, Vector3] = {}
	if t > 0.42:
		targets[1] = chest
		targets[2] = sample.to_global(Vector3(0, sample.height * 0.93, 0.1))
	_spirit.update_attraction(center, targets, delta)
	_pulse.global_position = center + _printer.global_basis.z * 0.19
	_pulse.light_energy = strength * (0.55 + 0.65 * exp(-pow((t - 0.82) * 15.0, 2)))
	if t >= 1.0:
		_spirit.hide()
