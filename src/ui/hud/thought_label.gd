## Смещает тень подписи в ритме HUD с разной фазой у соседних строк. [[Интерфейс]]
class_name UI_ThoughtLabel
extends Label

## Разводит эхо соседних строк по фазе — чтобы не дрожали хором.
var echo_phase := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		UI_HudMood.apply_echo(self, echo_phase)
