extends MultiMeshInstance3D
## Волокна облика БФЖ «Нити» для витрины: отдаёт шейдеру след стенда и долю хода,
## кривые волокон считает сам шейдер (soul_threads.gdshader). Узел top_level —
## волокна живут в мире и отстают по следу, а не едут за стендом. [[Облик БФЖ]].

const SoulMover := preload("res://dev/soul_look/soul_mover.gd")
## Размер массива `path` в шейдере.
const PATH_SAMPLES := 32

@export_range(1, 64) var threads := 20
## Скорость, на которой пучок вытянут по потоку целиком, м/с.
@export var full_flow_speed := 1.2
## Как быстро доля хода догоняет скорость: без сглаживания пучок дёргается на старте.
@export var flow_response := 4.0

var _flow := 0.0
var _path := PackedVector3Array()

@onready var _mover: SoulMover = get_parent() as SoulMover
@onready var _material: ShaderMaterial = material_override as ShaderMaterial


func _ready() -> void:
	multimesh.instance_count = threads
	for i in threads:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	_path.resize(PATH_SAMPLES)


func _process(delta: float) -> void:
	for i in PATH_SAMPLES:
		_path[i] = _mover.sample(float(i) / (PATH_SAMPLES - 1))
	var target := clampf(_mover.velocity().length() / maxf(full_flow_speed, 0.001), 0.0, 1.0)
	_flow = lerpf(_flow, target, 1.0 - exp(-flow_response * delta))
	_material.set_shader_parameter(&"path", _path)
	_material.set_shader_parameter(&"flow", _flow)
