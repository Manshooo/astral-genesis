class_name DoorVisual
extends Node3D
## На каждой стороне шлюза обозначено место, куда ведёт дверь. [[Цикл забега]]

@onready var _room_code: Label3D = %RoomCode
@onready var _room_name: Label3D = %RoomName
@onready var _corridor_code: Label3D = %CorridorCode
@onready var _corridor_name: Label3D = %CorridorName
@onready var _outside_lock: Label3D = %OutsideLock
@onready var _inside_lock: Label3D = %InsideLock


func bind(room: RS_LevelNode, room_name: String, corridor: RS_LevelNode, portal: C_DoorPortal) -> void:
	_room_code.text = _code(room)
	_room_code.show()
	_room_name.text = room_name
	_room_name.visible = not room_name.is_empty()
	if corridor == null:
		_show_lock("DOOR_WELDED")
		return
	_corridor_code.text = _code(corridor)
	_corridor_code.show()
	_corridor_name.text = "MAP_CORRIDOR"
	_corridor_name.show()
	portal.lock_changed.connect(_update_lock)
	_update_lock(portal.locked_by)


static func room_name_key(room: RS_LevelNode) -> String:
	var config := GameConfig.config
	if config.world_gen:
		for unique in config.world_gen.unique_rooms:
			if not unique or not unique.preset or not unique.preset.scene:
				continue
			if unique.preset.scene.resource_path == room.room_scene_path:
				return unique.map_label()
	var library := config.room_preset_library
	if room.room_type != &"" and library and library.type_catalog:
		var type := library.type_catalog.by_id(room.room_type)
		if type:
			return type.map_name
	return ""


static func _code(node: RS_LevelNode) -> String:
	return "D%d-F%d-%03d" % [node.depth, node.floor_index + 1, node.index_in_layer + 1]


func _update_lock(reason: StringName) -> void:
	match reason:
		C_DoorPortal.ENTRY_SEAL:
			_show_lock("DOOR_SEALED")
		&"level_access_key":
			_show_lock("DOOR_KEY_REQUIRED")
		_:
			_show_lock("")


func _show_lock(key: String) -> void:
	_outside_lock.text = key
	_inside_lock.text = key
