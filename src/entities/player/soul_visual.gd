extends Node3D
## Общий облик «Марево + Нити» для игрока и витрины. [[Захват тела#Облик души вне тела]]

const PATH_SAMPLES := 32
const THREAD_COUNT := 12
const ATTRACTION_RADIUS := 1.9
const TransferFx := preload("res://src/entities/player/soul_transfer_fx.gd")

@export_range(0.5, 1.5, 0.01) var visual_scale := 0.75
@export_range(0.1, 2.0, 0.01) var trail_seconds := 1.1
@export_range(0.1, 5.0, 0.1) var full_flow_speed := 1.2

var _history := PackedVector3Array()
var _path := PackedVector3Array()
var _previous := Vector3.ZERO
var _clock := 0.0
var _flow := 0.0
var _root_speed := 0.0
var _root_angle := 0.0
var _wake_velocity := Vector3.ZERO
var _wake_offset := Vector3.ZERO
var _transfer_shape_active := false
var _target_ids := PackedInt64Array()
var _target_positions := PackedVector3Array()
var _attraction := PackedVector4Array()

@onready var haze: MeshInstance3D = $Haze
@onready var threads: MultiMeshInstance3D = $Threads
@onready var transfer: TransferFx = $Transfer
@onready var _thread_material: ShaderMaterial = threads.material_override


func _ready() -> void:
	_history.resize(PATH_SAMPLES)
	_path.resize(PATH_SAMPLES)
	_target_ids.resize(THREAD_COUNT)
	_target_positions.resize(THREAD_COUNT)
	_attraction.resize(THREAD_COUNT)
	threads.set_instance_shader_parameter(&"visual_scale", visual_scale)
	_apply_shape(false)
	reset_at(global_position)


func reset_at(center: Vector3) -> void:
	_previous = center
	_history.fill(center)
	_clock = 0.0
	_flow = 0.0
	_wake_velocity = Vector3.ZERO
	_wake_offset = Vector3.ZERO
	_target_ids.fill(0)
	_attraction.fill(Vector4.ZERO)
	_thread_material.set_shader_parameter(&"attraction", _attraction)


func update_visual(center: Vector3, delta: float, decay: float, fade: float) -> void:
	global_position = center
	var displacement := center - _previous
	if displacement.length_squared() > 36.0:
		reset_at(center)
		displacement = Vector3.ZERO
	var velocity := displacement / maxf(delta * full_flow_speed, 0.001)
	var step := trail_seconds / (PATH_SAMPLES - 1)
	_clock += delta
	while _clock >= step:
		_clock -= step
		for i in range(PATH_SAMPLES - 1, 0, -1):
			_history[i] = _history[i - 1]
		_history[0] = center - velocity * full_flow_speed * _clock
	_previous = center

	_path[0] = Vector3.ZERO
	var fraction := _clock / step
	for i in range(1, PATH_SAMPLES):
		_path[i] = _history[i - 1].lerp(_history[i], 1.0 - fraction) - center
	_flow = lerpf(_flow, minf(velocity.length(), 1.0), 1.0 - exp(-4.0 * delta))
	var turn_rate := 0.65 + 0.8 * _flow + 0.55 * clampf(velocity.x, -1.0, 1.0)
	_root_speed = lerpf(_root_speed, turn_rate, 1.0 - exp(-2.3 * delta))
	_root_angle = fposmod(_root_angle + _root_speed * delta, TAU)
	_wake_velocity = _wake_velocity.lerp(velocity.limit_length(), 1.0 - exp(-5.0 * delta))
	_wake_offset = (_wake_offset + _wake_velocity * delta).limit_length(2.0)

	_thread_material.set_shader_parameter(&"path", _path)
	_thread_material.set_shader_parameter(&"flow", _flow)
	_thread_material.set_shader_parameter(&"root_angle", _root_angle)
	haze.set_instance_shader_parameter(&"travel", _wake_velocity)
	haze.set_instance_shader_parameter(&"travel_offset", _wake_offset)
	haze.set_instance_shader_parameter(&"decay", decay)
	threads.set_instance_shader_parameter(&"decay", decay)
	haze.transparency = fade
	threads.transparency = fade


func update_attraction(center: Vector3, nearby: Dictionary[int, Vector3], delta: float) -> void:
	if nearby.is_empty() and _target_ids.count(0) == THREAD_COUNT:
		return
	var targets := nearby
	if not nearby.is_empty() and nearby.size() <= 3:
		targets = nearby.duplicate()
		for id in nearby:
			targets[-id] = nearby[id]
	for id in targets:
		if not _target_ids.has(id):
			var slot := _target_ids.find(0)
			if slot < 0:
				break
			_target_ids[slot] = id
			_target_positions[slot] = targets[id]

	var blend := 1.0 - exp(-16.0 * delta)
	for i in THREAD_COUNT:
		var id := _target_ids[i]
		if id == 0:
			continue
		var strength := 0.0
		if targets.has(id):
			_target_positions[i] = _target_positions[i].lerp(targets[id], blend)
			strength = 1.0 - smoothstep(1.45, ATTRACTION_RADIUS, center.distance_to(targets[id]))
		var weight := lerpf(_attraction[i].w, strength, blend)
		if weight < 0.01 and strength == 0.0:
			_target_ids[i] = 0
			_attraction[i] = Vector4.ZERO
			continue
		var offset := (_target_positions[i] - center).limit_length(ATTRACTION_RADIUS)
		_attraction[i] = Vector4(offset.x, offset.y, offset.z, weight)
	_thread_material.set_shader_parameter(&"attraction", _attraction)


func set_transfer_shape(active: bool) -> void:
	if not active and not _transfer_shape_active:
		return
	_transfer_shape_active = active
	_apply_shape(active)


func _apply_shape(active: bool) -> void:
	var size_factor := transfer.core_size if active else 1.0
	threads.visible = not active
	haze.visible = size_factor > 0.03
	var size := maxf(size_factor, 0.04) * visual_scale
	var stretch := transfer.core_stretch if active else 0.0
	var axis := transfer.core_axis if active and not transfer.core_axis.is_zero_approx() else Vector3.FORWARD
	haze.basis = Basis(Quaternion(Vector3.FORWARD, axis)) * Basis.from_scale(Vector3(size, size, size * (1.0 + stretch)))
	haze.set_instance_shader_parameter(&"transfer_size", size)
	haze.set_instance_shader_parameter(&"transfer_axis", axis * (stretch / (1.0 + stretch)))
