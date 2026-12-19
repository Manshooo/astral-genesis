## После смерти показывает итоги и предлагает начать следующий забег. [[Цикл забега]]
extends UI_MenuScreen

const WORLD_SCENE := "res://src/world/world.tscn"

## Проявление из-под шторки RunManager.die(); короче затемнения.
const FADE_IN := 0.35

@onready var _revive: UI_EchoButton = %Revive


func _ready() -> void:
	super._ready()
	UIManager.leave_gameplay()

	UIManager.fade_from_black(FADE_IN)


func _on_revive_pressed() -> void:
	# Новый забег: world_seed/death_count не трогаем — смерть уже записана. Комплекс строится под загрузочным экраном (UI_LoadingScreen, enter_complex_async); кнопка гаснет от второго нажатия.
	_revive.disabled = true
	_revive.busy = true
	_revive.text = "RUN_SUMMARY_REVIVING"
	await SceneLoader.change_to(get_tree(), WORLD_SCENE)
