# Чтение и запись сохранений и настроек. [[Цикл забега]]
# CACHE_MODE_IGNORE нужен для повторного чтения изменённого файла.
class_name UserResourceFile
extends RefCounted

## Общий корень профиля. Отдельный процесс проверки выбирает свой каталог до первой записи.
static var directory := "user://"


static func _profile_path(path: String) -> String:
	return directory.path_join(path.trim_prefix("user://"))


## Ресурс из файла или null (нет, не читается или чужого типа); повреждённый — предупреждение, владелец начинает с чистого. [param owner] — для текста.
static func read(path: String, type: Script, owner: String) -> Resource:
	if directory.is_empty():
		return null
	path = _profile_path(path)
	if not ResourceLoader.exists(path):
		return null
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if loaded == null or not is_instance_of(loaded, type):
		push_warning("%s: файл %s повреждён — начинаю с чистого" % [owner, path])
		return null
	return loaded


## Записать ресурс; false — не вышло, push_error уже сказал.
static func write(resource: Resource, path: String, owner: String) -> bool:
	if directory.is_empty():
		return false
	path = _profile_path(path)
	var err := ResourceSaver.save(resource, path)
	if err != OK:
		push_error("%s: не удалось сохранить %s, код ошибки %d" % [owner, path, err])
		return false
	return true
