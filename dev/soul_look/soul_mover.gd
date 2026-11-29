extends Node3D
## Водит игровой облик по восьмёрке с остановками. [[Облик БФЖ]]

static var paused := false

@export var amplitude := Vector3(1.0, 0.15, 0.6)
@export var height := 1.4
@export var speed := 1.4
@export var phase_offset := 0.0

var _time := 0.0
var _phase := 0.0

@onready var blob: Node3D = $Blob


func _ready() -> void:
	_time = phase_offset
	_phase = phase_offset
	_place_blob()


func _process(delta: float) -> void:
	if paused:
		return
	_time += delta
	var gate := smoothstep(-0.2, 0.4, sin(_time * 0.8))
	_phase += delta * speed * gate
	_place_blob()


func _place_blob() -> void:
	blob.position = Vector3(
			amplitude.x * sin(_phase),
			height + amplitude.y * sin(_phase * 3.0),
			amplitude.z * sin(_phase * 2.0))
