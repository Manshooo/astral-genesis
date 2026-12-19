## Соединяет название показателя и значение пунктиром по ширине свободного места. [[Интерфейс]]
class_name UI_StatLeader
extends Control

const BASELINE_DROP := 4.0


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var y := roundf(size.y / 2.0 + BASELINE_DROP)
	UI_MenuStyle.draw_dotted(self, Vector2(0.0, y), Vector2(size.x, y), Color(UI_MenuStyle.TEXT, 0.28))
