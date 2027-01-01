# smoke: fixed-fps=60 timeout=400s
# slow: every park is built once, because its real ground, racks and Warden decide where the machine may stand
extends SceneTree

@warning_ignore_start("return_value_discarded")

# What the last run left lies where the ball broke, on a machine that stands there until it is taken back.
#   (a) the rarest part stays, the latest of equals; a death with nothing on the ball leaves the older one;
#   (b) a damaged save counts as none, and another pilot's own part waits;
#   (c) in every park, wherever the ball broke, it stands on level, free ground, clear of arrival, Warden and racks;
#   (e) a real death leaves the part the run wore, where the ball was;
#   (d) broken, it gives the part to this run once, and the profile forgets it.

const Context := preload("res://src/core/context.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const LastPart := preload("res://src/build/last_part.gd")
const LeftDays := preload("res://src/core/left_days.gd")
const LeftPost := preload("res://src/world/left_post.gd")
const MorningCard := preload("res://src/ui/morning_card.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const Parts := preload("res://src/build/parts.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Profile := preload("res://src/core/profile.gd")
const Progress := preload("res://src/core/progress.gd")
const World := preload("res://src/world/world.gd")
const T := preload("res://tests/support/t.gd")

const COMMON := "long_barrel"
const FEET_M := 2.5
const TILT_M := 1.6
const ROOM := Vector3(4.0, 4.0, 4.0)

var _t := T.new("last_part_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null or not game.gameplay_ready():
		await process_frame
	var ctx: Context = game.ctx
	_keeps(ctx)
	var flow: Flow = game.flow
	flow.press_start()
	flow.choose_class(0)
	for stage: int in range(1, ParkDefs.COUNT + 1):
		await _stands(game, stage)
	LeftDays.take_back(ctx)
	var broke := ctx.player.shown_position()
	ctx.run.parts.assign([COMMON])
	ctx.run.damage(99999.0, "chaser")
	var left := _left(ctx)
	_t.check("(e) a real death leaves it where the ball was", left.get("part") == COMMON and left.get("map") == "park_crown" \
			and Vector2(broke.x, broke.z).distance_to(left["at"]) < 1.0, "%s, broke at %s" % [left, broke])
	game.free()
	quit(_t.verdict())


func _keeps(ctx: Context) -> void:
	var profile: Profile = ctx.profile
	var rare := ""
	for part: String in Parts.ids():
		if Parts.rung_of(part) > Parts.rung_of(COMMON) and LastPart.pick([part]) == part:
			rare = part
			break
	_t.eq("(a) the rarest one stays", LastPart.pick([rare, COMMON]), rare)
	_t.eq("(a) of equals the latest", LastPart.pick(["focus_lens", COMMON]), COMMON)
	_t.eq("(a) nothing on the ball, nothing stays", LastPart.pick([]), "")
	_leave(ctx, [COMMON], "park_dam", Vector3(10.0, 3.0, -20.0))
	_t.eq("(a) it stays where the ball broke", _left(ctx), {"part": COMMON, "map": "park_dam", "at": Vector2(10.0, -20.0)})
	_leave(ctx, [], "park_pit", Vector3.ZERO)
	_t.eq("(a) a death with nothing leaves the older one", _left(ctx).get("map"), "park_dam")
	_leave(ctx, ["focus_lens"], "park_pit", Vector3.INF)
	_t.eq("(a) the next one takes its place", _left(ctx), {"part": "focus_lens", "map": "park_pit", "at": Vector2.INF})
	_t.check("(a) the card says so in few words", MorningCard.ledger_rows({"cogs": 0, "fetch": "Focus Lens"}).any(func(row: Array) -> bool: return row[0] == "Fetch" and row[2] == "Focus Lens"))
	for broken: Variant in [7, {}, {"part": "no_such", "map": "park_dam"}, {"part": COMMON, "map": "nowhere"}, {"part": COMMON}]:
		var doc := profile.days()
		doc[LeftDays.KEY] = broken
		profile.set_days(doc)
		_t.check("(b) damaged: %s" % str(broken), _left(ctx).is_empty())
	for part: String in Parts.ids():
		var only := str(Parts.row(part).get("class_id", ""))
		if only != "":
			_t.check("(b) a pilot's own part waits for that pilot", LastPart.fits(part, only) and not LastPart.fits(part, "nobody"))
			break


func _stands(game: Game, stage: int) -> void:
	var ctx: Context = game.ctx
	var terrain: Terrain = ctx.terrain
	var map: ParkMap = terrain.map_for(stage)
	var name := str(map.park["map"])
	for fell: Vector2 in [map.spawn, map.beacon, (map.spawn + map.beacon) * 0.5, Vector2(900.0, 900.0)]:
		var spot := LeftPost.place(map, fell)
		var clear := spot.is_finite() and spot.distance_to(map.spawn) >= LeftPost.FROM_ARRIVAL_M and spot.distance_to(map.beacon) >= LeftPost.FROM_WARDEN_M \
				and map.ring_spots.all(func(rack: Dictionary) -> bool: return spot.distance_to(rack["at"]) >= LeftPost.FROM_RACK_M)
		_t.check("(c) %s, broken at %s: it stands clear" % [name, fell.round()], clear, str(spot))
	var at := (map.spawn + map.beacon) * 0.5
	_leave(ctx, [COMMON], name, Vector3(at.x, 0.0, at.y))
	var flow: Flow = game.flow
	flow.enter_stage(stage, Vector3.ZERO, false)
	await _ticks(60)
	var world: World = game.world
	var posts := world.guards().filter(func(it: PartGuard) -> bool: return it.name == "Guard_" + LeftPost.ID)
	if not _t.check("(c) %s has one that wears it" % name, posts.size() == 1):
		return
	var post: PartGuard = posts[0]
	var there := LeftPost.place(map, at)
	var ground := terrain.drop_point(there.x, there.y, 0.0)
	var tilt := 0.0
	for turn: int in 8:
		var foot := there + Vector2.from_angle(TAU * turn / 8.0) * FEET_M
		var under := terrain.drop_point(foot.x, foot.y, 0.0)
		tilt = maxf(tilt, absf(under.y - ground.y))
	_t.check("(c) %s: level" % name, tilt <= TILT_M, "%.2f m" % tilt)
	var player: Player = ctx.player
	ctx.calm = false
	for i: int in 240:
		player.reset_to(ground + Vector3(0.0, 1.5, 80.0))
		await physics_frame
		if post.state == PartGuard.WORN:
			break
	if not _t.check("(c) %s: it stands up as the ball comes" % name, post.state == PartGuard.WORN and post.part_id == COMMON):
		return
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = ROOM
	query.shape = box
	query.collision_mask = 1
	query.transform.origin = ground + Vector3.UP * (TILT_M + ROOM.y * 0.5)
	_t.check("(c) %s: with room round it" % name, root.world_3d.direct_space_state.intersect_shape(query, 1).is_empty())
	var held: int = ctx.run.part_count(COMMON)
	post.guard.call("take_damage", 99999.0)
	for i: int in 180:
		player.reset_to(ground + Vector3(0.0, 1.5, 6.0))
		await physics_frame
		if post.state == PartGuard.TAKEN:
			break
	_t.eq("(d) %s: broken, the ball has it" % name, ctx.run.part_count(COMMON), held + 1)
	_t.check("(d) %s: and the profile forgets it" % name, _left(ctx).is_empty())
	var progress: Progress = ctx.progress
	_t.check("(d) %s: which waits to be written" % name, progress.has_pending_io())
	ctx.calm = true


func _ticks(count: int) -> void:
	for i: int in count:
		await physics_frame


func _leave(ctx: Context, worn: Array[String], map: String, at: Vector3) -> void:
	LeftDays.put(ctx, LastPart.row_of(worn, map, at))


func _left(ctx: Context) -> Dictionary:
	return LastPart.read(LeftDays.row(ctx))
