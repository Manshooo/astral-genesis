class_name S_BodySnatch
extends System
## Ведёт переход души и завершает захват на последнем физкадре. [[Захват тела#Переход души]]


func query() -> QueryBuilder:
	return q.with_all([C_PlayerInput, C_BodySnatch])


func deps() -> Dictionary[int, Array]:
	return {Runs.After: [S_Attack]}


func process(entities: Array[Entity], _components: Array, delta: float) -> void:
	for soul in entities:
		var bs := soul.get_component(C_BodySnatch) as C_BodySnatch
		var leave := bs.leave_requested
		var capture := bs.capture_requested
		bs.leave_requested = false
		bs.capture_requested = false

		# Урон текущего физкадра уже известен, а C_Dead появится только в gameplay.
		if soul.has_component(C_Dead) or worn_body_dying(soul):
			bs.clear_transition()
			continue

		if bs.phase != C_BodySnatch.Phase.IDLE:
			_tick_transition(soul, bs, delta)
			continue

		if soul.has_component(C_UIBlocked):
			continue
		if leave:
			if soul.has_component(C_Embodied):
				bs.begin(soul, C_BodySnatch.Phase.EXIT)
				_tick_transition(soul, bs, 0.0)
		elif capture:
			_try_capture(soul, bs)


func _try_capture(soul: Entity, bs: C_BodySnatch) -> void:
	# Луч не кастуем: цель под крестиком держит S_SnatchTargetDetector (Runs.Before) — один каст и один источник правды.
	var body := ECS.world.query.with_all([C_SnatchTargeted]).execute_one()
	if body == null:
		return

	# Габарит проверяем ДО броска: отказ по месту — не «не повезло», попытку тратить нечестно.
	var form := E_Body.form_of(body)
	if not _fits(soul, body, form):
		C_ScreenMessage.show_on(soul, "HUD_MSG_NO_ROOM", cmd)
		return

	var chance := C_StatModifiers.of(soul, C_StatModifiers.CAPTURE_CHANCE, bs.capture_success_chance)
	if randf() > chance:
		ECS.world.emit_event(&"body_snatch_failed", soul)
		return

	bs.begin(soul, C_BodySnatch.Phase.ENTER, body)
	bs.target_local_hit = (body.get_component(C_SnatchTargeted) as C_SnatchTargeted).local_hit
	_tick_transition(soul, bs, 0.0)


func _tick_transition(soul: Entity, bs: C_BodySnatch, delta: float) -> void:
	if bs.phase == C_BodySnatch.Phase.EXIT:
		if not soul.has_component(C_Embodied):
			bs.clear_transition()
			return
		bs.exit_offset = _exit_offset(soul)
		if bs.advance(delta):
			var rig := soul as Node as Node3D
			var destination := rig.global_position + bs.exit_offset if rig != null else Vector3.INF
			bs.clear_transition()
			O_ExpelFromBody.expel.call_deferred(soul, true, destination)
		return

	var body := bs.target
	if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion() \
			or not body.has_component(C_BodySnatchable):
		bs.clear_transition()
		return
	if not bs.advance(delta):
		return
	var reachable := _still_reachable(soul, body, bs)
	bs.clear_transition()
	if not reachable:
		return
	var form := E_Body.form_of(body)
	if not _fits(soul, body, form):
		C_ScreenMessage.show_on(soul, "HUD_MSG_NO_ROOM", cmd)
		return
	_embody(soul, body, form)
	var soul_node := soul as Node as Node3D
	AudioManager.play_event_3d(bs.capture_event, soul_node.global_position if soul_node else Vector3.ZERO)


func _still_reachable(soul: Entity, body: Entity, bs: C_BodySnatch) -> bool:
	var player := soul as E_Player
	if player == null or not bs.target_local_hit.is_finite():
		return true
	var rig := player as Node as CollisionObject3D
	var body_node := body as Node as Node3D
	var origin := player.eye_point()
	var point := body_node.to_global(bs.target_local_hit)
	var reach := C_StatModifiers.of(soul, C_StatModifiers.CAPTURE_RANGE, bs.capture_range)
	if origin.distance_squared_to(point) > pow(reach + 0.1, 2.0):
		return false
	var mask := S_SnatchTargetDetector.RAY_MASK & ~S_SnatchTargetDetector.ENEMIES_MASK
	var params := PhysicsRayQueryParameters3D.create(origin, point, mask, _exclude_bodies(rig, body_node))
	return rig.get_world_3d().direct_space_state.intersect_ray(params).is_empty()


func _exit_offset(soul: Entity) -> Vector3:
	var rig := soul as Node as CollisionObject3D
	var form := soul.get_component(C_BodyForm) as C_BodyForm
	if rig == null or form == null or form.restore_shape == null:
		return Vector3.ZERO
	var basis := rig.global_basis.orthonormalized()
	var side := basis.x
	var view := soul.get_component(C_ThirdPersonCamera) as C_ThirdPersonCamera
	if view != null:
		side = (Basis(Vector3.UP, view.yaw).x if is_finite(view.yaw) else side) * view.side
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = form.restore_shape
	params.transform.origin = rig.global_position
	params.collision_mask = rig.collision_mask & ~C_Phasing.PERMEABLE_BIT
	params.exclude = [rig.get_rid()]
	var space := rig.get_world_3d().direct_space_state
	var motion := side * 0.96 - basis.z * 0.28 + Vector3.UP * 0.24
	var available := _clear_motion(space, params, motion)
	if available.length_squared() < 0.25:
		var forward := _clear_motion(space, params, -basis.z * 0.92 + Vector3.UP * 0.22)
		if forward.length_squared() > available.length_squared():
			return forward
	return available


func _clear_motion(
		space: PhysicsDirectSpaceState3D, params: PhysicsShapeQueryParameters3D, motion: Vector3
) -> Vector3:
	params.motion = motion
	var hit := space.cast_motion(params)
	return motion * hit[0] if not hit.is_empty() else Vector3.ZERO


## Структурные правки — через cmd (правило v9); буфер применяется после process() (PER_SYSTEM), remove+add коалесцируются в один переезд архетипа.
func _embody(soul: Entity, body: Entity, form: C_BodyForm) -> void:
	# 1. Перенять ХАРАКТЕРИСТИКИ: тело отдаёт всё, что объявило (C_BodyTrait + C_Health), новая не требует правки здесь. СНАЧАЛА СНИМАЕМ ВСЁ НАДЕТОЕ: снятие по списку нового
	# оставило бы прыгающего безногого. Симметрия с O_ExpelFromBody — тем же правилом.
	for shed in E_Body.worn_by(soul):
		cmd.remove_component(soul, shed.get_script())

	for worn in E_Body.traits_of(body):
		if worn is C_BodyTrait:
			# Характеристика становится состоянием (C_BodyDecay открывает полный карман; C_BodyTrait.on_worn).
			(worn as C_BodyTrait).on_worn(soul)
		cmd.add_component(soul, worn)

	# 2. Состояние «во плоти» и ЧЬЮ плоть заняли (путь сцены переживает сохранение). Не «добавить, если нет»: при пересадке путь остался бы от прошлого тела.
	if soul.has_component(C_Embodied):
		cmd.remove_component(soul, C_Embodied)
	var embodied := C_Embodied.new()
	embodied.body_scene_path = (body as Node).scene_file_path
	cmd.add_component(soul, embodied)

	# 2.1. Облик: меш надевает O_BodyVisual, захват только просит.
	var visual := E_Body.visual_of(body)
	if visual:
		var previous := soul.get_component(C_BodyVisual) as C_BodyVisual
		if previous:
			# Пересадка тело→тело: вернуться надо к облику БФЖ, а не прошлого тела — откат переносим руками (буфер коалесцирует remove+add).
			visual.restore_mesh = previous.restore_mesh
			visual.restore_material = previous.restore_material
			visual.restore_transform = previous.restore_transform
			visual.restore_captured = previous.restore_captured
			cmd.remove_component(soul, C_BodyVisual)
		cmd.add_component(soul, visual)

	# 2.2. ФОРМА (габарит, уровень глаз) — O_BodyForm; restore_* переносим так же, как у облика.
	if form:
		var worn_form := soul.get_component(C_BodyForm) as C_BodyForm
		if worn_form:
			form.restore_shape = worn_form.restore_shape
			form.restore_eyes = worn_form.restore_eyes
			cmd.remove_component(soul, C_BodyForm)
		cmd.add_component(soul, form)

	# 3. Позиция в тело — только позиция и с поправкой E_Player.foot_offset (у тела origin — подошва, у игрока — центр коллайдера: иначе по пояс в пол). Поворот не трогаем:
	# yaw на E_Player, pitch на камере (см. PlayerPlacement.arrival_point).
	var soul_node := soul as Node as Node3D
	var body_node := body as Node as Node3D
	if soul_node and body_node:
		# Офсет по форме, которую риг НАДЕВАЕТ: компонент ещё в буфере, foot_offset() ответил бы призрачным габаритом.
		var player := soul as E_Player
		var lift := form.foot_offset() if form else Vector3.ZERO
		if lift == Vector3.ZERO and player:
			lift = player.foot_offset()
		soul_node.global_position = body_node.global_position + lift
		# Вселение — телепорт: без сброса интерполяции облик и камера проехали бы к телу за тик.
		soul_node.reset_physics_interpolation()

	# 4. Поглотить тело насовсем: помечаем в сейве сразу — комплекс из сида, без пометки возродился бы дубликатом.
	var origin := body.get_component(C_BodyOrigin) as C_BodyOrigin
	if origin:
		WorldSave.mark_body_consumed(origin.body_id)
	cmd.remove_entity(body)

	# Событие — в буфер, после правок выше (add_custom по порядку): иначе наблюдатель "body_snatched" увидел бы душу невоплощённой. Тем же вызовом — контрольная точка ПОСЛЕ применения буфера:
	# mark_body_consumed уже записал тело съеденным на диск, а вылет до смены комнаты дал бы сейв «тело поглощено, игрок призрак».
	cmd.add_custom(
		func():
			ECS.world.emit_event(&"body_snatched", soul)
			RunManager.save_progress()
	)


## Надетое тело на нуле, но смерть ещё не объявлена (см. process); бестелесной душе умирать нечем.
static func worn_body_dying(soul: Entity) -> bool:
	var health := soul.get_component(C_Health) as C_Health
	var decay := soul.get_component(C_BodyDecay) as C_BodyDecay
	return (health != null and health.current <= 0.0) or (decay != null and decay.remaining <= 0.0)


## Приподнимаем проверяемую капсулу над подошвой (см. _fits).
const _FLOOR_CLEARANCE := 0.05


## Влезает ли риг в новую форму на месте тела: пробуем ТАМ, где риг окажется, с маской ВОПЛОЩЁННОГО игрока (призрак проходит permeable, тело — нет). Исключаем себя и само тело
## (стоим вплотную, тело через кадр будет поглощено).
static func _fits(soul: Entity, body: Entity, form: C_BodyForm) -> bool:
	if form == null or form.shape == null:
		return true  # габарит не меняется — проверять нечего

	var soul_node := soul as Node as CollisionObject3D
	var body_node := body as Node as Node3D
	if soul_node == null or body_node == null:
		return true

	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = form.shape
	# Подошва тела всегда касается пола: без зазора капсула на границе давала ложное «не помещается» против пола-трисетки (тела в заспавненных комнатах стоят на y=0).
	# 5 см — на порядок больше физического допуска и меньше препятствия, которое проверка обязана ловить.
	params.transform = Transform3D(
		Basis.IDENTITY,
		body_node.global_position + form.foot_offset() + Vector3.UP * _FLOOR_CLEARANCE
	)
	params.collision_mask = soul_node.collision_mask | C_Phasing.PERMEABLE_BIT

	# Исключаем всё поддерево коллайдеров тела: кости рэгдолла на static_colliders, иначе тело не влезало бы само в себя.
	params.exclude = _exclude_bodies(soul_node, body_node)
	var space := soul_node.get_world_3d().direct_space_state
	return space.intersect_shape(params, 1).is_empty()


static func _exclude_bodies(soul_node: CollisionObject3D, body_node: Node3D) -> Array[RID]:
	var skip: Array[RID] = [soul_node.get_rid()]
	var body_collider := body_node as CollisionObject3D
	if body_collider:
		skip.append(body_collider.get_rid())
	for descendant in body_node.find_children("*", "CollisionObject3D", true, false):
		skip.append((descendant as CollisionObject3D).get_rid())
	return skip
