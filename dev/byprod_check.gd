extends "res://dev/check_harness.gd"
## События byProd, централизованные звуки интерфейса и общая громкость. [[Звук]]

## Версия byProd в CI, упакованная как bpdVersion(). Несовместимость биндинга видна только в логе.
const EXPECTED_RUNTIME_VERSION := (0 << 16) | (5 << 8) | 5

const ARCHITECT_HUM := preload("res://src/entities/architect/architect_hum.gd").EVENT_PATH


func _ready() -> void:
	await _run()
	_finish()


func _run() -> void:
	await _check_ui_audio()

	# --- 1. Расширение загрузилось и зарегистрировало классы ------------
	var missing: Array[String] = []
	for class_name_string in ["ByProdSoundManager", "ByProdEventDescription",
			"ByProdEventInstance", "ByProdGroupBus", "ByProdStreamPump"]:
		if not ClassDB.class_exists(class_name_string):
			missing.append(class_name_string)
	_check(
		"классы расширения зарегистрированы",
		missing.is_empty(),
		"нет %s — GDExtension не загрузился, проверить addons/byprod/bin/ и byprod.gdextension" % ", ".join(missing),
	)

	if not ClassDB.class_exists("ByProdSoundManager"):
		return

	# Собранный аддон лежит в git и потому может отстать от биндинга: подписка
	# на паузу появилась в godot-byprod позже первой выкладки. Спрашивается
	# здесь, до всякого рантайма, — это единственный ассерт про паузу, который
	# проходит и в CI, где рантайма нет вовсе.
	_check(
		"биндинг умеет подписывать инстанс на паузу",
		ClassDB.class_has_method("ByProdEventInstance", "set_auto_pause"),
		"в addons/byprod/bin/ лежит расширение старее godot-byprod@1de1fca — обновить",
	)

	# --- 2. Нативный рантайм ------------------------------------------
	# Его отсутствие — не провал: он не в репозитории. Провал — если из-за
	# этого что-то падает или врёт, поэтому дальше проверяется именно это.
	var runtime_present: bool = ClassDB.class_call_static("ByProdSoundManager", "is_runtime_available")
	print("  --   нативный byProd %s" % ("найден" if runtime_present else "отсутствует (ожидаемо без SDK)"))

	var last_error: String = ClassDB.class_call_static("ByProdSoundManager", "get_last_error")
	_check(
		"без рантайма отчёт о причине не пустой",
		runtime_present or not last_error.is_empty(),
		"is_runtime_available()=false, но get_last_error() молчит — диагностика потеряна",
	)

	# Менеджер берётся у AudioManager, а НЕ создаётся здесь свой: второй менеджер
	# в одном процессе роняет рантайм segfault'ом прямо в создании, когда
	# устройство уже открыто первым. Проверка, заводившая собственный, валила
	# прогон целиком — при том, что все её ассерты успевали пройти.
	var manager = AudioManager.sound_manager()

	# --- 3. Деградация без рантайма ------------------------------------
	if not runtime_present:
		var version: int = ClassDB.class_call_static("ByProdSoundManager", "get_runtime_version")
		_check(
			"без рантайма менеджера нет, и игра при этом жива",
			manager == null,
			"менеджер есть, хотя библиотека не загружена",
		)
		_check(
			"без рантайма версия читается как 0",
			version == 0,
			"версия %d при отсутствующей библиотеке" % version,
		)
		return

	# Прогон проверок не должен звучать у того, кто их запустил, — а запускают их
	# пачками и в наушниках. В headless AudioManager поднимает рантайм БЕЗ своего
	# устройства (host-mixed), и вот это здесь и сверяется.
	#
	# Ассерт слабый и честно слабый: у рантайма нет способа спросить «открыто ли
	# устройство», так что проверяется решение AudioManager, а не его следствие.
	# Ловит он ровно одно — убранную развилку по DisplayServer, из-за которой
	# звук вернулся бы в наушники молча. Наблюдаемое подтверждение — строка
	# рантайма в логе: «Audio started on null driver» вместо «on MiniAudio».
	_check(
		"headless-прогон не открывает устройство вывода",
		AudioManager._host_mixed,
		"рантайм поднят с настоящим устройством — проверки будут звучать",
	)

	# --- 4. Работа с рантаймом -----------------------------------------
	# Отсутствие менеджера при живом рантайме — это отсутствие устройства
	# (headless на машине без звука, CI). Не провал биндинга, но и проверять
	# дальше нечего: своего менеджера здесь заводить нельзя.
	if manager == null:
		print("  --   устройство недоступно (%s) — работа с рантаймом не проверяется" % (
				ClassDB.class_call_static("ByProdSoundManager", "get_last_error")))
		return

	_check(
		"AudioManager поднял менеджер byProd",
		manager.is_valid(),
		"менеджер есть, но невалиден",
	)

	var runtime_version: int = ClassDB.class_call_static("ByProdSoundManager", "get_runtime_version")
	_check(
		"версия рантайма — та, которую кладёт пайплайн",
		runtime_version == EXPECTED_RUNTIME_VERSION,
		"рантайм %d, ожидался %d" % [runtime_version, EXPECTED_RUNTIME_VERSION],
	)
	_check(
		"несуществующее событие даёт null, а не мусор",
		manager.get_event_description("event:/нет-такого") == null,
		"вернулось описание события, которого нет в проекте",
	)
	# Такт и слушатель — без ассерта: упавший рантайм роняет процесс до итоговой
	# строки, и раннер засчитывает это провалом сам.
	manager.update()
	manager.set_listener_transform(Vector3.ZERO, Vector3.FORWARD, Vector3.UP)
	manager.update()

	# --- 5. Проект звука доехал до рантайма ----------------------------
	# Событие находится только если рантайм принял и .byprod, и его банк: банки
	# он просит у хоста сам, и промах по каталогу выглядит ровно как «нет такого
	# события». Проверяется поэтому здесь, а не по флагу «проект загружен».
	var playing := ClassDB.class_get_integer_constant("ByProdEventInstance", "STATE_PLAYING")
	var events := [ARCHITECT_HUM, C_BodySnatch.new().capture_event, C_DoorMotion.new().event_path,
		RunManager.DEATH_EVENT,
		S_InteractInput.SUCCESS_EVENT, S_InteractInput.FAILURE_EVENT, AudioManager.UI_CHOICE_EVENT]
	for path: String in events:
		var description = manager.get_event_description(path)
		_check("событие %s на месте" % path, description != null)
		if description == null:
			continue
		var instance = description.create_instance()
		_check("инстанс %s создаётся" % path, instance != null)
		if instance == null:
			continue
		instance.start()
		manager.update()
		_check("событие %s играет" % path, instance.get_state() == playing)
		instance.stop()

	# --- 6. Громкость доезжает из настроек в мастер-шину ----------------
	# Через SettingsManager, а не прямым вызовом: проверяется именно цепочка
	# «ползунок → настройки → сигнал → движок», ради которой AudioManager на
	# settings_changed и подписан. Правка идёт по КОПИИ и откатывается ниже —
	# проверка не имеет права оставить игроку свою громкость.
	var original := SettingsManager.settings
	_check(
		"громкость из настроек доезжает до byProd",
		_volume_reaches_engine(manager, 0.5, 0.5),
		"мастер-шина осталась на прежнем значении — оборвалась цепочка настроек",
	)
	_check(
		"громкость выше единицы прижимается к единице",
		_volume_reaches_engine(manager, 2.0, 1.0),
		"движку ушло значение вне диапазона 0..1",
	)
	_check(
		"нулевая громкость доезжает как ноль, а не как «нет значения»",
		_volume_reaches_engine(manager, 0.0, 0.0),
		"ноль потерялся по дороге — тишина не включилась бы",
	)
	SettingsManager.settings = original

	# --- 7. Пауза игры останавливает звук ------------------------------
	# Инстанс берётся у AudioManager, а не у описания напрямую: подписка на
	# уровень тика ставится именно там, и проверка мимо него мерила бы путь,
	# которым механика звук не заводит.
	#
	# Ломается это тихо во все три стороны сразу: не подписанный инстанс,
	# автолоад, чей `_process` спит на паузе, и уровень тика, не вернувшийся к
	# FULL, выглядят одинаково — «звук ведёт себя не так», без единой ошибки в
	# логе. Поэтому проверяется наблюдаемое состояние голоса, а не вызовы.
	var paused_state := ClassDB.class_get_integer_constant("ByProdEventInstance", "STATE_PAUSED")
	var loop = AudioManager.create_event_instance(ARCHITECT_HUM)
	_check("AudioManager отдаёт инстанс события", loop != null, "create_event_instance() вернул null")
	if loop == null:
		return

	loop.start()
	manager.update()

	get_tree().paused = true
	var stopped_on_pause: bool = await _reaches_state(loop, paused_state)
	_check(
		"на паузе игры звук замолкает",
		stopped_on_pause,
		"состояние %d вместо %d — инстанс не подписан на уровень тика либо AudioManager спит на паузе" % [
			loop.get_state(), paused_state],
	)

	get_tree().paused = false
	var resumed: bool = await _reaches_state(loop, playing)
	_check(
		"после паузы звук едет дальше с того же места",
		resumed,
		"состояние %d вместо %d — уровень тика не вернулся к FULL" % [loop.get_state(), playing],
	)

	loop.stop()

	var world := _new_world()
	var architect := (load("res://src/entities/architect/e_architect.tscn") as PackedScene).instantiate() as Entity
	world.add_entity(architect)
	var hum := architect.get_node("Hum")
	_check("артефакт в мире заводит гул", hum.get("_instance") != null)
	world.remove_entity(architect)
	await get_tree().process_frame


func _check_ui_audio() -> void:
	await get_tree().process_frame
	var button := Button.new()
	button.text = "UI audio"
	button.position = Vector2(40, 40)
	button.size = Vector2(160, 64)
	button.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(button)
	await get_tree().process_frame
	var choice := AudioManager.UI_CHOICE_EVENT
	var refused := AudioManager.UI_REFUSAL_EVENT
	var sounds: Array[String] = []
	var on_sound := func(path: String, _pos: Vector3) -> void: sounds.append(path)
	AudioManager.event_requested.connect(on_sound)
	var clicks: Array[bool] = []
	button.pressed.connect(func() -> void: clicks.append(true))
	_click(button)
	_check("мышь: кнопка срабатывает и озвучивается один раз", clicks.size() == 1 and sounds == [choice], str(sounds))
	sounds.clear()

	button.grab_focus()
	get_tree().paused = true
	await get_tree().process_frame
	await get_tree().process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	get_viewport().push_input(key, true)
	key.pressed = false
	get_viewport().push_input(key, true)
	_check("клавиатура: событие запрашивается и на паузе", clicks.size() == 2 and sounds == [choice], str(sounds))
	get_tree().paused = false
	sounds.clear()

	# В 4.8 стандартный ui_accept содержит только клавиши, привязку геймпада
	# для проверки пути события добавляем на время сценария.
	var joy_binding := InputEventJoypadButton.new()
	joy_binding.button_index = JOY_BUTTON_A
	joy_binding.device = -1
	var had_binding := InputMap.action_has_event(&"ui_accept", joy_binding)
	if not had_binding:
		InputMap.action_add_event(&"ui_accept", joy_binding)
	var joy := InputEventJoypadButton.new()
	joy.button_index = JOY_BUTTON_A
	joy.pressed = true
	get_viewport().push_input(joy, true)
	joy.pressed = false
	get_viewport().push_input(joy, true)
	if not had_binding:
		InputMap.action_erase_event(&"ui_accept", joy_binding)
	_check("геймпад с привязанным ui_accept: выбор звучит один раз", clicks.size() == 3 and sounds == [choice], str(sounds))
	sounds.clear()

	button.disabled = true
	_click(button)
	_check("недоступная кнопка даёт только звук отказа", clicks.size() == 3 and sounds == [refused], str(sounds))
	sounds.clear()

	button.disabled = false
	button.set_meta(&"ui_sound", refused)
	button.press()
	_check("локальное переопределение меняет событие", sounds == [refused], str(sounds))
	sounds.clear()

	button.set_meta(&"ui_sound", "")
	button.press()
	_check("пустое событие оставляет кнопку беззвучной", sounds.is_empty(), str(sounds))
	button.remove_meta(&"ui_sound")

	remove_child(button)
	add_child(button)
	button.press()
	_check("повторный вход кнопки в дерево не дублирует сигнал", sounds == [choice], str(sounds))
	sounds.clear()

	var was_loaded := AudioManager._loaded
	AudioManager._loaded = false
	button.press()
	_check("без проекта byProd кнопка работает и запрашивает событие", sounds == [choice], str(sounds))
	AudioManager._loaded = was_loaded
	sounds.clear()

	var option := OptionButton.new()
	option.position = Vector2(40, 140)
	option.size = Vector2(160, 64)
	option.add_item("A")
	option.add_item("B")
	add_child(option)
	_check("заполнение списка не запускает звук", sounds.is_empty(), str(sounds))
	option.grab_focus()
	option.press()
	_check("список при открытии озвучивается один раз", sounds == [choice], str(sounds))
	sounds.clear()
	await get_tree().process_frame
	var popup := option.get_popup()
	popup.set_focused_item(1)
	key.pressed = true
	get_viewport().push_input(key, true)
	key.pressed = false
	get_viewport().push_input(key, true)
	_check("выбор пункта списка запрашивает событие один раз", option.selected == 1 and sounds == [choice], str(sounds))
	option.queue_free()
	AudioManager.event_requested.disconnect(on_sound)
	button.queue_free()
	await get_tree().process_frame


func _click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	get_viewport().push_input(motion, true)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = point
	click.pressed = true
	get_viewport().push_input(click, true)
	click.pressed = false
	get_viewport().push_input(click, true)


## Ставит громкость через настройки и отвечает, увидел ли её движок.
##
## Присваивание идёт в СВОЙСТВО settings целиком: сеттер и есть то, что
## применяет эффекты и шлёт settings_changed, — правка поля на месте прошла бы
## мимо всей цепочки и проверяла бы пустоту.
func _volume_reaches_engine(manager, requested: float, expected: float) -> bool:
	var draft := SettingsManager.settings.copy()
	draft.master_volume = requested
	SettingsManager.settings = draft
	return is_equal_approx(manager.get_global_volume(), expected)


## Ждёт, пока голос не придёт в состояние `state`, но не дольше нескольких
## кадров.
##
## Кадрами, а не одним ожиданием: уровень тика доезжает до рантайма из
## `AudioManager._process`, а `process_frame` летит ДО `_process` узлов — после
## одного `await` автолоад ещё не тикал ни разу. Запас сверх этого — на то, что
## рантайм мешает в своём потоке и применяет команду не обязательно в тот же
## вызов `update()`.
func _reaches_state(instance, state: int, frames: int = 8) -> bool:
	for _i in frames:
		await get_tree().process_frame
		if instance.get_state() == state:
			return true
	return false
