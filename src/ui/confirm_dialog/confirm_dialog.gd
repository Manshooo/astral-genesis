extends Control
## Общий вопрос с двумя ответами для UIManager.confirm. [[Интерфейс]]

var accepted := false


func setup(question: String, cancel_text: String, confirm_text: String) -> void:
	%Question.text = question
	%Cancel.text = cancel_text
	%Confirm.text = confirm_text
	%Cancel.pressed.connect(UIManager.close_top)
	%Confirm.pressed.connect(_accept)
	%Cancel.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		UIManager.close_top()


func _accept() -> void:
	accepted = true
	UIManager.close_top()
