extends Node3D
## Пространственный гул артефакта на время жизни комнаты. [[Звук]]

const EVENT_PATH := "event:/environment/architect’s hum"

var _instance: Object


func _ready() -> void:
	_instance = AudioManager.create_event_instance(EVENT_PATH)
	if _instance != null:
		_instance.set_3d_attributes(global_position, Vector3.ZERO)
		_instance.start()


func _exit_tree() -> void:
	if _instance != null:
		_instance.send_signal("stop")
		_instance.release_when_finished()
		_instance = null
