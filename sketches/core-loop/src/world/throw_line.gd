extends Node3D

# One park's line of throwing machines (throw_machines.gd holds the rules), the bin at its end and the deck
# that comes up as a ramp the first time a full line reaches it. How a machine looks is throw_rig.gd's.

const PartBox := preload("res://src/core/part_box.gd")
const ThrowMachines := preload("res://src/world/throw_machines.gd")
const ThrowMouth := preload("res://src/world/throw_mouth.gd")
const ThrowMark := preload("res://src/world/throw_mark.gd")
const TipDeck := preload("res://src/world/tip_deck.gd")
const ThrowRig := preload("res://src/world/throw_rig.gd")
const ThrowPointer := preload("res://src/world/throw_pointer.gd")
const ThrowLook := preload("res://src/world/throw_look.gd")
const ThrowYard := preload("res://src/world/throw_yard.gd")

# Beside the layout, not in it: nothing here shapes the ground, so moving a machine makes no baked map stale.
const ROWS := "res://src/world/park/throws/%s.json"
const RAMP_MAX_DEG := 22.0

# After a throw: who threw, how many in this line so far, and the velocity it gave.
signal thrown(hit: Dictionary)

# The solid stands this far inside the face the ball is thrown from, so the throw always comes first.
const INSET_M := 0.12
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
# A machine between the lens and the ball is left out of the picture. The camera itself is left alone.
const LENS_BACK := 14.0
const LENS_FRONT := 1.2
const LENS_SLACK := 0.6
const MOUTH_REACH := 6.0
# A piece this near to the line from the lens to the ball is in the way; the line ends in front of the ball.
const GAP_M := 0.3
const BALL_M := 1.4
const HOLD_S := 0.3
# With the lens this far from every machine none can stand between it and the ball. What had been left out is back
# HOLD_S later, and from then on nothing is asked.
const VIEW_M := 100.0

var machines: ThrowMachines
var deck: TipDeck
# On the machine whose row has `invites`: the one a player should hit first.
var mouth: ThrowMouth
var fill := 1.0
var poured := 0

var _ctx
var _bin := {}
var _look := ThrowLook.new()
var _rigs := {}
var _pointer: ThrowPointer
var _marks := {}
var _first := ""
var _ring_in := 0.0
var _clear := {}
var _views := {}
var _held := {}
var _unclear_s := HOLD_S * 2.0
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
	_build_pointer()
	_list_views()
	_call(_first)
	_bin = row["bin"]
	_build_bin(ground)
	var ramp: Dictionary = row["deck"]
	deck = TipDeck.new()
	add_child(deck)
	deck.setup(Vector2(ramp["at"][0], ramp["at"][1]), Vector2(ramp["size"][0], ramp["size"][1]), deg_to_rad(float(ramp["yaw_deg"])),
		deg_to_rad(float(ramp["rise_deg"])), ground)
	ThrowYard.dress_deck(deck, _look)


func _physics_process(delta: float) -> void:
	if _ctx == null or _ctx.player == null:
		return
	var player = _ctx.player
	if _ctx.camera != null and _ctx.camera.cam != null:
		clear_view(_ctx.camera.cam.global_position, player.ball_position(), delta)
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
	for id in _rigs:
		_rigs[id].step(delta)
	if _pointer != null:
		_pointer.step(delta)
	if mouth != null:
		mouth.step(delta)
	for id in _marks:
		_marks[id].step(delta)
	_ring(delta)
	if not ball.is_finite():
		return Vector3.ZERO
	var hit := machines.step(delta, ball, velocity, aim, pressed)
	if machines.chain == 0 and called() != _first:
		_call(_first)
	if hit.is_empty():
		return Vector3.ZERO
	_rigs[hit["id"]].hit()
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


# Takes out of the picture, but not out of its shadow, each machine that the lens is behind or inside of while the ball
# is in front, each one that stands between the two from any side, and the mouth of one that is not to be hit now when
# the lens comes into it. A leaf of the mouth or the signal arm goes alone when it alone is in the way.
func see_through(lens: Vector3, ball: Vector3, delta := INF) -> void:
	var near := ball.move_toward(lens, BALL_M)
	for m in machines.machines:
		var row: Dictionary = m["row"]
		var id := String(row["id"])
		var body: Node3D = get_node(id)
		var eye := body.to_local(lens)
		var slack := LENS_SLACK if _clear.get(id, false) else 0.0
		var half := float(row["size"][0]) * 0.5 + 2.0 + slack
		var face := float(row["size"][2]) * 0.5
		var hides := absf(eye.x) < half and eye.z > -LENS_BACK - slack and eye.z < face + LENS_FRONT + slack and body.to_local(ball).z > 0.0
		hides = hides or _views[_rigs[id]].any(_between.bind(lens, near))
		_clear[id] = hides
		for view in _views[_rigs[id]] + _views[_marks[id]]:
			_leave_out(view, hides, delta)
		if mouth != null and row.get("invites", false):
			slack = LENS_SLACK if _clear.get("mouth", false) else 0.0
			var inside: bool = not _marks[id].lit and absf(eye.x) < half + MOUTH_REACH and absf(eye.z) < MOUTH_REACH + slack
			_clear["mouth"] = hides or inside
			for view in _views[mouth]:
				_leave_out(view, hides or inside or _between(view, lens, near), delta)
		if _pointer != null and id == _first:
			for view in _views[_pointer]:
				_leave_out(view, hides or _between(view, lens, near), delta)


func clear_view(lens: Vector3, ball: Vector3, delta: float) -> void:
	_unclear_s = HOLD_S * 2.0 if _any_within(lens, VIEW_M) else _unclear_s - delta
	if _unclear_s > 0.0:
		see_through(lens, ball, delta)


func _any_within(lens: Vector3, far: float) -> bool:
	for m in machines.machines:
		if (get_node(String(m["row"]["id"])) as Node3D).global_position.distance_squared_to(lens) < far * far:
			return true
	return false


# What is out already stays out a little longer, so that nothing flickers at the edge.
func _between(view: GeometryInstance3D, from: Vector3, to: Vector3) -> bool:
	var room := GAP_M + (LENS_SLACK if _is_out(view) else 0.0)
	var back := view.global_transform.affine_inverse()
	return PartBox.of(view).grow(room).intersects_segment(back * from, back * to) != null


func _is_out(view: GeometryInstance3D) -> bool:
	return view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


# It comes back only when nothing has asked it away for HOLD_S, so a piece never blinks.
func _leave_out(view: GeometryInstance3D, asked: bool, delta: float) -> void:
	_held[view] = HOLD_S if asked else _held.get(view, 0.0) - delta
	var out: bool = _held[view] > 0.0
	if _is_out(view) != out:
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if out else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


# After everything is built: the plate of a machine hangs in its rig, so it goes with it.
func _list_views() -> void:
	for node: Node in _rigs.values() + _marks.values() + [mouth, _pointer]:
		if node != null:
			_views[node] = node.find_children("*", "GeometryInstance3D", true, false)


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
	if _pointer != null:
		_pointer.points = id == _after(_first) and id != _first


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
	var rig := ThrowRig.new()
	body.add_child(rig)
	rig.setup(row["kind"], size, _look)
	_rigs[String(row["id"])] = rig
	if row["kind"] == "stamp":
		for side in [-1.0, 1.0]:
			_solid(body, Vector3(0.9, 13.0, 0.9), Vector3(side * (size.x * 0.5 - 0.65), 6.5, 0.0))
	if row.get("invites", false):
		mouth = ThrowMouth.new()
		body.add_child(mouth)
		# A machine may reach on past its mouth, so that no ball slips by at that end.
		var asks: Dictionary = row.get("mouth", {"off": 0.0, "wide": size.x})
		mouth.position.x = float(asks["off"])
		mouth.setup(Vector3(float(asks["wide"]), size.y, size.z), _look)
	var mark := ThrowMark.new()
	body.add_child(mark)
	mark.setup(rig.plate_host(), _look, float(row.get("mouth", {"off": 0.0})["off"]), rig.plate_z(), -size.z * 0.5 - 0.9,
		17.0 if row["kind"] == "stamp" else ThrowMark.HIGH)
	_marks[String(row["id"])] = mark


# On the end of the first machine that is nearer to the one it throws to.
func _build_pointer() -> void:
	if _first == "" or _after(_first) == _first:
		return
	var body: Node3D = get_node(_first)
	var long: float = machines.machines.filter(func(m): return m["row"]["id"] == _first)[0]["row"]["size"][0]
	var way := body.to_local((get_node(_after(_first)) as Node3D).global_position)
	var foot := Vector3(signf(way.x) * (long * 0.5 - 2.6), 0.0, -2.6)
	_pointer = ThrowPointer.new()
	body.add_child(_pointer)
	_pointer.setup(foot, way - foot, _look)


func _build_bin(ground: Callable) -> void:
	var at := Vector3(_bin["at"][0], 0.0, _bin["at"][1])
	at.y = float(ground.call(at.x, at.z))
	var body := StaticBody3D.new()
	body.name = "Bin"
	body.position = at
	body.rotation.y = deg_to_rad(float(_bin["yaw_deg"]))
	add_child(body)
	# One round mast at the side: four legs under the bin stood in the way of balls that roll through there.
	_solid_round(body, MAST_R, 9.6, Vector3(0.0, 4.8, MAST_OUT))
	_solid(body, Vector3(7.6, 3.2, 5.4), Vector3(0.0, 8.4, 0.0))
	_heap = ThrowYard.dress_bin(body, _look, MAST_R, MAST_OUT)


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


func _sound(kind: String, at: Vector3, db: float, pitch: float) -> void:
	var presentation = _ctx.root.get("presentation") if _ctx != null else null
	if presentation != null and presentation.audio != null:
		presentation.audio.play_at(kind, at, db, pitch)
