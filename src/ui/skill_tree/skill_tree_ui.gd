## Переключает деревья навыков и обновляет экран после покупки. [[Прокачка]]
class_name SkillTreeUI
extends UI_MenuScreen

## Как долго держится строка «Ранг N открыт» (§7).
const TOAST_TIME := 1.4
const UNLOCK_EVENT := "event:/ui/skill_unlock"

@onready var _graph: UI_SkillGraph = %Graph
@onready var _card: UI_SkillCard = %Card
@onready var _wallet_label: Label = %WalletLabel
@onready var _wallet_value: Label = %WalletValue
@onready var _toast: Label = %Toast
@onready var _tab_soul: BaseButton = %TabSoul
@onready var _tab_architect: BaseButton = %TabArchitect

class Tab:
	var manager: SkillProgression
	var tree: RS_SkillTree

	func _init(progression: SkillProgression, data: RS_SkillTree) -> void:
		manager = progression
		tree = data


var _tabs: Array[Tab] = []
var _tab := -1
var _toast_tween: Tween


func setup(skill_manager: SkillProgression, tree_data: RS_SkillTree) -> void:
	_tabs.clear()
	var architect := skill_manager == ArchitectManager
	if architect:
		_tabs.append(Tab.new(SkillManager, SkillManager.SKILL_TREE))
		_tabs.append(Tab.new(skill_manager, tree_data))
	else:
		_tabs.append(Tab.new(skill_manager, tree_data))
		if skill_manager == SkillManager and ArchitectManager.is_met():
			_tabs.append(Tab.new(ArchitectManager, ArchitectManager.SKILL_TREE))
	_tab_soul.visible = _tabs.size() > 1
	_tab_architect.visible = _tabs.size() > 1
	_tab_soul.pressed.connect(_switch_tab.bind(0))
	_tab_architect.pressed.connect(_switch_tab.bind(1))
	_graph.skill_selected.connect(_on_skill_selected)
	_card.unlock_requested.connect(_on_unlock_requested)
	_switch_tab(1 if architect else 0)


func _switch_tab(index: int) -> void:
	if index == _tab or index >= _tabs.size():
		return
	_disconnect_manager()
	# Отклик прошлой покупки — про другое дерево.
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 0.0
	_tab = index
	var tab := _tabs[index]
	(_tab_soul if index == 0 else _tab_architect).button_pressed = true
	tab.manager.skill_unlocked.connect(_on_skill_unlocked)
	_wallet_label.text = tr(tab.tree.wallet_key)
	_graph.setup(tab.manager, tab.tree, tab.manager == ArchitectManager)
	_refresh_wallet()
	var first := _graph.default_selection()
	if first != &"":
		_graph.select(first)
		first_focus = _graph.neuron(first)


func _disconnect_manager() -> void:
	if _tab < 0:
		return
	var manager := _tabs[_tab].manager
	if manager.skill_unlocked.is_connected(_on_skill_unlocked):
		manager.skill_unlocked.disconnect(_on_skill_unlocked)


func _on_skill_selected(id: StringName) -> void:
	_show_card(id)


func _show_card(id: StringName) -> void:
	var tab := _tabs[_tab]
	var def: RS_SkillDefinition = tab.tree.get_definition(id)
	if def == null:
		return
	_card.show_skill(def, tab.tree, tab.manager)


func _on_unlock_requested(id: StringName) -> void:
	_tabs[_tab].manager.unlock(id)


## Разблокировка меняет валюту, доступность соседей и видимое (мог открыться целая ветка): сеть обновляется полностью, отклик — на открытом нейроне.
func _on_skill_unlocked(id: StringName, new_rank: int) -> void:
	_graph.refresh()
	_graph.play_unlock_effect(id)
	_refresh_wallet()
	_flash(_wallet_value)
	_show_card(id)
	_card.flash()
	_show_toast(tr("SKILL_UNLOCKED") % new_rank)
	AudioManager.play_event_ui(UNLOCK_EVENT)


func _refresh_wallet() -> void:
	var tab := _tabs[_tab]
	_wallet_value.text = tab.tree.amount_text(tab.manager.save.skill_points)


func _flash(label: Label) -> void:
	var tween := create_tween()
	label.add_theme_color_override(&"font_color", UI_HudMood.OVER)
	tween.tween_method(func(c: Color) -> void: label.add_theme_color_override(&"font_color", c),
			UI_HudMood.OVER, UI_MenuStyle.TEXT, 1.2).set_ease(Tween.EASE_OUT)


func _show_toast(line: String) -> void:
	if _toast_tween:
		_toast_tween.kill()
	_toast.text = line
	_toast.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, TOAST_TIME * 0.2)
	_toast_tween.tween_interval(TOAST_TIME * 0.6)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, TOAST_TIME * 0.2)


func _on_close_pressed() -> void:
	UIManager.close_top()


func _exit_tree() -> void:
	_disconnect_manager()
