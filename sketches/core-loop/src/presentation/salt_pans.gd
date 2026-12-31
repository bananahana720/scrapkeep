extends Node3D
# The shore of the salt pans: plates of crust that dried in layers all round the water, a wooden sluice at the low end, a rake
# and a heap of what was raked. It lies on the ground as it is, flat enough that a ball rolls over it.

const HeatBeds := preload("res://src/presentation/heat_beds.gd")
const GlassWare := preload("res://src/presentation/glass_ware.gd")
const KIT := preload("res://assets/models/kilns/salt_pan.glb")

# Which pools are pans, by how their names begin. The rest are troughs of brick.
const PANS := ["salt_pan", "step_pan", "lesson_pan", BASIN]
const RAKED := "salt_pan"
# So deep that only its shore is white.
const BASIN := "basin"
const CRUSTS := ["CrustA", "CrustB", "CrustC"]
const PLATE_M := 1.75
# Where the bank stands out of the water the shore lies at its foot, found in steps so long.
const FOOT_BIT_M := 0.4
const FOOT_DRY_M := 0.12
# Steeper than this no crust holds, as rise over a metre.
const STEEP := 0.45
const SEEN_M := 150.0
const SMALL_SEEN_M := 90.0


static func is_pan(r: Dictionary) -> bool:
	return r.kind == "pool" and PANS.any(func(name_from: String) -> bool: return String(r.id).begins_with(name_from))


static func is_deep(r: Dictionary) -> bool:
	return r.kind == "pool" and String(r.id).begins_with(BASIN)


func dress(rows: Array[Dictionary], ground: Callable) -> void:
	var tools := {"Sluice": _none(), "Rake": _none(), "Heap": _none()}
	for r in rows:
		if is_pan(r) and ground.is_valid():
			_shore(r, ground)
			if String(r.id).begins_with(RAKED):
				_tools(r, ground, tools)
	for piece: String in tools:
		var at: Array[Transform3D] = tools[piece]
		if not at.is_empty():
			var _crowd := GlassWare.many(self, GlassWare.parts(KIT)[piece], at, SMALL_SEEN_M)


static func _none() -> Array[Transform3D]:
	return []


# Plates along the water's edge, their thick side to the water, and a thinner row behind them.
func _shore(r: Dictionary, ground: Callable) -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = hash(r.id)
	var plates: Array[Array] = []
	for kind: String in CRUSTS:
		plates.append(_none())
	var half := Vector2(r.size.x, r.size.z) * 0.5
	for p in HeatBeds.edge(r, PLATE_M):
		var inward := Vector3(-signf(p.x), 0.0, 0.0) if absf(p.x) / half.x > absf(p.z) / half.y else Vector3(0.0, 0.0, -signf(p.z))
		var at := _foot(r, p, inward, minf(half.x, half.y), ground)
		for row in 2:
			if chance.randf() < (0.06 if row == 0 else 0.45):
				continue
			var out_m := chance.randf_range(-0.6, 0.1) + 1.5 * row
			var xf := _lie(r.frame * (at - inward * out_m), r.frame.basis * inward, chance.randf_range(-0.3, 0.3), ground)
			if xf.basis.y.y < 0.5:
				continue
			var wide := chance.randf_range(0.75, 1.3)
			plates[chance.randi() % plates.size()].append(xf.scaled_local(Vector3(wide, 1.0, chance.randf_range(0.7, 1.15) * (1.0 - 0.25 * row))))
	for i in plates.size():
		if not plates[i].is_empty():
			var _crowd := GlassWare.many(self, GlassWare.parts(KIT)[CRUSTS[i]], plates[i], SEEN_M)


# From the edge inward to where the bank dips under the water.
static func _foot(r: Dictionary, p: Vector3, inward: Vector3, far: float, ground: Callable) -> Vector3:
	var water: float = r.frame.origin.y
	var at := p
	var gone := 0.0
	while gone < far:
		var here: Vector3 = r.frame * at
		if ground.call(here.x, here.z) < water + FOOT_DRY_M:
			return at
		at += inward * FOOT_BIT_M
		gone += FOOT_BIT_M
	return p


# On the ground at `at`, leaning as it leans, z toward `facing`. Lies flat (a zero up) where the ground is too steep.
static func _lie(at: Vector3, facing: Vector3, turn: float, ground: Callable) -> Transform3D:
	var here: float = ground.call(at.x, at.z)
	var lean := Vector3(ground.call(at.x - 0.6, at.z) - ground.call(at.x + 0.6, at.z), 1.2, ground.call(at.x, at.z - 0.6) - ground.call(at.x, at.z + 0.6)) / 1.2
	if Vector2(lean.x, lean.z).length() > STEEP:
		return Transform3D(Basis.FLIP_Y, at)
	var up := lean.normalized()
	var side := up.cross(facing.rotated(Vector3.UP, turn)).normalized()
	return Transform3D(Basis(side, up, side.cross(up)), Vector3(at.x, here, at.z))


# The sluice stands on the lower long side near one end, the rake and the heap lie on the upper one near the other.
static func _tools(r: Dictionary, ground: Callable, into: Dictionary) -> void:
	var half := Vector2(r.size.x, r.size.z) * 0.5
	var high := func(z: float) -> float:
		var at: Vector3 = r.frame * Vector3(0.0, 0.0, z)
		return ground.call(at.x, at.z)
	var low: float = 1.0 if high.call(half.y + 3.0) < high.call(-half.y - 3.0) else -1.0
	for piece: Array in [["Sluice", 0.84, low, 0.5, 0.0], ["Rake", -0.78, -low, 1.0, 0.35], ["Heap", -0.88, -low, 1.8, 0.0]]:
		var inward := Vector3(0.0, 0.0, -piece[2])
		var foot := _foot(r, Vector3(piece[1] * half.x, 0.0, piece[2] * half.y), inward, half.y, ground)
		var xf := _lie(r.frame * (foot - inward * piece[3]), r.frame.basis * inward, piece[4], ground)
		if xf.basis.y.y > 0.0:
			var there: Array[Transform3D] = into[piece[0]]
			there.append(xf)
