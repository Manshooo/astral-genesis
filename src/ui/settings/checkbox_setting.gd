## Дублирует состояние флажка текстом, чтобы оно читалось на тёмном фоне. [[Интерфейс]]
class_name CheckboxSetting
extends CheckBox

@export var setting_key: String = ""

signal setting_changed(control: CheckboxSetting)


func _ready() -> void:
	toggled.connect(_on_toggled)
	_refresh_text()


func _on_toggled(_pressed: bool) -> void:
	_refresh_text()
	setting_changed.emit(self)


func get_setting_value() -> bool:
	return button_pressed


func set_setting_value(v: Variant) -> void:
	# set_pressed_no_signal: значение из черновика — не правка игрока, setting_changed зажёг бы «Применить».
	set_pressed_no_signal(bool(v))
	_refresh_text()


func _refresh_text() -> void:
	text = "SETTINGS_ON" if button_pressed else "SETTINGS_OFF"
