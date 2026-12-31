extends Node3D

const LoosePaint := preload("res://src/core/loose_paint.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const RISE := 5.0
const LATCH_TIME := 0.85
const VENT_TIME := 0.32
const DROP_TIME := 0.36
const BREAK_HOLD := 0.48
const RECOVER := 0.76
const PANES := 18

var spread := 0.0
var _travel := 0.0
var _base := 0.0
var _glass: MeshInstance3D
var _crown: MeshInstance3D
var _crack: MeshInstance3D
var _jets: MeshInstance3D
var _panes: MultiMeshInstance3D
var _fall := RECOVER
var _burst := 0.0
var _open := false
var _guarded := false


func build(seat: Vector3, cached: Callable) -> void:
	name = "CockpitLift"
	position = seat
	_base = seat.y
	visible = false
	var steel := Palette.solid(Color.WHITE)
	steel.vertex_color_use_as_albedo = true
	steel.vertex_color_is_srgb = true
	steel.uv1_triplanar = false
	steel.uv2_triplanar = false
	steel.metallic = 0.45
	steel.roughness = 0.46
	_piece("Piston", cached.call("cockpit_piston", _piston), steel)
	_crown = _piece("Crown", cached.call("cockpit_crown", _lid), steel)
	_guarded = FlashGuard.on
	var hot := Palette.solid(Color.WHITE, FlashGuard.spike(0.55, 1.24), false)
	hot.emission = Palette.ANCIENT
	hot.vertex_color_use_as_albedo = true
	hot.vertex_color_is_srgb = true
	LoosePaint.own(hot)
	_glass = _piece("PressureGlass", cached.call("cockpit_glass", _lens), hot)
	_crack = _piece("Split", cached.call("cockpit_split", _split), Palette.unshaded(Palette.CHARCOAL))
	_jets = _piece("ReliefJets", cached.call("cockpit_jets", _vents), Palette.unshaded(Palette.LEDGER_CREAM))
	_jets.visible = false
	_panes = MultiMeshInstance3D.new()
	_panes.name = "BrokenGlass"
	_panes.visible = false
	_panes.top_level = true
	_panes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_panes.material_override = hot
	_panes.multimesh = MultiMesh.new()
	_panes.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_panes.multimesh.mesh = cached.call("cockpit_pane", _pane)
	_panes.multimesh.instance_count = PANES
	add_child(_panes)


func _piece(label: String, shape: ArrayMesh, mat: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = label
	piece.mesh = shape
	piece.material_override = mat
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	return piece


func step(open: bool, cracked: bool, seconds: float, calm: bool, delta: float) -> void:
	if _fall < RECOVER:
		_fall = RECOVER if calm else minf(RECOVER, _fall + delta)
	if not open and not visible:
		return
	if _guarded != FlashGuard.on:
		_guarded = FlashGuard.on
		_glass.material_override.emission_energy_multiplier = FlashGuard.spike(0.55, 1.24)
	if open != _open or (open and cracked != _crack.visible):
		_burst = VENT_TIME if open and not calm and not FlashGuard.on else 0.0
		_open = open
		_glass.visible = open
		_crack.visible = open and cracked
	if _travel != float(open):
		_travel = move_toward(_travel, float(open), delta / (0.23 if open else DROP_TIME)) if not calm else float(open)
		spread = smoothstep(0.0, 1.0, _travel)
		position.y = _base + RISE * spread
	visible = open or _travel > 0.0 or _fall < RECOVER
	# The jaws squeeze the aperture shut before the real contact window runs out.
	var aperture := smoothstep(0.0, LATCH_TIME, seconds) if open else 0.0
	var jaw := lerpf(-1.92, 0.0, aperture)
	if not is_equal_approx(_crown.position.y, jaw):
		_crown.position.y = jaw
		_glass.scale.y = 0.19 + 0.81 * aperture
		_glass.position.y = jaw * 0.5
		_crack.transform = _glass.transform
	_burst = maxf(_burst - delta, 0.0) if not calm and not FlashGuard.on else 0.0
	_jets.visible = _burst > 0.0
	if _jets.visible:
		var t := 1.0 - _burst / VENT_TIME
		var reach := lerpf(0.48, 1.0, smoothstep(0.0, 0.80, t))
		_jets.scale = Vector3(reach, 1.0 - smoothstep(0.26, 1.0, t), reach)
	if _panes.visible:
		_panes.visible = not calm and _fall < DROP_TIME and visible
		if _panes.visible:
			_scatter(_fall)


func shatter() -> void:
	if not _open:
		return
	# The pieces leave the jaws in world space, even as the lift recoils.
	_panes.global_position = aim_point()
	_fall = 0.0
	_panes.visible = true


func recoil() -> float:
	# The sheared lift hits the stop, sticks there, then releases the load.
	return smoothstep(0.0, 0.075, _fall) * (1.0 - smoothstep(BREAK_HOLD, RECOVER, _fall))


func _scatter(t: float) -> void:
	var fraction := 1.0 - smoothstep(0.15, DROP_TIME, t)
	for i in PANES:
		var a := TAU * float(i) / PANES
		var at := Vector3(cos(a), 0.0, sin(a)) * (1.42 + (10.0 + 2.25 * (i % 5)) * t)
		at.y = (i % 3 - 1) * 0.64 + (3.5 + 2.1 * (i % 4) - 22.0 * t) * t
		var tumble := Basis(Vector3.UP, -a) * Basis(Vector3.FORWARD, (9.0 if i % 2 else -13.0) * t)
		_panes.multimesh.set_instance_transform(i, Transform3D(tumble.scaled(Vector3.ONE * fraction), at))


func aim_point() -> Vector3:
	return _glass.global_position


func casing() -> Array:
	return [self, AABB(Vector3(-2.45, -6.32, -2.45), Vector3(4.9, 8.08, 4.9)), [get_node("Piston"), _crown, _glass, _crack, _jets]]


static func _piston(st: SurfaceTool) -> void:
	BossModel.turn_profile(st, Vector3.ZERO, Vector2.ONE, 16, [
		[-6.32, 2.42, Palette.CHARCOAL], [-5.91, 2.42, Palette.RUST], [-5.77, 2.34, Palette.BRASS],
		[-5.41, 2.05, Palette.COPPER], [-4.98, 2.02, Palette.VERDIGRIS], [-4.88, 1.96, Palette.STEEL],
		[-4.72, 1.54, Palette.CHARCOAL], [-4.15, 1.54, Palette.VERDIGRIS], [-3.88, 1.38, Palette.COPPER],
		[-3.76, 1.38, Palette.BRASS], [-3.74, 1.16, Palette.CABLE], [-2.30, 1.16, Palette.STEEL],
		[-2.27, 1.49, Palette.CABLE], [-2.0, 1.49, Palette.RUST], [-1.76, 1.99, Palette.VERDIGRIS],
		[-1.55, 1.99, Palette.BRASS], [-1.37, 1.88, Palette.CHARCOAL], [-1.23, 1.80, Palette.COPPER],
		[-1.12, 1.80, Palette.LEDGER], [-1.12, 0.0, Palette.CHARCOAL]])
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var ray := Vector3(cos(a), 0.0, sin(a))
		BossModel.turn_profile(st, ray * 1.62, Vector2.ONE, 6, [
			[-4.52, 0.20, Palette.CABLE], [-2.2, 0.18, Palette.COPPER], [-1.68, 0.24, Palette.STEEL]])


static func _lid(st: SurfaceTool) -> void:
	BossModel.turn_profile(st, Vector3.ZERO, Vector2.ONE, 16, [
		[1.10, 0.0, Palette.CABLE], [1.10, 1.84, Palette.CHARCOAL], [1.22, 1.99, Palette.BRASS],
		[1.40, 2.01, Palette.COPPER], [1.56, 1.82, Palette.VERDIGRIS], [1.59, 1.60, Palette.STEEL],
		[1.59, 1.12, Palette.CABLE], [1.74, 0.99, Palette.BRASS], [1.74, 0.0, Palette.CHARCOAL]])
	for i in 8:
		var a := TAU * float(i) / 8.0
		BossModel.turn_profile(st, Vector3(cos(a), 0.0, sin(a)) * 1.48, Vector2.ONE, 6, [
			[1.54, 0.21, Palette.CHARCOAL], [1.75, 0.18, Palette.STEEL], [1.75, 0.0, Palette.BRASS]])


static func _lens(st: SurfaceTool) -> void:
	BossModel.turn_profile(st, Vector3.ZERO, Vector2.ONE, 16, [
		[-1.16, 1.36, Palette.CHARCOAL], [-1.02, 1.56, Color("23725e")], [-0.87, 1.64, Color("3aad75")],
		[-0.76, 1.64, Palette.ANCIENT], [-0.70, 1.60, Color("488551")], [-0.27, 1.65, Color("76d54b")],
		[0.42, 1.66, Palette.ANCIENT], [0.68, 1.62, Color("d5ff9d")], [0.80, 1.62, Color("509455")],
		[0.93, 1.59, Palette.ANCIENT], [1.16, 1.4, Color("43885e")]])


static func _pane(st: SurfaceTool) -> void:
	BossModel.turn_profile(st, Vector3.ZERO, Vector2(0.64, 1.0), 4, [
		[-0.72, 0.0, Palette.CHARCOAL], [-0.18, 0.40, Color("3aad75")],
		[0.12, 0.32, Palette.ANCIENT], [0.53, 0.0, Color("d5ff9d")]])


static func _split(st: SurfaceTool) -> void:
	for i in 5:
		var a := TAU * float(i) / 5.0
		var side := Vector3(-sin(a), 0.0, cos(a)) * (1.0 if i % 2 else -1.0)
		var p := Vector3(cos(a), 0.0, sin(a)) * 1.68 + Vector3.UP * (0.18 * (i % 3 - 1))
		_fissure(st, side, 0.18, [p - side * 0.38 - Vector3.UP * 1.2, p + side * 0.07 - Vector3.UP * 0.53,
			p - side * 0.06 - Vector3.UP * 0.32, p + side * 0.16, p - side * 0.18 + Vector3.UP * 0.14,
			p + side * 0.29 + Vector3.UP * 0.71, p + side * 0.18 + Vector3.UP * 1.24])
		_fissure(st, side, 0.10, [p + side * 0.22, p + side * 0.46 + Vector3.UP * 0.31, p + side * 0.79 + Vector3.UP * 0.46])


static func _fissure(st: SurfaceTool, side: Vector3, width: float, points: Array) -> void:
	for i in range(1, points.size()):
		var p: Vector3 = points[i - 1]
		var q: Vector3 = points[i]
		for v in [p, q, q + side * width, q + side * width, p + side * width, p]:
			st.set_uv(Vector2(v.dot(side), v.y))
			st.add_vertex(v)


static func _vents(st: SurfaceTool) -> void:
	for i in 17:
		var a := TAU * float(i) / 17.0
		var ray := Vector3(cos(a), 0.0, sin(a))
		var base := ray * 1.85
		var tip := ray * (3.6 + 0.47 * (i % 5)) + Vector3.UP * (1.2 + 0.86 * (i % 3))
		for edge in [ray.cross(Vector3.UP), Vector3.UP]:
			for v in [base - edge * 0.11, tip, base + edge * 0.11]:
				st.set_uv(Vector2(v.x, v.y))
				st.add_vertex(v)
