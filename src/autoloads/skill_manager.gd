# Навыки души и её отдельное сохранение. [[Прокачка]]
extends SkillProgression

const SAVE_PATH := "user://skills.tres"
const DEFAULT_SAVE_PATH := "res://data/default_skill_save.tres"
const SKILL_TREE_PATH := "res://data/skill_tree.tres"


func _init() -> void:
	super(SAVE_PATH, DEFAULT_SAVE_PATH, SKILL_TREE_PATH)
