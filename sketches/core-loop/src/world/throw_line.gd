extends Node3D

# One park's line of throwing machines (throw_machines.gd holds the rules), the bin at its end and the deck
# that comes up as a ramp the first time a full line reaches it. Grey stand-ins: each kind has its own shape.

const ThrowMachines := preload("res://src/world/throw_machines.gd")
const ThrowMouth := preload("res://src/world/throw_mouth.gd")
const ThrowMark := preload("res://src/world/throw_mark.gd")
const TipDeck := preload("res://src/world/tip_deck.gd")
const Palette := preload("res://src/core/palette.gd")

# Beside the layout, not in it: nothing here shapes the ground, so moving a machine makes no baked map stale.
const ROWS := "res://src/world/park/throws/%s.json"
const RAMP_MAX_DEG := 22.0

# After a throw: who threw, how many in this line so far, and the velocity it gave.
signal thrown(hit: Dictionary)

# The solid stands this far inside the face the ball is thrown from, so the throw always comes first.
const INSET_M := 0.12
const KICK_S := 0.34
const LADDER_PITCH := [1.0, 1.26, 1.5, 2.0]
const LADDER_DB := [-6.0, -3.0, 0.0, 3.0]
const VOICE := {"belt": "rebound_spring_snap", "buffer": "shell_spring", "stamp": "slam_boom", "tipple": "bat_return_clang"}
const RUNG := "clank"
const TIMED_VOICE := "smash_crack"
const TIMED_DB := 3.0
const SPARKS := 24
const SPARK_MPS := 22.0
const SHAKE := 0.12
const EMPTY_SHARE := 0.2
const MAST_R := 0.55
const MAST_OUT := 4.5
# After a hit the machine to hit next rings, from where it stands.
const RING_S := 0.18
const RING_DB := -2.0
# The arrows that run along the belt, the way it throws.
const ARROW_GAP := 3.5
const ARROW_MPS := 5.0
# A machine between the lens and the ball is left out of the picture. The camera itself is left alone.
const LENS_BACK := 14.0
const LENS_FRONT := 1.2
const LENS_SLACK := 0.6
const MOUTH_REACH := 6.0
const GREYS := [Color(0.42, 0.42, 0.42), Color(0.58, 0.58, 0.58), Color(0.27, 0.27, 0.27)]

var machines: ThrowMachines
var deck: TipDeck
# On the machine whose row has `invites`: the one a player should hit first.
var mouth: ThrowMouth
var fill := 1.0
var poured := 0

var _ctx
var _bin := {}
var _moving := {}
var _marks := {}
var _first := ""
var _ring_in := 0.0
var _arrows: Array[Node3D] = []
var _run := 0.0
var _clear := {}
var _heap: Node3D
var _rng := RandomNumberGenerator.new()


static func rows_of(map_id: String) -> Array:
	var path := ROWS % map_id
	if not FileAccess.file_exists(path):
		return []
	return JSON.parse_string(FileAccess.get_file_as_string(path))["throw_rows"]


# What is wrong with a row, in words; empty when it can be built.
static func faults(row: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var ids := []
	for m in row["machines"]:
		if m["id"] in ids:
			out.append("%s stands twice" % m["id"])
		ids.append(m["id"])
		if not VOICE.has(m["kind"]):
			out.append("%s is a %s, which nothing builds" % [m["id"], m["kind"]])
	for m in row["machines"]:
		for to in m["next"]:
			if not (to is Array and to.size() == 2) and (to == m["id"] or not to in ids):
				out.append("%s throws to %s, which is not another machine or a point" % [m["id"], to])
		if m["next"].is_empty():
			out.append("%s throws to nothing" % m["id"])
	if row["machines"].filter(func(m): return m.get("invites", false)).size() > 1:
		out.append("more than one machine asks to be hit first")
	if not row["bin"]["by"] in ids:
		out.append("no machine opens the bin")
	if float(row["deck"]["rise_deg"]) <= 0.0 or float(row["deck"]["rise_deg"]) > RAMP_MAX_DEG:
		out.append("the deck is no ramp a ball can climb")
	return out


# `ctx_ref` may be null: the rules and the solids need only the ground.
func setup(ctx_ref, row: Dictionary, ground: Callable, gravity: float) -> void:
	name = "ThrowLine"
	top_level = true
	transform = Transform3D.IDENTITY
	_ctx = ctx_ref
	_rng.seed = hash(row["id"])
	machines = ThrowMachines.new()
	add_child(machines)
	machines.setup(row["machines"], ground, gravity)
	for m in machines.machines:
		_build_machine(m)
	for m in row["machines"]:
		if m.get("invites", false):
			_first = m["id"]
	_call(_first)
	_bin = row["bin"]
	_build_bin(ground)
	var ramp: Dictionary = row["deck"]
	deck = TipDeck.new()
	add_child(deck)
	deck.setup(Vector2(ramp["at"][0], ramp["at"][1]), Vector2(ramp["size"][0], ramp["size"][1]), deg_to_rad(float(ramp["yaw_deg"])),
		deg_to_rad(float(ramp["rise_deg"])), ground)
	_box(deck, Vector3(float(ramp["size"][0]), 0.3, float(ramp["size"][1])), Vector3(0.0, -0.16, float(ramp["size"][1]) * 0.5), 1)


func _physics_process(delta: float) -> void:
	if _ctx == null or _ctx.player == null:
		return
	var player = _ctx.player
	if _ctx.camera != null and _ctx.camera.cam != null:
		see_through(_ctx.camera.cam.global_position, player.ball_position())
	if player.is_frozen() or player.in_set_piece():
		step(delta, Vector3.INF, Vector3.ZERO)
		return
	var aim: Vector3 = player.held_heading()
	if aim.length() < 0.1:
		aim = -player.drive_basis.z
	var push := step(delta, player.ball_position(), player.state.velocity, aim, player.intent.shift_pressed)
	if push != Vector3.ZERO:
		# Told first: a launch ends the landing bonus, which would otherwise be taken back out of the throw.
		_ctx.events.world_fact.emit("kicker_launch", player.ball_position())
		player.add_velocity(push)


# One tick. Returns what the machine adds to the ball's velocity, or zero.
func step(delta: float, ball: Vector3, velocity: Vector3, aim := Vector3.ZERO, pressed := false) -> Vector3:
	fill = minf(fill + delta / float(_bin["refill_s"]), 1.0)
	_heap.scale.y = maxf(fill, 0.02)
	deck.step(delta)
	_animate(delta)
	if mouth != null:
		mouth.step(delta)
	for id in _marks:
		_marks[id].step(delta)
	_ring(delta)
	_roll_arrows(delta)
	if not ball.is_finite():
		return Vector3.ZERO
	var hit := machines.step(delta, ball, velocity, aim, pressed)
	if machines.chain == 0 and called() != _first:
		_call(_first)
	if hit.is_empty():
		return Vector3.ZERO
	_moving[hit["id"]] = KICK_S
	if mouth != null and mouth.get_parent().name == hit["id"]:
		mouth.bite()
	_call(_after(hit["id"]))
	if not hit.has("late"):
		_ring_in = RING_S
	var level: int = hit["level"]
	if hit["timed"]:
		_answer(hit)
	if not hit.has("late"):
		_sound(String(VOICE[hit["kind"]]), hit["at"], LADDER_DB[level], 1.0)
		_sound(RUNG, hit["at"], LADDER_DB[level], LADDER_PITCH[level])
	if _ctx != null and _ctx.camera != null:
		_ctx.camera.shake(SHAKE * (1.0 + level) * (1.6 if hit["timed"] else 1.0), 0.2)
	if hit["id"] == _bin["by"] and not hit.has("late") and hit["chain"] >= int(_bin["needs"]):
		_open()
	thrown.emit(hit)
	return hit["velocity"] - velocity


func _ring(delta: float) -> void:
	if _ring_in <= 0.0:
		return
	_ring_in -= delta
	if _ring_in <= 0.0 and called() != "":
		_sound(RUNG, _marks[called()].global_position + Vector3.UP * ThrowMark.PLATE_Y, RING_DB, LADDER_PITCH[mini(machines.chain, LADDER_PITCH.size() - 1)])


func _roll_arrows(delta: float) -> void:
	_run = fmod(_run + delta * ARROW_MPS, ARROW_GAP)
	var half := ARROW_GAP * _arrows.size() * 0.5
	for i in _arrows.size():
		var x := -half + i * ARROW_GAP + _run
		_arrows[i].position.x = x
		# They grow out of one drum and go into the other.
		_arrows[i].scale = Vector3.ONE * clampf((half - absf(x)) / ARROW_GAP, 0.01, 1.0)


# Takes out of the picture, but not out of its shadow, each machine that the lens is behind or inside of while the ball
# is in front, and the mouth of one that is not to be hit now when the lens comes into it.
func see_through(lens: Vector3, ball: Vector3) -> void:
	for m in machines.machines:
		var row: Dictionary = m["row"]
		var id := String(row["id"])
		var body: Node3D = get_node(id)
		var eye := body.to_local(lens)
		var slack := LENS_SLACK if _clear.get(id, false) else 0.0
		var half := float(row["size"][0]) * 0.5 + 2.0 + slack
		var face := float(row["size"][2]) * 0.5
		var hides := absf(eye.x) < half and eye.z > -LENS_BACK - slack and eye.z < face + LENS_FRONT + slack and body.to_local(ball).z > 0.0
		_leave_out(id, body, hides)
		if mouth != null and row.get("invites", false):
			slack = LENS_SLACK if _clear.get("mouth", false) else 0.0
			var inside: bool = not _marks[id].lit and absf(eye.x) < half + MOUTH_REACH and absf(eye.z) < MOUTH_REACH + slack
			_leave_out("mouth", mouth, hides or inside)


func _leave_out(key: String, node: Node3D, out: bool) -> void:
	if _clear.get(key, false) == out:
		return
	_clear[key] = out
	for view: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		if key != "mouth" and mouth != null and mouth.is_ancestor_of(view):
			continue
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if out else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


# The machine whose lamp burns.
func called() -> String:
	for id in _marks:
		if _marks[id].lit:
			return id
	return ""


func _call(id: String) -> void:
	for other in _marks:
		_marks[other].light(other == id)
	if mouth != null:
		mouth.asks = id == _first


# Whom a machine throws to first. The last one throws to no machine, and there the line begins again.
func _after(id: String) -> String:
	for m in machines.machines:
		if m["row"]["id"] == id and m["row"]["next"][0] is String:
			return m["row"]["next"][0]
	return _first


# A well-timed boost: one more voice over the machine's own, and sparks off the face, along the throw.
func _answer(hit: Dictionary) -> void:
	_sound(TIMED_VOICE, hit["at"], LADDER_DB[hit["level"]] + TIMED_DB, LADDER_PITCH[hit["level"]])
	var pieces = _ctx.get("destructibles") if _ctx != null else null
	if is_instance_valid(pieces):
		pieces.spawn_sparks(hit["at"] - hit["normal"], SPARKS, (hit["velocity"] as Vector3).normalized(), SPARK_MPS, false)


# The deck comes up once and stays. The bin pours what has gathered in it since it was last emptied.
func _open() -> void:
	deck.rise_now()
	if fill < EMPTY_SHARE:
		return
	var share := fill
	fill = 0.0
	poured += 1
	var line: Dictionary = _bin["pour"]
	var from := Vector3(line["from"][0], deck.global_position.y + 0.6, line["from"][1])
	var to := Vector3(line["to"][0], from.y, line["to"][1])
	_sound("rock_grind_dust_hiss", _heap.global_position, 0.0, 1.0)
	if _ctx == null or _ctx.get("build") == null:
		return
	var way := (to - from).normalized()
	_ctx.build.scrap.drop_line(from, way, from.distance_to(to), ceili(float(_bin["scrap"]) * share), _rng)
	_ctx.build.scrap.drop_cogs_line(from, way, from.distance_to(to), ceili(float(_bin["cogs"]) * share))


func _build_machine(m: Dictionary) -> void:
	var row: Dictionary = m["row"]
	var size := Vector3(row["size"][0], row["size"][1], row["size"][2])
	var body := StaticBody3D.new()
	body.name = String(row["id"])
	body.position = Vector3(m["at"].x, m["base"], m["at"].y)
	body.rotation.y = deg_to_rad(float(row["face_deg"]))
	_solid(body, size - Vector3(INSET_M, 0.0, INSET_M) * 2.0, Vector3(0.0, size.y * 0.5, 0.0))
	add_child(body)
	var part := Node3D.new()
	part.name = "Part"
	body.add_child(part)
	if row.get("invites", false):
		mouth = ThrowMouth.new()
		body.add_child(mouth)
		# A machine may reach on past its mouth, so that no ball slips by at that end.
		var asks: Dictionary = row.get("mouth", {"off": 0.0, "wide": size.x})
		mouth.position.x = float(asks["off"])
		mouth.setup(Vector3(float(asks["wide"]), size.y, size.z))
	# In the belt's own face, which lies open; on the front of the others, which are shut.
	var mark := ThrowMark.new()
	body.add_child(mark)
	mark.setup(part, float(row.get("mouth", {"off": 0.0})["off"]), size.z * 0.5 + (-0.29 if row["kind"] == "belt" else 0.05),
		-size.z * 0.5 - 0.9, 17.0 if row["kind"] == "stamp" else ThrowMark.HIGH)
	_marks[String(row["id"])] = mark
	match row["kind"]:
		"belt":
			for side in [-1.0, 1.0]:
				_drum(body, size.z * 0.75, size.y + 0.8, Vector3(side * (size.x * 0.5 - size.z * 0.5), (size.y + 0.8) * 0.5, 0.0), 2)
			_box(part, Vector3(size.x - 1.0, size.y * 0.6, size.z * 0.5), Vector3(0.0, size.y * 0.5, 0.0), 0)
			for i in int((size.x - 2.0) / ARROW_GAP):
				_arrows.append(_arrow(part, Vector3(0.0, size.y * 0.5, size.z * 0.25 + 0.03)))
		"buffer":
			_box(part, Vector3(size.x, size.y, 0.5), Vector3(0.0, size.y * 0.5, size.z * 0.5 - 0.25), 1)
			for k in 3:
				for ring in 4:
					_drum(body, 0.7, 0.18, Vector3((k - 1) * size.x * 0.33, size.y * 0.5, size.z * 0.5 - 0.7 - ring * 0.45), 2, true)
			_box(body, Vector3(size.x * 0.8, size.y * 0.8, 0.8), Vector3(0.0, size.y * 0.4, -size.z * 0.5 - 0.8), 0)
		"stamp":
			_box(body, size * Vector3(1.0, 0.45, 1.0), Vector3(0.0, size.y * 0.225, 0.0), 0)
			for side in [-1.0, 1.0]:
				_box(body, Vector3(0.9, 13.0, 0.9), Vector3(side * (size.x * 0.5 - 0.65), 6.5, 0.0), 2)
				_solid(body, Vector3(0.9, 13.0, 0.9), Vector3(side * (size.x * 0.5 - 0.65), 6.5, 0.0))
			_box(body, Vector3(size.x, 1.0, 1.6), Vector3(0.0, 13.0, 0.0), 2)
			_box(part, Vector3(size.x * 0.7, 2.4, size.z * 0.8), Vector3(0.0, 8.0, 0.0), 1)
			_box(part, Vector3(1.0, 6.0, 1.0), Vector3(0.0, 11.0, 0.0), 1)
		"tipple":
			_box(part, Vector3(size.x, size.y, 0.6), Vector3(0.0, size.y * 0.5, size.z * 0.5 - 0.3), 1)
			_drum(body, 0.6, size.x + 1.2, Vector3(0.0, 0.5, 0.0), 2, false, true)


func _build_bin(ground: Callable) -> void:
	var at := Vector3(_bin["at"][0], 0.0, _bin["at"][1])
	at.y = float(ground.call(at.x, at.z))
	var body := StaticBody3D.new()
	body.name = "Bin"
	body.position = at
	body.rotation.y = deg_to_rad(float(_bin["yaw_deg"]))
	add_child(body)
	# One round mast at the side: four legs under the bin stood in the way of balls that roll through there.
	_drum(body, MAST_R, 9.6, Vector3(0.0, 4.8, MAST_OUT), 2)
	_solid_round(body, MAST_R, 9.6, Vector3(0.0, 4.8, MAST_OUT))
	for x in [-2.4, 2.4]:
		_box(body, Vector3(0.5, 0.6, MAST_OUT + 2.6), Vector3(x, 6.6, (MAST_OUT - 2.6) * 0.5), 2)
	_box(body, Vector3(5.4, 0.8, 0.8), Vector3(0.0, 6.6, MAST_OUT), 2)
	_box(body, Vector3(7.6, 0.4, 5.4), Vector3(0.0, 7.0, 0.0), 0)
	_solid(body, Vector3(7.6, 3.2, 5.4), Vector3(0.0, 8.4, 0.0))
	for x in [-3.7, 3.7]:
		_box(body, Vector3(0.3, 3.0, 5.4), Vector3(x, 8.5, 0.0), 0)
	_box(body, Vector3(7.6, 3.0, 0.3), Vector3(0.0, 8.5, -2.6), 0)
	_heap = Node3D.new()
	_heap.position.y = 7.2
	body.add_child(_heap)
	_box(_heap, Vector3(6.9, 3.4, 4.8), Vector3(0.0, 1.7, 0.0), 1)


# Out on the hit and back, the same at any frame rate. Only what is seen moves; the solid stands still.
func _animate(delta: float) -> void:
	for id in _moving.keys():
		var left: float = _moving[id] - delta
		var part := get_node("%s/Part" % id) as Node3D
		var out := sin(PI * clampf(left / KICK_S, 0.0, 1.0))
		match _kind(id):
			"belt", "buffer":
				part.position = Vector3(0.0, 0.0, out * 1.1)
			"stamp":
				part.position = Vector3(0.0, -out * 4.0, 0.0)
			"tipple":
				part.rotation.x = out * 0.9
		if left <= 0.0:
			_moving.erase(id)
		else:
			_moving[id] = left


func _kind(id: String) -> String:
	for m in machines.machines:
		if m["row"]["id"] == id:
			return m["row"]["kind"]
	return ""


func _solid(body: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var holder := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	holder.shape = shape
	holder.position = at
	body.add_child(holder)


func _solid_round(body: StaticBody3D, radius: float, length: float, at: Vector3) -> void:
	var holder := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = length
	holder.shape = shape
	holder.position = at
	body.add_child(holder)


func _arrow(parent: Node3D, at: Vector3) -> Node3D:
	var arrow := Node3D.new()
	arrow.position = at
	parent.add_child(arrow)
	for side in [-1.0, 1.0]:
		var bar := MeshInstance3D.new()
		bar.mesh = BoxMesh.new()
		bar.mesh.size = Vector3(1.5, 0.42, 0.06)
		bar.material_override = Palette.solid(ThrowMark.LIGHT, ThrowMark.LIGHT_GLOW)
		bar.position = Vector3(0.0, side * 0.42, 0.0)
		bar.rotation.z = -side * PI * 0.25
		arrow.add_child(bar)
	return arrow


func _box(parent: Node3D, size: Vector3, at: Vector3, grey: int) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_show(parent, mesh, at, grey)


func _drum(parent: Node3D, radius: float, length: float, at: Vector3, grey: int, facing := false, lying := false) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	var view := _show(parent, mesh, at, grey)
	if facing:
		view.rotation.x = PI * 0.5
	if lying:
		view.rotation.z = PI * 0.5


func _show(parent: Node3D, mesh: Mesh, at: Vector3, grey: int) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = Palette.solid(GREYS[grey])
	view.position = at
	parent.add_child(view)
	return view


func _sound(kind: String, at: Vector3, db: float, pitch: float) -> void:
	var presentation = _ctx.root.get("presentation") if _ctx != null else null
	if presentation != null and presentation.audio != null:
		presentation.audio.play_at(kind, at, db, pitch)
