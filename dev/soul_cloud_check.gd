extends "res://dev/check_harness.gd"
## Облик души (C_SoulCloud, S_SoulCloud) на настоящем e_player.tscn: вне тела
## марево и нити видны и идут за душой, вплотную к камере сгусток гаснет; во плоти гаснут все;
## захват и выход проходят через фазу с нитями, пересадка и выход возвращают пустой слот меша.
##
## Ломается это тихо: облик, не погасший во плоти, остаётся поверх тела, а
## слот, запомнивший меш прошлого тела, после выхода оставляет душу в чужом теле.
## Слот — первая геометрия рига: частицы, вставшие раньше него в дереве, отняли
## бы его у O_BodyVisual, и вселение молча не надело бы меш.
##
## Чего не ловит: коалесценцию remove+add C_BodyVisual при пересадке, от которой
## страхует C_BodyVisual.restore_captured, — здесь снятие прошлого облика
## срабатывает раньше надевания, и мутация «без флага» проходит зелёной.
##
## Запускать: godot --headless dev/soul_cloud_check.tscn

const PLAYER_SCENE := "res://src/entities/player/e_player.tscn"
const BODY_SCENE := "res://src/entities/body/e_body.tscn"
const CRAWLER_SCENE := "res://src/entities/body/e_body_crawler.tscn"
const TICK := 0.016

var _skill_save_backup := PackedByteArray()
var _had_skill_save := false
var _original_skill_save: PlayerSkillSave


func _ready() -> void:
	# Выход из тела бывает «Чистым выходом» и сразу пишет очко в skills.tres — снимаем до мира.
	_skill_save_backup = FileAccess.get_file_as_bytes(SkillManager.SAVE_PATH)
	_had_skill_save = not _skill_save_backup.is_empty()
	_original_skill_save = SkillManager.save
	SkillManager.save = _original_skill_save.duplicate()
	SkillManager.save.ranks = _original_skill_save.ranks.duplicate()

	var world := _new_world()
	_add_systems(world, "physics", [S_BodySnatch.new()])
	_add_systems(world, "gameplay", [S_SoulCloud.new()])
	world.add_observer(O_ExpelFromBody.new())
	world.add_observer(O_BodyVisual.new())
	world.add_observer(O_BodyForm.new())
	world.add_observer(O_SoulExit.new())

	await _run(world)
	_restore_skill_save()

	_finish()


func _run(world: World) -> void:
	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as E_Player
	world.add_entity(player)
	await get_tree().process_frame
	var cloud := player.get_component(C_SoulCloud) as C_SoulCloud
	var root := player.get_node(cloud.root_path) as Node3D
	var head := root.get_node("Haze") as MeshInstance3D
	var trail := root.get_node("Threads") as MultiMeshInstance3D
	var transfer := root.get_node("Transfer") as MeshInstance3D
	var slot := RS_EntityVisuals.primary(player) as MeshInstance3D

	# --- 1. Вне тела облик виден и идёт за душой -------------------------
	_tick(10)
	_check("вне тела сгусток виден", root.visible, "")
	_check("вне тела линза и нити видны", head.is_visible_in_tree() and trail.is_visible_in_tree(), "")
	_check("нити имеют геометрию", trail.multimesh.instance_count > 0, str(trail.multimesh.instance_count))
	_check("основной меш рига — пустой слот души, а не геометрия облика",
		slot != null and slot.mesh == null, str(RS_EntityVisuals.primary(player)))

	(player as Node as Node3D).global_position += Vector3(4.0, 0.0, 0.0)
	_tick(3)
	var path := (trail.material_override as ShaderMaterial).get_shader_parameter(&"path") as PackedVector3Array
	_check("нити тянутся от текущей позиции к прошлой", path.size() == 32 and path[0].is_zero_approx()
		and path[-1].x < -3.0, str(path))
	_tick(120)
	_check("сгусток ушёл за душой", head.global_position.distance_to((player as Node as Node3D).global_position) < 0.01,
		"%s против %s" % [head.global_position, (player as Node as Node3D).global_position])

	# --- 1а. Камера вплотную — сгусток гаснет ---------------------------
	var near_camera := Camera3D.new()
	add_child(near_camera)
	near_camera.make_current()
	var center := (player as Node as Node3D).global_position
	near_camera.global_position = center + Vector3(0.0, 0.0, 0.2)
	_tick(1)
	var close := minf(head.transparency, trail.transparency)
	near_camera.global_position = center + Vector3(0.0, 0.0, 5.0)
	_tick(1)
	_check("камера вплотную — сгусток гаснет, издали — плотный", close > 0.9 and head.transparency == 0.0 and trail.transparency == 0.0,
		"вплотную %.2f, издали %.2f" % [close, head.transparency])
	near_camera.queue_free()

	# --- 1б. Чем ближе распад, тем призрачнее -----------------------------
	# Кривая — UI_HudMood.decay, та же, что у дуги и свечения: проверяется направление, а не числа.
	var life := player.get_component(C_Lifespan) as C_Lifespan
	var soul_max := life.effective_max(player)
	var states: Array[Dictionary] = []
	for share in [1.0, 0.2, 0.02]:
		life.current = soul_max * share
		_tick(1)
		states.append({
			"head": _decay_of(head),
			"trail": _decay_of(trail),
		})
	var calm: Dictionary = states[0]
	var low: Dictionary = states[1]
	var faint: Dictionary = states[2]
	_check("на спокойном запасе облик не призрачен", calm.head == 0.0 and calm.trail == 0.0,
		str(calm))
	_check("у порога сгусток и след призрачнее, и чем ближе, тем сильнее",
		0.0 < low.head and low.head < faint.head and 0.0 < low.trail and low.trail < faint.trail,
		"%s → %s" % [low, faint])
	life.current = soul_max

	await _check_nearby_creatures(world, player, trail)

	# --- 2. Во плоти облик гаснет весь ------------------------------------
	var body := _spawn_body(world, BODY_SCENE, Vector3(7.0, 0.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var bs := player.get_component(C_BodySnatch) as C_BodySnatch
	bs.capture_success_chance = 1.0
	var interrupted := body
	bs.capture_requested = true
	await _physics(1)
	_check("вселение не забирает тело на первом тике", bs.phase == C_BodySnatch.Phase.ENTER
		and not player.has_component(C_Embodied) and world.entities.has(interrupted))
	world.remove_entity(interrupted)
	await _physics(1)
	_check("исчезнувшая цель отменяет переход", bs.phase == C_BodySnatch.Phase.IDLE
		and not player.has_component(C_Embodied))

	body = _spawn_body(world, BODY_SCENE, Vector3(7.0, 0.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	bs.capture_requested = true
	await _physics(1)
	await _physics(ceili(bs.duration * Engine.physics_ticks_per_second * 0.38))
	_tick(1)
	var body_mesh_node := RS_EntityVisuals.primary(body) as MeshInstance3D
	_check("на переходе есть ленты и свет на теле", transfer.mesh.get_surface_count() > 0
		and body_mesh_node.material_overlay is ShaderMaterial and not trail.visible)
	bs.capture_requested = true
	bs.leave_requested = true
	await _finish_transition(bs)
	await get_tree().process_frame
	_tick(1)
	var body_mesh := E_Body.visual_of_scene(BODY_SCENE).mesh

	_check("захват состоялся", player.has_component(C_Embodied), str(body))
	_check("повторные запросы на переходе погашены",
		bs.phase == C_BodySnatch.Phase.IDLE and not bs.capture_requested and not bs.leave_requested)
	_check("во плоти сгусток погас", not root.visible, "")
	_check("во плоти линза и нити скрыты", not trail.is_visible_in_tree() and not head.is_visible_in_tree(), "")
	_check("меш тела надет на слот", slot.mesh == body_mesh, "%s вместо %s" % [slot.mesh, body_mesh])

	# --- 3. Пересадка тело→тело и выход возвращают пустой слот ----------
	var crawler := _spawn_body(world, CRAWLER_SCENE, (player as Node as Node3D).global_position + Vector3(-3.0, 0.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	bs.capture_requested = true
	await _physics(1)
	await _finish_transition(bs)
	await get_tree().process_frame
	_tick(1)
	_check("пересадка состоялась", player.has_component(C_Embodied) and slot.mesh != body_mesh, str(crawler))
	_check("после пересадки облик по-прежнему погашен", not root.visible, "")

	# Душа уходит с разгону: брошенное тело обязано продолжить этот ход по инерции, а не рухнуть на месте.
	var push := Vector3(3.0, 0.0, 0.0)
	(player.get_component(C_Velocity) as C_Velocity).velocity = push
	var left_at := (player as Node as Node3D).global_position
	bs.leave_requested = true
	await _physics(1)
	_check("добровольный выход сначала собирает душу внутри тела",
		bs.phase == C_BodySnatch.Phase.EXIT and player.has_component(C_Embodied))
	await _physics(ceili(bs.duration * Engine.physics_ticks_per_second * 0.58))
	_tick(1)
	_check("до выхода вытягиваются нити", transfer.mesh.get_surface_count() > 0 and player.has_component(C_Embodied))
	await _finish_transition(bs)
	await get_tree().process_frame
	_tick(1)
	var soul_speed := (player.get_component(C_Velocity) as C_Velocity).velocity
	_check("душа уносит из тела лишь долю скорости, тело — всю",
		soul_speed.is_equal_approx(push * cloud.exit_inertia) and cloud.exit_inertia < 1.0,
		"%s при скорости тела %s и доле %.2f" % [soul_speed, push, cloud.exit_inertia])
	var fx := _exit_fx(player)
	var husk := fx._husk if fx else null
	_check("выход оставил брошенное тело того, из которого вышли",
		husk != null and husk.scene_file_path == CRAWLER_SCENE, str(husk.scene_file_path if husk else fx))
	_check("брошенное тело не в мире ECS — второй раз его не захватить",
		husk != null and not ECS.world.entities.has(husk as Node as Entity), "")
	_check("брошенное тело ничего не задевает: ни луч захвата, ни игрока",
		husk != null and _layers_of(husk) == 0, "слои %d" % (_layers_of(husk) if husk else -1))
	_check("добровольно вышедший сгусток уже собран", cloud.unfold == 1.0)
	_check("после выхода слот снова пуст, а не с мешем прошлого тела", slot.mesh == null, str(slot.mesh))
	_check("после выхода сгусток снова виден", root.visible, "")
	path = (trail.material_override as ShaderMaterial).get_shader_parameter(&"path") as PackedVector3Array
	_check("при выходе след собран в новой позиции", path.size() == 32 and path[-1].is_zero_approx(), str(path))
	_check("вышедший сгусток стоит в душе, а не там, где прятался",
		head.global_position.distance_to((player as Node as Node3D).global_position) < 0.01,
		"%s против %s" % [head.global_position, (player as Node as Node3D).global_position])

	# Брошенное тело летит по ходу души, а за время эффекта испаряется и убирает себя.
	await get_tree().create_timer(0.4).timeout
	var drift := _husk_center(husk) - left_at if is_instance_valid(husk) else Vector3.ZERO
	_check("брошенное тело ушло по инерции в сторону хода души", drift.dot(push.normalized()) > 0.3,
		"сдвиг %s при скорости %s" % [drift, push])
	await get_tree().create_timer(fx.evaporate_seconds * 0.5).timeout
	var decaying := _decaying_meshes(husk, fx.decay_material)
	_check("на видимых мешах оболочки включён шейдер распада", decaying > 0, "%d мешей" % decaying)
	var mesh := husk.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var decay := float(mesh.get_instance_shader_parameter(&"decay_progress"))
	_check("распад идёт", 0.0 < decay and decay < 1.0, "%.2f" % decay)
	_tick(int(ceil(cloud.unfold_seconds / TICK)) + 1)
	_check("сгусток развернулся и снова по запасу", _decay_of(head) == 0.0, "%.2f" % _decay_of(head))
	await get_tree().create_timer(fx.fall_seconds + fx.evaporate_seconds + fx.linger_seconds).timeout
	_check("брошенное тело испарилось", not is_instance_valid(husk), "")
	_check("эффект выхода убрал себя сам", not is_instance_valid(fx), "")

	# --- 4. Брошенное тело продолжает из позы, в которой его бросили ------
	# Риг пока носит один меш без скелета, и живой позы в событии нет — поза задаётся здесь: одна кость повёрнута.
	var probe := (load(CRAWLER_SCENE) as PackedScene).instantiate()
	var probe_skeleton := probe.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var bone_name := probe_skeleton.get_bone_name(probe_skeleton.get_bone_count() - 1)
	var bent := Transform3D(Basis(Vector3.RIGHT, 1.2), probe_skeleton.get_bone_pose_position(probe_skeleton.get_bone_count() - 1))
	probe.free()
	var pose_fx := O_SoulExit.FX_SCENE.instantiate() as SoulExitFx
	(player as Node).get_parent().add_child(pose_fx)
	pose_fx.start(load(CRAWLER_SCENE) as PackedScene, Transform3D(Basis.IDENTITY, Vector3(0, 0, 10)), Vector3.ZERO,
		player as Node as Node3D, {bone_name: bent})
	var husk_skeleton := pose_fx._husk.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var got := husk_skeleton.get_bone_pose_rotation(husk_skeleton.find_bone(bone_name))
	_check("брошенное тело встаёт в позу, в которой его застал выход, а не в позу покоя",
		got.is_equal_approx(bent.basis.get_rotation_quaternion()), "%s вместо %s" % [got, bent.basis.get_rotation_quaternion()])
	pose_fx.queue_free()

	await _check_rigged_exit_pose(player)
	_check_speed_skill(player, bs)


func _check_rigged_exit_pose(player: E_Player) -> void:
	var scene := preload("res://src/entities/body/e_body_scientist.tscn")
	var body := scene.instantiate() as E_Body
	var skeleton := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var id := skeleton.get_bone_count() - 1
	var bone := skeleton.get_bone_name(id)
	var pose := {bone: Transform3D(Basis(Vector3.RIGHT, 0.6), skeleton.get_bone_pose_position(id))}
	body.free()
	var fx := O_SoulExit.FX_SCENE.instantiate() as SoulExitFx
	(player as Node).get_parent().add_child(fx)
	fx.start(scene, Transform3D(Basis.IDENTITY, Vector3(0, 0, 15)), Vector3.ZERO, player as Node as Node3D, pose)
	var worn := fx._husk.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var got := worn.get_bone_pose_rotation(worn.find_bone(bone))
	_check("профиль рэгдолла не затёр позу выхода", got.is_equal_approx(Quaternion(Vector3.RIGHT, 0.6)))
	fx.queue_free()
	await get_tree().process_frame


func _finish_transition(snatch: C_BodySnatch) -> void:
	await _physics(ceili(snatch.duration * Engine.physics_ticks_per_second) + 1)


func _check_speed_skill(player: Entity, snatch: C_BodySnatch) -> void:
	var tree := load("res://data/skill_tree.tres") as RS_SkillTree
	var skill := tree.get_definition(C_StatModifiers.BODY_TRANSFER_SPEED)
	_check("навык скорости есть в дереве", skill != null)
	if skill == null:
		return
	var flat := {}
	var mult := {}
	RS_StatModifier.fold(skill.modifiers, skill.max_rank, flat, mult)
	var modifiers := player.get_component(C_StatModifiers) as C_StatModifiers
	modifiers.set_source(&"transfer_check", flat, mult)
	for phase in [C_BodySnatch.Phase.ENTER, C_BodySnatch.Phase.EXIT]:
		snatch.begin(player, phase)
		var base := snatch.enter_seconds if phase == C_BodySnatch.Phase.ENTER else snatch.exit_seconds
		_check("навык ускоряет фазу %s" % phase, snatch.duration > 0.0 and snatch.duration < base)
		snatch.clear_transition()
	modifiers.clear_source(&"transfer_check")


func _check_nearby_creatures(world: World, player: E_Player, trail: MultiMeshInstance3D) -> void:
	var rig := player as Node as Node3D
	var start := rig.global_position
	var corpse := (load(BODY_SCENE) as PackedScene).instantiate() as E_Body
	var enemy := preload("res://src/entities/enemy/e_enemy_hound.tscn").instantiate() as E_Enemy
	var distant := (load(BODY_SCENE) as PackedScene).instantiate() as E_Body
	var actors: Array[Entity] = [corpse, enemy, distant]
	var offsets := [Vector3(-1.35, -0.85, 0.0), Vector3(1.72, -1.23, 0.0), Vector3(0.0, -0.85, 3.0)]
	for i in actors.size():
		var node := actors[i] as Node as Node3D
		node.position = start + (offsets[i] as Vector3)
		world.add_entity(actors[i])
	await get_tree().physics_frame
	_tick(30)
	var pulls := _thread_pulls(trail)
	_check("нити тянутся к живому существу и трупу одновременно",
		pulls.any(func(p: Vector4) -> bool: return p.x > 0.8 and p.w > 0.35)
		and pulls.any(func(p: Vector4) -> bool: return p.x < -0.8 and p.w > 0.35))
	_check("тело в трёх метрах не притягивает нити",
		not pulls.any(func(p: Vector4) -> bool: return p.z > 0.5 and p.w > 0.0))

	rig.global_position = start + Vector3(0.0, 0.0, -4.0)
	rig.reset_physics_interpolation()
	_tick(1)
	_check("после пролёта натяжение уходит плавно",
		_thread_pulls(trail).any(func(p: Vector4) -> bool: return p.w > 0.0))
	_tick(30)
	_check("вдали нити возвращаются к свободному следу",
		not _thread_pulls(trail).any(func(p: Vector4) -> bool: return p.w > 0.0))
	for actor in actors:
		world.remove_entity(actor)
	rig.global_position = start
	rig.reset_physics_interpolation()
	await get_tree().process_frame


func _thread_pulls(trail: MultiMeshInstance3D) -> Array:
	return Array((trail.material_override as ShaderMaterial).get_shader_parameter(&"attraction") as PackedVector4Array)


## Распад, отданный облику; −1 — не отдан вовсе (параметр экземпляра не выставлен).
func _decay_of(node: GeometryInstance3D) -> float:
	var value: Variant = node.get_instance_shader_parameter(&"decay")
	return float(value) if value != null else -1.0


func _exit_fx(player: Entity) -> SoulExitFx:
	for node in (player as Node).get_parent().get_children():
		if node is SoulExitFx:
			return node as SoulExitFx
	return null


## Сумма слоёв коллизий всех тел оболочки: 0 — ничто в ней ни с чем не сталкивается как цель.
func _layers_of(husk: Node) -> int:
	var total := 0
	for node in [husk] + husk.find_children("*", "CollisionObject3D", true, false):
		if node is CollisionObject3D:
			total |= (node as CollisionObject3D).collision_layer
	return total


func _decaying_meshes(husk: Node, material: ShaderMaterial) -> int:
	var count := 0
	for node in husk.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var all := mesh.mesh != null and mesh.mesh.get_surface_count() > 0
		for surface in (mesh.mesh.get_surface_count() if mesh.mesh else 0):
			var active := mesh.get_active_material(surface) as ShaderMaterial
			all = all and active != null and active.shader == material.shader
		if all:
			count += 1
	return count


## Где сейчас тело: по костям рэгдолла, без них — по корню.
func _husk_center(husk: Node3D) -> Vector3:
	var bones := husk.find_children("*", "PhysicalBone3D", true, false)
	if bones.is_empty():
		return husk.global_position
	var sum := Vector3.ZERO
	for bone in bones:
		sum += (bone as Node3D).global_position
	return sum / bones.size()


func _tick(frames: int) -> void:
	for i in frames:
		ECS.process(TICK, "gameplay")


func _spawn_body(world: World, path: String, at: Vector3) -> Entity:
	# Entity наследует Node, поэтому до Node3D — через двойной каст, как в S_BodySnatch._embody.
	var body := (load(path) as PackedScene).instantiate() as Entity
	(body as Node as Node3D).position = at
	world.add_entity(body)
	body.add_component(C_SnatchTargeted.new())
	return body


## Возвращает сейв навыков разработчика ровно таким, каким он был до прогона.
func _restore_skill_save() -> void:
	SkillManager.save = _original_skill_save
	if _had_skill_save:
		var file := FileAccess.open(SkillManager.SAVE_PATH, FileAccess.WRITE)
		if file:
			file.store_buffer(_skill_save_backup)
			file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SkillManager.SAVE_PATH))
	_check("сейв навыков разработчика возвращён на место",
		FileAccess.get_file_as_bytes(SkillManager.SAVE_PATH) == _skill_save_backup, "")
