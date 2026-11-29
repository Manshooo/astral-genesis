extends MeshInstance3D
## Тянет ленты между сгустком и телом и возвращает телу его облик. [[Захват тела#Переход души]]

const CONTACT := preload("res://src/entities/player/soul_contact.gdshader")
const CONTACT_NAMES: Array[StringName] = [&"contact_a", &"contact_b", &"contact_c"]
const SEGMENTS := 20
const HEIGHTS: Array[float] = [0.65, 0.39, 0.81]
const SIDE: Array[float] = [-0.20, 0.29, 0.13]

var center := Vector3.ZERO
var core_size := 1.0
var core_axis := Vector3.FORWARD
var core_stretch := 0.0

var _from := BodyContacts.new()
var _to := BodyContacts.new()
var _contact_material := ShaderMaterial.new()
var _ribbons: ImmediateMesh
var _camera_position := Vector3.ZERO
var _drawing := false


func _ready() -> void:
	global_transform = Transform3D.IDENTITY
	_contact_material.shader = CONTACT
	_ribbons = mesh as ImmediateMesh


func update_transfer(soul: Entity, snatch: C_BodySnatch, origin: Vector3, camera: Camera3D) -> void:
	if not snatch.transition_cleared.is_connected(clear):
		snatch.transition_cleared.connect(clear, CONNECT_ONE_SHOT)
	var t := snatch.visual_progress()
	var worn := soul.has_component(C_Embodied)
	if worn and not _from.bound:
		var appearance := soul.get_node_or_null(NodePath(O_BodyVisual.WORN_NODE))
		var parts := [RS_EntityVisuals.primary(soul)] if appearance == null else (
			appearance.find_children("*", "MeshInstance3D", true, false)
		)
		_from.bind(parts, _contact_material)

	_ribbons.clear_surfaces()
	_drawing = false
	_camera_position = camera.global_position if camera != null else origin + Vector3.BACK * 3.0
	if snatch.phase == C_BodySnatch.Phase.ENTER and is_instance_valid(snatch.target):
		var target := snatch.target as Node as Node3D
		if target == null:
			center = origin
			return
		if not _to.bound:
			_to.bind(RS_EntityVisuals.geometries(snatch.target), _contact_material, target)
		var shape := E_Body.form_of(snatch.target)
		var target_origin := target.get_global_transform_interpolated().origin
		if shape != null:
			target_origin += shape.foot_offset()
		_enter(origin, target_origin, worn, t)
	else:
		_leave(origin, snatch.exit_offset, t)
	if _drawing:
		_ribbons.surface_end()


func clear() -> void:
	_from.restore()
	_to.restore()
	_ribbons.clear_surfaces()
	core_size = 1.0


func draw_forced_exit(body: Node3D, geometry: Array, soul_position: Vector3, body_center: Vector3, t: float) -> void:
	if not _from.bound:
		_from.bind(geometry, _contact_material, body)
	_ribbons.clear_surfaces()
	_drawing = false
	var camera := get_viewport().get_camera_3d()
	_camera_position = camera.global_position if camera != null else soul_position + Vector3.BACK
	center = body_center.lerp(soul_position, smoothstep(0.0, 0.7, t))
	_detach(body_center, soul_position - body_center, t)
	if _drawing:
		_ribbons.surface_end()


func _exit_tree() -> void:
	clear()


func _enter(origin: Vector3, target: Vector3, worn: bool, t: float) -> void:
	var destination := _to.middle(target)
	var pull := smoothstep(0.20, 0.98, t)
	core_axis = (destination - origin).normalized()
	core_stretch = 0.58 * sin(PI * pull)
	center = origin.lerp(destination, pull)
	center += Vector3.UP * sin(pull * PI) * 0.13
	core_size = (smoothstep(0.04, 0.38, t) if worn else 1.0) * (1.0 - smoothstep(0.48, 1.0, t))
	var approach := origin - destination
	for i in CONTACT_NAMES.size():
		var contact := _to.anchor(target, approach, i)
		var reach := smoothstep(0.015 + i * 0.065, 0.24 + i * 0.065, t)
		var held := smoothstep(0.85, 1.0, reach) * (1.0 - smoothstep(0.78, 1.0, t))
		_to.light(i, contact, held * (0.72 + 0.28 * sin(t * 24.0 + float(i))))
		_thread(center, center.lerp(contact, reach), t, i, reach * (1.0 - smoothstep(0.86, 1.0, t)))
	_to.shiver(approach, t, smoothstep(0.18, 0.36, t) * (1.0 - smoothstep(0.46, 0.97, t)))
	if worn:
		_detach(origin, destination - origin, smoothstep(0.0, 0.68, t))


func _leave(origin: Vector3, offset: Vector3, t: float) -> void:
	var gather := _from.middle(origin)
	var depart := smoothstep(0.26, 0.96, t)
	core_axis = offset.normalized()
	core_stretch = 0.62 * sin(PI * depart)
	center = gather.lerp(origin + offset, depart)
	core_size = 0.26 * smoothstep(0.03, 0.32, t) + 0.74 * smoothstep(0.50, 1.0, t)
	_detach(origin, offset, t)


func _detach(origin: Vector3, direction: Vector3, t: float) -> void:
	for i in CONTACT_NAMES.size():
		var contact := _from.anchor(origin, direction, i)
		var release := smoothstep(0.46 + i * 0.12, 0.64 + i * 0.16, t)
		var strength := smoothstep(0.02, 0.23, t) * (1.0 - release)
		_from.light(i, contact, strength * 0.78)
		_thread(center, contact.lerp(center, release * release), -t, i + 3, strength)
	_from.shiver(direction, t, sin(t * PI))


func _thread(start: Vector3, end: Vector3, t: float, index: int, strength: float) -> void:
	var span := end - start
	if strength <= 0.005 or span.length_squared() < 0.0001:
		return
	if not _drawing:
		_ribbons.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_drawing = true
	var axis := span.normalized()
	var normal := axis.cross(Vector3.UP).normalized()
	if normal.length_squared() < 0.01:
		normal = Vector3.RIGHT
	var binormal := axis.cross(normal)
	var max_slack := minf(0.20, span.length() * 0.36)
	var previous := start
	var previous_side := Vector3.ZERO
	var previous_pulse := 0.0
	for step in SEGMENTS + 1:
		var u := float(step) / SEGMENTS
		var wave := u * TAU * 1.65 - t * 13.0 + index * 2.1
		var slack := max_slack * sin(u * PI)
		var point := start + span * u + slack * (normal * sin(wave) + binormal * cos(wave) * 0.65)
		var width := (0.012 + 0.006 * sin(u * PI)) * lerpf(0.45, 1.0, strength)
		var side := axis.cross(_camera_position - point).normalized() * width
		if side.length_squared() < 0.000001:
			side = normal * width
		var pulse := pow(0.5 + 0.5 * cos(u * TAU * 2.0 - t * 25.0), 5.0)
		if step > 0:
			var before := (step - 1.0) / SEGMENTS
			_vertex(previous - previous_side, before, 0.0, previous_pulse, strength)
			_vertex(point - side, u, 0.0, pulse, strength)
			_vertex(point + side, u, 1.0, pulse, strength)
			_vertex(previous - previous_side, before, 0.0, previous_pulse, strength)
			_vertex(point + side, u, 1.0, pulse, strength)
			_vertex(previous + previous_side, before, 1.0, previous_pulse, strength)
		previous = point
		previous_side = side
		previous_pulse = pulse


func _vertex(point: Vector3, u: float, v: float, light: float, strength: float) -> void:
	_ribbons.surface_set_uv(Vector2(u, v))
	_ribbons.surface_set_color(Color(light, 0.0, 0.0, strength))
	_ribbons.surface_add_vertex(point)


class BodyContacts:
	var bound := false
	var _parts: Array[MeshInstance3D] = []
	var _bones: Array[PhysicalBone3D] = []
	var _overlays: Array[Material] = []
	var _origins: Array[Vector3] = []
	var _offsets: Array[Vector3] = []
	var _interpolation: Array[Node.PhysicsInterpolationMode] = []
	var _material: ShaderMaterial

	func bind(parts: Array, material: ShaderMaterial, body: Node = null) -> void:
		bound = true
		_material = material
		if body != null:
			for node in body.find_children("*", "PhysicalBone3D", true, false):
				var bone := node as PhysicalBone3D
				if bone.is_simulating_physics():
					_bones.append(bone)
		for node in parts:
			var part := node as MeshInstance3D
			if part == null or part.mesh == null or not part.is_visible_in_tree():
				continue
			_parts.append(part)
			_overlays.append(part.material_overlay)
			_origins.append(part.position)
			_offsets.append(Vector3.ZERO)
			_interpolation.append(part.physics_interpolation_mode)
			part.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			part.material_overlay = material

	func middle(fallback: Vector3) -> Vector3:
		return _bounds(fallback).get_center()

	func anchor(fallback: Vector3, approach: Vector3, index: int) -> Vector3:
		var bounds := _bounds(fallback)
		var direction := Vector3(approach.x, 0.0, approach.z).normalized()
		if direction == Vector3.ZERO:
			direction = Vector3.FORWARD
		var across := direction.cross(Vector3.UP)
		var inner := bounds.get_center() + across * minf(bounds.size.x, bounds.size.z) * SIDE[index]
		inner.y = bounds.position.y + bounds.size.y * HEIGHTS[index]
		if not _bones.is_empty():
			return _bone_contact(inner, direction)
		var outer := inner + direction * (bounds.size.length() + 0.1)
		var closest := inner
		var distance := INF
		for part in _parts:
			if not is_instance_valid(part):
				continue
			var transform := part.get_global_transform_interpolated()
			var local := transform.affine_inverse()
			var hit: Variant = part.get_aabb().intersects_segment(local * outer, local * inner)
			if hit is Vector3:
				var world := transform * (hit as Vector3)
				var gap := outer.distance_squared_to(world)
				if gap < distance:
					distance = gap
					closest = world.move_toward(inner, 0.12)
		return closest

	func _bone_contact(inner: Vector3, approach: Vector3) -> Vector3:
		var closest := inner
		var distance := INF
		for bone in _bones:
			if not is_instance_valid(bone):
				continue
			var point := bone.get_global_transform_interpolated().origin
			var gap := inner.distance_squared_to(point)
			if gap < distance:
				distance = gap
				closest = point
		return closest + approach * 0.09 + Vector3.UP * 0.045

	func _bounds(fallback: Vector3) -> AABB:
		var bounds := AABB()
		for bone in _bones:
			if not is_instance_valid(bone):
				continue
			var point := bone.get_global_transform_interpolated().origin
			var bone_box := AABB(point - Vector3.ONE * 0.08, Vector3.ONE * 0.16)
			bounds = bone_box if not bounds.has_volume() else bounds.merge(bone_box)
		if bounds.has_volume():
			return bounds
		for part in _parts:
			if not is_instance_valid(part):
				continue
			var box := part.get_global_transform_interpolated() * part.get_aabb()
			bounds = box if not bounds.has_volume() else bounds.merge(box)
		return bounds if bounds.has_volume() else AABB(fallback - Vector3.ONE * 0.2, Vector3.ONE * 0.4)

	func light(index: int, position: Vector3, strength: float) -> void:
		var value := Vector4(position.x, position.y, position.z, strength)
		for part in _parts:
			if is_instance_valid(part):
				part.set_instance_shader_parameter(CONTACT_NAMES[index], value)

	func shiver(direction: Vector3, progress: float, strength: float) -> void:
		var shift := (direction.normalized() * sin(progress * TAU * 3.4)
			+ Vector3.UP * sin(progress * TAU * 4.8) * 0.4) * (0.032 * strength)
		for i in _parts.size():
			var part := _parts[i]
			if not is_instance_valid(part):
				continue
			var parent := part.get_parent() as Node3D
			_offsets[i] = parent.global_basis.inverse() * shift if parent != null else shift
			part.position = _origins[i] + _offsets[i]

	func restore() -> void:
		for i in _parts.size():
			var part := _parts[i]
			if not is_instance_valid(part):
				continue
			if part.material_overlay == _material:
				for param in CONTACT_NAMES:
					part.set_instance_shader_parameter(param, Vector4.ZERO)
				part.material_overlay = _overlays[i]
			if part.position.is_equal_approx(_origins[i] + _offsets[i]):
				part.position = _origins[i]
			part.physics_interpolation_mode = _interpolation[i]
			if part.is_inside_tree():
				part.reset_physics_interpolation()
		_parts.clear()
		_bones.clear()
		_overlays.clear()
		_origins.clear()
		_offsets.clear()
		_interpolation.clear()
		bound = false
