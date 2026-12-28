extends Node3D
## Пропускает оба плеча камеры сквозь отмеченные коллайдеры. [[Камера от третьего лица]]

const RIGS := &"third_person_rigs"
const PASS_THROUGH := &"camera_pass_through"

var exceptions: Array[RID] = []


# Комната и камера могут появиться в любом порядке, в том числе после смены слоя.
static func allow_through(body: CollisionObject3D) -> void:
	body.add_to_group(PASS_THROUGH)
	body.get_tree().call_group(RIGS, &"_include_exception", body.get_rid())
	body.tree_exiting.connect(_forget.bind(body), CONNECT_ONE_SHOT)


static func _forget(body: CollisionObject3D) -> void:
	body.get_tree().call_group(RIGS, &"_remove_exception", body.get_rid())
	body.remove_from_group(PASS_THROUGH)


func _enter_tree() -> void:
	add_to_group(RIGS)
	for body: CollisionObject3D in get_tree().get_nodes_in_group(PASS_THROUGH):
		_include_exception(body.get_rid())


func _exit_tree() -> void:
	remove_from_group(RIGS)
	for rid in exceptions.duplicate():
		_remove_exception(rid)


func _include_exception(rid: RID) -> void:
	exceptions.append(rid)
	$Shoulder.add_excluded_object(rid)
	$Shoulder/Arm.add_excluded_object(rid)


func _remove_exception(rid: RID) -> void:
	exceptions.erase(rid)
	$Shoulder.remove_excluded_object(rid)
	$Shoulder/Arm.remove_excluded_object(rid)
