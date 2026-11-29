class_name S_SoulCloud
extends System
## Показывает облик вне тела, передаёт ему распад и положение камеры. [[Захват тела#Облик души вне тела]]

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
		var shown := not entity.has_component(C_Embodied)
		if not shown:
			visual.hide()
			cloud.applied = 0
			continue

		var rig := entity as Node as Node3D
		var center := rig.get_global_transform_interpolated().origin
		if cloud.applied != 1:
			cloud.unfold = 0.0 if cloud.applied == 0 else 1.0
			visual.reset_at(center)
			cloud.applied = 1
		cloud.unfold = minf(cloud.unfold + delta / maxf(cloud.unfold_seconds, 0.001), 1.0)
		var vitals := UI_HudMood.read_vitals(entity)
		var decay := UI_HudMood.decay(vitals.active()) if vitals != null else 0.0
		decay = maxf(decay, 1.0 - smoothstep(0.0, 1.0, cloud.unfold))
		visual.update_visual(center, delta, decay, _camera_fade(entity, center))
		visual.show()


func _camera_fade(entity: Entity, center: Vector3) -> float:
	var camera := entity.get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var view := entity.get_component(C_ThirdPersonCamera) as C_ThirdPersonCamera
	if view == null or view.own_fade == BaseMaterial3D.DISTANCE_FADE_DISABLED:
		return 0.0
	return 1.0 - smoothstep(view.own_fade_near, view.own_fade_far, camera.global_position.distance_to(center))
