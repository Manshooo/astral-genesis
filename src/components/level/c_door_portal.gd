class_name C_DoorPortal
extends Component
## Связь двери с веткой коридора или портала с соседним узлом. [[Цикл забега]]

signal lock_changed(reason: StringName)

## Особый замок: дверь хаба за вышедшим (RunManager._sync_entry_seal); ключа нет.
const ENTRY_SEAL := &"entry_seal"

## Пустая цель означает заваренный проём.
@export var target_node_id: StringName = &""
## Идентификатор ключа или печать хаба.
@export var locked_by: StringName = &"":
	set(value):
		if locked_by != value:
			locked_by = value
			lock_changed.emit(value)


func is_locked() -> bool:
	return locked_by != &""
