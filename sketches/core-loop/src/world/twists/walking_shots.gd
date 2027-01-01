extends Node3D
# A row of charges somebody set along open ground goes off one after the other, just ahead of the ball that comes by. Each
# opens a heap that lies there hot and cools lump by lump, so whoever follows close behind the blasts gets most, and the
# far heaps are worth more. What the ball takes is not its own yet: it hangs on the ball until it leaves the row or the row
# ends, and one blast that catches the ball takes all of it. What goes up depends on the world: water, rock, or a stone
# that falls out of the sky. A blast marks its ground WARN_S ahead, stands to one side with free ground beside it, hurts
# once and never moves the ball. Machines caught in one are beaten like by any blast.

const Palette := preload("res://src/core/palette.gd")
const SignMeshes := preload("res://src/core/sign_meshes.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Spray := preload("res://src/world/twists/spray.gd")
const Made := preload("res://src/world/twists/made.gd")

# As many as the ground has room for.
const MOST := 8
const LEAST := 5
const GAP_M := 18.0
const SIDE_M := 5.5
const NEED := {"gap_m": GAP_M, "lead": 3, "count": MOST, "least": LEAST, "side_m": SIDE_M + 1.5, "both": false}
# The front moves at least this fast, so a ball at cruise falls behind and one that hurries keeps up. A ball that is
# faster still pushes it along: each charge goes off LEAD_S before the ball gets there, never behind it.
const FRONT_MPS := 17.0
const LEAD_S := 0.4
const FIRST_S := 0.7
const WARN_S := 1.3
# The ball sets it off this far in front of the first charge, or on passing it.
const WAKE_M := 46.0
const WAKE_MPS := 5.0
const WAKE_SIDE_M := 24.0
const RADIUS_M := 5.0
const REACH_UP_M := 7.0
const HARM := 14.0
const MACHINE_HARM := 120.0
const TOSS := 16.0
const LUMPS := 5
const LUMP_S := 0.55
const FIRST_LUMP_S := 0.9
const TAKE_M := 4.2
# Cogs for one lump of the first heap in park 1; the k-th heap pays k times that, scaled to what parts cost in the park.
const LUMP_COGS := 1.0
const FALL_M := 60.0
const FALL_S := 0.9
const REST_S := 1.6
const SINK_S := 1.2
# The smoke stays small: the pay under it is what counts.
const SMOKE_M := 3.0

# What goes up, by world.
const BODIES := {
	1: {"burst": "water", "sounds": ["water_slap", "bomb_blast_1"], "post": Palette.VERDIGRIS},
	2: {"burst": "rock", "sounds": ["raid_kest_boom", "bomb_blast_2"], "post": Palette.SANDSTONE},
	3: {"burst": "stone", "sounds": ["rockfall_boom", "bomb_blast_3"], "post": Palette.MAST_STEEL},
}

# Rolling this far off the middle line, or past the last charge, makes what hangs on the ball its own.
const LEAVE_SIDE_M := 14.0
const LEAVE_END_M := 12.0
# How hard a ball with every key held gathers speed: a charge must go off before that one is there, too.
const HURRY_MPS2 := 9.0

signal banked(cogs: int)
signal lost(cogs: int)

var ctx
var state := ""
# Taken and not yet the ball's own.
var at_stake := 0
var cogs_paid := 0
var lumps_taken := 0
var times_hit := 0
var _clock := 0.0
var _shots: Array[Dictionary] = []
var _plan: Array[Dictionary] = []
var _row: Array[Dictionary] = []
var _body := {}
var _pot: Node3D
var _pot_words: Label3D
var _torn: MultiMeshInstance3D
var _torn_s := INF


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "WalkingShots"
	_build_pot()
	set_physics_process(false)


# The whole way it was laid on: [{at, way}], the points that lead up to it and then one for each charge.
func plan() -> Array[Dictionary]:
	return _plan


func need() -> Dictionary:
	return NEED


func lay(way: Array[Dictionary]) -> void:
	clear()
	_plan = way
	_row = way.slice(need().lead)
	_body = BODIES[clampi(int(ctx.flow.stage_def().get("world", 1)), 1, BODIES.size())]
	_set_charges()
	state = "set"
	set_physics_process(true)


func _set_charges() -> void:
	for i in _row.size():
		var outward: Vector3 = _row[i].way.cross(Vector3.UP) * _row[i].side
		_shots.append(_build_shot(i + 1, _on_floor(_row[i].at + outward * SIDE_M), _row[i].way, outward))


# Whatever takes the row away, a Warden or the way out, leaves the ball what it holds.
func clear() -> void:
	if ctx.run.alive():
		_bank()
	for shot in _shots:
		shot.root.queue_free()
		if shot.mark != null:
			shot.mark.queue_free()
	_pot.visible = false
	_torn.visible = false
	_torn_s = INF
	_shots.clear()
	state = ""
	_clock = 0.0
	at_stake = 0
	cogs_paid = 0
	lumps_taken = 0
	times_hit = 0
	set_physics_process(false)


static func lumps_lying(age: float) -> int:
	return clampi(LUMPS - floori((age - FIRST_LUMP_S) / LUMP_S) - 1, 0, LUMPS) if age >= FIRST_LUMP_S else LUMPS


func lump_worth(plates: int) -> int:
	return maxi(1, roundi(LUMP_COGS * plates * float(ctx.flow.stage_def().get("kill_scrap", 1.0)) * 0.5))


func spots() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for shot in _shots:
		out.append(shot.at)
	return out


func went(i: int) -> bool:
	return i < _shots.size() and _shots[i].age >= 0.0


func marked(i: int) -> bool:
	return mark(i) != null and mark(i).visible


func mark(i: int) -> Node3D:
	return _shots[i].mark if i < _shots.size() else null


func _physics_process(delta: float) -> void:
	var ball: Vector3 = ctx.player.shown_position()
	if state == "set":
		if _comes_by(ball):
			state = "walking"
			_sound("klaxon", _shots[0].at, 0.0)
		return
	_clock += delta
	_light_next(ball)
	for i in _shots.size():
		_step_shot(i, _shots[i], delta, ball)
		# The blow may have been the last one, and that clears the row away.
		if state == "":
			return
	if at_stake > 0 and _has_left(ball):
		_bank()
	_torn_s += delta
	_torn.at_age(_torn_s)
	if state == "walking" and _shots[-1].age >= FIRST_LUMP_S + LUMPS * LUMP_S:
		state = "over"
		_bank()
	if state == "over" and _shots[-1].age > 8.0:
		clear()


func _process(_delta: float) -> void:
	_pot.visible = at_stake > 0
	if at_stake > 0:
		_pot.global_transform = Transform3D(ctx.camera.yaw_basis(), ctx.player.shown_position())


func leave_m() -> float:
	return LEAVE_SIDE_M


func _has_left(ball: Vector3) -> bool:
	var near := _nearest(ball)
	var to: Vector3 = ball - _row[near].at
	var way: Vector3 = _row[near].way
	return absf(to.dot(way.cross(Vector3.UP))) > leave_m() or near == _row.size() - 1 and to.dot(way) > LEAVE_END_M


func _bank() -> void:
	if at_stake == 0:
		return
	var worth := at_stake
	at_stake = 0
	cogs_paid += worth
	ctx.run.add_cogs(worth)
	ctx.events.cogs_collected.emit(worth, ctx.run.cogs)
	_sound("part_get", ctx.player.shown_position(), 2.0)
	banked.emit(worth)


func _lose() -> void:
	if at_stake == 0:
		return
	var worth := at_stake
	at_stake = 0
	_torn.global_position = ctx.player.shown_position()
	_torn_s = 0.0
	_sound("scrap_rip", ctx.player.shown_position(), 2.0)
	lost.emit(worth)


func _comes_by(ball: Vector3) -> bool:
	var to: Vector3 = ball - _row[0].at
	var way: Vector3 = _row[0].way
	var along := to.dot(way)
	# Only a ball that rolls along the row, not one that crosses it.
	if ctx.player.planar_velocity().dot(way) < WAKE_MPS:
		return false
	return along > -WAKE_M and along < GAP_M and absf(to.dot(way.cross(Vector3.UP))) < WAKE_SIDE_M and absf(to.y) < 14.0


# The next charge is lit when its turn has come, or sooner for a ball that would be there too soon.
func _light_next(ball: Vector3) -> void:
	var next := 0
	while next < _shots.size() and _shots[next].lit < INF:
		next += 1
	if next == _shots.size():
		return
	var turn: float = FIRST_S if next == 0 else _shots[next - 1].lit + GAP_M / FRONT_MPS
	if _clock >= turn or _seconds_to(next, ball) <= WARN_S + LEAD_S:
		_shots[next].lit = _clock


# How soon the ball can be at the ground of charge `i`, if it hurries as it can.
func _seconds_to(i: int, ball: Vector3) -> float:
	var near := _nearest(ball)
	var way: Vector3 = _row[near].way
	var left: float = maxf(0.0, (i - near) * GAP_M - (ball - _row[near].at).dot(way) - RADIUS_M)
	var speed: float = maxf(0.0, ctx.player.planar_velocity().dot(way))
	return (sqrt(speed * speed + 2.0 * HURRY_MPS2 * left) - speed) / HURRY_MPS2


func _nearest(ball: Vector3) -> int:
	var near := 0
	for k in _row.size():
		if ball.distance_squared_to(_row[k].at) < ball.distance_squared_to(_row[near].at):
			near = k
	return near


func _step_shot(i: int, shot: Dictionary, delta: float, ball: Vector3) -> void:
	var until: float = shot.lit + WARN_S - _clock
	if until > WARN_S:
		return
	if not shot.lit_up:
		shot.lit_up = true
		shot.mark.appear()
		(shot.lamp as MeshInstance3D).material_override = Palette.solid(Palette.HAZARD, 2.0)
		_sound("raid_kest_tick", shot.at, 2.0, 1.0 + 0.05 * i)
	if until > 0.0:
		shot.mark.set_progress(1.0 - until / WARN_S)
		if _body.burst == "stone":
			_drop_stone(shot, until)
		return
	if shot.age < 0.0:
		shot.age = 0.0
		_go_off(i, shot, ball)
		if state == "":
			return
	else:
		shot.age += delta
	_settle(shot)
	_offer(i, shot, ball)


func _go_off(i: int, shot: Dictionary, ball: Vector3) -> void:
	shot.mark.queue_free()
	shot.mark = null
	shot.post.visible = false
	var flat := Vector2(ball.x - shot.at.x, ball.z - shot.at.z).length()
	var caught: bool = flat < RADIUS_M + Tuning.RADIUS * 0.5 and ball.y - shot.at.y < REACH_UP_M
	if caught:
		times_hit += 1
		_lose()
		ctx.run.damage(HARM, "blast", {"from": shot.at})
		if state == "":
			return
	var inside := func(feet: Vector3) -> bool:
		return Vector2(feet.x - shot.at.x, feet.z - shot.at.z).length() < RADIUS_M + 1.0 and absf(feet.y - shot.at.y) < REACH_UP_M
	HazardHits.strike(get_tree(), inside, "blast", MACHINE_HARM, TOSS, {},
		func(feet: Vector3) -> Vector3: return (feet - shot.at).normalized() + Vector3.UP * 0.6)
	ctx.spawner.effects.blast(shot.at, SMOKE_M, "water" if _body.burst == "water" else "rock")
	for id: String in _body.sounds:
		_sound(id, shot.at, 0.0, 1.0 + 0.03 * i)
	# Whoever stood in it gets nothing out of it.
	shot.heap.visible = not caught


# The heap jumps up, then lies: the lumps go cold and sink one after the other.
func _settle(shot: Dictionary) -> void:
	shot.spray.at_age(shot.age)
	if shot.stone != null:
		var down := clampf((float(shot.age) - REST_S) / SINK_S, 0.0, 1.0)
		shot.stone.position.y = shot.up - down * 6.0
		shot.stone.visible = down < 1.0
	if not shot.heap.visible:
		return
	var lying := lumps_lying(shot.age)
	for k in LUMPS:
		var lump: Node3D = shot.lumps[k]
		var goes := FIRST_LUMP_S + (LUMPS - 1 - k) * LUMP_S
		var sunk := clampf((float(shot.age) - goes) / 0.4 + 1.0, 0.0, 1.0)
		lump.position.y = shot.rest[k].y + 3.0 * maxf(0.0, sin(minf(1.0, shot.age / 0.45) * PI)) - sunk * 1.6
		lump.visible = k < lying
	if lying == 0:
		shot.heap.visible = false


func _offer(i: int, shot: Dictionary, ball: Vector3) -> void:
	if not shot.heap.visible or not ctx.run.alive():
		return
	if Vector2(ball.x - shot.at.x, ball.z - shot.at.z).length() > TAKE_M or ball.y - shot.at.y > REACH_UP_M:
		return
	var got := lumps_lying(shot.age)
	shot.heap.visible = false
	if got == 0:
		return
	var worth := got * lump_worth(shot.plates)
	lumps_taken += got
	at_stake += worth
	_pot_words.text = str(at_stake)
	_sound("scrap_tick_%d" % got, shot.at, 4.0)
	_sound("cog_tick", shot.at, 4.0, 0.9 + 0.08 * i)


func _drop_stone(shot: Dictionary, until: float) -> void:
	shot.stone.visible = until < FALL_S
	var share := 1.0 - until / FALL_S
	shot.stone.position.y = shot.up + FALL_M * (1.0 - share * share)


func _sound(id: String, at: Vector3, db: float, pitch := 1.0) -> void:
	var shown = ctx.root.get("presentation")
	if shown != null and shown.audio != null:
		shown.audio.play_at(id, at, db, pitch, "SFX", id)


# --- what is seen ---

# What hangs on the ball: a cog and how many, in the colour of the heaps they came from.
func _build_pot() -> void:
	_pot = Node3D.new()
	_pot.name = "AtStake"
	_pot.top_level = true
	_pot.visible = false
	add_child(_pot)
	Made.part(_pot, SignMeshes.plate("cog", 0.55), Palette.solid(Palette.LEDGER_CREAM, 1.0, false), Vector3(-0.55, 0.3, 2.05))
	_pot_words = Made.words(_pot, "0", Vector3(0.2, 0.3, 2.05), 0.0042, Palette.LEDGER_CREAM)
	_pot_words.outline_size = 28
	_pot_words.outline_modulate = Palette.STEEL_PLATE
	_pot_words.no_depth_test = true
	_torn = Spray.of(Palette.solid(Palette.LEDGER_CREAM, 0.8, false), false)
	_torn.top_level = true
	add_child(_torn)


# `plates`: how much the heap holds, and as many plates hang on its post.
func _build_shot(plates: int, at: Vector3, way: Vector3, outward: Vector3) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	root.global_transform = Transform3D(Basis.looking_at(way, Vector3.UP), at)
	# The post stands outside its own blast circle's inner lane, away from the middle of the row.
	var post := Node3D.new()
	root.add_child(post)
	post.global_position = _on_floor(at + outward * 3.0)
	var paint := PropMeshes.weathered_material(_body.post, 0.75, 0.3)
	Made.part(post, PropMeshes.bevel_prop_box(Vector3(0.34, 7.0, 0.34)), paint, Vector3.UP * 2.9)
	Made.part(post, PropMeshes.bevel_prop_box(Vector3(2.0, 0.22, 0.22)), paint, Vector3.UP * 5.6)
	# As many cream plates as the heap is worth, one over the other: the row climbs like a stair.
	for k in plates:
		Made.part(post, PropMeshes.bevel_prop_box(Vector3(1.5, 0.3, 0.12)), Palette.solid(Palette.LEDGER_CREAM, 0.6), Vector3(0.0, 1.5 + k * 0.45, 0.22))
	var lamp := Made.part(post, SignMeshes.plate("burst", 1.5), Palette.solid(Palette.CHARCOAL), Vector3(0.0, 6.6, 0.1))
	var heap := Node3D.new()
	heap.visible = false
	root.add_child(heap)
	var lumps: Array[Node3D] = []
	var rest: Array[Vector3] = []
	var size := 0.8 + 0.09 * (plates - 1)
	for k in LUMPS:
		var turn := TAU * k / LUMPS
		var place := _on_floor(at + Vector3(cos(turn), 0.0, sin(turn)) * 2.1)
		var lump := Made.part(heap, SignMeshes.plate("cog", 1.9 * size), Palette.solid(Palette.LEDGER_CREAM, 1.1), root.to_local(place) + Vector3.UP * 1.1)
		lump.rotation = Vector3(-0.35, turn, 0.0)
		lumps.append(lump)
		rest.append(lump.position)
	var stone: MeshInstance3D = null
	if _body.burst == "stone":
		stone = Made.part(root, PropMeshes.bevel_prop_box(Vector3(3.4, 3.0, 3.4)), PropMeshes.weathered_material(Palette.STEEL, 0.9, 0.1), Vector3.UP * FALL_M)
		stone.rotation = Vector3(0.2, _shots.size() * 0.7, 0.15)
		stone.visible = false
	var water: bool = _body.burst == "water"
	var spray := Spray.of(Palette.solid(Palette.water_tone().lerp(Color.WHITE, 0.25) if water else Palette.SANDSTONE, 0.3 if water else 0.05, false), water)
	root.add_child(spray)
	# Laid with the row and dark until its turn: making one takes longer than a step should.
	var red: Node3D = Telegraph.ring(self, ctx.terrain, Threat.Type.INSTANT, at, RADIUS_M, REACH_UP_M)
	red.lands_on_live = false
	red.stand_by()
	return {"at": at, "plates": plates, "root": root, "spray": spray, "post": post, "lamp": lamp, "mark": red, "lit_up": false, "lit": INF, "age": -1.0, "heap": heap, "lumps": lumps, "rest": rest,
		"stone": stone, "up": 0.6}


func _on_floor(at: Vector3) -> Vector3:
	return Vector3(at.x, ctx.terrain.height(at.x, at.z), at.z)
