class_name C_Interactable
extends Component
## Параметры действия и его подсказки для выделенного объекта. [[Взаимодействие]]

@export var action_name: StringName = &"interact"
## Подпись подсказки — ключ перевода (ui.csv); переводит HUD, клавиша вклеивается после.
@export var prompt_text: String
@export var enabled: bool = true
## Показывать ли в подсказке клавишу (false — запечатанная дверь «Прохода нет»).
@export var show_key_hint: bool = true

## Вне тела подсказка остаётся, но нажатие не выполняет действие.
@export var requires_body: bool = false
