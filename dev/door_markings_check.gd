extends "res://dev/check_harness.gd"
## Стороны шлюза, адреса веток и смена печати хаба на собранном слое. [[Цикл забега]]


func _ready() -> void:
	var world := _new_world()
	_add_systems(world, "physics", [S_DoorMotion.new()])
	var config := GameConfig.config
	var graph := RS_LevelGraph.new().generate_run(2026, config.room_preset_library, config.world_gen)
	RunManager.current_graph = graph
	var layer := RunManager.layer
	var hub := graph.get_node_data(graph.entry_node_id)
	layer.spawn(hub.depth)
	_check_addresses(layer)
	_check_welded()
	var door := layer.room(hub.id).doors[0]
	_check_seal(door, hub.id)
	await _check_motion(door)
	RunManager._end_run()
	_finish()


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
