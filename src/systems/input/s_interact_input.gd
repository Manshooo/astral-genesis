class_name S_InteractInput
extends System
## Передаёт нажатие выделенной цели, если форма игрока позволяет действие. [[Взаимодействие]]

const SUCCESS_EVENT := "event:/ui/interection_true"
const FAILURE_EVENT := "event:/ui/interection_false"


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
		AudioManager.play_event_non_spatial(FAILURE_EVENT)
		return
	assert(target.has_method("interact"), "У %s есть C_Interactable, но нет interact()" % target.name)
	# Действие может сменить сцену или состав мира. Дожидаемся конца обхода GECS.
	_interact.call_deferred(target)


func _interact(target: Entity) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion():
		return
	var succeeded: bool = target.call(&"interact")
	AudioManager.play_event_non_spatial(SUCCESS_EVENT if succeeded else FAILURE_EVENT)
