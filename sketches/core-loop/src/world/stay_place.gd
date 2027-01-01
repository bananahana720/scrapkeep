extends Node3D

# Stay or go: one thing in a park that a ball hits on purpose to raise the stakes, up to three steps (a park's
# stay_rows entry). Each step sends more machines, from a place you can see, and makes every job done after it leave a
# find in the pot. The pot is paid at once when the Warden falls. The step shows as a big piece that moves into place,
# so it can be counted from anywhere without a word. Leaving it alone is always fine.
# The wheel you hit turns while a hit counts. It stands still while none does, as in a park with no room for the machines,
# and turns again when one does. When none will count any more a pale plate with a tick closes it.
# The machines are the price of a step. They come before the ordinary ones, which wait while the park is full; a wave
# that finds no room to land is sent again; and a step nobody can come for is not raised. The park's own hard limit
# holds for them too: what does not fit comes when there is room.
# It takes hits until the Warden fight begins: a step has to stand through the park, not just the last blow.
# A row can own an event instead. Then the first step starts that event and always may; each later one, while the event
# still waits, gives it its whole warning again; and the pot is paid when what came down lies still, or when the Warden
# falls before it began. Whoever leaves the park while it still comes down is paid on leaving. Whoever stops hitting
# gets the event. The event shows the steps itself, so its row needs no pieces.
# The low masts of its cloths have no body either: a ball goes through and they fly apart. Their cloth then lies on the
# ground, and one that is raised later opens there. A step stands without its mast.
# It has no body and never touches the ball. Nothing here is saved: a stage entered again starts at step 0.

const Activities := preload("res://src/world/activities.gd")
const Director := preload("res://src/world/director.gd")
const CraftMeshes := preload("res://src/core/craft_prop_meshes.gd")
const LoopTally := preload("res://src/core/loop_tally.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const SluiceWheel := preload("res://src/world/sluice_wheel.gd")
const Lean := preload("res://src/core/lean.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const StayMast := preload("res://src/world/stay_mast.gd")
const StaySail := preload("res://src/world/stay_sail.gd")

const MODEL_PATH := "res://assets/models/%s.glb"
const HIT_UP_M := 5.0
const HIT_DOWN_M := 2.0
# The ball has to leave by this much before it can hit again, so rolling on the spot is one hit.
const LEAVE_M := 3.0
# Where the ball meets the post, for each metre the model is drawn to its own, and how far post and wheel lean.
const POST_M := 0.5
const LEANS := 0.34
const RAISE_S := 2.4
const FIRST_CALL_S := 1.5
const FULL_RETRY_S := 4.0
# A wave is looked for again this long after it was called: it lands after Director.ARRIVAL.
const LANDED_S := Director.ARRIVAL + 0.2
# Closer to the machines' place than this, the way they come from is the way from the thing you hit.
const FROM_NEAR_M := 12.0
const IDLE_TURN := 0.5
const RAISE_TURN := 7.0
# So often the wheel looks whether a hit would count.
const LOOK_S := 0.2
const FURLED := 0.07
const FURLED_BELLY := 0.3
# A cloth hangs this far in front of its stand, on the side of the thing you hit.
const SAIL_OUT_M := 1.1
# A mast up to this height that carries a cloth breaks when a ball goes through it, and its cloth comes down.
const BREAKS_M := 20.0
const DROP_S := 0.9
const LIE_M := 0.3
const LIE_BELLY := 0.4
const DISC_TOP := 0.55
# The plate that closes the wheel, in the model's own metres: over the spokes, inside the rim, in front of the hub.
const PLATE_AT := Vector3(0.0, 0.0, 0.3)
const PLATE_R := 1.06
const PLATE_THICK := 0.12
const TICK := [Vector2(-0.5, 0.0), Vector2(-0.12, -0.4), Vector2(0.58, 0.47)]
const TICK_WIDE := 0.24
const CLOSE_S := 0.5

signal raised(step: int)
signal paid(step: int, finds: Array)

var step := 0
var pot: Array[String] = []

var _ctx
var _row := {}
var _hit := {}
var _hit_at := Vector3.ZERO
var _near := true
var _company: Array[Dictionary] = []
var _calls: Array[Dictionary] = []
var _pieces: Array[Dictionary] = []
var _wheel: Node3D
var _lean: Lean
var _warden_fell := false
var _look := 0.0
var _counts := false
var _closed := 0.0
var _plate: Node3D
var _still := -1.0
var _over := false


static func rows_in(park: Dictionary) -> Array:
	return park.get("stay_rows", [])


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Stay_" + String(row.id)
	top_level = true
	_ctx = ctx_ref
	_row = row
	_hit = row["hit"]
	_hit_at = _ground(_hit.at)
	for group in row.company:
		_company.append({"row": group, "left": 0.0, "due": 0, "calls": 0, "name": "stay_%d#" % _company.size(), "tag": ""})
	for call_row in row.calls:
		_calls.append({"row": call_row, "left": 0.0, "done": false})
	_ctx.events.activity_done.connect(_on_job_done)
	_ctx.events.beacon_unsealed.connect(_on_warden_down)
	_ctx.events.event_started.connect(_on_event_started)
	# The way out is taken: that is before the cleared stage is saved or left.
	_ctx.events.flow_changed.connect(func(state: String): if state == "launch": _on_leaving())
	for i in row.get("stands", []).size():
		if _breaks(row.stands[i]):
			_stand_mast(row.stands[i], "%s_mast_%d" % [row.id, i + 1], draw)
	if draw:
		_build()


func hit_at() -> Vector3:
	return _hit_at


func steps() -> int:
	return (_row.steps as Array).size()


# How far the piece of a step has come, 0 at rest and 1 in place.
func shown(index: int) -> float:
	return float(_pieces[index].t) if index < _pieces.size() else 0.0


# How far the piece of a step has come down with its mast, 0 in place and 1 on the ground.
func fallen(index: int) -> float:
	return float(_pieces[index].down) if index < _pieces.size() else 0.0


func is_over() -> bool:
	return _over


# How far the plate over the wheel has closed, 0 open and 1 shut: no hit counts here any more.
func closed() -> float:
	return _closed


func can_raise() -> bool:
	if _over or step >= steps():
		return false
	if _row.has("event") and step == 0:
		return _ctx.flow.in_stage() and _finds_room()
	return _standing() and not _ctx.flow.engaged() and not _ctx.flow.warden_held() and _ctx.player.tuning.option("overtime") == "on" \
		and _kind_for({}) != "" and _finds_room()


# Whether no hit will ever count here again. An event's first step still may when the Warden has fallen.
func _finished() -> bool:
	return _over or step >= steps() or _warden_fell and not (_row.has("event") and step == 0)


# The machines of a step, one group of them for each kind.
func _coming(at_step: int) -> Array:
	return _company.filter(func(group): return int(group.row.from_step) == at_step)


# Who stays asked for more, so more come than a park holds otherwise.
const STAY_MORE := 8


# How many machines the park still takes, with those on their way.
func _room() -> int:
	var director: Director = _world().director
	# What counts as held stops at the limit, the living go past it.
	var held: int = _world().director_held()
	return director.total_cap() + STAY_MORE - maxi(held, director.alive_in_all) - director.arrivals.size()


# Whether each group of the next step finds room for one machine at least, after those before it.
func _finds_room() -> bool:
	var coming := _coming(step + 1)
	if coming.is_empty():
		return true
	var room := _room()
	for group in coming:
		if room <= 0:
			return false
		room -= mini(int(group.row.count), room)
	return true


func raise() -> bool:
	if not can_raise():
		return false
	var coming := _coming(step + 1)
	for group in coming:
		group.due = int(group.row.count)
		group.tag = ""
	if not coming.all(func(group): return _call_wave(group)) \
			or _row.has("event") and not _world().reach_event_step(String(_row.event.id), step + 1):
		for group in coming:
			_world().director.call_off(group.tag)
		return false
	step += 1
	if _row.steps[step - 1].find != "none":
		_world().director.trigger_risk_beacon()
		if _row.has("event"):
			pot.append(String(_row.steps[step - 1].find))
	for call_row in _calls:
		if int(call_row.row.from_step) == step:
			call_row.left = FIRST_CALL_S
	for strike in _row.get("strikes", []):
		if int(strike.from_step) == step and _world().strike_field() != null:
			_world().strike_field().add_point(_ground(strike.at))
	LoopTally.note(_ctx.run, "overtime")
	_ctx.events.world_fact.emit("overtime_rung", _hit_at)
	raised.emit(step)
	return true


func _standing() -> bool:
	return _ctx.flow.in_stage() and _ctx.flow.sealed and is_instance_valid(_ctx.flow.warden)


func _world() -> Variant:
	return _ctx.root.world


func _ground(at: Array) -> Vector3:
	return Vector3(at[0], _ctx.terrain.height(at[0], at[1]), at[1])


func _physics_process(delta: float) -> void:
	_move_pieces(delta)
	_feel_ball(delta)
	if _still >= 0.0 and _ctx.flow.in_stage():
		_still -= delta
		if _still < 0.0:
			_pay()
	if not (_standing() or _row.has("event") and _ctx.flow.in_stage()):
		return
	_watch_ball(_ctx.player.shown_position(), _ctx.player.state.velocity.length())
	if step > 0 and not _over and _standing() and _ctx.can_spawn():
		_send(delta)


# Every touch is answered, also the one that raises nothing: too slow, too early, or after the last step.
func _feel_ball(delta: float) -> void:
	if _lean == null or _ctx.flow == null or not _ctx.flow.in_stage():
		return
	_lean.step(delta)
	var velocity: Vector3 = _ctx.player.state.velocity
	var off: Vector3 = _ctx.player.shown_position() - _hit_at
	var share := _lean.touched(off, velocity, Tuning.RADIUS + POST_M * float(_hit.scale), HIT_UP_M)
	if share > 0.0:
		_lean.knock(velocity, share)
		_ctx.events.world_fact.emit("wheel_knocked", _ctx.player.shown_position())


func _watch_ball(ball: Vector3, speed: float) -> void:
	var flat := Vector2(ball.x - _hit_at.x, ball.z - _hit_at.z).length()
	var up := ball.y - _hit_at.y
	var reach := float(_hit.reach_m)
	if flat > reach + LEAVE_M or up > HIT_UP_M + LEAVE_M or up < -HIT_DOWN_M - LEAVE_M:
		_near = false
	elif not _near and flat <= reach and up <= HIT_UP_M and up >= -HIT_DOWN_M \
			and speed >= Activities.RAM_MIN_PER_CRUISE * _ctx.player.tuning.tier_cruise():
		_near = true
		raise()


func _send(delta: float) -> void:
	for group in _company:
		if int(group.row.from_step) > step:
			continue
		group.left -= delta
		if group.left <= 0.0:
			_see_wave(group)
	for call_row in _calls:
		if call_row.done or int(call_row.row.from_step) > step:
			continue
		call_row.left -= delta
		if call_row.left <= 0.0:
			# A row that runs already, or waits for its clear ground, is asked again later.
			var started: bool = _world().events.trigger_event(String(call_row.row.event))
			var every := float(call_row.row.every_s)
			call_row.done = started and every <= 0.0
			call_row.left += every if started else FULL_RETRY_S


# A wave is due until every machine of it has landed: one that finds the ball too close to its landing place is gone
# without a word, and is called again. The next wave sends only what no longer stands. A call is counted once.
func _see_wave(group: Dictionary) -> void:
	if group.tag != "":
		if _world().director.on_the_way(group.tag) > 0:
			group.left = LANDED_S
			return
		group.due = maxi(0, group.due - _world().director.landed(group.tag))
		group.tag = ""
		if group.due == 0:
			group.left = float(group.row.every_s)
			return
	elif group.due == 0:
		group.due = maxi(0, int(group.row.count) - _standing_of(group.name))
	if group.due == 0 or not _call_wave(group):
		group.left = FULL_RETRY_S


# The director warns, finds safe ground and lands them, on the side of the ball that faces their place. It looks from
# where a rolling ball will be when they land, then from where it is now, and for a ball in the open air from this place.
func _call_wave(group: Dictionary) -> bool:
	var director = _world().director
	var kind := _kind_for(group.row)
	var room := _room()
	if kind == "" or room <= 0:
		return false
	group.calls += 1
	group.tag = "%s%d." % [group.name, group.calls]
	var at: Vector3 = _ctx.player.shown_position()
	var going: Vector3 = _ctx.player.planar_velocity() * Director.ARRIVAL
	for ball: Vector2 in [Vector2(at.x + going.x, at.z + going.z), Vector2(at.x, at.z), Vector2(_hit_at.x, _hit_at.z)]:
		if director.request_arrivals(kind, mini(group.due, room), ball, way(group.row, ball), "", group.tag) > 0:
			group.left = LANDED_S
			return true
	return false


# A camp that is broken stops its kind, so another of this place's kinds comes instead, or one the park still sends.
func _kind_for(group: Dictionary) -> String:
	var kinds: Array = (_row.company as Array).map(func(other): return other.kind)
	return _world().director.kind_that_comes([group.kind] + kinds if group.has("kind") else kinds)


# How many machines of a wave, or of all waves of a group, stand in the park.
func _standing_of(tag: String) -> int:
	return get_tree().get_nodes_in_group("enemy").filter(func(enemy): return String(enemy.get_meta("called_by", "")).begins_with(tag)).size()


func way(group: Dictionary, ball: Vector2) -> Vector2:
	var from := Vector2(group.from[0], group.from[1])
	if from.distance_to(ball) > FROM_NEAR_M:
		return (from - ball).normalized()
	return (from - Vector2(_hit_at.x, _hit_at.z)).normalized()


func _on_job_done(_id: String, _at: Vector3) -> void:
	if step > 0 and _standing() and not _row.has("event"):
		pot.append(String(_row.steps[step - 1].find))


func _on_warden_down(_stage: int) -> void:
	_warden_fell = true
	# A fight near by holds an event of its own back. If it has not begun by now, the stay is paid here and is over; the
	# event still comes. One that has begun is paid when it lies still.
	if step > 0 and not _over:
		_over = _row.has("event")
		_pay()


func _on_event_started(id: String) -> void:
	if _row.has("event") and id == String(_row.event.id) and step > 0 and not _over:
		_over = true
		_still = float(_row.event.still_s)


func _on_leaving() -> void:
	if _still >= 0.0:
		_still = -1.0
		_pay(true)


# A panel lies where the ball is and is picked up. Whoever is on the way out could not pick it up any more, so they get it.
func _pay(leaving := false) -> void:
	var at: Vector3 = _ctx.player.shown_position()
	var finds := pot.duplicate()
	var last := (_row.steps as Array).slice(0, step).filter(func(row): return row.find != "none").size()
	_world().director.clear_risk_beacons()
	if last > 0:
		_ctx.build.overtime_paid(at, last, finds, leaving)
		_ctx.events.world_fact.emit("overtime_paid", at)
	step = 0
	pot.clear()
	paid.emit(last, finds)


func _build() -> void:
	var foot := _ground(_hit.at)
	var thing: Node3D = load(MODEL_PATH % String(_hit.model)).instantiate()
	thing.scale = Vector3.ONE * float(_hit.scale)
	thing.position = foot
	thing.rotation.y = deg_to_rad(float(_hit.yaw_deg))
	add_child(thing)
	_lean = Lean.new(thing, LEANS)
	var model := thing.find_child("Wheel", true, false) as MeshInstance3D
	_wheel = SluiceWheel.take_off(model)
	if _wheel != null:
		_plate = _build_plate(model)
	for stand in _row.get("stands", []):
		if not _breaks(stand):
			_box(stand.size, "steel").position = _ground(stand.at) + Vector3.UP * float(stand.size[1]) * 0.5
	for index in steps():
		if not _row.steps[index].has("piece"):
			continue
		var piece: Dictionary = _row.steps[index].piece
		var body: Node3D
		var piece_foot := _ground(piece.at)
		var yaw := deg_to_rad(float(piece.yaw_deg))
		if piece.look == "cloth":
			body = StaySail.build(Vector2(piece.size[0], piece.size[1]), index + 1)
			add_child(body)
			var front := Vector3.BACK.rotated(Vector3.UP, yaw)
			if front.dot(foot - piece_foot) < 0.0:
				yaw += PI
				front = -front
			piece_foot += front * SAIL_OUT_M
		else:
			body = _box(piece.size, String(piece.look))
		body.rotation.y = yaw
		_pieces.append({"row": piece, "node": body, "foot": piece_foot, "yaw": yaw, "t": 0.0, "falls": false, "down": 0.0})
		_pose(_pieces[-1])


func _breaks(stand: Dictionary) -> bool:
	return float(stand.size[1]) <= BREAKS_M and _row.steps.any(func(other): return other.has("piece") and other.piece.look == "cloth" and other.piece.at == stand.at)


func _stand_mast(stand: Dictionary, id: String, draw: bool) -> void:
	var mast := StayMast.new()
	mast.name = id
	add_child(mast)
	mast.setup(_ctx, id, _ground(stand.at), Vector3(stand.size[0], stand.size[1], stand.size[2]), draw)
	mast.broke.connect(func():
		for piece in _pieces:
			piece.falls = piece.falls or piece.row.at == stand.at)


# It sits on the stand and not on the wheel, so the tick is upright however the wheel has stopped.
func _build_plate(model: Node3D) -> Node3D:
	var plate := Node3D.new()
	plate.name = "Plate"
	plate.position = SluiceWheel.AXLE + PLATE_AT
	plate.visible = false
	model.add_child(plate)
	var cover := MeshInstance3D.new()
	var round_plate := CylinderMesh.new()
	round_plate.top_radius = PLATE_R
	round_plate.bottom_radius = PLATE_R
	round_plate.height = PLATE_THICK
	round_plate.radial_segments = 32
	round_plate.rings = 1
	cover.mesh = round_plate
	cover.rotation.x = PI * 0.5
	cover.material_override = CraftMeshes.weathered_material(Palette.LEDGER_CREAM, 0.5, 0.0, 0.0, "stay_plate", false)
	plate.add_child(cover)
	for i in TICK.size() - 1:
		var line: Vector2 = TICK[i + 1] - TICK[i]
		var middle: Vector2 = (TICK[i] + TICK[i + 1]) * 0.5
		var stroke := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(line.length() + TICK_WIDE, TICK_WIDE, 0.08)
		stroke.mesh = box
		stroke.position = Vector3(middle.x, middle.y, PLATE_THICK * 0.5)
		stroke.rotation.z = line.angle()
		stroke.material_override = CraftMeshes.weathered_material(Palette.CHARCOAL, 0.7, 0.0, 0.0, "stay_tick", false)
		plate.add_child(stroke)
	return plate


func _box(size: Array, look: String) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size[0], size[1], size[2])
	view.mesh = box
	match look:
		"disc":
			view.mesh = _disc(size)
			view.material_override = CraftMeshes.weathered_material(Palette.SAND, 0.35, 0.0, 0.0, "stay_disc", false)
		_:
			view.material_override = CraftMeshes.weathered_material(Palette.STEEL, 0.6, 0.5, 0.0, "stay_steel", true)
	add_child(view)
	return view


# The glazed saucer of a lightning rod: wide and pale on a dark post, with a gap to the next one, so the raised ones are
# counted by their shape from below as from far off.
func _disc(size: Array) -> CylinderMesh:
	var disc := CylinderMesh.new()
	disc.bottom_radius = float(size[0]) * 0.5
	disc.top_radius = disc.bottom_radius * DISC_TOP
	disc.height = size[1]
	disc.radial_segments = 24
	disc.rings = 1
	return disc


func _move_pieces(delta: float) -> void:
	var moving := false
	for index in _pieces.size():
		var piece := _pieces[index]
		if index < step and piece.t < 1.0:
			piece.t = minf(1.0, piece.t + delta / RAISE_S)
			moving = true
			_pose(piece)
		if piece.falls and piece.down < 1.0:
			piece.down = minf(1.0, piece.down + delta / DROP_S)
			_pose(piece)
	if not moving and _closed < 1.0 and _finished():
		_closed = 1.0 if MotionPrefs.reduced_motion else minf(1.0, _closed + delta / CLOSE_S)
		if _plate != null:
			_plate.visible = true
			_plate.scale = Vector3.ONE * smoothstep(0.0, 1.0, _closed)
	if _wheel != null and _closed == 0.0 and not MotionPrefs.reduced_motion:
		# It turns slowly while it takes a hit, and stands still when it does not.
		_look -= delta
		if _look <= 0.0:
			_look = LOOK_S
			_counts = can_raise()
		_wheel.rotate_z(delta * (RAISE_TURN if moving else IDLE_TURN if _counts else 0.0))


# "rise" lifts a piece until its foot is at "high". "unfurl" lifts a rolled cloth by its upper edge, then lets it fall open.
func _pose(piece: Dictionary) -> void:
	var row: Dictionary = piece.row
	var half := float(row.size[1]) * 0.5
	var t: float = piece.t
	# A disc is there or it is not: one at rest would be counted.
	piece.node.visible = row.look != "disc" or t > 0.0
	if row.move == "unfurl":
		var open := lerpf(FURLED, 1.0, smoothstep(0.5, 1.0, t))
		piece.node.position = piece.foot + Vector3.UP * lerpf(float(row.low), float(row.high), smoothstep(0.0, 0.5, t))
		if piece.node.has_node("Cloth"):
			var fell: float = piece.down * piece.down
			piece.node.get_node("Cloth").scale = Vector3(1.0, open, lerpf(FURLED_BELLY, 1.0, open) * lerpf(1.0, LIE_BELLY, fell))
			piece.node.position.y = lerpf(piece.node.position.y, piece.foot.y + LIE_M, fell)
			piece.node.rotation = Vector3(-PI * 0.5 * fell, piece.yaw, 0.0)
		else:
			piece.node.scale.y = open
			piece.node.position.y -= half * open
	else:
		piece.node.position = piece.foot + Vector3.UP * (lerpf(float(row.low), float(row.high), smoothstep(0.0, 1.0, t)) + half)
