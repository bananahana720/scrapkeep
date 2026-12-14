extends Node3D

const BossModel := preload("res://src/boss/boss_model.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

var _winches: Array[MeshInstance3D] = []
var _mounts: Array[Vector3] = []
var _jacks: Array[MeshInstance3D] = []
var _pivots: Array[Node3D] = []
var _coils: Array[StandardMaterial3D] = []
var _cover: MeshInstance3D
var _drop := 0.0
var _fold := 0.0


func build(cached: Callable, pivots: Array, rig: Node3D) -> void:
	name = "CraneDrive"
	var steel := Palette.solid(Color.WHITE)
	steel.vertex_color_use_as_albedo = true
	steel.vertex_color_is_srgb = true
	steel.metallic = 0.44
	steel.roughness = 0.52
	# The casting already has face UVs for the metal and its wear.
	steel.uv1_triplanar = false
	steel.uv2_triplanar = false
	_cover = _piece(self, "WindingHouse", cached.call("winding_house", _house), steel)
	_cover.position.z = -1.1
	_piece(_cover, "Grille", cached.call("winding_grille", _grille), Palette.solid(Palette.AMBER, 0.9, false))
	for i in pivots.size():
		var rotor := _piece(self, "Winch%d" % i, cached.call("crane_winch", _winch), steel)
		rotor.position = pivots[i] - position + Vector3.UP * 1.55
		rotor.rotation.z = -signf(rotor.position.x) * PI * 0.5
		var coil := Palette.solid(Palette.AMBER, 0.16, false)
		_piece(rotor, "Coil", cached.call("winch_coil", _coil), coil)
		_winches.append(rotor)
		_mounts.append(rotor.position)
		_coils.append(coil)
		_jacks.append(_piece(self, "Jack%d" % i, cached.call("crane_jack", _jack), steel))
		_pivots.append(rig.find_child("CranePivot" + ["Port", "Starboard"][i], true, false))
		_seat(i, rotor.position)


func axle(i: int) -> Vector3:
	return _winches[i].global_position


# The hydraulic yoke raises the bearing, not the magnet or its committed sweep.
func _seat(i: int, at: Vector3) -> void:
	_winches[i].position = at
	if _pivots[i] != null:
		_pivots[i].position = position + at
	var jack := _jacks[i]
	jack.visible = at.y > 0.85
	if jack.visible:
		jack.position = Vector3(at.x * 0.88, -0.1, at.z)
		jack.scale.y = (at.y + 0.10) / 4.0


func casings() -> Array:
	var boxes := []
	for shell in get_children():
		boxes.append([shell, shell.get_aabb(), [shell] + shell.get_children()])
	return boxes


func stow(spread: float) -> void:
	# Opening the cockpit moves the shields alone. Leave the loaded jacks on
	# their bearings until the Furnace actually starts folding the crane away.
	if _fold == spread:
		return
	# Pull the axles inboard before lowering them into the bay between the wheels.
	_fold = spread
	for i in _winches.size():
		var seat := _mounts[i]
		seat.x *= 1.0 - 0.5 * smoothstep(0.0, 0.50, spread)
		seat.y = lerpf(seat.y, -position.y * 0.5, smoothstep(0.20, 1.0, spread))
		_seat(i, seat)
		_winches[i].visible = spread < 1.0
	_lower_cover()


func expose_core(open: bool, calm: bool, delta: float) -> void:
	# A stagger drops the central casting away from the reactor without detaching the winches.
	var target := 1.0 if open else 0.0
	if _drop == target:
		return
	_drop = target if calm else move_toward(_drop, target, delta / (0.16 if open else 0.32))
	_lower_cover()


func _lower_cover() -> void:
	var recess := maxf(_fold, smoothstep(0.0, 1.0, _drop))
	_cover.position.y = -8.35 * recess
	_cover.visible = recess < 1.0


func covers_core() -> bool:
	return visible and _fold == 0.0 and _drop == 0.0


func wind(i: int, hazard, calm: bool, bowed: float, buckle: float) -> void:
	var winding := 0.0
	var angle := 0.0
	if is_instance_valid(hazard):
		var charge: float = hazard.warn_fraction()
		var age: float = hazard.age - hazard.warn_seconds
		winding = smoothstep(0.05, 0.70, charge) * (1.0 - smoothstep(-0.02, 0.27, age))
		# Wind tight, hold the teeth, then pay the cable back out across the sweep.
		angle = 2.0 * smoothstep(0.04, 0.57, charge) - 2.0 * smoothstep(-0.19, hazard.live_seconds, age)
	var side := signf(_winches[i].position.x)
	# The high side of the banking hull takes up the load. When the chassis
	# kneels for the opening, the ram has to extend to hold the cable taut.
	var lift := lerpf(-0.78, 1.65, bowed) * winding if not calm else 0.0
	var at := _mounts[i] + Vector3.UP * lerpf(lift, -2.12, buckle)
	if _winches[i].position != at:
		_seat(i, at)
	var mount := Basis(Vector3.FORWARD, side * PI * 0.5)
	_winches[i].basis = mount if calm else mount * Basis(Vector3.UP, angle)
	var energy := FlashGuard.spike(0.16, 0.16 + 1.9 * winding)
	if not is_equal_approx(_coils[i].emission_energy_multiplier, energy):
		_coils[i].emission_energy_multiplier = energy


static func _piece(parent: Node3D, label: String, shape: ArrayMesh, surface: StandardMaterial3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = shape
	part.material_override = surface
	if surface.emission_enabled:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


static func _jack(st: SurfaceTool) -> void:
	# A cast saddle straddles two exposed hydraulic rams under the drum.
	BossModel.turn_profile(st, Vector3.ZERO, Vector2(1.0, 1.48), 8, [
		[-0.12, 1.16, Palette.CHARCOAL], [0.27, 1.15, Palette.COPPER], [0.44, 1.14, Palette.AMBER],
		[0.55, 0.94, Palette.CABLE], [1.42, 0.93, Palette.VERDIGRIS], [1.62, 1.02, Palette.BRASS],
		[1.81, 1.02, Palette.COPPER], [1.85, 0.0, Palette.CHARCOAL]])
	for side in [-1.0, 1.0]:
		BossModel.turn_profile(st, Vector3(0.0, 0.0, 0.89 * side), Vector2.ONE, 8, [
			[1.8, 0.52, Palette.COPPER], [1.99, 0.52, Palette.CHARCOAL], [2.02, 0.34, Palette.BRASS],
			[3.05, 0.34, Palette.STEEL], [3.08, 0.53, Palette.CABLE], [3.43, 0.56, Palette.RUST]])
	BossModel.turn_profile(st, Vector3.ZERO, Vector2(1.0, 1.6), 8, [
		[3.18, 0.0, Palette.CABLE], [3.18, 0.92, Palette.CHARCOAL], [3.26, 0.97, Palette.AMBER],
		[3.92, 0.94, Palette.VERDIGRIS], [4.10, 0.74, Palette.COPPER], [4.10, 0.0, Palette.STEEL]])


static func _house(st: SurfaceTool) -> void:
	# A flared casting above the furnace throat, with a deep brow over the hot grating.
	BossModel.turn_profile(st, Vector3.ZERO, Vector2(1.0, 1.18), 8, [
		[-0.25, 2.68, Palette.CHARCOAL], [0.35, 2.68, Palette.COPPER], [0.56, 2.55, Palette.STEEL],
		[1.65, 2.22, Palette.VERDIGRIS], [1.75, 2.22, Palette.AMBER], [1.87, 2.28, Palette.CABLE],
		[2.27, 2.28, Palette.COPPER], [2.35, 1.71, Palette.CHARCOAL]])
	BossModel.turn_profile(st, Vector3.UP * 2.0, Vector2(1.12, 1.25), 8, [
		[0.32, 1.84, Palette.CHARCOAL], [0.47, 1.80, Palette.STEEL],
		[2.15, 1.52, Palette.VERDIGRIS], [2.45, 1.86, Palette.CHARCOAL], [2.61, 1.88, Palette.AMBER],
		[2.68, 1.51, Palette.RUST], [3.57, 1.51, Palette.CHARCOAL], [3.63, 2.34, Palette.CHARCOAL],
		[3.85, 2.35, Palette.COPPER], [4.67, 2.02, Palette.VERDIGRIS], [4.81, 1.91, Palette.STEEL],
		[4.81, 1.55, Palette.CHARCOAL], [5.17, 1.48, Palette.CHARCOAL], [5.34, 1.45, Palette.BRASS],
		[5.34, 1.14, Palette.STEEL], [5.02, 1.12, Palette.RUST], [5.02, 0.0, Palette.CHARCOAL]])
	for side in [-1.0, 1.0]:
		var stack := Vector3(1.12 * side, 2.0, 1.61)
		BossModel.turn_profile(st, stack, Vector2.ONE, 8, [
			[3.76, 0.50, Palette.CHARCOAL], [4.95, 0.42, Palette.RUST], [5.43, 0.38, Palette.CABLE],
			[5.55, 0.51, Palette.COPPER], [5.92, 0.51, Palette.VERDIGRIS], [6.05, 0.55, Palette.BRASS],
			[6.05, 0.36, Palette.STEEL], [5.65, 0.36, Palette.CHARCOAL], [5.65, 0.0, Palette.CABLE]])
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		var pin := Vector3(cos(a) * 1.12, 0.0, sin(a) * 1.25) * 1.68 + Vector3.UP * 2.0
		BossModel.turn_profile(st, pin, Vector2.ONE, 6, [[2.57, 0.16, Palette.COPPER], [3.70, 0.16, Palette.STEEL]])


static func _grille(st: SurfaceTool) -> void:
	for y in [2.78, 3.10, 3.42]:
		BossModel.turn_profile(st, Vector3.UP * 2.0, Vector2(1.12, 1.25), 8, [[y - 0.09, 1.56, Color.WHITE], [y + 0.09, 1.56, Color.WHITE]])


static func _winch(st: SurfaceTool) -> void:
	BossModel.turn_profile(st, Vector3.ZERO, Vector2.ONE, 20, [
		[-0.91, 0.0, Palette.CHARCOAL], [-0.91, 1.76, Palette.VERDIGRIS], [-0.72, 2.06, Palette.COPPER],
		[-0.48, 2.10, Palette.STEEL], [-0.38, 1.86, Palette.CHARCOAL], [0.24, 1.86, Palette.CABLE],
		[0.36, 2.13, Palette.CHARCOAL], [0.65, 2.13, Palette.VERDIGRIS], [0.77, 2.03, Palette.STEEL],
		[0.77, 1.70, Palette.COPPER], [0.59, 1.58, Palette.RUST], [0.59, 0.86, Palette.CHARCOAL],
		[0.91, 0.75, Palette.STEEL], [0.98, 0.64, Palette.COPPER], [0.98, 0.0, Palette.VERDIGRIS]])
	for k in 12:
		var a := TAU * k / 12.0
		var ray := Vector3(cos(a), 0.0, sin(a))
		var lug := Vector2.ONE * (1.0 if k % 3 == 0 else 0.68)
		BossModel.turn_profile(st, ray * 1.90, lug, 6, [
			[0.24, 0.39, Palette.CHARCOAL], [0.75, 0.38, Palette.VERDIGRIS], [0.91, 0.30, Palette.BRASS],
			[0.91, 0.15, Palette.COPPER], [0.99, 0.15, Palette.CHARCOAL], [0.99, 0.0, Palette.STEEL]])


static func _coil(st: SurfaceTool) -> void:
	BossModel.turn_profile(st, Vector3.ZERO, Vector2.ONE, 28, [[0.62, 1.47, Color.WHITE], [0.62, 1.08, Color.WHITE]])
