# res://src/systems/physics/s_snatch_target_detector.gd
# Группа "physics": луч (space-state только из _physics_process). Каждый физкадр держит C_SnatchTargeted на теле с C_BodySnatchable под крестиком в пределах capture_range;
# прицел и S_BodySnatch читают метку — один каст и один источник правды о цели. Луч — от глаз к точке под прицелом (AimRay):
# дальность от тела, стена обрывает (раньше луч видел только enemies и доставал сквозь стены).
class_name S_SnatchTargetDetector
extends System

## Тела-кандидаты на слое enemies (layer_3, бит 2).
const ENEMIES_MASK := 1 << 2
## Что видит луч: стены (static_colliders, бит 0) и enemies. Двери на moving_colliders в маске нет — как у удара.
const RAY_MASK := (1 << 0) | ENEMIES_MASK

## Сколько не-целей на enemies луч проходит насквозь — предел против ошибки в данных.
const MAX_PIERCED := 8

var _current_target: Entity = null


func query() -> QueryBuilder:
	return q.with_all([C_PlayerInput, C_BodySnatch]).with_none([C_UIBlocked])


## Строго ДО S_BodySnatch (буфер применяется после process() каждой системы, метка уже стоит) и ПОСЛЕ S_Movement — луч из точки тела после тика.
func deps() -> Dictionary[int, Array]:
	return {Runs.Before: [S_BodySnatch], Runs.After: [S_Movement, S_CameraAim]}


func process(entities: Array[Entity], _components: Array, _delta: float) -> void:
	if entities.is_empty():
		_clear_target()
		return

	var player := entities[0] as E_Player
	if player == null or player.view_camera == null:
		_clear_target()
		return

	var snatch := player.get_component(C_BodySnatch) as C_BodySnatch
	if snatch.phase != C_BodySnatch.Phase.IDLE:
		_clear_target()
		return
	# Дальность — стат: перк прибавляет к базе (C_StatModifiers).
	var reach := C_StatModifiers.of(player, C_StatModifiers.CAPTURE_RANGE, snatch.capture_range)
	var hit := _raycast_body(player, reach)
	var target := hit.get("entity") as Entity
	var point := Vector3.INF
	if target != null:
		point = (target as Node as Node3D).to_local(hit.position)

	if target == _current_target:
		if target != null:
			var marker := target.get_component(C_SnatchTargeted) as C_SnatchTargeted
			marker.local_hit = point
		return
	if _current_target and is_instance_valid(_current_target):
		cmd.remove_component(_current_target, C_SnatchTargeted)
	if target:
		var marker := C_SnatchTargeted.new()
		marker.local_hit = point
		cmd.add_component(target, marker)
	_current_target = target


## Луч от глаз к точке под прицелом: захватываемая Entity или null. На enemies стоят и живые враги (без C_BodySnatchable) — такой хит
## луч проходит насквозь, иначе враг заслонял бы цели за собой (на moving_colliders его видела бы стеной всякая маска). Стену узнаём по
## слою, не по отсутствию сущности: кости трупов лежат и на static_colliders, но с битом enemies.
func _raycast_body(player: E_Player, capture_range: float) -> Dictionary:
	var space := player.view_camera.get_world_3d().direct_space_state
	var params := AimRay.query(player, capture_range, RAY_MASK)
	var skip: Array[RID] = params.exclude
	for _i in MAX_PIERCED:
		var hit := space.intersect_ray(params)
		if hit.is_empty():
			return {}
		var collider := hit.collider as CollisionObject3D
		if collider == null or collider.collision_layer & ENEMIES_MASK == 0:
			return {}
		var target := _resolve_snatchable(hit.collider)
		if target != null:
			return {"entity": target, "position": hit.position}
		skip.append(hit.rid)
		params.exclude = skip
	return {}


## Вверх от коллайдера до Entity с C_BodySnatchable.
func _resolve_snatchable(collider: Object) -> Entity:
	var node := collider as Node
	while node:
		if node is Entity and node.has_component(C_BodySnatchable):
			return node
		node = node.get_parent()
	return null


func _clear_target() -> void:
	if _current_target and is_instance_valid(_current_target):
		cmd.remove_component(_current_target, C_SnatchTargeted)
	_current_target = null
