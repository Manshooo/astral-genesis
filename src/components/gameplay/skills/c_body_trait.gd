class_name C_BodyTrait
extends Component
## Характеристика, которую душа получает на время владения телом. [[Захват тела]]


## Момент надевания трейта на душу (зовёт S_BodySnatch): для трейтов, где авторское и рабочее число
## различаются (C_BodyDecay). [param _soul] явно: трейт ещё не надет, parent пуст.
func on_worn(_soul: Entity) -> void:
	pass
