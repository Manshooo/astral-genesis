class_name S_InteractInput
extends System
## Передаёт нажатие выделенной цели, если форма игрока позволяет действие. [[Взаимодействие]]


func query() -> QueryBuilder:
	return q.with_all([C_Interactable, C_Highlighted])


func process(entities: Array[Entity], _components: Array, _delta: float) -> void:
	if entities.is_empty() or not Input.is_action_just_pressed("interact"):
		return
	if C_BodySnatch.is_active(E_Player.find()):
		return
	var target := entities[0]
	var interaction := target.get_component(C_Interactable) as C_Interactable
	if interaction and interaction.requires_body and not E_Player.is_embodied():
		return
	assert(target.has_method("interact"), "У %s есть C_Interactable, но нет interact()" % target.name)
	# Действие может сменить сцену или состав мира. Дожидаемся конца обхода GECS.
	target.call_deferred(&"interact")
