extends "res://dev/check_harness.gd"
## Масштаб рамы, обводка створок, адреса веток и смена печати хаба. [[Цикл забега]] [[Взаимодействие]]


func _ready() -> void:
	var world := _new_world()
	_add_systems(world, "physics", [S_DoorMotion.new()])
	world.add_observer(O_OutlineVisual.new())
	for scene in ["complex_door", "double_door", "exit_door"]:
		await _check_outline(world, scene)
	var config := GameConfig.config
	var graph := RS_LevelGraph.new().generate_run(2026, config.room_preset_library, config.world_gen)
	RunManager.current_graph = graph
	var layer := RunManager.layer
	var hub := graph.get_node_data(graph.entry_node_id)
	layer.spawn(hub.depth)
	_check_addresses(layer)
	_check_welded()
	var door := layer.room(hub.id).doors[0]
	_check_marking_light(door.get_node(^"Visual") as DoorVisual)
	_check_seal(door, hub.id)
	await _check_motion(door)
	RunManager._end_run()
	_finish()


func _check_outline(world: World, scene: String) -> void:
	var door := (load("res://src/entities/door/%s.tscn" % scene) as PackedScene).instantiate() as Entity
	world.add_entity(door)
	await get_tree().process_frame
	var frame := door.get_node(^"Visual/door_frame_A") as MeshInstance3D
	_check("%s сохраняет масштаб рамы" % scene, frame.scale.is_equal_approx(Vector3.ONE))
	var leaves := [
		door.get_node(^"Visual/door_leaf_L/door_leaf_L_mesh"),
		door.get_node(^"Visual/door_leaf_R/door_leaf_R_mesh"),
	]
	var meshes := RS_EntityVisuals.geometries(door)
	var layers := func(mesh: GeometryInstance3D) -> int: return mesh.layers
	var original := meshes.map(layers)
	door.add_component(C_Highlighted.new())
	await _physics(1)
	var lit := meshes.filter(
		func(mesh: GeometryInstance3D) -> bool: return (mesh.layers & O_OutlineVisual.OUTLINE_LAYER) != 0
	)
	_check(
		"%s обводит только обе створки" % scene,
		lit.size() == 2 and leaves[0] in lit and leaves[1] in lit,
		str(lit)
	)
	door.remove_component(C_Highlighted)
	await _physics(1)
	_check("%s восстанавливает слои" % scene, original == meshes.map(layers))
	world.remove_entity(door)


func _check_addresses(layer: LayerStreamer) -> void:
	var has_multi_door := false
	var has_typed := false
	var has_blank := false
	for room: LayerStreamer.SpawnedRoom in layer.rooms.values():
		var node := layer.graph.get_node_data(room.node_id)
		has_multi_door = has_multi_door or room.doors.size() > 1
		for door in room.doors:
			var portal := door.get_component(C_DoorPortal) as C_DoorPortal
			var branch := layer.graph.get_node_data(portal.target_node_id)
			var visual := door.get_node(^"Visual") as DoorVisual
			var outside := visual.get_node(^"%RoomCode") as Label3D
			var inside := visual.get_node(^"%CorridorCode") as Label3D
			var purpose := visual.get_node(^"%RoomName") as Label3D
			var corridor := visual.get_node(^"%CorridorName") as Label3D
			_check("снаружи адрес комнаты %s" % node.id, _matches(outside, node), outside.text)
			_check("изнутри адрес ветки %s" % branch.id, _matches(inside, branch), inside.text)
			_check("изнутри подписан коридор", corridor.visible and not corridor.text.is_empty())
			if node.room_type != &"":
				has_typed = true
				_check("у типовой комнаты есть назначение", purpose.visible and not purpose.text.is_empty())
			elif node.id == layer.graph.entry_node_id:
				_check("у хаба есть имя", purpose.visible and not purpose.text.is_empty())
			elif not purpose.visible and purpose.text.is_empty():
				has_blank = true
	_check("на слое проверено несколько дверей одной комнаты", has_multi_door)
	_check("проверены комнаты с назначением и без него", has_typed and has_blank)


func _matches(label: Label3D, node: RS_LevelNode) -> bool:
	var expected := "D%d-F%d-%03d" % [node.depth, node.floor_index + 1, node.index_in_layer + 1]
	return label.visible and label.text == expected


func _check_welded() -> void:
	var visual := (load("res://src/entities/door/door_visual.tscn") as PackedScene).instantiate() as DoorVisual
	add_child(visual)
	var node := RS_LevelNode.new()
	node.depth = 3
	node.floor_index = 1
	node.index_in_layer = 13
	visual.bind(node, DoorVisual.room_name_key(node), null, C_DoorPortal.new())
	_check("адрес без назначения", visual.get_node(^"%RoomCode").text == "D3-F2-014" and not visual.get_node(^"%RoomName").visible)
	_check("у заваренной двери нет ложного адреса", not visual.get_node(^"%CorridorCode").visible)
	_check("у заваренной двери есть предупреждение", not visual.get_node(^"%InsideLock").text.is_empty())
	visual.free()


func _check_marking_light(visual: DoorVisual) -> void:
	for label: Label3D in visual.find_children("*", "Label3D", true, false):
		_check("надпись %s учитывает освещение" % label.name, label.shaded)
		var plate := label.get_node_or_null(^"Plate") as Sprite3D
		if plate:
			_check("подложка %s учитывает освещение" % label.name, plate.shaded)


func _check_seal(door: Entity, hub_id: StringName) -> void:
	var portal := door.get_component(C_DoorPortal) as C_DoorPortal
	var outside := door.get_node(^"Visual/%OutsideLock") as Label3D
	var inside := door.get_node(^"Visual/%InsideLock") as Label3D
	_check("на старте предупреждения нет", outside.text.is_empty() and inside.text.is_empty())
	RunManager.current_node_id = portal.target_node_id
	RunManager._sync_entry_seal()
	_check("печать видна с обеих сторон", not outside.text.is_empty() and inside.text == outside.text)
	RunManager.current_node_id = hub_id
	RunManager._sync_entry_seal()
	_check("после снятия печати обе стороны чистые", outside.text.is_empty() and inside.text.is_empty())
	portal.locked_by = &"level_access_key"
	_check("для известного ключа есть предупреждение", not outside.text.is_empty())
	portal.locked_by = &"unknown"
	_check("неизвестный замок не оставил старое предупреждение", outside.text.is_empty())
	portal.locked_by = &""


func _check_motion(door: Entity) -> void:
	var visual := door.get_node(^"Visual") as DoorVisual
	var code := visual.get_node(^"%RoomCode") as Label3D
	var title := visual.get_node(^"%RoomName") as Label3D
	var start := visual.to_local(code.global_position).x
	var motion := door.get_component(C_DoorMotion) as C_DoorMotion
	S_DoorMotion.open(door)
	await _physics(ceili(motion.duration * Engine.physics_ticks_per_second) + 3)
	# Снаружи смотрим вдоль +Z, поэтому левая створка уходит в +X.
	var shift := visual.to_local(code.global_position).x - start
	_check("код уехал влево", is_equal_approx(shift, motion.slide), str(shift))
	_check("название уехало вправо", visual.to_local(title.global_position).x < -motion.slide)
