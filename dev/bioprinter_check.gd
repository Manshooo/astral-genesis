extends "res://dev/check_harness.gd"
## Доступ к пульту и блокировка переключателя на время печати. [[Взаимодействие]]

const HUB := preload("res://src/levels/hub/hub.tscn")


func _ready() -> void:
	var world := _new_world()
	var hub := HUB.instantiate()
	var printer := hub.get_node("Bioprinter") as E_Incubator
	hub.remove_child(printer)
	hub.free()
	var button := printer.get_node("PrintSwitch") as E_InteractableObject
	world.add_entity(printer)
	world.add_entity(button)

	var panel := printer.get_component(C_Interactable) as C_Interactable
	var prompt := button.get_component(C_Interactable) as C_Interactable
	_check("Пульт открывает дерево навыков только в теле",
		panel.enabled and panel.requires_body and printer.actions.size() == 1 and printer.actions[0] is A_OpenSkillTree)
	_check("Запуск печати доступен только в теле", prompt.enabled and prompt.requires_body)

	button.interact()
	_check("Во время печати повторный запуск заблокирован", not prompt.enabled)
	printer.get_node("PrintCycle").call("_physics_process", 60.0)
	_check("После завершения печать снова доступна", prompt.enabled)
	_finish()
