extends Node3D

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

var _winches: Array[MeshInstance3D] = []
var _mounts: Array[Vector3] = []
var _coils: Array[StandardMaterial3D] = []
var _cover: MeshInstance3D
var _drop := 0.0
var _fold := 0.0


func build(cached: Callable, pivots: Array) -> void:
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
		rotor.position = pivots[i] - position
		rotor.rotation.z = -signf(rotor.position.x) * PI * 0.5
		var coil := Palette.solid(Palette.AMBER, 0.16, false)
		_piece(rotor, "Coil", cached.call("winch_coil", _coil), coil)
		_winches.append(rotor)
		_mounts.append(rotor.position)
		_coils.append(coil)


func casings() -> Array:
	var boxes := []
	for shell in get_children():
		boxes.append([shell, shell.get_aabb(), [shell] + shell.get_children()])
	return boxes


func stow(spread: float) -> void:
	# Pull the axles inboard before lowering them into the bay between the wheels.
	_fold = spread
	for i in _winches.size():
		var seat := _mounts[i]
		seat.x *= 1.0 - 0.5 * smoothstep(0.0, 0.50, spread)
		seat.y = lerpf(seat.y, -position.y * 0.5, smoothstep(0.20, 1.0, spread))
		_winches[i].position = seat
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
	_cover.position.y = -6.1 * recess
	_cover.visible = recess < 1.0


func covers_core() -> bool:
	return visible and _fold == 0.0 and _drop == 0.0


func wind(i: int, hazard, calm: bool) -> void:
	var winding := 0.0
	var angle := 0.0
	if is_instance_valid(hazard):
		var charge: float = hazard.warn_fraction()
		var age: float = hazard.age - hazard.warn_seconds
		winding = smoothstep(0.05, 0.70, charge) * (1.0 - smoothstep(-0.02, 0.27, age))
		# Wind tight, hold the teeth, then pay the cable back out across the sweep.
		angle = 2.0 * smoothstep(0.04, 0.57, charge) - 2.0 * smoothstep(-0.19, hazard.live_seconds, age)
	var side := signf(_winches[i].position.x)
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


static func _house(st: SurfaceTool) -> void:
	# A flared casting above the furnace throat, with a deep brow over the hot grating.
	_turn(st, Vector3.ZERO, Vector2(1.0, 1.22), 8, [
		[-0.25, 1.85, Palette.CHARCOAL], [0.28, 1.97, Palette.COPPER], [0.47, 1.80, Palette.STEEL],
		[2.15, 1.52, Palette.VERDIGRIS], [2.45, 1.86, Palette.CHARCOAL], [2.61, 1.88, Palette.AMBER],
		[2.68, 1.51, Palette.RUST], [3.57, 1.51, Palette.CHARCOAL], [3.63, 2.34, Palette.CHARCOAL],
		[3.85, 2.35, Palette.COPPER], [4.67, 2.02, Palette.VERDIGRIS], [4.81, 1.91, Palette.STEEL],
		[4.81, 1.55, Palette.CHARCOAL], [5.17, 1.48, Palette.CHARCOAL], [5.34, 1.45, Palette.BRASS],
		[5.34, 1.14, Palette.STEEL], [5.02, 1.12, Palette.RUST], [5.02, 0.0, Palette.CHARCOAL]])
	for side in [-1.0, 1.0]:
		var stack := Vector3(0.95 * side, 0.0, 1.61)
		_turn(st, stack, Vector2.ONE, 8, [
			[3.76, 0.50, Palette.CHARCOAL], [4.95, 0.42, Palette.RUST], [5.43, 0.38, Palette.CABLE],
			[5.55, 0.51, Palette.COPPER], [5.92, 0.51, Palette.VERDIGRIS], [6.05, 0.55, Palette.BRASS],
			[6.05, 0.36, Palette.STEEL], [5.65, 0.36, Palette.CHARCOAL], [5.65, 0.0, Palette.CABLE]])
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		var pin := Vector3(cos(a), 0.0, sin(a) * 1.22) * 1.68
		_turn(st, pin, Vector2.ONE, 6, [[2.57, 0.16, Palette.COPPER], [3.70, 0.16, Palette.STEEL]])


static func _grille(st: SurfaceTool) -> void:
	for y in [2.78, 3.10, 3.42]:
		_turn(st, Vector3.ZERO, Vector2(1.0, 1.22), 8, [[y - 0.09, 1.56, Color.WHITE], [y + 0.09, 1.56, Color.WHITE]])


static func _winch(st: SurfaceTool) -> void:
	_turn(st, Vector3.ZERO, Vector2.ONE, 20, [
		[-0.91, 0.0, Palette.CHARCOAL], [-0.91, 1.76, Palette.VERDIGRIS], [-0.72, 2.06, Palette.COPPER],
		[-0.48, 2.10, Palette.STEEL], [-0.38, 1.86, Palette.CHARCOAL], [0.24, 1.86, Palette.CABLE],
		[0.36, 2.13, Palette.CHARCOAL], [0.65, 2.13, Palette.VERDIGRIS], [0.77, 2.03, Palette.STEEL],
		[0.77, 1.70, Palette.COPPER], [0.59, 1.58, Palette.RUST], [0.59, 0.86, Palette.CHARCOAL],
		[0.91, 0.75, Palette.STEEL], [0.98, 0.64, Palette.COPPER], [0.98, 0.0, Palette.VERDIGRIS]])
	for k in 12:
		var a := TAU * k / 12.0
		var ray := Vector3(cos(a), 0.0, sin(a))
		var lug := Vector2.ONE * (1.0 if k % 3 == 0 else 0.68)
		_turn(st, ray * 1.90, lug, 6, [
			[0.24, 0.39, Palette.CHARCOAL], [0.75, 0.38, Palette.VERDIGRIS], [0.91, 0.30, Palette.BRASS],
			[0.91, 0.15, Palette.COPPER], [0.99, 0.15, Palette.CHARCOAL], [0.99, 0.0, Palette.STEEL]])


static func _coil(st: SurfaceTool) -> void:
	_turn(st, Vector3.ZERO, Vector2.ONE, 28, [[0.62, 1.47, Color.WHITE], [0.62, 1.08, Color.WHITE]])


# Turn a stepped profile about the axle. Each row specifies height, radius and the finish of the incoming band.
static func _turn(st: SurfaceTool, at: Vector3, scale_xz: Vector2, sides: int, profile: Array) -> void:
	for k in sides:
		var a := TAU * (k + 0.5) / sides
		var b := TAU * (k + 1.5) / sides
		var u := Vector3(cos(a) * scale_xz.x, 0.0, sin(a) * scale_xz.y)
		var v := Vector3(cos(b) * scale_xz.x, 0.0, sin(b) * scale_xz.y)
		var p := Vector3.ZERO
		var q := Vector3.ZERO
		for j in profile.size():
			var row: Array = profile[j]
			var centre := at + Vector3.UP * float(row[0])
			var r := centre + v * float(row[1])
			var s := centre + u * float(row[1])
			if j > 0:
				st.set_color(row[2])
				if p != q:
					_tri(st, p, q, r)
				if r != s:
					_tri(st, p, r, s)
			p = s
			q = r


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a).abs()
	for p in [a, b, c]:
		var uv := Vector2(p.x, p.z) if n.y >= maxf(n.x, n.z) else Vector2(p.z if n.x > n.z else p.x, p.y)
		st.set_uv(uv)
		st.set_uv2(uv)
		st.add_vertex(p)
