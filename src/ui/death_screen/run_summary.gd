extends VBoxContainer
## Общая сводка после смерти и побега. [[Цикл забега]]

const STAT_ROW_SCENE := preload("res://src/ui/death_screen/stat_row.tscn")

## При нуле число видимых строк каталога не ограничено.
@export var row_limit: int = 0


func _ready() -> void:
	var stats := RunStats.last
	var catalog := GameConfig.config.run_stat_catalog
	if stats == null or catalog == null:
		return
	for row: RS_RunStatRow in catalog.visible_rows(stats):
		if row_limit > 0 and get_child_count() >= row_limit:
			break
		var view: UI_StatRow = STAT_ROW_SCENE.instantiate()
		add_child(view)
		view.setup(tr(row.label_key), catalog.value_text(row, stats))
