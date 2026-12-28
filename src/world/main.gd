# Корень игровой сцены: кадровый цикл ECS, вход в забег под загрузочным экраном. Вики: [[GECS и правила движка]], [[Цикл забега]].
extends Node

@onready var world: World = $World

const HUD_SCENE := preload("res://src/ui/hud/hud.tscn")
const PRINT_INTRO := preload("res://src/ui/body_print/print_intro.tscn")

## Отладочный оверлей (dev/debug_overlay.gd). load() по пути, не preload: dev/* исключён из экспорта — отсутствие файла значит «нет читов», а не «мир не грузится».
const DEBUG_OVERLAY_PATH := "res://dev/debug_overlay.tscn"


func _ready() -> void:
	ECS.world = world
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	UIManager.enabled = false
	var hud := HUD_SCENE.instantiate() as CanvasLayer
	add_child(hud)
	add_child(ShadowBudget.new())
	hud.hide()
	hud.process_mode = Node.PROCESS_MODE_DISABLED
	set_process(false)
	set_physics_process(false)
	# Комплекс строится в фоне, кадры идут под шторкой (UI_LoadingScreen).
	var loading := UI_LoadingScreen.create()
	add_child(loading)
	if not await RunManager.enter_complex_async(-1, _print_body.bind(loading)):
		return  # вход отменён — сцену уже сменили
	set_process(true)
	set_physics_process(true)
	hud.process_mode = Node.PROCESS_MODE_INHERIT
	hud.show()
	_add_debug_overlay()
	# Пауза и карты — когда мир есть: иначе Esc открыл бы паузу поверх шторки.
	UIManager.enabled = true
	if is_instance_valid(loading):
		await loading.dismiss()
	else:
		UIManager.fade_from_black(0.32)


func _print_body(hub: Entity, loading: UI_LoadingScreen) -> String:
	var intro := PRINT_INTRO.instantiate()
	intro.process_mode = Node.PROCESS_MODE_DISABLED
	hub.add_child(intro)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await loading.dismiss()
	intro.process_mode = Node.PROCESS_MODE_INHERIT
	var path: String = await intro.play()
	if not path.is_empty():
		intro.queue_free()
	return path


## Оверлей или null — читов в этой сборке нет.
func _add_debug_overlay() -> Node:
	if not OS.has_feature("debug"):
		return null
	if not ResourceLoader.exists(DEBUG_OVERLAY_PATH):
		return null
	var overlay: Node = load(DEBUG_OVERLAY_PATH).instantiate()
	add_child(overlay)
	return overlay


func _process(delta: float) -> void:
	ECS.process(delta, "input")
	ECS.process(delta, "gameplay")


func _physics_process(delta: float) -> void:
	ECS.process(delta, "physics")
