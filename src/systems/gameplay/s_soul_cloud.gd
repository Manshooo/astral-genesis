class_name S_SoulCloud
extends System
## Показывает облик души и направляет её свободные нити к существам рядом. [[Захват тела#Облик души вне тела]]

const SoulVisual := preload("res://src/entities/player/soul_visual.gd")


func query() -> QueryBuilder:
	return q.with_all([C_SoulCloud])


func deps() -> Dictionary[int, Array]:
	return {Runs.After: [S_ThirdPersonCamera]}


func process(entities: Array[Entity], _components: Array, delta: float) -> void:
	for entity in entities:
		var cloud := entity.get_component(C_SoulCloud) as C_SoulCloud
		var visual := entity.get_node_or_null(cloud.root_path) as SoulVisual
		if visual == null:
			continue
		var snatch := entity.get_component(C_BodySnatch) as C_BodySnatch
		var transitioning := snatch != null and snatch.phase != C_BodySnatch.Phase.IDLE
		if entity.has_component(C_Embodied) and not transitioning:
			visual.hide()
			cloud.applied = 0
			continue

		var rig := entity as Node as Node3D
		var center := rig.get_global_transform_interpolated().origin
		if transitioning:
			visual.transfer.update_transfer(entity, snatch, center, rig.get_viewport().get_camera_3d())
			center = visual.transfer.center
			visual.set_transfer_shape(true)
			visual.update_visual(center, delta, 0.0, _camera_fade(entity, center))
			visual.show()
			continue
		visual.set_transfer_shape(false)
		if cloud.applied != 1:
			cloud.unfold = 0.0 if cloud.applied == 0 else 1.0
			visual.reset_at(center)
			cloud.applied = 1
		cloud.unfold = minf(cloud.unfold + delta / maxf(cloud.unfold_seconds, 0.001), 1.0)
		var vitals := UI_HudMood.read_vitals(entity)
		var decay := UI_HudMood.decay(vitals.active()) if vitals != null else 0.0
		decay = maxf(decay, 1.0 - smoothstep(0.0, 1.0, cloud.unfold))
		visual.update_visual(center, delta, decay, _camera_fade(entity, center))
		visual.update_attraction(center, _nearby_creatures(center), delta)
		visual.show()


func _nearby_creatures(center: Vector3) -> Dictionary[int, Vector3]:
	var nearby: Dictionary[int, Vector3] = {}
	for candidate in ECS.world.query.with_any([C_Health, C_BodySnatchable]).execute():
		if not (candidate is E_Body or candidate is E_Enemy):
			continue
		var creature := candidate as Node3D
		if creature == null or not creature.is_visible_in_tree() or creature.is_queued_for_deletion():
			continue
		var anchor := _creature_anchor(candidate as Entity, creature, center)
		if not anchor.is_finite():
			continue
		var surface := anchor.move_toward(center, 0.16)
		if center.distance_squared_to(surface) < SoulVisual.ATTRACTION_RADIUS * SoulVisual.ATTRACTION_RADIUS:
			nearby[creature.get_instance_id()] = surface
	return nearby


func _creature_anchor(entity: Entity, creature: Node3D, center: Vector3) -> Vector3:
	var ragdoll := entity.get_component(C_Ragdoll) as C_Ragdoll
	if ragdoll != null and ragdoll.elapsed >= 0.0 and is_instance_valid(ragdoll.simulator):
		var nearest: PhysicalBone3D
		var limit := SoulVisual.ATTRACTION_RADIUS + 0.25
		var best := limit * limit
		for node in ragdoll.simulator.get_children():
			var bone := node as PhysicalBone3D
			if bone == null:
				continue
			var gap := bone.global_position.distance_squared_to(center)
			if gap < best:
				best = gap
				nearest = bone
		return nearest.get_global_transform_interpolated().origin if nearest != null else Vector3.INF

	var collider := creature.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
	var local := collider.position if collider != null else Vector3.UP * 0.55
	var limit := SoulVisual.ATTRACTION_RADIUS + 0.25
	if center.distance_squared_to(creature.to_global(local)) >= limit * limit:
		return Vector3.INF
	return creature.get_global_transform_interpolated() * local


func _camera_fade(entity: Entity, center: Vector3) -> float:
	var camera := entity.get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var view := entity.get_component(C_ThirdPersonCamera) as C_ThirdPersonCamera
	if view == null or view.own_fade == BaseMaterial3D.DISTANCE_FADE_DISABLED:
		return 0.0
	return 1.0 - smoothstep(view.own_fade_near, view.own_fade_far, camera.global_position.distance_to(center))
