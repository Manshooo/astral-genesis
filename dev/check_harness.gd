extends Node
## Общая обвязка headless-сцен, учёт ошибок скрипта и управление физкадрами. [[Проверки]]

## Имя группы, которую крутят подконтрольные физкадры по умолчанию, — та же, что
## main.gd гоняет из _physics_process.
const PHYSICS_GROUP := "physics"

var _profile: DirAccess
var _original_files := {}
var _ok := 0
var _fail := 0
## Печатать ли строку на каждый пройденный ассерт. Проверки с тысячами
## однотипных ассертов (прогон инструмента по сидам) выключают её: в логе CI
## нужны провалы, а не две с половиной тысячи «ok».
var _print_passes := true
## Сколько подконтрольных физкадров ещё осталось прогнать (см. _physics).
var _pending_ticks := 0
var _script_errors := _ScriptErrorCounter.new()


## Ошибка скрипта прерывает блок. Намеренные push_error в отрицательных сценариях допустимы.
## Движок вызывает логгер с разных потоков.
class _ScriptErrorCounter:
	extends Logger

	var _mutex := Mutex.new()
	var _count := 0
	var _first := ""

	func _log_error(
		function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		error_type: int,
		_script_backtraces: Array[ScriptBacktrace],
	) -> void:
		if error_type != ERROR_TYPE_SCRIPT:
			return
		_mutex.lock()
		_count += 1
		if _first == "":
			_first = "%s (%s:%d, %s)" % [rationale if rationale != "" else code, file, line, function]
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func count() -> int:
		_mutex.lock()
		var result := _count
		_mutex.unlock()
		return result

	func first() -> String:
		_mutex.lock()
		var result := _first
		_mutex.unlock()
		return result


func _enter_tree() -> void:
	OS.add_logger(_script_errors)
	# Автолоады уже прочли профиль. До _ready сценария отделяем и файлы, и состояние в памяти.
	_profile = DirAccess.create_temp("astral-check-")
	if _profile == null:
		UserResourceFile.directory = ""
		_check("временный профиль создан", false)
		push_error("Не удалось создать временный профиль проверки")
		get_tree().quit(1)
		return
	UserResourceFile.directory = _profile.get_current_dir()
	for path: String in [
		WorldSave.SAVE_PATH, SkillManager.SAVE_PATH, ArchitectManager.SAVE_PATH, SettingsManager.SETTINGS_PATH,
	]:
		_original_files[path] = _file_signature(path)
	WorldSave.save = RS_WorldSave.new()
	WorldSave.has_save_file = false
	SkillManager.save = SkillManager._fresh_save()
	ArchitectManager.save = ArchitectManager._fresh_save()


func _file_signature(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


func _exit_tree() -> void:
	OS.remove_logger(_script_errors)


func _check(what: String, passed: bool, detail: String = "") -> void:
	if passed:
		_ok += 1
		if _print_passes:
			print("  ok   %s" % what)
	else:
		_fail += 1
		print("  FAIL %s  (%s)" % [what, detail])


## Без итоговой строки раннер отвергнет даже код 0, который возвращает --quit-after.
func _finish() -> void:
	for path: String in _original_files:
		_check("профиль игрока не изменён: %s" % path, _file_signature(path) == _original_files[path])
	var errors := _script_errors.count()
	_check(
		"прогон без ошибок скрипта",
		errors == 0,
		"SCRIPT ERROR: %d, первая — %s" % [errors, _script_errors.first()]
	)
	print("=== ИТОГ: ок=%d, провалов=%d ===" % [_ok, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## Свежий мир под проверку, сразу назначенный ECS.world.
func _new_world() -> World:
	var world := World.new()
	add_child(world)
	ECS.world = world
	return world


## При нескольких телах помечаем только одну цель, иначе execute_one() выберет произвольную.
func _spawn_body(world: World, path: String, at: Vector3, targeted: bool = true) -> Entity:
	var body := (load(path) as PackedScene).instantiate() as Entity
	(body as Node as Node3D).position = at
	world.add_entity(body)
	if targeted:
		body.add_component(C_SnatchTargeted.new())
	return body


## Сортировка по deps() должна совпадать с World.initialize() в игре.
func _add_systems(world: World, group: String, systems: Array) -> void:
	for system: System in systems:
		system.group = group
	world.add_systems(systems, true)


## Что делает один подконтрольный физкадр. По умолчанию — группа "physics";
## проверка, которой нужно больше (гнать тело, тикать "gameplay"), переопределяет.
func _on_physics_tick(delta: float) -> void:
	ECS.process(delta, PHYSICS_GROUP)


func _physics_process(delta: float) -> void:
	if _pending_ticks <= 0:
		return
	_pending_ticks -= 1
	_on_physics_tick(delta)


## Прогоняет [param frames] физкадров и ждёт, пока они отработают.
func _physics(frames: int) -> void:
	_pending_ticks = frames
	while _pending_ticks > 0:
		await get_tree().physics_frame
	await get_tree().physics_frame  # последнему тику дать долететь
