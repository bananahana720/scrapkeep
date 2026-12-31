extends Node3D
# What heat does in a place: fires that make the ball glow, water that throws it, and things that give way to a hot
# ball and hold a cold one. Built from rows, so a park or a test yard only lists what stands where.
#
# Every row: "kind", "at" [x, y, z] of its middle, "size" [across, up, along], optional "yaw_deg".
#   fire   the ball takes heat inside it, up to "top" (1 white; blue fire goes past it)
#   pool   a glowing ball is thrown out by its own steam
#   melt   solid for a cold ball, gone for a hot one, and set again after "back_s" (0: never)
#   gate   solid until the fuse that names it has burnt down
#   draught  air drawn along its +z with "push" metres a second squared, the pull of a kiln. In a park "pitch_deg" tips it
#            up from its foot, so 90 is a flue. With "speed" it stops pushing a ball that is that fast along it. One that
#            a ball rides on never holds back a ball that comes the other way
#          "loose" names it for the double beat: on the second blow it stands ajar for a moment, with fire enough in it
#          to make a ball glow
#   lamp   lights when a glowing ball passes
#   bubble  hot glass on a stick. It never slows a ball: it bursts, makes it glow, and is blown again after "back_s"
#   eye    a round glass in the floor, lit from below by each blow of the double beat
#   bottle a brick kiln with a door toward its +z, a neck and a pool in its foot. Steam sends a ball up the neck. After
#          "shots" of those it bursts, and a stump stays
#   firing no place of its own. One after another the kilns in "of" are fired, each a list of rows that light up in that
#          order for "rise_s". Then for "for_s" its draught pulls twice as hard, and a bottle needs no hot ball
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
signal burst(at: Vector3)
# A kiln starts to light up, and is fired once all of it burns.
signal kiln_lit(at: Vector3)
signal kiln_fired(at: Vector3)
signal popped(at: Vector3)
signal loosened(place: String, at: Vector3)

# How far ahead of the ball a hot thing gives way, in seconds of its own motion. A ball must never touch it.
const MELT_LEAD_S := 0.10
const MELT_REACH_M := Tuning.RADIUS + 0.6
const STEAM_REST_S := 0.35
# A slam that lands just short of the water still counts when the ball rolls in.
const SLAM_KEPT_S := 0.35
const FUSE_SPEED := 30.0
const FUSE_REACH_M := 4.5
const LAMP_REACH_M := 7.0
const CLEAR_M := 14.0
const FUSE_UP_M := 0.3
# A fuse in a park lies on the ground, bent at least this often.
const FUSE_BIT_M := 5.0
# A bottle's wall from its foot to its neck, as [how far out, how high] in shares of its half width and its height.
const BOTTLE := [[1.0, 0.0], [1.0, 0.19], [1.0, 0.27], [0.9, 0.42], [0.66, 0.64], [0.41, 0.82], [0.32, 1.0]]
const BOTTLE_SIDES := 40
const DOOR_SIDES := 4
# So many rings of the wall have the door in them. The same ones are left when it bursts.
const DOOR_RINGS := 2
const STUMP_RINGS := 1
# A bottle stands at a place if its middle is this near to it.
const BOTTLE_NEAR_M := 1.0
# Shut in, steam throws harder. It reaches the middle of the neck as it comes up to it.
const BOTTLE_UP := 1.5
const TO_NECK_S := 0.8
# So near its door the ball pushes it.
const DOOR_TOUCH_M := 0.3
const AJAR_S := 1.0
const AJAR_REACH_M := 4.0
const FIRED_PUSH := 2.0
# A draught without a speed of its own fades out over these, so no pull makes a ball faster than the second.
const DRAUGHT_FADES := Vector2(55.0, 63.0)
# Less steep than this, as the rise of its way, a draught is ridden. A steeper one is a flue and lifts all that falls in.
const RIDDEN_RISE := 0.7
# A ball this slow stands, whichever way it rolls.
const STANDS_MS := 1.0
# How bright each blow of the beat lights an eye, and how long that takes to fade.
const EYE_BLOWS := [0.6, 1.0]
const EYE_FADE_S := 0.9
# The first firing does not wait as long as the later ones.
const FIRST_FIRING := 0.35
# How far a fire and a pool reach into the ground, so a ball that rolls over a dip stays in them.
const SUNK_M := {"fire": 1.0, "pool": 0.5}
# A fire bed lies on the ground as it is. Water is level, and where the ground falls away under it, it runs down with it.
const SHEET_BIT_M := 1.5
const SHEET_UP_M := 0.1

var glow := BallGlow.new()
var ball
# Seeded by whoever builds this, so a run fires its kilns in the same order each time.
var chance := RandomNumberGenerator.new()
var rows: Array[Dictionary] = []
# The height of the ground at x, z, for what is drawn on it. Whoever builds these works in a park hands it over.
var land := Callable()
var _rest := 0.0
var _slam_s := 0.0


func setup(ball_ref, from: Array) -> void:
	ball = ball_ref
	for row in from:
		rows.append(_build(row))


# Something hot that comes and goes, a pot of coals on the ground. Whoever puts it here takes it away.
func add(row: Dictionary) -> Dictionary:
	rows.append(_build(row))
	return rows[-1]


func remove(built: Dictionary) -> void:
	for i in rows.size():
		if is_same(rows[i], built):
			rows.remove_at(i)
			return


# The rows for what a ground's plan lists, moved to `at`. Rows speak world metres.
static func rows_of(plan: Dictionary, at := Vector3.ZERO) -> Array:
	var out := []
	for f in plan.get("fires", []):
		var row := {"kind": "fire", "at": [f.x, f.y + 1.0, f.z], "size": [f.w, 4.0, f.l]}
		if f.kind == "blue":
			row["top"] = 1.4
		out.append(row)
	for f: Dictionary in plan.get("pools", []):
		out.append({"kind": "pool", "id": f.get("id", ""), "at": [f.x, f.y, f.z], "size": [f.w, 1.0, f.l]})
	for f in plan.get("glass", []):
		out.append({"kind": "melt", "form": "glass", "at": [f.x, f.y, f.z], "size": [f.w, 1.2, f.l], "yaw_deg": f.yaw, "back_s": 6.0})
	for f in plan.get("draughts", []):
		out.append({"kind": "draught", "at": [f.x, f.y, f.z], "size": [f.w, f.h, f.l], "yaw_deg": f.yaw, "push": f.push})
	for row in out:
		row.at = [row.at[0] + at.x, row.at[1] + at.y, row.at[2] + at.z]
	return out


# The same rows with the ground under their fires and pools, for how they are drawn. What burns stays as it is.
static func laid(from: Array, ground: Callable) -> Array:
	return from.map(func(row: Dictionary) -> Dictionary:
		if not SUNK_M.has(row.kind):
			return row
		var foot: float = row.at[1] - row.size[1] * 0.5 + SUNK_M[row.kind]
		var flat := {"kind": row.kind, "at": [row.at[0], row.at[2]], "size": row.size, "yaw_deg": row.get("yaw_deg", 0.0)}
		return row.merged({"sheet": _sheet(flat, foot, ground)}))


# A row of a park's "heat_rows" in world metres. Its "y" is a foot. Without one it lies on the ground, at its slope.
static func on_ground(row: Dictionary, ground: Callable) -> Dictionary:
	var out := row.duplicate()
	if row.kind == "firing":
		return out
	if row.kind == "fuse":
		out["points"] = []
		for i in row.points.size():
			var to := Vector2(row.points[i][0], row.points[i][1])
			var from := Vector2(row.points[maxi(0, i - 1)][0], row.points[maxi(0, i - 1)][1])
			var bits := maxi(1, ceili(from.distance_to(to) / FUSE_BIT_M))
			for k in range(1, bits + 1):
				var p := from.lerp(to, float(k) / bits)
				out["points"].append([p.x, ground.call(p.x, p.y) + FUSE_UP_M, p.y])
		return out
	var up := Vector3.UP
	var foot: float = row.y if row.get("y") != null else ground.call(row.at[0], row.at[1])
	if row.get("pitch_deg") != null:
		var frame := Basis(Vector3.UP, deg_to_rad(row.yaw_deg)) * Basis(Vector3.RIGHT, -deg_to_rad(row.pitch_deg))
		var middle: Vector3 = Vector3(row.at[0], foot, row.at[1]) + frame.z * row.size[2] * 0.5
		out["up"] = frame.y
		out["at"] = [middle.x, middle.y, middle.z]
		return out
	if row.get("y") == null and SUNK_M.has(row.kind):
		var turn := deg_to_rad(row.yaw_deg)
		var along: Vector2 = Vector2(sin(turn), cos(turn)) * row.size[2] * 0.5
		var across: Vector2 = Vector2(cos(turn), -sin(turn)) * row.size[0] * 0.5
		var here := Vector2(row.at[0], row.at[1])
		var rise := func(way: Vector2) -> float: return ground.call(here.x + way.x, here.y + way.y)
		var climb := Vector3(along.x * 2.0, rise.call(along) - rise.call(-along), along.y * 2.0)
		var lean := Vector3(across.x * 2.0, rise.call(across) - rise.call(-across), across.y * 2.0)
		up = climb.cross(lean).normalized()
	out["up"] = up
	var at: Vector3 = Vector3(row.at[0], foot, row.at[1]) + up * (row.size[1] * 0.5 - SUNK_M.get(row.kind, 0.0))
	out["at"] = [at.x, at.y, at.z]
	if SUNK_M.has(row.kind):
		out["sheet"] = _sheet(row, foot, ground)
	return out


# The drawn top of a fire or a pool: rows of points across it, in world metres, and how far each is over the ground. Below 0 the
# bank stands out of the water there.
static func _sheet(row: Dictionary, foot: float, ground: Callable) -> Dictionary:
	var turn := Basis(Vector3.UP, deg_to_rad(row.yaw_deg))
	var bits := Vector2i(maxi(1, ceili(row.size[0] / SHEET_BIT_M)), maxi(1, ceili(row.size[2] / SHEET_BIT_M)))
	var points := PackedVector3Array()
	var over := PackedFloat32Array()
	for j in bits.y + 1:
		for i in bits.x + 1:
			var p := turn * Vector3((float(i) / bits.x - 0.5) * row.size[0], 0.0, (float(j) / bits.y - 0.5) * row.size[2]) + Vector3(row.at[0], 0.0, row.at[1])
			p.y = ground.call(p.x, p.z)
			if row.kind == "pool":
				p.y = minf(p.y, foot)
			points.append(p + Vector3.UP * SHEET_UP_M)
			var _added := over.append(p.y + SHEET_UP_M - ground.call(p.x, p.z))
	return {"bits": bits, "points": points, "over": over}


static func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _build(row: Dictionary) -> Dictionary:
	var out := {"kind": row.kind, "id": row.get("id", ""), "row": row, "open": false, "wait": 0.0}
	if row.kind == "fuse":
		out["line"] = PackedVector3Array(row.points.map(_v3))
		out["burnt"] = -1.0
		return out
	out["share"] = 0.0
	out["fired"] = false
	if row.kind == "firing":
		out["kiln"] = -1
		out["t"] = -1.0
		out["due"] = chance.randf_range(row.every_s[0], row.every_s[1]) * FIRST_FIRING
		return out
	var tilt := Basis(Quaternion(Vector3.UP, row.get("up", Vector3.UP)))
	var frame := Transform3D(tilt * Basis(Vector3.UP, deg_to_rad(row.get("yaw_deg", 0.0))), _v3(row.at))
	out["frame"] = frame
	out["inverse"] = frame.affine_inverse()
	out["size"] = _v3(row.get("size", [2, 2, 2]))
	if row.kind == "bottle":
		out["shots"] = 0
		var walls := StaticBody3D.new()
		walls.transform = frame
		add_child(walls)
		for faces: PackedVector3Array in [bottle_faces(out.size, STUMP_RINGS, BOTTLE.size() - 1), bottle_faces(out.size, 0, STUMP_RINGS)]:
			var wall := ConcavePolygonShape3D.new()
			wall.backface_collision = true
			wall.set_faces(faces)
			var holder := CollisionShape3D.new()
			holder.shape = wall
			walls.add_child(holder)
			if not out.has("shape"):
				out["shape"] = holder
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


# The wall of a bottle between two of its rings, as triangles about its middle.
static func bottle_faces(size: Vector3, from: int, to: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for ring in range(from, to):
		for side in BOTTLE_SIDES:
			# Side 0 begins where the door does, and the door is in the middle of +z.
			if ring < DOOR_RINGS and side < DOOR_SIDES:
				continue
			var q: Array[Vector3] = []
			for k: Vector2i in [Vector2i(ring, side), Vector2i(ring, side + 1), Vector2i(ring + 1, side + 1), Vector2i(ring + 1, side)]:
				var turn := TAU * (k.y - DOOR_SIDES * 0.5) / BOTTLE_SIDES
				var out_m: float = BOTTLE[k.x][0] * size.x * 0.5
				q.append(Vector3(sin(turn) * out_m, (BOTTLE[k.x][1] - 0.5) * size.y, cos(turn) * out_m))
			out.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
	return out


# The doors of all bottles, shut or not, as crew_defs.gd doors() has them.
func doors(free_m: float) -> Array:
	return rows.filter(func(r: Dictionary) -> bool: return r.kind == "bottle").map(func(r: Dictionary) -> Dictionary:
		return {"at": Vector2(r.frame.origin.x, r.frame.origin.z), "yaw_deg": rad_to_deg(atan2(r.frame.basis.z.x, r.frame.basis.z.z)), "house_m": r.size.x, "free_m": free_m})


# The door of the bottle that stands there, for keep_out.gd. {} for none, and while its gate is shut.
func door(at: Vector2) -> Dictionary:
	for r in rows:
		if r.kind != "bottle" or Vector2(r.frame.origin.x, r.frame.origin.z).distance_to(at) > BOTTLE_NEAR_M:
			continue
		var sill: Vector3 = r.frame * Vector3(0.0, r.size.y * -0.5 + Tuning.RADIUS, r.size.z * 0.5)
		if rows.any(func(gate: Dictionary) -> bool: return gate.kind == "gate" and not gate.open and _inside(gate, sill, Tuning.RADIUS)):
			return {}
		return {"way": Vector2(r.frame.basis.z.x, r.frame.basis.z.z).normalized(), "wall_m": r.size.z * 0.5,
			"half_m": sin(PI * DOOR_SIDES / BOTTLE_SIDES) * r.size.z * 0.5}
	return {}


func reset() -> void:
	glow.reset()
	_rest = 0.0
	_slam_s = 0.0
	for r in rows:
		if r.kind == "fuse":
			r.burnt = -1.0
		else:
			_open(r, false)
			r.shots = 0
			r.share = 0.0
			r.fired = false
			r.erase("ajar")
			if r.kind == "firing":
				r.t = -1.0
			r.wait = 0.0
			r.erase("going")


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
					ball.add_external_accel(r.frame.basis.z * float(r.row.push) * pull(r) * _takes(r, velocity))
			"melt":
				if r.get("ajar", 0.0) > 0.0:
					r.ajar -= delta
					if _inside(r, at, AJAR_REACH_M):
						in_fire = true
						top = maxf(top, 1.0)
				_step_melt(r, delta, at, velocity)
			"lamp":
				if not r.open and glow.hot() and at.distance_to(r.frame.origin) < LAMP_REACH_M:
					r.open = true
					lit.emit(r.frame.origin)
			"bubble":
				if r.open:
					_set_again(r, delta, at)
				elif _inside(r, at, Tuning.RADIUS):
					_open(r, true)
					r.wait = r.row.back_s
					glow.value = maxf(glow.value, 1.0)
					popped.emit(r.frame.origin)
			"eye":
				r.share = move_toward(r.share, 0.0, delta / EYE_FADE_S)
			"fuse":
				_step_fuse(r, delta, at)
			"bottle":
				_step_bottle(r, delta, at, velocity)
			"gate":
				_push_out(r, at)
			"firing":
				_step_firing(r, delta)
	if glow.step(delta, in_fire, top):
		burned.emit(at)


func _quench(at: Vector3, velocity: Vector3) -> void:
	var heat := glow.value
	var out := glow.quench(velocity, _slam_s > 0.0)
	if out == velocity:
		return
	_rest = STEAM_REST_S
	for r in rows:
		if r.kind == "bottle" and not r.open and _inside(r, at, 0.0):
			out = _up_the_neck(r, at, out)
	thrown.emit(at, heat, out)


func _up_the_neck(r: Dictionary, at: Vector3, out: Vector3) -> Vector3:
	var off: Vector3 = r.frame.origin - at
	r.shots += 1
	if r.shots >= int(r.row.shots):
		# It holds until the ball is out of it.
		r.wait = TO_NECK_S * 1.5
	r["going"] = Vector3(out.x, 0.0, out.z)
	return Vector3(off.x / TO_NECK_S, out.y * BOTTLE_UP, off.z / TO_NECK_S)


# How much of a draught's push a ball at that velocity takes, from 0 to 1.
static func _takes(r: Dictionary, velocity: Vector3) -> float:
	var way: Vector3 = r.frame.basis.z
	if way.y < RIDDEN_RISE and velocity.dot(Vector3(way.x, 0.0, way.z).normalized()) < -STANDS_MS:
		return 0.0
	var along := velocity.dot(way)
	if r.row.get("speed") != null:
		return 1.0 if along < r.row.speed else 0.0
	return 1.0 - smoothstep(DRAUGHT_FADES.x, DRAUGHT_FADES.y, along)


# A door in a bottle's wall gives way to a ball that touches it from inside, so nobody is shut in.
func _push_out(gate: Dictionary, at: Vector3) -> void:
	if gate.open or not _inside(gate, at, Tuning.RADIUS + DOOR_TOUCH_M):
		return
	for r in rows:
		if r.kind == "bottle" and _inside(r, at, 0.0) and _inside(r, gate.frame.origin, 0.0):
			_open(gate, true)
			opened.emit(gate.id)
			return


# Above the neck the ball has the way and the speed back that it came in with. So has one that falls short, once the
# wall is wide enough around it.
func _step_bottle(r: Dictionary, delta: float, at: Vector3, velocity: Vector3) -> void:
	if r.has("going"):
		var up: float = (r.inverse * at).y - r.size.y * 0.5
		if up > Tuning.RADIUS:
			thrown.emit(at, 0.2, r.going + Vector3.UP * velocity.y)
			r.erase("going")
		elif velocity.y < 0.0 and up < (BOTTLE[DOOR_RINGS][1] - 1.0) * r.size.y:
			thrown.emit(at, 0.0, r.going + Vector3.UP * velocity.y)
			r.erase("going")
	if r.fired and not r.open and _rest <= 0.0 and _inside(r, at, 0.0) and velocity.y < 1.0:
		glow.value = 1.0
		_quench(at, velocity)
	if r.open or r.wait <= 0.0:
		return
	r.wait -= delta
	if r.wait <= 0.0:
		_open(r, true)
		burst.emit(r.frame.origin)


func _step_firing(r: Dictionary, delta: float) -> void:
	if r.t < 0.0:
		r.due -= delta
		if r.due > 0.0:
			return
		var others: int = r.row.of.size() - 1
		r.kiln = 0 if others == 0 else (r.kiln + 1 + chance.randi_range(0, others - 1)) % (others + 1) if r.kiln >= 0 else chance.randi_range(0, others)
		r.t = 0.0
		kiln_lit.emit(_kiln(r)[0].frame.origin)
		return
	var before: float = r.t
	r.t += delta
	var parts := _kiln(r)
	var done: bool = r.t >= r.row.rise_s + r.row.for_s
	for i in parts.size():
		parts[i].share = 0.0 if done else clampf(r.t / r.row.rise_s * parts.size() - i, 0.0, 1.0)
		parts[i].fired = r.t >= r.row.rise_s and not done
	if before < r.row.rise_s and r.t >= r.row.rise_s:
		kiln_fired.emit(parts[-1].frame.origin)
	if done:
		r.t = -1.0
		r.due = chance.randf_range(r.row.every_s[0], r.row.every_s[1])


# How many times its own strength a draught pulls now. A fired one does not add to what it has gained.
static func pull(r: Dictionary) -> float:
	return maxf(r.get("gain", 1.0), FIRED_PUSH if r.fired else 1.0)


# How high a fire burns, from 0 to 1: what a firing gives it, or what it has gained for good.
static func height(r: Dictionary) -> float:
	return maxf(r.share, r.get("lift", 0.0))


# From now on the draught of that name pulls so many times as hard. A retry keeps it.
func strengthen(id: String, gain: float) -> void:
	for r in rows:
		if r.id == id:
			r["gain"] = gain


# So high the fire of that name burns, whatever is fired.
func lift(id: String, high: float) -> void:
	for r in rows:
		if r.id == id:
			r["lift"] = high


func _kiln(r: Dictionary) -> Array[Dictionary]:
	return rows.filter(func(other: Dictionary) -> bool: return other.id in r.row.of[r.kiln])


# Listens to the double beat: the first blow warns, the second frees.
func beat_struck(blow: int, _beat := {}) -> void:
	for r in rows:
		if r.kind == "eye":
			r.share = EYE_BLOWS[clampi(blow, 1, EYE_BLOWS.size()) - 1]
		if blow == 2 and r.kind == "melt" and r.row.has("loose") and not r.open:
			r.ajar = AJAR_S
			loosened.emit(r.row.loose, r.frame.origin)


static func within(r: Dictionary, at: Vector3) -> bool:
	return _inside(r, at, 0.0)


static func _inside(r: Dictionary, at: Vector3, margin: float) -> bool:
	var p: Vector3 = (r.inverse * at).abs()
	var half: Vector3 = r.size * 0.5 + Vector3.ONE * margin
	return p.x <= half.x and p.y <= half.y and p.z <= half.z


# What gave way comes back once the ball is well clear of it.
func _set_again(r: Dictionary, delta: float, at: Vector3) -> void:
	r.wait -= delta
	if r.row.get("back_s", 0.0) > 0.0 and r.wait <= 0.0 and not _inside(r, at, CLEAR_M):
		_open(r, false)


func _step_melt(r: Dictionary, delta: float, at: Vector3, velocity: Vector3) -> void:
	if r.open:
		_set_again(r, delta, at)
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
