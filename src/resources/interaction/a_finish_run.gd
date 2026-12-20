class_name A_FinishRun
extends RS_InteractionAction
## Завершает забег при выходе на поверхность. [[Цикл забега]]


func execute(_entity: Entity, _interactor: Node = null) -> bool:
	if not RunManager._in_run():
		return false
	RunManager.finish_run()
	return true
