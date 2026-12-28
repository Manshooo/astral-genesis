extends "res://dev/check_harness.gd"
## После смерти печать выдаёт одно тело и ставит точку продолжения. [[Цикл забега]]

const WORLD := preload("res://src/world/world.tscn")


func _ready() -> void:
	WorldSave.save.world_seed = 3324
	_check("Первый забег пропускает выбор оболочки", not RunManager.needs_body_print())
	WorldSave.record_death()
	add_child(WORLD.instantiate())
	await RunManager.layer_changed
	await get_tree().process_frame
	var hub := RunManager.layer.room(RunManager.current_graph.entry_node_id).entity
	var intro := hub.get_node_or_null("PrintIntro")
	_check("До печати нет игрока и точки продолжения",
		intro != null and E_Player.find() == null and not WorldSave.save.run_in_progress)
	if not intro:
		_finish()
		return
	while not intro.can_process():
		await get_tree().process_frame
	var selector := intro.get_node("Over/Selector")
	var expected: String = selector.body.resource_path
	selector.get_node("%Print").pressed.emit()
	var skip := InputEventKey.new()
	skip.keycode = KEY_ESCAPE
	skip.pressed = true
	get_viewport().push_input(skip)
	await RunManager.complex_entered
	await get_tree().process_frame
	var player := E_Player.find()
	var body := player.get_component(C_Embodied) as C_Embodied
	var health := player.get_component(C_Health) as C_Health
	var decay := player.get_component(C_BodyDecay) as C_BodyDecay
	_check("Пропуск даёт выбранную оболочку с живым телом",
		body and body.body_scene_path == expected and health.current > 0 and decay.remaining > 0)
	var saved := WorldSave._load()
	_check("На диске можно продолжить в напечатанном теле",
		saved.run_in_progress and saved.body_scene_path == expected)
	RunManager.leave_to_menu()
	await get_tree().process_frame
	WorldSave.save.body_scene_path = ""
	_check("Сохранённая вне тела душа не получает новую оболочку", not RunManager.needs_body_print())
	_finish()
