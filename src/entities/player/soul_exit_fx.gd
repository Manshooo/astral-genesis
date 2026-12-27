class_name SoulExitFx
extends Node3D
## Роняет оставленную оболочку и разыгрывает распад. [[Захват тела#Распад оболочки]]

const TransferFx := preload("res://src/entities/player/soul_transfer_fx.gd")

enum Concept { FILAMENTS, FRACTURE, ASH }
const DURATIONS: Array[float] = [1.0, 0.78, 1.35]

## Сколько тело падает, прежде чем начать испаряться.
@export var fall_seconds := 0.28
@export var evaporate_seconds := 1.22
## Время на затухание осколков и пыли после исчезновения тела.
@export var linger_seconds := 2.2
## Центр выброса над подошвой у тел без рэгдолла.
@export var burst_height := 1.0
@export var concept := Concept.FILAMENTS
@export_range(1, 32) var filament_count := 12
@export var decay_material: ShaderMaterial
## Толчок верха тела вперёд при выходе стоя, м/с: без него тело из позы покоя стояло бы истуканом и оседало на месте.
@export var stand_push := 0.8

var forced_exit_seconds := 0.0

var _soul: Node3D
var _husk: Node3D
var _bones: Array[PhysicalBone3D] = []
var _geometry: Array[GeometryInstance3D] = []
var _velocity := Vector3.ZERO
var _kicked := false
var _decaying := false
var _time := 0.0
var _forward := Vector3.FORWARD
var _decay_height := Vector2(0.0, 1.0)
var _local_bounds := AABB()

@onready var _burst := %Burst as GPUParticles3D
@onready var _vapor := %Vapor as GPUParticles3D
@onready var _filaments := %Filaments as MultiMeshInstance3D
@onready var _transfer: TransferFx = $Transfer


## Тело ставится подошвой в placement — туда, где стоял риг; velocity — скорость рига в момент выхода; pose —
## поза костей надетого тела в этот миг (имя кости → локальная поза), пустая — тело стартует из своей позы покоя;
## look — облик надетого тела (C_Look), иначе сгорало бы тело в одежде сцены, а не та, что носили.
func start(body_scene: PackedScene, placement: Transform3D, velocity: Vector3, soul: Node3D, pose: Dictionary = {},
		look: C_Look = null) -> void:
	global_transform = placement
	_soul = soul
	_velocity = velocity
	_forward = -placement.basis.z
	_husk = body_scene.instantiate() as Node3D
	# Ни луч захвата, ни игрок оболочку не задевают: она декорация, а не тело — поглощённое не захватить снова.
	# Маска остаётся — кости падают на пол. До add_child: рэгдолл стартует в _ready.
	for node in [_husk] + _husk.find_children("*", "CollisionObject3D", true, false):
		if node is CollisionObject3D:
			(node as CollisionObject3D).collision_layer = 0
	var body := _husk as Node as E_Body
	if body != null:
		body.has_exit_pose = not pose.is_empty()
	_apply_pose(pose)
	RS_EntityVisuals.dress(_husk.get_node_or_null(E_Body.VISUAL_NODE), look)
	add_child(_husk)
	for node in _husk.find_children("*", "PhysicalBone3D", true, false):
		_bones.append(node as PhysicalBone3D)
	for node in _husk.find_children("*", "GeometryInstance3D", true, false):
		var part := node as GeometryInstance3D
		if not part.is_visible_in_tree():
			continue
		_geometry.append(part)
		var box := RS_EntityVisuals.transform_relative_to(part, _husk) * part.get_aabb()
		_local_bounds = box if _local_bounds.size == Vector3.ZERO else _local_bounds.merge(box)
	_decay_height = Vector2(_husk.global_position.y + _local_bounds.position.y, maxf(_local_bounds.size.y, 0.2))
	if concept == Concept.FILAMENTS:
		# В headless при копировании MultiMesh ненулевого размера буфер остаётся пустым.
		_filaments.multimesh.instance_count = filament_count
	else:
		_configure_particles()


func _physics_process(_delta: float) -> void:
	# Скорость костям — со второго физкадра после старта рэгдолла: в первом он только встаёт в позу и перезаписал бы её.
	if _kicked or _bones.is_empty() or _time <= 0.0:
		return
	_kicked = true
	_topple()


## Тело теряет управление: скорость костям растёт с высотой — верх уходит дальше ног, и тело заваливается, а не
## скользит истуканом. Выход стоя добавляет верху толчок вперёд, иначе тело из позы покоя оседало бы на месте.
func _topple() -> void:
	var low := INF
	var high := -INF
	for bone in _bones:
		low = minf(low, bone.global_position.y)
		high = maxf(high, bone.global_position.y)
	var push := _forward * stand_push * (1.0 - clampf(_velocity.length() / 2.0, 0.0, 1.0))
	for bone in _bones:
		var up := clampf((bone.global_position.y - low) / maxf(high - low, 0.01), 0.0, 1.0)
		bone.linear_velocity = _velocity * lerpf(0.35, 1.3, up) + push * up


## Поза брошенного тела — та, в которой его застал выход: ставится скелету ДО add_child, потому что рэгдолл стартует
## в _ready тела и берёт позу скелета в этот миг. Кости сверяются по имени — скелеты одной сцены совпадают.
func _apply_pose(pose: Dictionary) -> void:
	if pose.is_empty():
		return
	for node in _husk.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		for bone_name: String in pose:
			var bone := skeleton.find_bone(bone_name)
			if bone < 0:
				continue
			var local: Transform3D = pose[bone_name]
			skeleton.set_bone_pose_position(bone, local.origin)
			skeleton.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())
			skeleton.set_bone_pose_scale(bone, local.basis.get_scale())


func _process(delta: float) -> void:
	_time += delta
	if _time < forced_exit_seconds and is_instance_valid(_soul) and is_instance_valid(_husk):
		var target := _soul.get_global_transform_interpolated().origin
		_transfer.draw_forced_exit(_husk, _geometry, target, _husk_center(), _time / forced_exit_seconds)
	var onset := maxf(fall_seconds, forced_exit_seconds)
	var duration := evaporate_seconds * DURATIONS[concept]
	var t := clampf((_time - onset) / maxf(duration, 0.001), 0.0, 1.0)
	if is_instance_valid(_husk) and _time >= onset:
		if not _decaying:
			_transfer.clear()
			_start_decay()
		if concept == Concept.FILAMENTS:
			_update_filaments(t)
		else:
			_vapor.global_position = _husk_center()
			_vapor.emitting = t > 0.08 and t < 0.88
		var progress := _decay_curve(t)
		for g in _geometry:
			g.set_instance_shader_parameter(&"decay_progress", progress)
		if t >= 1.0:
			_husk.queue_free()
			_husk = null
	var linger := 0.0 if concept == Concept.FILAMENTS else linger_seconds
	if _time >= onset + duration + linger:
		queue_free()


func _update_filaments(t: float) -> void:
	_filaments.visible = is_instance_valid(_soul)
	if not _filaments.visible:
		return
	var target := _soul.get_global_transform_interpolated().origin
	var strands := _filaments.multimesh
	var bounds := AABB(_filaments.to_local(target), Vector3.ZERO)
	for i in strands.instance_count:
		var root: Vector3
		if _bones.is_empty():
			var angle := i * 2.39996
			var height := (i + 0.5) / strands.instance_count
			var offset := Vector3(cos(angle) * 0.28, height - 0.5, sin(angle) * 0.28)
			root = _local_bounds.get_center() + offset * _local_bounds.size
		else:
			var bone := _bones[floori(float(i) * _bones.size() / strands.instance_count)]
			root = _filaments.to_local(bone.get_global_transform_interpolated().origin)
		strands.set_instance_transform(i, Transform3D(Basis.IDENTITY, root))
		bounds = bounds.expand(root)
	# Изгибы и дальний конец ленты появляются только в вершинном шейдере.
	_filaments.custom_aabb = bounds.grow(0.8)
	_filaments.set_instance_shader_parameter(&"soul_position", target)
	_filaments.set_instance_shader_parameter(&"unravel", t)


func _decay_curve(t: float) -> float:
	match concept:
		Concept.FRACTURE:
			return 0.32 * smoothstep(0.07, 0.22, t) + 0.43 * smoothstep(0.34, 0.49, t) + 0.25 * smoothstep(0.68, 0.96, t)
		Concept.ASH:
			return smoothstep(0.0, 1.0, t)
		_:
			return pow(t, 1.35)


func _start_decay() -> void:
	_decaying = true
	if concept != Concept.FILAMENTS:
		_burst.global_position = _husk_center()
		_burst.restart()
	var height := _decay_height
	if not _bones.is_empty():
		var low := INF
		var high := -INF
		for bone in _bones:
			low = minf(low, bone.global_position.y)
			high = maxf(high, bone.global_position.y)
		height = Vector2(low - 0.12, maxf(high - low + 0.24, 0.2))
	for g in _geometry:
		var mesh_instance := g as MeshInstance3D
		if decay_material == null or mesh_instance == null or mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var decay := decay_material.duplicate() as ShaderMaterial
			var own := mesh_instance.get_active_material(surface) as BaseMaterial3D
			if own != null:
				decay.set_shader_parameter(&"albedo_color", own.albedo_color)
				decay.set_shader_parameter(&"albedo_tex", own.albedo_texture)
				decay.set_shader_parameter(&"uv_scale", Vector2(own.uv1_scale.x, own.uv1_scale.y))
				decay.set_shader_parameter(&"uv_offset", Vector2(own.uv1_offset.x, own.uv1_offset.y))
				decay.set_shader_parameter(&"roughness", own.roughness)
				decay.set_shader_parameter(&"metalness", own.metallic)
			mesh_instance.set_surface_override_material(surface, decay)
		mesh_instance.material_override = null
		g.set_instance_shader_parameter(&"decay_concept", int(concept))
		g.set_instance_shader_parameter(&"decay_height", height)


func _configure_particles() -> void:
	var vapor := _vapor.process_material as ParticleProcessMaterial
	vapor.emission_box_extents = (_local_bounds.size * 0.4).max(Vector3(0.15, 0.15, 0.15))
	var burst := _burst.process_material as ParticleProcessMaterial
	_burst.set_instance_shader_parameter(&"decay_concept", int(concept))
	_vapor.set_instance_shader_parameter(&"decay_concept", int(concept))
	match concept:
		Concept.FRACTURE:
			burst.initial_velocity_min = 0.55
			burst.initial_velocity_max = 1.25
			burst.gravity = Vector3.DOWN * 1.8
			_burst.lifetime = 0.65
			_vapor.amount = 36
		Concept.ASH:
			vapor.gravity = Vector3.UP * 0.6
			vapor.spread = 36.0
			_vapor.amount = 120


## Пока тело падает, середина — по костям; у тела без рэгдолла — по его коробке.
func _husk_center() -> Vector3:
	if _bones.is_empty():
		return _husk.global_position + _husk.global_basis.y * burst_height
	var sum := Vector3.ZERO
	for bone in _bones:
		sum += bone.global_position
	return sum / _bones.size()
