extends Node3D

# The one sign that a machine is about to strike: a round red glass in a wire cage, bolted to the fixed
# body above the root of the tool that hits. It is lit from the first moment of the warning until the
# blow has landed, steady the whole time, and out again within OUT_S. It throws no light on anything.
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const OUT_S := 0.12
const GLASS_LIT := Color("ff2a1f")
const GLASS_OUT := Color("3a0d0b")
const IRON := Color("26282a")
const ENERGY := 3.2
const BARS := 6

var _glass: StandardMaterial3D
var _marks: Array = []
var _heat := 0.0


static func fit(host: Node3D, at: Vector3, size := 1.0) -> Node3D:
	var lamp := new()
	host.add_child(lamp)
	lamp.name = "WarningLamp"
	lamp.position = at
	lamp.scale = Vector3.ONE * size
	return lamp


func _init() -> void:
	_glass = Palette.solid(GLASS_OUT)
	_glass.roughness = 0.18
	_glass.emission_enabled = true
	_glass.emission = GLASS_LIT
	var frame := MeshInstance3D.new()
	frame.mesh = _cage()
	frame.material_override = _iron()
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.set_meta("no_shadow", true)
	add_child(frame)
	var bulb := MeshInstance3D.new()
	bulb.name = "Glass"
	bulb.mesh = _dome()
	bulb.material_override = _glass
	bulb.position = Vector3.UP * 0.46
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulb.set_meta("no_shadow", true)
	add_child(bulb)
	_show(0.0)


static func _iron() -> StandardMaterial3D:
	var iron := Palette.solid(IRON)
	iron.metallic = 0.6
	iron.roughness = 0.5
	Palette.apply_look_pbr(iron, "rusted-salvaged-plate", 0.6, 0.48)
	return iron


static func _dome() -> ArrayMesh:
	var dome := SphereMesh.new()
	dome.radius = 0.36
	dome.height = 0.72
	dome.radial_segments = 20
	dome.rings = 10
	# Baked like the cage around it.
	var st := SurfaceTool.new()
	st.append_from(dome, 0, Transform3D.IDENTITY)
	return st.commit()


static func _cage() -> ArrayMesh:
	var st := SurfaceTool.new()
	var foot := CylinderMesh.new()
	foot.top_radius = 0.42
	foot.bottom_radius = 0.5
	foot.height = 0.22
	foot.radial_segments = 16
	st.append_from(foot, 0, Transform3D(Basis.IDENTITY, Vector3.UP * 0.11))
	var rod := CylinderMesh.new()
	rod.top_radius = 0.035
	rod.bottom_radius = 0.035
	rod.height = 0.27
	rod.radial_segments = 6
	rod.rings = 1
	for i in BARS:
		var round_it := Basis(Vector3.UP, TAU * i / BARS)
		for k in 3:
			var low := _bend(k / 3.0)
			var high := _bend((k + 1.0) / 3.0)
			var way := round_it * (high - low)
			st.append_from(rod, 0, Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())), round_it * ((low + high) * 0.5)))
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.40
	hoop.outer_radius = 0.47
	hoop.rings = 20
	hoop.ring_segments = 6
	st.append_from(hoop, 0, Transform3D(Basis.IDENTITY, Vector3.UP * 0.48))
	return st.commit()


static func _bend(f: float) -> Vector3:
	return Vector3(0.44 * cos(f * PI * 0.5), 0.24 + 0.68 * sin(f * PI * 0.5), 0.0)


# Watches one blow, from its warning to its landing. A blow that travels keeps it lit until it is over.
func watch(mark, travels := false) -> void:
	_marks.append([mark, travels])


func quiet() -> void:
	_marks.clear()


func lit() -> bool:
	return _heat > 0.0


func step(delta: float) -> void:
	_marks = _marks.filter(func(row): return is_instance_valid(row[0]) and not row[0].is_done() and (row[1] or not row[0].is_live()))
	_heat = 1.0 if not _marks.is_empty() else move_toward(_heat, 0.0, delta / OUT_S)
	_show(_heat)


func _show(heat: float) -> void:
	_glass.albedo_color = GLASS_OUT.lerp(GLASS_LIT, heat)
	_glass.emission_energy_multiplier = FlashGuard.emit(ENERGY * heat)
