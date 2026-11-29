extends Node3D
## Тела для вселения и синхронный показ трёх вариантов распада. [[Полигон#Переход души]]

const BODY := preload("res://src/entities/body/e_body_scientist.tscn")
const HOUND := preload("res://src/entities/body/e_body_hound.tscn")
const TITLES := ["Волокна", "Излом", "Оседание"]

@export var title := "Переход души"

var _bodies: Array[Entity] = []
var _demos: Array[SoulExitFx] = []

@onready var _approach: Node3D = $Approach
@onready var _comparison: Node3D = $Comparison


func setup(_polygon: Node) -> void:
	reset_targets()


func debug_entries() -> Array[Dictionary]:
	return [
		{"title": "Переход души: положить тела", "call": reset_targets, "close": true},
		{"title": "Распад: сравнить три варианта", "call": play_concepts, "close": true},
	]


func reset_targets() -> String:
	for body in _bodies:
		if is_instance_valid(body) and not body.is_queued_for_deletion() and ECS.world.entities.has(body):
			ECS.world.remove_entity(body)
	_bodies.clear()
	var scenes := [BODY, HOUND]
	for i in _approach.get_child_count():
		var mark := _approach.get_child(i) as Marker3D
		var body := (scenes[i] as PackedScene).instantiate() as Entity
		mark.add_child(body)
		ECS.world.add_entity(body)
		_bodies.append(body)
	return "Тела на месте"


func play_concepts() -> String:
	for fx in _demos:
		if is_instance_valid(fx):
			fx.queue_free()
	_demos.clear()
	var source := BODY.instantiate() as E_Body
	var skeleton := source.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var pose := {}
	for bone in skeleton.get_bone_count():
		pose[skeleton.get_bone_name(bone)] = skeleton.get_bone_pose(bone)
	source.free()
	for i in TITLES.size():
		var mark := _comparison.get_child(i) as Marker3D
		var fx := O_SoulExit.FX_SCENE.instantiate() as SoulExitFx
		fx.concept = i as SoulExitFx.Concept
		mark.add_child(fx)
		fx.start(BODY, mark.global_transform, Vector3.ZERO, mark.get_node("Convergence") as Node3D, pose)
		_demos.append(fx)
	return " · ".join(TITLES)
