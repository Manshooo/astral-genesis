extends Node3D
## Ручной маршрут для сравнения обстановки при одной и той же игровой камере.
## Вики: [[Полигон]] → Эталон комплекса.

const SEED := 20508
const DEPTH := 1
const LAB := preload("res://src/levels/procedural/rooms/lab/lab_room.tscn")
const VIVARIUM := preload("res://src/levels/procedural/rooms/lab/vivarium_room.tscn")
const ENVIRONMENT := preload("res://assets/world_environment.tres")
# Маски проёмов по сторонам света в порядке С, В, Ю, З.
const TILES := {
	Vector3i(0, 0, 3): 1, Vector3i(0, 0, 2): 13, Vector3i(0, 0, 1): 5,
	Vector3i(-1, 0, 2): 2,
	Vector3i.ZERO: 6, Vector3i(1, 0, 0): 10, Vector3i(2, 0, 0): 15,
	Vector3i(2, 0, 1): 1, Vector3i(2, 0, -1): 5, Vector3i(3, 0, 0): 10,
}

@export var title := "Эталон комплекса"
@export var dummy_scene: PackedScene
@export var trim: RS_CorridorKit

var _polygon: Node
var _arena_environment: Environment
var _lighting: LevelEnvironment
var _doors: Array[Entity] = []


func setup(polygon: Node) -> void:
	_polygon = polygon
	set_physics_process(false)


func arrive() -> void:
	if visible:
		return
	if _doors.is_empty():
		_build_route()
	$Bodies.lay_bodies()
	_polygon.get_node("Arena/Sun").hide()
	var arena := _polygon.get_node("WorldEnvironment") as WorldEnvironment
	_arena_environment = arena.environment
	arena.environment = null
	_lighting = LevelEnvironment.new()
	_lighting.environment = ENVIRONMENT
	add_child(_lighting)
	_lighting._on_layer_changed(DEPTH)
	show()
	set_physics_process(true)


func depart() -> void:
	if not visible:
		return
	set_physics_process(false)
	hide()
	_lighting.free()
	_polygon.get_node("WorldEnvironment").environment = _arena_environment
	_polygon.get_node("Arena/Sun").show()


func debug_entries() -> Array[Dictionary]:
	return [
		{"title": "Комплекс: переключить детали", "call": toggle_details, "close": true},
		{"title": "Комплекс: силовая магистраль", "call": _toggle_power, "close": true},
		{"title": "Комплекс: вернуть тела ко входу", "call": _restock},
	]


func toggle_details() -> String:
	_set_group_visible($Details, not $Details.visible)
	_set_group_visible($OriginalCages, not $Details.visible)
	return "Эталон с деталями" if $Details.visible else "Исходный кит"


func _set_group_visible(group: Node3D, enabled: bool) -> void:
	group.visible = enabled
	for shape: CollisionShape3D in group.find_children("*", "CollisionShape3D", true, false):
		shape.disabled = not enabled


func _toggle_power() -> String:
	if not $Details.visible:
		toggle_details()
	$Details/Supply.visible = not $Details/Supply.visible
	return "Техническая зона" if $Details/Supply.visible else "Вентиляция"


func _restock() -> String:
	if not visible:
		return "Сначала перейдите на эталонный участок"
	return "Возвращено тел: %d" % $Bodies.lay_bodies()


func _physics_process(_delta: float) -> void:
	# На полигоне нет графа забега. Автоподход даёт провести через тот же шлюз и душу.
	var player := E_Player.find() as Node as Node3D
	if player == null:
		return
	for door in _doors:
		var offset := (door as Node as Node3D).to_local(player.global_position)
		if absf(offset.z) < 3.0 and absf(offset.x) < 2.1:
			S_DoorMotion.open(door)
			(door.get_component(C_DoorMotion) as C_DoorMotion).held = 0.0


func _build_route() -> void:
	var plan := RS_LayerPlan.new()
	var kit := GameConfig.config.corridor_kit
	for cell: Vector3i in TILES:
		var end := 0
		if cell == Vector3i(2, 0, -1):
			end = 1
		elif cell == Vector3i(3, 0, 0):
			end = 2
		var tile := kit.instantiate(TILES[cell], end)
		tile.position = plan.embedding.cell_origin(cell)
		add_child(tile)
		var cladding := trim.instantiate(TILES[cell], end)
		cladding.position = tile.position
		$Details.add_child(cladding)
	_room(plan, LAB, &"lab", Vector3i(1, 0, -3), Vector4i(2, 0, -2, 2))
	_room(plan, VIVARIUM, &"creature_containment", Vector3i(4, 0, 0), Vector4i(4, 0, 0, 3))
	for light: LevelLight in find_children("*", "LevelLight", true, false):
		light._on_layer_changed(DEPTH)
	var dummy := dummy_scene.instantiate() as E_Enemy
	dummy.transform = $Target.transform
	add_child(dummy)
	ECS.world.add_entity(dummy)
	dummy.remove_component(C_EnemyInput)


func _room(plan: RS_LayerPlan, scene: PackedScene, kind: StringName, cell: Vector3i, face: Vector4i) -> void:
	var room := scene.instantiate() as Node3D
	var shell := RS_RoomLayout.shell_of(room)
	plan.cells[kind] = cell
	plan.footprints[kind] = shell.size
	plan.door_faces[kind] = {face: true}
	room.transform = plan.room_transform(kind)
	var doors := shell.walls.assemble(room, kind, plan)
	RoomDressing.dress_room(room, kind, DEPTH, SEED)
	add_child(room)
	if scene == VIVARIUM:
		# Старые клетки нужны для сравнения. Скрытие меша не отключает решётку.
		for original: Node3D in room.find_children("SM_animal_cage_*", "Node3D", false, false):
			original.reparent($OriginalCages)
		_set_group_visible($OriginalCages, not $Details.visible)
	ECS.world.add_entity(room as Node as Entity)
	for child: Entity in room.find_children("*", "Entity", true, false):
		ECS.world.add_entity(child)
	var destination := RS_LevelNode.new()
	destination.room_type = kind
	destination.depth = DEPTH
	destination.index_in_layer = 1 + _doors.size()
	var corridor := RS_LevelNode.new()
	corridor.depth = DEPTH
	for node: Node3D in doors:
		var door := node as Node as Entity
		_doors.append(door)
		door.remove_component(C_Interactable)
		var visual := door.get_node("Visual") as DoorVisual
		visual.bind(destination, DoorVisual.room_name_key(destination), corridor, C_DoorPortal.new())
