extends Node3D
## Цикл печати образца X-16. Дверь и подача идут по одной шкале времени. [[Взаимодействие]]

signal completed

const CameraRigScript := preload("res://src/entities/player/camera_rig.gd")
const BUILD_START := 1.8
const BUILD_END := 11.8
const CURE_TIME := 0.72
const MIN_HEIGHT := 0.315
const PARK := 2.78
const NOZZLES := 12
const SPIN_RAMP := 0.8
const ROTOR_TURNS := 3
const PROFILE_HZ := 60
const PROFILE_STEPS := int((BUILD_END - BUILD_START) * PROFILE_HZ)
const VALVE_TIME := 0.16
const TRANSIT_TIME := 0.1
const DROPLET_FLAGS := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY

@export var hose_material: ShaderMaterial

@onready var _mount: Node3D = $"../Model/printer_mount"
@onready var _lift: AnimatableBody3D = $"../Model/print_carriage"
@onready var _rotor: AnimatableBody3D = $"../Model/print_carriage/print_rotor"
@onready var _door: AnimatableBody3D = $"../Model/pressure_door"
@onready var _sample: Node3D = $Sample
@onready var _drive: AnimationPlayer = $Drive
@onready var _spray: GPUParticles3D = $Spray
@onready var _mist: GPUParticles3D = $Mist
@onready var _glow: OmniLight3D = $Front
@onready var _lamp: OmniLight3D = $WorkLight
@onready var _switch: E_InteractableObject = $"../PrintSwitch"

var _jets: Array[Node3D] = []
var _threads: Array[MeshInstance3D] = []
var _profiles: Array[PackedVector3Array] = []
var _hoses: Array[MeshInstance3D] = []
var _ports: Array[Node3D] = []
var _clock := 0.0
var _running := false
var _released := false
var _rng := RandomNumberGenerator.new()
var _splash_time := 0.0
var door_angle := 0.0
var power := 0.0
var elapsed: float:
	get:
		return _clock


func _enter_tree() -> void:
	CameraRigScript.allow_through($"../Model/pressure_door")


func _ready() -> void:
	set_physics_process(false)
	_sample.position = _mount.get_node("PrintOrigin").position
	for i in range(1, NOZZLES + 1):
		_jets.append(_rotor.get_node("Jet%02d" % i))
		_threads.append(get_node("Jets/Stream%02d" % i))
	for side in ["L", "R"]:
		var hose := _mount.get_node("line_" + side) as MeshInstance3D
		hose.material_override = hose_material
		hose.extra_cull_margin = 1.4
		_hoses.append(hose)
		_ports.append(_lift.get_node("line_" + side + "_in"))
	_drive.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_lift.sync_to_physics = false
	_rotor.sync_to_physics = false
	_door.sync_to_physics = false


## Стартовый образец остаётся в камере только до передачи управления игроку.
func print_for_player(sample: Node3D) -> void:
	$Sample.hide()
	_sample = sample
	add_child(sample)
	_sample.position = $Sample.position
	_profiles.clear()
	start()


func release_player() -> void:
	if _running:
		# Пропуск приводит и коллизию створки, и каретку в штатное конечное положение.
		_advance(_drive.current_animation_length - _clock + 0.01)
	_sample.hide()
	_sample.queue_free()
	_sample = $Sample
	_profiles.clear()


func start(_source: Entity = null) -> void:
	if _running:
		return
	_running = true
	_clock = 0.0
	_splash_time = 0.0
	_sample.prepare()
	var prompt := _switch.get_component(C_Interactable) as C_Interactable
	if prompt:
		prompt.enabled = false
	_drive.play(&"cycle")
	_drive.advance(0.0)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_advance(delta)


func _advance(delta: float) -> void:
	_clock += delta
	# Распределяем расчёт по кадрам первой продувки.
	while (
		_clock < BUILD_END and _profiles.size() < NOZZLES
		and _clock >= BUILD_START * _profiles.size() / NOZZLES
	):
		_profiles.append(_flow_profile(_jets[_profiles.size()].position))
	_drive.advance(delta)
	var closing := _released and _clock < 1.46
	var angle := 94.0 * (1.0 - smoothstep(0.0, 1.46, _clock)) if closing else door_angle
	_door.rotation.y = deg_to_rad(angle)
	_lamp.light_energy = power
	var duration := BUILD_END - BUILD_START
	var fraction := clampf((_clock - BUILD_START) / duration, 0.0, 1.0)
	var level: float = _sample.height * fraction
	var plane := _sample.position.y + level
	var rail := maxf(MIN_HEIGHT, plane + 0.025)
	if _clock < BUILD_START:
		rail = lerpf(PARK if _released else 1.4, MIN_HEIGHT, smoothstep(0.18, BUILD_START, _clock))
	elif _clock > BUILD_END:
		rail = lerpf(rail, PARK, smoothstep(BUILD_END, 13.48, _clock))
	_move_ring(rail)
	var curing := smoothstep(BUILD_END, BUILD_END + CURE_TIME, _clock)
	_sample.visible = _clock >= BUILD_START
	_sample.set_front(level + 0.32 * curing)
	_feed(plane, fraction, delta)
	_mist.emitting = (_clock > 0.35 and _clock < 1.3) or (_clock > 12.8 and _clock < 14.75)
	if not _drive.is_playing():
		_sample.finish()
		_released = true
		_running = false
		set_physics_process(false)
		var prompt := _switch.get_component(C_Interactable) as C_Interactable
		if prompt:
			prompt.enabled = true
		completed.emit()


func _move_ring(height: float) -> void:
	_lift.position.y = height
	_rotor.rotation.y = _rotor_angle(_clock)
	for i in _hoses.size():
		var hose := _hoses[i]
		var drop := hose.position.y - height - _ports[i].position.y
		hose.set_instance_shader_parameter(&"drop", drop)
		var sway := 0.021 * sin(3.0 * _clock + i) * sin(PI * clampf(_clock / 13.48, 0.0, 1.0))
		hose.set_instance_shader_parameter(&"sway", sway)


func _rotor_angle(time: float) -> float:
	# Интеграл скорости по времени цикла. Перед подачей разгон, после неё торможение.
	var duration := BUILD_END - BUILD_START
	var speed := TAU * ROTOR_TURNS / (duration + SPIN_RAMP)
	if time < BUILD_START:
		var elapsed := maxf(0.0, time - BUILD_START + SPIN_RAMP)
		return speed * elapsed * elapsed / (2.0 * SPIN_RAMP)
	if time > BUILD_END:
		var left := maxf(0.0, BUILD_END + SPIN_RAMP - time)
		return TAU * ROTOR_TURNS - speed * left * left / (2.0 * SPIN_RAMP)
	return speed * (time - BUILD_START + SPIN_RAMP * 0.5)


# Поза и траектория повторяются. Два прохода дают время до ближайшего
# края участка подачи, чтобы клапан успел закрыться ещё до просвета между ногами.
func _flow_profile(nozzle: Vector3) -> PackedVector3Array:
	var profile := PackedVector3Array()
	profile.resize(PROFILE_STEPS + 1)
	for step in range(1, PROFILE_STEPS):
		var time := BUILD_START + float(step) / PROFILE_HZ
		var axis: Vector3 = Vector3.UP * (_sample.height * step / PROFILE_STEPS)
		var radial := nozzle.rotated(Vector3.UP, _rotor_angle(time))
		if not _sample.contact(axis + radial, axis).is_empty():
			profile[step] = Vector3(profile[step - 1].x + 1.0, 0.0, 0.0)
	var remaining := 0.0
	for step in range(PROFILE_STEPS - 1, 0, -1):
		var elapsed := profile[step].x
		if elapsed == 0.0:
			remaining = 0.0
			continue
		remaining += 1.0
		# Напор, начало и конец заполненного участка от сопла (0) до тела (1).
		var pressure := smoothstep(3.0, VALVE_TIME * PROFILE_HZ, minf(elapsed, remaining))
		var head := clampf((elapsed - 3.0) / (TRANSIT_TIME * PROFILE_HZ), 0.0, 1.0)
		var tail := 1.0 - clampf((remaining - 3.0) / (TRANSIT_TIME * PROFILE_HZ), 0.0, 1.0)
		profile[step] = Vector3(pressure, tail, head)
	return profile


func _feed(plane: float, fraction: float, delta: float) -> void:
	var printing := fraction > 0.0 and fraction < 1.0
	var frame := fraction * PROFILE_STEPS
	var step := floori(frame)
	_glow.position.y = plane + 0.14
	_glow.light_energy = (0.13 + 0.018 * sin(21.0 * _clock)) if printing else 0.0
	_splash_time += delta
	var splash := _splash_time >= 1.0 / 45.0
	if splash:
		_splash_time = fmod(_splash_time, 1.0 / 45.0)
	for i in NOZZLES:
		var thread := _threads[i]
		if not printing:
			thread.hide()
			continue
		var radial := _rotor.transform * _jets[i].position
		var axis := Vector3.UP * (plane - _sample.position.y)
		var hit: Dictionary = _sample.contact(axis + radial, axis)
		if hit.is_empty():
			thread.hide()
			continue
		# На краях контакта напор ещё нулевой, но струя уже следует за соплом.
		var state := _profiles[i][step].lerp(_profiles[i][step + 1], frame - step)
		var flow := state.x
		var from := _lift.position + radial
		var to: Vector3 = _sample.position + hit.position
		var direction := (to - from).normalized()
		var basis_y := to - from
		var basis_x := direction.cross(Vector3.UP).normalized()
		var basis_z := basis_x.cross(direction)
		thread.transform = Transform3D(Basis(basis_x, basis_y, basis_z), (from + to) * 0.5)
		thread.set_instance_shader_parameter(&"flow", flow)
		thread.set_instance_shader_parameter(&"liquid", Vector3(state.y, state.z, _clock + i * 0.317))
		if not thread.visible:
			thread.show()
			# После паузы старая позиция осталась на другом участке кольца.
			thread.reset_physics_interpolation()
		if splash and state.z >= 1.0 and _rng.randf() < flow * 0.7:
			var v := Vector3(_rng.randf_range(-0.21, 0.21), _rng.randf_range(0.22, 0.73), _rng.randf_range(-0.21, 0.21))
			_spray.emit_particle(Transform3D(Basis.IDENTITY, to), v - 0.22 * direction, Color.WHITE, Color.WHITE, DROPLET_FLAGS)
