extends Node3D
## Мозг и его проводка в колбе биопринтера. [[Взаимодействие]]

const BOB := 0.019
const MAX_TURN := 0.11
const MAX_ROLL := 0.028
const CABLE_COUNT := 6

@export var specimen_material: ShaderMaterial
@export var cable_material: ShaderMaterial

@onready var _mount: Node3D = $"../Model/printer_mount"
@onready var _brain: MeshInstance3D = _mount.get_node("brain_specimen")
@onready var _glass: MeshInstance3D = _mount.get_node("vessel")
@onready var _light: OmniLight3D = $Glow

var _rest: Transform3D
var _time := 0.0
var _energy: float
var _leads: Array[Lead] = []


class Lead:
	var mesh: MeshInstance3D
	var tip: Node3D
	var rest_tip: Vector3
	var outward: Vector3
	var bend := Vector3.ZERO

	func _init(mount: Node3D, index: int, material: ShaderMaterial) -> void:
		mesh = mount.get_node("cable_%02d" % index)
		tip = mount.get_node("brain_specimen/electrode_%02d/Tip%02d" % [index, index])
		var feed: Node3D = mount.get_node("Feed%02d" % index)
		var glass: Node3D = mount.get_node("vessel")
		rest_tip = mesh.to_local(tip.global_position)
		var radial := mesh.to_local(feed.global_position) - mesh.to_local(glass.global_position)
		outward = Vector3(radial.x, 0, radial.z).normalized()
		mesh.material_override = material
		mesh.extra_cull_margin = 0.1
		mesh.set_instance_shader_parameter(&"rest_height", rest_tip.y)

	func follow(delta: float) -> void:
		var end := mesh.to_local(tip.global_position)
		var shift := end - rest_tip
		# На растяжении дуга распрямляется. Только середина запаздывает за электродом.
		var slack := rest_tip.length() - end.length()
		var target := outward * slack * 0.85 - Vector3(shift.x, 0, shift.z) * 0.27
		bend = bend.lerp(target, 1.0 - exp(-4.2 * delta))
		mesh.set_instance_shader_parameter(&"tip_offset", shift)
		mesh.set_instance_shader_parameter(&"bend", bend)


func _ready() -> void:
	_rest = _brain.transform
	_brain.material_override = specimen_material
	_brain.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_energy = _light.light_energy
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var size := _glass.get_aabb().size
	_glass.set_instance_shader_parameter(&"liquid_depth", minf(size.x, size.z))
	for i in range(1, CABLE_COUNT + 1):
		_leads.append(Lead.new(_mount, i, cable_material))


func _process(delta: float) -> void:
	_time += delta
	var phase := TAU * _time / 7.4
	var drift := Vector3(0.008 * sin(phase * 0.7), BOB * sin(phase), 0.005 * sin(phase * 1.3))
	var turn := MAX_TURN * sin(phase * 0.52)
	var roll := MAX_ROLL * sin(phase * 0.81)
	var rotation_offset := Basis(Vector3.UP, turn) * Basis(Vector3.BACK, roll)
	_brain.transform = Transform3D(rotation_offset * _rest.basis, _rest.origin + drift)
	for lead in _leads:
		lead.follow(delta)
	var glow := 1.0 + 0.065 * sin(phase * 1.73) + 0.025 * sin(phase * 2.41)
	_glass.set_instance_shader_parameter(&"glow", glow)
	_light.light_energy = _energy * glow
