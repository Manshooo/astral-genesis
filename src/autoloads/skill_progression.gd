# Покупка рангов и прогресс условий для души и Архитектора. [[Прокачка]]
class_name SkillProgression
extends Node

signal skill_unlocked(id: StringName, new_rank: int)
## Таблица рангов изменилась — пересчитайте всё (читает O_ApplySkillEffects). Не skill_unlocked:
## тот — событие для UI, и слать его по разу на каждый открытый навык значило бы врать.
signal skills_changed
## Условие ранга выполнено — значение ранга усилено бонусом. Не skills_changed: он не говорит, ЧТО выполнено.
signal condition_completed(id: StringName, rank: int)

## Не preload: падает в debug/export на кастомном ресурсе (godotengine/godot#100100) — load() в _init.
var DEFAULT_SAVE: PlayerSkillSave
var SKILL_TREE: RS_SkillTree

var save: PlayerSkillSave

var _save_path: String
## Есть прогресс условий, не записанный на диск: он идёт кадрами, flush() зовут контрольные точки.
var _dirty := false


func _init(save_path: String, default_save_path: String, tree_path: String) -> void:
	_save_path = save_path
	DEFAULT_SAVE = load(default_save_path)
	SKILL_TREE = load(tree_path)


func _ready() -> void:
	save = _load()


func get_rank(id: StringName) -> int:
	return save.ranks.get(id, 0)


## Видимость навыка не зависит от остатка валюты.
func requirements_met(id: StringName) -> bool:
	return _meets_all(SKILL_TREE.get_definition(id))


func _meets_all(definition: RS_SkillDefinition, preview: bool = false) -> bool:
	if definition == null:
		return false
	for req in definition.requires:
		if not requirement_met(req, preview):
			return false
	return true


## Изученный навык остаётся видимым даже после изменения требований в данных.
func is_revealed(id: StringName) -> bool:
	if get_rank(id) > 0:
		return true
	return requirements_met(id)


func is_previewed(id: StringName) -> bool:
	var definition := SKILL_TREE.get_definition(id)
	return get_rank(id) == 0 and not _meets_all(definition) and _meets_all(definition, true)


func can_unlock(id: StringName) -> bool:
	return _purchase_price(id) >= 0


## Отрицательное значение означает отказ. Нулевая цена допустима.
func _purchase_price(id: StringName) -> int:
	var definition := SKILL_TREE.get_definition(id)
	if definition == null:
		push_warning("%s: неизвестный навык '%s'" % [name, id])
		return -1
	var price := definition.cost_for_next_rank(get_rank(id))
	if price < 0 or price > save.skill_points or not _meets_all(definition):
		return -1
	return price


func unlock(id: StringName) -> bool:
	var price := _purchase_price(id)
	if price < 0:
		return false
	var next_rank := get_rank(id) + 1
	save.skill_points -= price
	save.ranks[id] = next_rank
	_save()

	skill_unlocked.emit(id, next_rank)
	skills_changed.emit()
	return true


## «Новая игра» — чистый лист. Смерть этого не делает: прокачанное дерево игрок уносит из забега.
func reset() -> void:
	save = _fresh_save()
	_save()
	skills_changed.emit()


## Встреча с владельцем дерева состоялась (PlayerSkillSave.met).
func mark_met() -> void:
	if save.met:
		return
	save.met = true
	_save()


## Встречал ли игрок владельца дерева; старый сейв без поля помнит встречу по следам (ранги, очки).
func is_met() -> bool:
	if save.met or save.skill_points > 0:
		return true
	for rank in save.ranks.values():
		if int(rank) > 0:
			return true
	return false


func add_skill_points(amount: int) -> void:
	save.skill_points += amount
	_save()


## Применяет все разблокированные навыки — при спавне игрока, чтобы свежая душа получила модификаторы.
func reapply_all() -> void:
	skills_changed.emit()


## Модификаторы открытых рангов, свёрнутые по RS_StatModifier.fold — для O_ApplySkillEffects и stat().
func fold_modifiers(flat: Dictionary, mult: Dictionary) -> void:
	for definition in SKILL_TREE.skills:
		var rank := get_rank(definition.id)
		if rank > 0:
			# Бонус условия — значению ранга, только если условие именно этого ранга выполнено.
			var bonus := definition.bonus_for_rank(rank) if is_condition_met(definition.id, rank) else 0.0
			RS_StatModifier.fold(definition.modifiers, rank, flat, mult, bonus)


## Значение стата мира (уровень карты, ручки генерации): души может не быть, поэтому читается
## из дерева по правилу «база плюс модификаторы».
func stat(stat_id: StringName, base: float) -> float:
	var flat := {}
	var mult := {}
	fold_modifiers(flat, mult)
	return RS_StatModifier.resolve(stat_id, base, flat, mult)


## Накопленный прогресс условия ранга [param rank] навыка [param id].
func get_condition_progress(id: StringName, rank: int) -> float:
	return float(save.condition_progress.get(condition_key(id, rank), 0.0))


## Выполнено ли условие ранга; у ранга без условия — false (бонус без условия не за что давать).
func is_condition_met(id: StringName, rank: int) -> bool:
	var def := SKILL_TREE.get_definition(id)
	if def == null:
		return false
	var condition := def.condition_for_rank(rank)
	return condition != null and condition.is_met(get_condition_progress(id, rank))


static func condition_key(id: StringName, rank: int) -> String:
	return "%s:%d" % [id, rank]


## Душа прошла meters по новым клеткам: зачитывается условиям ТЕКУЩИХ рангов (считается с покупки ранга).
func add_distance(meters: float) -> void:
	if meters <= 0.0:
		return
	for definition in SKILL_TREE.skills:
		var rank := get_rank(definition.id)
		var condition := definition.condition_for_rank(rank) if rank > 0 else null
		if condition == null or condition.type != RS_SkillCondition.Type.DISTANCE_NEW_CELLS:
			continue
		var key := condition_key(definition.id, rank)
		var before := float(save.condition_progress.get(key, 0.0))
		if condition.is_met(before):
			continue
		_set_progress(definition, rank, condition, minf(before + meters, condition.target))


## Захвачено тело вида scene_path: каждому условию CAPTURE_KINDS вид засчитывается раз; слабые не считаются.
func note_capture(scene_path: String, body_class: int) -> void:
	if scene_path.is_empty():
		return
	for definition in SKILL_TREE.skills:
		var rank := get_rank(definition.id)
		var condition := definition.condition_for_rank(rank) if rank > 0 else null
		if condition == null or condition.type != RS_SkillCondition.Type.CAPTURE_KINDS:
			continue
		if not condition.accepts_body_class(body_class):
			continue
		var key := condition_key(definition.id, rank)
		var seen: Array = save.condition_seen.get(key, [])
		if seen.has(scene_path) or condition.is_met(float(seen.size())):
			continue
		seen.append(scene_path)
		save.condition_seen[key] = seen
		_set_progress(definition, rank, condition, float(seen.size()))


## Дописать на диск прогресс, накопленный кадрами.
func flush() -> void:
	if _dirty:
		_save()


func _set_progress(
	definition: RS_SkillDefinition, rank: int, condition: RS_SkillCondition, value: float
) -> void:
	save.condition_progress[condition_key(definition.id, rank)] = value
	if not condition.is_met(value):
		_dirty = true
		return
	# Выполнение — событие: пишем сразу (иначе вылет теряет подвиг) и пересчитываем модификаторы.
	_save()
	condition_completed.emit(definition.id, rank)
	skills_changed.emit()


## В предпросмотре допускается один недостающий ранг, но цель уже должна быть видна.
func requirement_met(req: RS_SkillRequirement, preview: bool = false) -> bool:
	if req == null:
		return false
	var threshold := req.min_value - int(preview)
	match req.type:
		RS_SkillRequirement.Type.SKILL_RANK:
			return get_rank(req.target_skill) >= threshold and (not preview or is_revealed(req.target_skill))
		RS_SkillRequirement.Type.BRANCH_TOTAL_RANKS:
			var total := 0
			var visible_target := not preview
			for skill in SKILL_TREE.get_branch_skills(req.target_branch):
				total += get_rank(skill.id)
				visible_target = visible_target or is_revealed(skill.id)
			return visible_target and total >= threshold
	return false


func _save() -> void:
	_dirty = false
	UserResourceFile.write(save, _save_path, name)


func _load() -> PlayerSkillSave:
	var loaded := UserResourceFile.read(_save_path, PlayerSkillSave, name) as PlayerSkillSave
	return loaded if loaded else _fresh_save()


func _fresh_save() -> PlayerSkillSave:
	return DEFAULT_SAVE.snapshot()
