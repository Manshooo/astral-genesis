class_name A_FinishRun
extends RS_InteractionAction
## Завершает забег при выходе на поверхность. [[Цикл забега]]


func execute(_entity: Entity, _interactor: Node = null) -> void:
	RunManager.finish_run()
