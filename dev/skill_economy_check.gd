extends "res://dev/check_harness.gd"
## Награда за выход из тела, покупка рангов и сброс прокачки. [[Прокачка]]

const BODY_DECAY_MAX := 60.0


func _ready() -> void:
	_check_exit_reward(_new_world())
	_check_stat_coverage()
	_check_new_game()
	_check_trees()
	_check_requirements()
	_finish()


func _check_exit_reward(world: World) -> void:
	var stub := PlayerSkillSave.new()
	SkillManager.save = stub

	var soul := _make_soul()
	world.add_entity(soul)

	_wear_body(soul, 40.0)  # 40/60 = 33% выжато — ниже порога
	O_ExpelFromBody.expel(soul, true)
	_check(
		"чистый выход ниже 50% выжатости награды не даёт",
		stub.skill_points == 0,
		"skill_points=%d" % stub.skill_points
	)

	# Награда — из таблицы очков души, а не константа в наблюдателе: шкалу
	# пересчитывает баланс, и проверка не должна ломаться на каждом пересчёте.
	var bonus := RS_SoulPointsTable.current().clean_exit_points
	_wear_body(soul, 30.0)  # 30/60 = ровно 50% — порог включительно
	O_ExpelFromBody.expel(soul, true)
	_check(
		"чистый выход РОВНО на 50% выжатости даёт награду",
		stub.skill_points == bonus,
		"skill_points=%d, ждали %d" % [stub.skill_points, bonus]
	)

	_wear_body(soul, 10.0)  # 10/60 = 83% выжато — заметно выше порога
	O_ExpelFromBody.expel(soul, true)
	_check(
		"чистый выход сильно выжатого тела даёт награду",
		stub.skill_points == 2 * bonus,
		"skill_points=%d, ждали %d" % [stub.skill_points, 2 * bonus]
	)

	_wear_body(soul, 0.0)  # тело выжато полностью — самый "щедрый" случай для порога
	O_ExpelFromBody.expel(soul, false)
	_check(
		"гибель тела награды не даёт, даже полностью выжатого",
		stub.skill_points == 2 * bonus,
		"skill_points=%d" % stub.skill_points
	)


func _check_stat_coverage() -> void:
	# Стат, который не трогает ни один навык, — мёртвая точка чтения: механика
	# его спрашивает, а прокачать его нечем.
	var unused: Array[String] = []
	for stat in C_StatModifiers.ALL:
		var covered := false
		for def in SkillManager.SKILL_TREE.skills:
			for mod in def.modifiers:
				covered = covered or mod.stat == stat
		if not covered:
			unused.append(String(stat))
	_check("каждый стат каталога занят навыком", unused.is_empty(), "никто не трогает: %s" % ", ".join(unused))


func _check_new_game() -> void:
	SkillManager.save = SkillManager._fresh_save()
	var price := SkillManager.SKILL_TREE.get_definition(&"body_snatch").cost_for_next_rank(0)
	SkillManager.save.skill_points = price
	_check("покупка первого ранга", SkillManager.unlock(&"body_snatch"))
	_check("покупка списала ровно цену ранга", SkillManager.save.skill_points == 0)
	var loaded := UserResourceFile.read(SkillManager.SAVE_PATH, PlayerSkillSave, "проверка") as PlayerSkillSave
	_check("купленный ранг сохранён на диске", loaded != null and loaded.ranks.get(&"body_snatch") == 1)
	SkillManager.save.condition_progress["trial:1"] = 1.0
	SkillManager.save.condition_seen["trial:1"] = ["first"]
	var copy := SkillManager.save.snapshot()
	copy.condition_seen["trial:1"].append("second")
	_check("списки видов не разделяются между сохранениями",
			SkillManager.save.condition_seen["trial:1"].size() == 1)
	_check(
		"новая игра: покупка навыка не пишет в дефолтный сейв",
		SkillManager.DEFAULT_SAVE.ranks.is_empty(),
		"дефолт унёс ранги: %s" % [SkillManager.DEFAULT_SAVE.ranks]
	)

	SkillManager.reset()
	_check(
		"новая игра: ранги сброшены",
		SkillManager.save.ranks.is_empty(),
		"остались ранги: %s" % [SkillManager.save.ranks]
	)
	_check(
		"новая игра: очки сброшены",
		SkillManager.save.skill_points == SkillManager.DEFAULT_SAVE.skill_points,
		"skill_points=%d" % SkillManager.save.skill_points
	)

	_check("новая игра очищает условия", SkillManager.save.condition_seen.is_empty()
			and SkillManager.save.condition_progress.is_empty())


func _check_trees() -> void:
	for tree: RS_SkillTree in [SkillManager.SKILL_TREE, ArchitectManager.SKILL_TREE]:
		var problems := tree.validate()
		_check("дерево %s без расхождений" % tree.resource_path.get_file(), problems.is_empty(), "; ".join(problems))

	var broken := RS_SkillTree.new()
	var pricey := _skill(&"pricey", &"loop")
	pricey.max_rank = 4  # цен по умолчанию три
	broken.skills = [pricey, _skill(&"loop", &"pricey"), _skill(&"dangling", &"nowhere"), _skill(&"dangling", &"")]
	var found := "; ".join(broken.validate())
	_check("validate(): ранг без цены", found.contains("max_rank=4"), found)
	_check("validate(): навык объявлен дважды", found.contains("«dangling» объявлен дважды"), found)
	_check("validate(): требование в никуда", found.contains("«nowhere»"), found)
	_check("validate(): цикл требований", found.contains("цикл"), found)
	var missing_cost := pricey.cost_for_next_rank(3)
	_check("ранг без цены не продаётся", missing_cost == -1, str(missing_cost))
	var invalid := _skill(&"negative", &"")
	invalid.cost_per_rank = [-2, 0, 1]
	broken.skills = [invalid]
	_check("отрицательная цена отклонена", not broken.validate().is_empty() and invalid.cost_for_next_rank(0) == -1)
	_check("нулевая цена разрешена", invalid.cost_for_next_rank(1) == 0)


func _check_requirements() -> void:
	var original := SkillManager.SKILL_TREE
	var root := _skill(&"root", &"")
	var next := _skill(&"next", &"root")
	var last := _skill(&"last", &"next")
	var tree := RS_SkillTree.new()
	tree.skills = [root, next, last]
	SkillManager.SKILL_TREE = tree
	_check("виден только один шаг вперёд", SkillManager.is_previewed(next.id) and not SkillManager.is_previewed(last.id))
	SkillManager.save.ranks[root.id] = 1
	_check("без очков следующий навык виден, но купить нельзя",
			SkillManager.is_revealed(next.id) and not SkillManager.can_unlock(next.id))
	var total := RS_SkillRequirement.new()
	total.type = RS_SkillRequirement.Type.BRANCH_TOTAL_RANKS
	total.target_branch = root.branch
	total.min_value = 2
	last.branch = &"other"
	last.requires = [total]
	_check("до суммы по ветке не хватает ранга", SkillManager.is_previewed(last.id) and not SkillManager.requirement_met(total))
	SkillManager.save.ranks[next.id] = 1
	_check("ранги разных навыков суммируются", SkillManager.requirements_met(last.id))
	SkillManager.SKILL_TREE = original


func _skill(id: StringName, needs: StringName) -> RS_SkillDefinition:
	var skill := RS_SkillDefinition.new()
	skill.id = id
	if needs != &"":
		var requirement := RS_SkillRequirement.new()
		requirement.target_skill = needs
		skill.requires = [requirement]
	return skill


func _wear_body(soul: Entity, remaining: float) -> void:
	if not soul.has_component(C_Embodied):
		soul.add_component(C_Embodied.new())
	var decay := soul.get_component(C_BodyDecay) as C_BodyDecay
	if decay == null:
		decay = C_BodyDecay.new()
		decay.maximum = BODY_DECAY_MAX
		soul.add_component(decay)
	decay.remaining = remaining


func _make_soul() -> Entity:
	var soul := Entity.new()
	soul.name = "Soul"
	soul.component_resources = [C_PlayerInput.new(), C_Lifespan.new(), C_StatModifiers.new()]
	return soul
