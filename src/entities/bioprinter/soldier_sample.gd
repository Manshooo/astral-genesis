extends Node3D
## Визуальный образец, без игровых компонентов тела. [[Взаимодействие]]

@export var actor: MeshInstance3D
@export var glasses: MeshInstance3D
@export var deposition: ShaderMaterial

@onready var _visual: Node3D = $Visual
@onready var _pose: AnimationPlayer = $Pose

var _surface := TriangleMesh.new()
var _prepared := false
var height: float


func _ready() -> void:
	for mesh: MeshInstance3D in _visual.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = mesh == actor
	for bone: CollisionObject3D in _visual.find_children("*", "CollisionObject3D", true, false):
		bone.collision_layer = 0
		bone.collision_mask = 0
	hide()


func prepare() -> void:
	_pose.play(&"human/idle")
	_pose.seek(0.0, true)
	_pose.pause()
	if not _prepared:
		_capture_pose()
		_prepared = true
	actor.material_override = deposition
	set_front(-0.1)
	hide()


func set_front(level: float) -> void:
	actor.set_instance_shader_parameter(&"front", level - _visual.position.y)
	if glasses:
		glasses.visible = level >= height


func finish() -> void:
	actor.material_override = null
	_pose.play(&"human/idle")


func contact(start: Vector3, end: Vector3) -> Dictionary:
	return _surface.intersect_segment(start, end)


# Один раз на экземпляр переводим вершины из позы привязки в первую позу idle.
# Так профиль доступен и без чтения буфера с видеокарты.
func _capture_pose() -> void:
	var skeleton := actor.get_node(actor.skeleton) as Skeleton3D
	var skin := actor.skin
	var palette: Array[Transform3D] = []
	for i in skin.get_bind_count():
		var bone := skeleton.find_bone(skin.get_bind_name(i))
		palette.append(skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(i))
	var arrays := actor.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var influences := bones.size() / points.size()
	var floor_y := INF
	var top_y := -INF
	for i in points.size():
		var p := Vector3.ZERO
		for j in influences:
			var k := i * influences + j
			if weights[k] > 0.0:
				p += (palette[bones[k]] * points[i]) * weights[k]
		points[i] = p
		floor_y = minf(floor_y, p.y)
		top_y = maxf(top_y, p.y)
	_visual.position.y = -floor_y
	height = top_y - floor_y
	var faces := PackedVector3Array()
	faces.resize(indices.size())
	for i in indices.size():
		faces[i] = points[indices[i]] + _visual.position
	_surface.create_from_faces(faces)
