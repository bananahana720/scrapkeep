extends Node3D
# What heat does in a place: fires that make the ball glow, water that throws it, and things that give way to a hot
# ball and hold a cold one. Built from rows, so a park or a test yard only lists what stands where.
#
# Every row: "kind", "at" [x, y, z] of its middle, "size" [across, up, along], optional "yaw_deg".
#   fire   the ball takes heat inside it, up to "top" (1 white; blue fire goes past it)
#   pool   a glowing ball is thrown out by its own steam
#   melt   solid for a cold ball, gone for a hot one, and set again after "back_s" (0: never)
#   gate   solid until the fuse that names it has burnt down
#   draught  air drawn along its +z with "push" metres a second squared, the pull of a kiln
#   lamp   lights when a glowing ball passes
#   fuse   "points" instead of a place, "opens" the id of a gate. Catches from a hot ball anywhere along it.

const BallGlow := preload("res://src/movement/ball_glow.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# Steam throws the ball at `velocity`. Whoever built these works hands that to the ball.
signal thrown(at: Vector3, heat: float, velocity: Vector3)
signal melted(at: Vector3, size: Vector3)
signal burned(at: Vector3)
signal lit(at: Vector3)
signal fuse_lit(id: String)
signal opened(id: String)

# How far ahead of the ball a hot thing gives way, in seconds of its own motion. A ball must never touch it.
const MELT_LEAD_S := 0.10
const MELT_REACH_M := Tuning.RADIUS + 0.6
const STEAM_REST_S := 0.35
# A slam that lands just short of the water still counts when the ball rolls in.
const SLAM_KEPT_S := 0.35
const FUSE_SPEED := 30.0
const FUSE_REACH_M := 3.5
const LAMP_REACH_M := 7.0
const CLEAR_M := 14.0

var glow := BallGlow.new()
var ball
var rows: Array[Dictionary] = []
var _rest := 0.0
var _slam_s := 0.0


func setup(ball_ref, from: Array) -> void:
	ball = ball_ref
	for row in from:
		rows.append(_build(row))


# The rows for what a ground's plan lists, moved to `at`. Rows speak world metres.
static func rows_of(plan: Dictionary, at := Vector3.ZERO) -> Array:
	var out := []
	for f in plan.get("fires", []):
		var row := {"kind": "fire", "at": [f.x, f.y + 1.0, f.z], "size": [f.w, 4.0, f.l]}
		if f.kind == "blue":
			row["top"] = 1.4
		out.append(row)
	for f in plan.get("pools", []):
		out.append({"kind": "pool", "at": [f.x, f.y, f.z], "size": [f.w, 1.0, f.l]})
	for f in plan.get("glass", []):
		out.append({"kind": "melt", "form": "glass", "at": [f.x, f.y, f.z], "size": [f.w, 1.2, f.l], "yaw_deg": f.yaw, "back_s": 6.0})
	for f in plan.get("draughts", []):
		out.append({"kind": "draught", "at": [f.x, f.y, f.z], "size": [f.w, f.h, f.l], "yaw_deg": f.yaw, "push": f.push})
	for row in out:
		row.at = [row.at[0] + at.x, row.at[1] + at.y, row.at[2] + at.z]
	return out


static func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _build(row: Dictionary) -> Dictionary:
	var out := {"kind": row.kind, "id": row.get("id", ""), "row": row, "open": false, "wait": 0.0}
	if row.kind == "fuse":
		out["line"] = PackedVector3Array(row.points.map(_v3))
		out["burnt"] = -1.0
		return out
	var frame := Transform3D(Basis(Vector3.UP, deg_to_rad(row.get("yaw_deg", 0.0))), _v3(row.at))
	out["frame"] = frame
	out["inverse"] = frame.affine_inverse()
	out["size"] = _v3(row.get("size", [2, 2, 2]))
	if row.kind in ["melt", "gate"]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = out.size
		shape.shape = box
		body.add_child(shape)
		body.transform = frame
		add_child(body)
		out["shape"] = shape
	return out


func reset() -> void:
	glow.reset()
	_rest = 0.0
	_slam_s = 0.0
	for r in rows:
		if r.kind == "fuse":
			r.burnt = -1.0
		else:
			_open(r, false)


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	var at: Vector3 = ball.ball_position()
	var velocity: Vector3 = ball.state.velocity
	var in_fire := false
	var top := 0.0
	_rest = maxf(0.0, _rest - delta)
	_slam_s = SLAM_KEPT_S if ball.kit != null and ball.kit.slamming else maxf(0.0, _slam_s - delta)
	for r in rows:
		match r.kind:
			"fire":
				if _inside(r, at, Tuning.RADIUS):
					in_fire = true
					top = maxf(top, r.row.get("top", 1.0))
			"pool":
				if _rest <= 0.0 and glow.value > 0.0 and _inside(r, at, Tuning.RADIUS):
					_quench(at, velocity)
			"draught":
				if _inside(r, at, 0.0):
					ball.add_external_accel(r.frame.basis.z * float(r.row.push))
			"melt":
				_step_melt(r, delta, at, velocity)
			"lamp":
				if not r.open and glow.hot() and at.distance_to(r.frame.origin) < LAMP_REACH_M:
					r.open = true
					lit.emit(r.frame.origin)
			"fuse":
				_step_fuse(r, delta, at)
	if glow.step(delta, in_fire, top):
		burned.emit(at)


func _quench(at: Vector3, velocity: Vector3) -> void:
	var heat := glow.value
	var out := glow.quench(velocity, _slam_s > 0.0)
	if out == velocity:
		return
	_rest = STEAM_REST_S
	thrown.emit(at, heat, out)


static func _inside(r: Dictionary, at: Vector3, margin: float) -> bool:
	var p: Vector3 = (r.inverse * at).abs()
	var half: Vector3 = r.size * 0.5 + Vector3.ONE * margin
	return p.x <= half.x and p.y <= half.y and p.z <= half.z


func _step_melt(r: Dictionary, delta: float, at: Vector3, velocity: Vector3) -> void:
	if r.open:
		r.wait -= delta
		if r.row.get("back_s", 0.0) > 0.0 and r.wait <= 0.0 and not _inside(r, at, CLEAR_M):
			_open(r, false)
		return
	if not glow.hot():
		return
	var reach := AABB(r.size * -0.5, r.size).grow(MELT_REACH_M)
	if reach.intersects_segment(r.inverse * at, r.inverse * (at + velocity * MELT_LEAD_S)) or reach.has_point(r.inverse * at):
		_open(r, true)
		r.wait = r.row.get("back_s", 0.0)
		melted.emit(r.frame.origin, r.size)


func _step_fuse(r: Dictionary, delta: float, at: Vector3) -> void:
	if r.burnt < 0.0:
		if not glow.hot():
			return
		var before := 0.0
		for i in range(1, r.line.size()):
			var near := Geometry3D.get_closest_point_to_segment(at, r.line[i - 1], r.line[i])
			if near.distance_to(at) < FUSE_REACH_M:
				r.burnt = before + r.line[i - 1].distance_to(near)
				fuse_lit.emit(r.id)
				return
			before += r.line[i - 1].distance_to(r.line[i])
		return
	var long := fuse_length(r)
	if r.burnt >= long:
		return
	r.burnt = minf(long, r.burnt + FUSE_SPEED * delta)
	if r.burnt >= long:
		for other in rows:
			if other.kind == "gate" and other.id == r.row.get("opens", ""):
				_open(other, true)
				opened.emit(other.id)


static func fuse_length(r: Dictionary) -> float:
	var long := 0.0
	for i in range(1, r.line.size()):
		long += r.line[i - 1].distance_to(r.line[i])
	return long


# Where the spark is, or INF while the fuse is cold or burnt out.
static func spark(r: Dictionary) -> Vector3:
	if r.burnt < 0.0 or r.burnt >= fuse_length(r):
		return Vector3.INF
	var left: float = r.burnt
	for i in range(1, r.line.size()):
		var part: float = r.line[i - 1].distance_to(r.line[i])
		if left <= part:
			return r.line[i - 1].lerp(r.line[i], left / maxf(part, 0.001))
		left -= part
	return Vector3.INF


func _open(r: Dictionary, open: bool) -> void:
	r.open = open
	if r.has("shape"):
		r.shape.set_deferred("disabled", open)
