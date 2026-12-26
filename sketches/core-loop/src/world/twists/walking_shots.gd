extends Node3D
# A row of charges somebody set along open ground goes off one after the other, just ahead of the ball that comes by. Each opens a heap that lies there hot and cools lump by lump, so whoever follows close behind the
# blasts gets most, and the far heaps are worth more. What goes up depends on the world: water, rock, or a stone that
# falls out of the sky. A blast marks its ground WARN_S ahead, alternates from side to side with free ground between, hurts
# once and never moves the ball. Machines caught in one are beaten like by any blast.

const Palette := preload("res://src/core/palette.gd")
const SignMeshes := preload("res://src/core/sign_meshes.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const Tuning := preload("res://src/movement/tuning.gd")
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
# What a blast throws straight up, seen from far over other ground.
const JET_S := 1.1
const JET_M := 15.0

# What goes up, by world.
const BODIES := {
	1: {"burst": "water", "sounds": ["water_slap", "bomb_blast_1"], "post": Palette.VERDIGRIS},
	2: {"burst": "rock", "sounds": ["raid_kest_boom", "bomb_blast_2"], "post": Palette.SANDSTONE},
	3: {"burst": "stone", "sounds": ["rockfall_boom", "bomb_blast_3"], "post": Palette.MAST_STEEL},
}

signal walked(taken: int, cogs: int)

var ctx
var state := ""
var cogs_paid := 0
var lumps_taken := 0
var times_hit := 0
var _clock := 0.0
var _shots: Array[Dictionary] = []
var _plan: Array[Dictionary] = []
var _row: Array[Dictionary] = []
var _body := {}


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "WalkingShots"
	set_physics_process(false)


# The whole way it was laid on: [{at, way}], the points that lead up to it and then one for each charge.
func plan() -> Array[Dictionary]:
	return _plan


func lay(way: Array[Dictionary]) -> void:
	clear()
	_plan = way
	_row = way.slice(NEED.lead)
	_body = BODIES[clampi(int(ctx.flow.stage_def().get("world", 1)), 1, BODIES.size())]
	for i in _row.size():
		var outward: Vector3 = _row[i].way.cross(Vector3.UP) * _row[i].side
		_shots.append(_build_shot(i, _on_floor(_row[i].at + outward * SIDE_M), _row[i].way, outward))
	state = "set"
	set_physics_process(true)


func clear() -> void:
	for shot in _shots:
		shot.root.queue_free()
	_shots.clear()
	state = ""
	_clock = 0.0
	cogs_paid = 0
	lumps_taken = 0
	times_hit = 0
	set_physics_process(false)


static func lumps_lying(age: float) -> int:
	return clampi(LUMPS - floori((age - FIRST_LUMP_S) / LUMP_S) - 1, 0, LUMPS) if age >= FIRST_LUMP_S else LUMPS


func lump_worth(i: int) -> int:
	return maxi(1, roundi(LUMP_COGS * (i + 1) * float(ctx.flow.stage_def().get("kill_scrap", 1.0)) * 0.5))


func spots() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for shot in _shots:
		out.append(shot.at)
	return out


func went(i: int) -> bool:
	return i < _shots.size() and _shots[i].age >= 0.0


func marked(i: int) -> bool:
	return i < _shots.size() and _shots[i].mark != null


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
	if state == "walking" and _shots[-1].age >= FIRST_LUMP_S + LUMPS * LUMP_S:
		state = "over"
		walked.emit(lumps_taken, cogs_paid)
	if state == "over" and _shots[-1].age > 8.0:
		clear()


func _comes_by(ball: Vector3) -> bool:
	var to: Vector3 = ball - _row[0].at
	var way: Vector3 = _row[0].way
	var along := to.dot(way)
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


# How long the ball needs along the row to charge `i` as it rolls now.
func _seconds_to(i: int, ball: Vector3) -> float:
	var near := 0
	for k in _row.size():
		if ball.distance_squared_to(_row[k].at) < ball.distance_squared_to(_row[near].at):
			near = k
	var way: Vector3 = _row[near].way
	var left: float = (i - near) * GAP_M - (ball - _row[near].at).dot(way)
	return left / maxf(1.0, ctx.player.planar_velocity().dot(way))


func _step_shot(i: int, shot: Dictionary, delta: float, ball: Vector3) -> void:
	var until: float = shot.lit + WARN_S - _clock
	if until > WARN_S:
		return
	if shot.mark == null and shot.age < 0.0:
		shot.mark = Telegraph.ring(shot.root, ctx.terrain, Threat.Type.INSTANT, shot.at, RADIUS_M, REACH_UP_M)
		shot.mark.lands_on_live = false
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
	else:
		shot.age += delta
	_settle(shot)
	_offer(i, shot, ball)


func _go_off(i: int, shot: Dictionary, ball: Vector3) -> void:
	shot.mark.queue_free()
	shot.mark = null
	shot.post.visible = false
	var flat := Vector2(ball.x - shot.at.x, ball.z - shot.at.z).length()
	if flat < RADIUS_M + Tuning.RADIUS * 0.5 and ball.y - shot.at.y < REACH_UP_M:
		times_hit += 1
		ctx.run.damage(HARM, "blast", {"from": shot.at})
	var inside := func(feet: Vector3) -> bool:
		return Vector2(feet.x - shot.at.x, feet.z - shot.at.z).length() < RADIUS_M + 1.0 and absf(feet.y - shot.at.y) < REACH_UP_M
	HazardHits.strike(get_tree(), inside, "blast", MACHINE_HARM, TOSS, {},
		func(feet: Vector3) -> Vector3: return (feet - shot.at).normalized() + Vector3.UP * 0.6)
	ctx.spawner.effects.blast(shot.at, RADIUS_M + 2.0, "water" if _body.burst == "water" else "rock")
	for id: String in _body.sounds:
		_sound(id, shot.at, 0.0, 1.0 + 0.03 * i)
	shot.heap.visible = true


# The heap jumps up, then lies: the lumps go cold and sink one after the other.
func _settle(shot: Dictionary) -> void:
	if shot.stone != null:
		var down := clampf((float(shot.age) - REST_S) / SINK_S, 0.0, 1.0)
		shot.stone.position.y = shot.up - down * 6.0
		shot.stone.visible = down < 1.0
	if not shot.heap.visible:
		return
	if shot.jet != null:
		var share := clampf(float(shot.age) / JET_S, 0.0, 1.0)
		shot.jet.visible = share < 1.0
		shot.jet.position.y = JET_M * 0.5 * maxf(0.02, sin(sqrt(share) * PI))
		shot.jet.scale = Vector3(1.0 + share * 0.5, maxf(0.02, sin(sqrt(share) * PI)), 1.0 + share * 0.5)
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
	var worth := got * lump_worth(i)
	lumps_taken += got
	cogs_paid += worth
	ctx.run.add_cogs(worth)
	ctx.events.cogs_collected.emit(worth, ctx.run.cogs)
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

func _build_shot(i: int, at: Vector3, way: Vector3, outward: Vector3) -> Dictionary:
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
	for k in i + 1:
		Made.part(post, PropMeshes.bevel_prop_box(Vector3(1.5, 0.3, 0.12)), Palette.solid(Palette.LEDGER_CREAM, 0.6), Vector3(0.0, 1.5 + k * 0.45, 0.22))
	var lamp := Made.part(post, SignMeshes.plate("burst", 1.5), Palette.solid(Palette.CHARCOAL), Vector3(0.0, 6.6, 0.1))
	var heap := Node3D.new()
	heap.visible = false
	root.add_child(heap)
	var lumps: Array[Node3D] = []
	var rest: Array[Vector3] = []
	var size := 0.8 + 0.09 * i
	for k in LUMPS:
		var turn := TAU * k / LUMPS
		var place := _on_floor(at + Vector3(cos(turn), 0.0, sin(turn)) * 1.7)
		var lump := Made.part(heap, SignMeshes.plate("cog", 1.9 * size), Palette.solid(Palette.LEDGER_CREAM, 1.1), root.to_local(place) + Vector3.UP * 0.9)
		lump.rotation = Vector3(-0.35, turn, 0.0)
		lumps.append(lump)
		rest.append(lump.position)
	var stone: MeshInstance3D = null
	if _body.burst == "stone":
		stone = Made.part(root, PropMeshes.bevel_prop_box(Vector3(3.4, 3.0, 3.4)), PropMeshes.weathered_material(Palette.STEEL, 0.9, 0.1), Vector3.UP * FALL_M)
		stone.rotation = Vector3(0.2, i * 0.7, 0.15)
		stone.visible = false
	var jet: MeshInstance3D = null
	if _body.burst != "stone":
		var stuff := Palette.water_tone() if _body.burst == "water" else Palette.SANDSTONE
		jet = Made.part(root, PropMeshes.fluted_plume_column(1.2, 2.1, JET_M), Palette.solid(stuff, 0.15), Vector3.ZERO)
		jet.visible = false
	return {"at": at, "root": root, "jet": jet, "post": post, "lamp": lamp, "mark": null, "lit": INF, "age": -1.0, "heap": heap, "lumps": lumps, "rest": rest,
		"stone": stone, "up": 0.6}


func _on_floor(at: Vector3) -> Vector3:
	return Vector3(at.x, ctx.terrain.height(at.x, at.z), at.z)
