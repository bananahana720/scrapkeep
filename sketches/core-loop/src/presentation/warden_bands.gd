extends Node3D

# What a beaten Warden leaves on the ball: a heavy iron band in two halves, one for each Warden of this run. The halves fly
# in from him, stand open beside the ball and slam shut round it. They stay, stand level with the pilot and leave the view of
# the pilot, the arms and the ground free. Only a picture: nothing here is solid or knows the ball's speed.

signal shut

const Paint := preload("res://src/core/craft_prop_meshes.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const IRON := Color(0.36, 0.38, 0.42)
const STEEL := Color(0.78, 0.76, 0.70)
# Where the bands lie along the ball, the nearest to the camera first; from the fourth on a second plate lies on the first.
const ROWS: Array[float] = [0.40, 0.12, -0.16]
const WIDE_M := 0.25
const THICK_M := 0.13
const ROUND_M := 1.04
# Each half reaches from so far off the top to so far off the bottom, in degrees: the arms' roots and the ground stay free.
const FROM_DEG := 24.0
const TO_DEG := 128.0
const PLATES := 5
const GAP := 0.90
const RIVET_M := 0.05
const FLIES_S := 0.5
const SHUTS_S := 0.09
const OPEN_M := 0.75
const ARC_M := 3.0
# A half is drawn larger while it is far off, so that it is seen to come.
const FAR_SIZE := 2.2

var worn := 0
# So far is the last band: 1 when it is shut.
var _clock := INF
var _from := Vector3.ZERO
var _halves: Array[Node3D] = []


func _init() -> void:
	name = "WardenBands"


# As many bands as this. With `from`, the place he fell, in the world, the last one flies in and tells when it is shut.
func wear(count: int, from := Vector3.INF) -> void:
	if count == worn:
		return
	for half in _halves.slice(count * 2):
		half.queue_free()
	_halves = _halves.slice(0, count * 2)
	for i in range(_halves.size() / 2, count):
		for side: float in [-1.0, 1.0]:
			_halves.append(_half(i, side))
	worn = count
	_clock = 0.0 if from.is_finite() else INF
	_from = from
	_stand()


func closing() -> bool:
	return _clock < FLIES_S + SHUTS_S


func step(delta: float) -> void:
	if not closing():
		return
	_clock += delta
	_stand()
	if not closing():
		shut.emit()


func _stand() -> void:
	for i in _halves.size():
		var half := _halves[i]
		var side := -1.0 if i % 2 == 0 else 1.0
		half.transform = Transform3D.IDENTITY
		if i < _halves.size() - 2 or not closing():
			continue
		var beside := Vector3.RIGHT * side * OPEN_M
		if _clock < FLIES_S:
			var t := _clock / FLIES_S
			var far := to_local(_from) if is_inside_tree() else Vector3.FORWARD * 10.0
			half.position = far.lerp(beside, t * t) + Vector3.UP * ARC_M * 4.0 * t * (1.0 - t) * (1.0 - t)
			half.basis = Basis(Vector3.BACK, side * (1.0 - t) * TAU).scaled(Vector3.ONE * lerpf(FAR_SIZE, 1.0, t))
		else:
			var s := (_clock - FLIES_S) / SHUTS_S
			half.position = beside * (1.0 - s * s)


func _half(band: int, side: float) -> Node3D:
	var view := MeshInstance3D.new()
	view.name = "Band%d%s" % [band + 1, "L" if side < 0.0 else "R"]
	view.mesh = _plates(ROWS[band % ROWS.size()], ROUND_M + (THICK_M + 0.01) * (band / ROWS.size()), side)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(view)
	InkOutline.apply(view, "pilot")
	return view


# Flat plates bent round the ball, with bare steel at both rims and a rivet on each.
static func _plates(along: float, radius: float, side: float) -> ArrayMesh:
	var iron := SurfaceTool.new()
	var steel := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plate := BoxMesh.new()
	var rim := BoxMesh.new()
	var rivet := CylinderMesh.new()
	rivet.top_radius = RIVET_M * 0.7
	rivet.bottom_radius = RIVET_M
	rivet.height = RIVET_M
	rivet.radial_segments = 6
	rivet.rings = 0
	# Off the ball's middle it is narrower.
	var reach := sqrt(maxf(0.0, radius * radius - along * along * 0.8))
	var turn := deg_to_rad(TO_DEG - FROM_DEG) / PLATES
	plate.size = Vector3(2.0 * reach * tan(turn * 0.5) * GAP, THICK_M, WIDE_M)
	rim.size = Vector3(plate.size.x * 0.96, THICK_M * 0.5, WIDE_M * 0.16)
	for i in PLATES:
		var angle := deg_to_rad(FROM_DEG) + turn * (i + 0.5)
		var out := Vector3(sin(angle) * side, cos(angle), 0.0)
		var pose := Basis(Vector3(out.y, -out.x, 0.0), out, Vector3.BACK)
		var at := out * (reach + THICK_M * 0.5) + Vector3.BACK * along
		iron.append_from(plate, 0, Transform3D(pose, at))
		for edge: float in [-1.0, 1.0]:
			steel.append_from(rim, 0, Transform3D(pose, at + out * THICK_M * 0.42 + Vector3.BACK * edge * WIDE_M * 0.43))
			steel.append_from(rivet, 0, Transform3D(pose, at + pose.x * edge * plate.size.x * 0.32 + out * THICK_M * 0.55))
	iron.set_material(Paint.weathered_material(IRON, 0.62, 0.45))
	steel.set_material(Paint.weathered_material(STEEL, 0.42, 0.5))
	return steel.commit(iron.commit())
