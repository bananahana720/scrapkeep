extends Node3D

# The fence of old flume staves. A ball at speed goes through it and keeps its speed: the panel is gone
# before the two touch. On the next visit somebody has mended it with new wood, and left your dent in.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const Kit := preload("res://src/world/camp_kit.gd")
const Recipes := preload("res://src/world/park/park_recipes.gd")

const KEY := "fence"
const PANELS := 11
const STAVES := 4
const STAVE_M := 0.54
const PANEL_M := STAVES * STAVE_M
const BREAK_MPS := 5.0
const BALL_M := 1.05
const AHEAD_S := 0.05
const REST_S := 7.0
const DENT_M := 0.42

signal broke(panel: int, at: Vector3)

var _store
var _ground
var _panels: Array[Node3D] = []
var _flying: Array[RigidBody3D] = []
var _broken := {}
var _rest := 0.0


func setup(pose: Transform3D, ground, store) -> void:
	name = "Fence"
	transform = pose
	_ground = ground
	_store = store
	mend()


# Every panel stands again. Those a ball went through before wear new wood and its dent.
func mend() -> void:
	for body in _flying:
		body.queue_free()
	for panel in _panels:
		panel.queue_free()
	_flying.clear()
	_panels.clear()
	_broken.clear()
	var dents := dents_of(_store)
	for k in PANELS:
		_panels.append(_panel(k, float(dents.get(str(k), 0.0))))


# Which panels were ever broken, with the side the ball came from. Anything else in the save is passed over.
static func dents_of(store) -> Dictionary:
	var out := {}
	var kept = store.camp_get(KEY, {}) if store != null and store.has_method("camp_get") else {}
	if kept is Dictionary:
		for key in kept:
			if String(key).is_valid_int() and int(key) >= 0 and int(key) < PANELS and (kept[key] is float or kept[key] is int):
				out[String(key)] = signf(float(kept[key]))
	return out


# `at` and `velocity` are the ball's in Camp's metres.
func step(delta: float, at: Vector3, velocity: Vector3) -> void:
	if _rest > 0.0:
		_rest -= delta
		if _rest <= 0.0:
			for body in _flying:
				body.freeze = true
	var here := transform.affine_inverse() * at
	var going := transform.basis.inverse() * velocity
	if absf(going.z) < BREAK_MPS or here.y > 3.4:
		return
	for k in PANELS:
		if _broken.has(k):
			continue
		var mid := spot(k)
		var gap := (mid.z - here.z) * signf(going.z)
		if gap < -BALL_M or gap > BALL_M + absf(going.z) * AHEAD_S:
			continue
		var across := here.x + going.x * maxf(gap, 0.0) / absf(going.z)
		if absf(across - mid.x) < PANEL_M * 0.5 + BALL_M * 0.8:
			_break(k, across - mid.x, going)


func standing(panel: int) -> bool:
	return not _broken.has(panel)


# The middle of a panel at its foot, in the fence's own metres.
func spot(panel: int) -> Vector3:
	var x := (panel - (PANELS - 1) * 0.5) * PANEL_M
	var z := 0.6 * sin(panel * 0.48)
	var at := transform * Vector3(x, 0.0, z)
	return Vector3(x, _ground.height(at.x, at.z) - transform.origin.y, z)


func _break(panel: int, across: float, going: Vector3) -> void:
	_broken[panel] = true
	var old := _panels[panel]
	var mid := spot(panel)
	old.visible = false
	for body in old.find_children("*", "StaticBody3D", true, false):
		body.process_mode = Node.PROCESS_MODE_DISABLED
		(body as StaticBody3D).collision_layer = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = panel * 7 + 3
	for k in STAVES:
		var row := _stave(panel, k)
		for piece in 2:
			var long: float = row.high * (0.55 if piece == 0 else 0.45)
			var kit := Kit.new()
			kit.box(Vector3(0.46, long, 0.11), Transform3D.IDENTITY, "plank")
			var body := RigidBody3D.new()
			body.mass = 9.0
			body.gravity_scale = 2.4
			body.collision_layer = 0
			body.collision_mask = 0
			body.set_collision_mask_value(Recipes.WORLD_LAYER, true)
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.44, long, 0.12)
			var collider := CollisionShape3D.new()
			collider.shape = shape
			body.add_child(collider)
			add_child(body)
			kit.finish(body, "Stave")
			LoosePaint.wear(body)
			body.position = mid + Vector3(row.x, long * 0.5 if piece == 0 else row.high * 0.78, 0.0)
			var push := 1.0 - 0.28 * absf(row.x - across)
			var speed := absf(going.z)
			body.linear_velocity = transform.basis * Vector3(going.x * 0.5 + (row.x - across) * rng.randf_range(1.5, 4.0), speed * rng.randf_range(0.15, 0.42) + 2.0,
				going.z * rng.randf_range(0.55, 1.05) * maxf(push, 0.35))
			body.angular_velocity = Vector3(rng.randf_range(-9, 9), rng.randf_range(-5, 5), rng.randf_range(-9, 9))
			_flying.append(body)
	_rest = REST_S
	if _store != null and _store.has_method("camp_set"):
		var dents := dents_of(_store)
		dents[str(panel)] = signf(going.z)
		_store.camp_set(KEY, dents)
	broke.emit(panel, transform * (mid + Vector3.UP))


func _stave(panel: int, k: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1100 + panel * STAVES + k
	var high := rng.randf_range(2.3, 3.2)
	return {"x": (k - (STAVES - 1) * 0.5) * STAVE_M, "high": high,
		"lean": Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.16, 0.16), rng.randf_range(-0.05, 0.05))}


func _panel(panel: int, dent: float) -> Node3D:
	var kit := Kit.new()
	var mid := spot(panel)
	for k in STAVES:
		var row := _stave(panel, k)
		var bulge := dent * DENT_M * (1.0 - 0.45 * absf(row.x) / STAVE_M)
		var of := "plank" if dent == 0.0 else "new_plank"
		if dent == 0.0:
			kit.box(Vector3(0.46, row.high, 0.11), Transform3D(Basis.from_euler(row.lean), Vector3(row.x, row.high * 0.5 - 0.25, 0.0)), of)
			continue
		# Bent out at the height of a ball, the old break still showing under the new boards.
		var low := Vector3(row.x, -0.25, 0.0)
		var belly := Vector3(row.x, 1.15, bulge)
		var top := Vector3(row.x, row.high - 0.25, bulge * 0.15)
		kit.bar(low, belly, 0.46, 0.09, "plank", false, Vector3.BACK)
		kit.bar(belly - Vector3.UP * 0.05, top, 0.44, 0.08, of, false, Vector3.BACK)
	for y: float in [0.85, 1.95]:
		var out := dent * DENT_M * (0.8 if y < 1.0 else 0.5)
		var a := Vector3(-PANEL_M * 0.5 - 0.1, y, 0.09)
		var b := Vector3(0.0, y + 0.03, 0.09 + maxf(out, 0.0))
		var c := Vector3(PANEL_M * 0.5 + 0.1, y, 0.09)
		kit.bar(a, b, 0.03, 0.12, "iron")
		kit.bar(b, c, 0.03, 0.12, "iron")
	if dent != 0.0:
		kit.bar(Vector3(-0.9, 0.5, 0.12 + maxf(dent, 0.0) * DENT_M), Vector3(0.95, 1.75, 0.12 + maxf(dent, 0.0) * DENT_M), 0.05, 0.3, "new_plank")
		for x: float in [-0.8, 0.85]:
			for y: float in [0.0, 0.1]:
				kit.rod(Vector3(x, 0.55 + (x + 0.9) * 0.68 + y, 0.1 + maxf(dent, 0.0) * DENT_M), Vector3(x, 0.55 + (x + 0.9) * 0.68 + y, 0.17 + maxf(dent, 0.0) * DENT_M), 0.025, "worn", 6)
	kit.solid_box(Vector3(PANEL_M, 2.6, 0.3), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2, 0.0)))
	return kit.finish(self, "Panel%d" % panel, Transform3D(Basis.IDENTITY, mid))
