class_name C_BodySnatch
extends Component
## Запросы и текущая фаза переноса души. [[Захват тела#Переход души]]

enum Phase { IDLE, ENTER, EXIT }

signal transition_cleared

@export var capture_range: float = 2.0
@export var capture_success_chance: float = 0.5
## Время перехода без навыка, в секундах.
@export_range(0.0, 2.0, 0.01) var enter_seconds := 0.46
@export_range(0.0, 2.0, 0.01) var exit_seconds := 0.56
## Звук удавшегося захвата — разовое событие byProd ([[Звук]]).
@export var capture_event: String = "event:/sfx/convension"

## Транзиентный запрос захвата на кадр: ставит E_Player, сбрасывает S_BodySnatch. Не экспортируется.
var capture_requested := false

## Транзиентный запрос ПОКИНУТЬ тело (leave_body): ввод ставит флаг, решает S_BodySnatch. Только
## добровольный выход отдаёт игроку остаток запаса тела (O_ExpelFromBody.expel).
var leave_requested := false

var phase := Phase.IDLE
var target: Entity
var elapsed := 0.0
var previous_elapsed := 0.0
var duration := 0.0
var exit_offset := Vector3.ZERO
var target_local_hit := Vector3.INF


func begin(soul: Entity, next: Phase, body: Entity = null) -> void:
	phase = next
	target = body
	elapsed = 0.0
	previous_elapsed = 0.0
	duration = phase_seconds(soul, next)
	var input := soul.get_component(C_PlayerInput) as C_PlayerInput
	if input != null:
		input.move_direction = Vector3.ZERO
		input.sprint_held = false
		input.jump_pressed = false
		input.sprint_pressed = false
		input.attack_pressed = false
		input.ability_pressed = 0


func phase_seconds(soul: Entity, next: Phase) -> float:
	var speed := maxf(0.1, C_StatModifiers.of(soul, C_StatModifiers.BODY_TRANSFER_SPEED, 1.0))
	return (enter_seconds if next == Phase.ENTER else exit_seconds) / speed


func clear_transition() -> void:
	if phase == Phase.IDLE:
		return
	phase = Phase.IDLE
	target = null
	target_local_hit = Vector3.INF
	exit_offset = Vector3.ZERO
	transition_cleared.emit()


func advance(delta: float) -> bool:
	previous_elapsed = elapsed
	elapsed += delta
	return elapsed >= duration


func visual_progress() -> float:
	var sampled := lerpf(previous_elapsed, elapsed, Engine.get_physics_interpolation_fraction())
	return clampf(sampled / maxf(duration, 0.001), 0.0, 1.0)


static func is_active(soul: Entity) -> bool:
	var snatch := soul.get_component(C_BodySnatch) as C_BodySnatch if soul != null else null
	return snatch != null and snatch.phase != Phase.IDLE
