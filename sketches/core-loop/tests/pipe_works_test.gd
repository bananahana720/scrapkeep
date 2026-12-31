# smoke: solo fixed-fps=90 timeout=600s (about 20 drives of the Dam's powerhouse from the canal's lip)
extends SceneTree
# guards: src/world/park/pipe_works.gd _build_channel _shape _closed

const Drive := preload("res://tools/support/powerhouse_drive.gd")
const Lines := preload("res://tools/support/powerhouse_lines.gd")
const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

# The Dam's powerhouse (park_dam.json pipe_rows), driven by keyboard lines from the canal's lip
# (tools/support/powerhouse_lines.gd). Each promise is checked and then shown to fail with its
# mechanism taken away:
#  - two ways, one landing: over the roof and through the hall both leave by the west side and reach
#    the Warden; planted, a way-in door that will not break keeps the ball from the hall's exit;
#  - the hall takes its time: a careful ball with no key held is 2.5 s in it and still reaches the Warden's yard, and
#    one that stopped in the water comes out; planted, water twice as fast rushes it and no water leaves it there;
#  - a ball overshooting on the roof throw's line is turned back toward the fight; planted, without
#    the banked wall it runs on west;
#  - the roof grate gives way under a jump and a slam and holds under a ball that only rolls over it;
#    planted, a grate that asks no weight breaks under the rolling ball;
#  - the high road is reached from the crest and leaves higher than the roof way; planted, without
#    its kick the same keys stay low;
#  - skill pays: a boost, the grate and the high road each leave faster than holding forward;
#  - water carries only a ball in its channel, never one under it;
#  - neither way stops the ball against something: the roof keeps its speed round the bend, and a slam
#    through the grate is not anchored and leaves fast;
#  - the ball is never hidden: every face of the building carries the see-through cut; planted, a
#    plain mesh does not.
# Machines let the ball pass here: which of them stands in the lane differs from run to run, and each ram comes out a
# little different. `--hz=60` drives at another tick rate, with the same --fixed-fps.
# The gantry's hook hangs beside the ways, clear of every driven line, and takes the harpoon.

## The roof stands at 20; a way out below this left by the hall's door.
const HALL_EXIT_Y := 16.0
## Both ways come down and roll on at the Warden at least this fast.
const ROLL_MPS := 25.0
## A ball that rolls into the hall this fast with no key held is a careful driver's. It is out at the channel's lip no
## sooner than HALL_S, so the hall is there to be seen, and gets no faster than HALL_TOP_MPS.
const CAREFUL_MPS: Array[float] = [20.0, 26.0]
const HALL_S := 2.5
const HALL_TOP_MPS := 40.0
## What a skilled way out adds over holding forward.
const PAYS_MPS := 3.0
## At other tick rates than the game's own a ball beats on the high road's bend more, so there it only has to be faster.
const GAME_HZ := 90
## Where the pairs with and without a boost start on the roof, and how fast.
const BOOST_FROM_X: Array[float] = [126.0, 127.0, 128.0]
const BOOST_FROM_MPS := 36.0
## How far west an overshoot may run before the wall has turned it.
const TURNED_X := -30.0
## The same spot by the hall's east wall, on the roof's water and on the yard floor under it.
const ON_ROOF := Vector3(146.0, 21.0, 498.0)
const IN_YARD := Vector3(146.0, 1.4, 498.0)
## How much higher the high road leaves the building than the roof way does.
const HIGHER_M := 4.0
## Along this stretch the high road runs above the roof way. A ball on the road is above ON_ROAD_Y there, one on the
## roof far below it. Past it the roof's bend throws a fast ball as high as the road, so the way out does not tell them apart.
const ROAD_Z := Vector2(520.0, 550.0)
const ON_ROAD_Y := 28.0
## The most of its speed a ball may lose to the shape of a way.
const MAY_LOSE := 0.25
## A ball through the grate leaves at least this fast.
const GRATE_MPS := 45.0
## How far the crane's hook stands off the roof way.
const HOOK_CLEAR_M := 12.0
## The lanes that ride highest on the bend's outer wall.
const BEND_LANES: Array[String] = ["over -3 v14", "over -3 v19", "over -7 v19", "over +4 v19"]

var _t := T.new("pipe_works_test")
var _game: Node
var _park: Dictionary
var _lines: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(word.trim_prefix("--hz="))
	_game = await Drive.boot(self)
	Drive.let_ball_pass_machines(self)
	_park = _game.ctx.terrain.map().park
	_lines = Lines.all()
	for row: Dictionary in _park["pipe_rows"]:
		_t.eq("row %s is accepted" % row["id"], PipeWorks.validate_row(row), "")
	_t.eq("a ball on the roof is in the roof's water", _game.world.pipe_works.channel_under(ON_ROOF), "spill_chute")
	_t.eq("a ball in the yard under the roof's edge is in no water", _game.world.pipe_works.channel_under(IN_YARD), "")
	var over: Dictionary = await _drive("over -3 v19")
	await _two_ways(over)
	await _hall_takes_its_time()
	await _bend_keeps_speed()
	await _overshoot()
	await _grate(over)
	await _high_road(over)
	await _skill_pays()
	await _dry_underneath()
	await _past_the_outlet()
	_ball_in_sight()
	var hook: CollisionObject3D = _game.world.pipe_works.crane("gantry").hook
	_t.check("the harpoon takes the crane's hook", hook.collision_layer == Augments.WORLD_MASK
		and hook.is_in_group(Augments.ANCHOR_GROUP))
	var close := INF
	for at: Array in over.trace:
		close = minf(close, (at[1] as Vector3).distance_to(hook.global_position))
	_t.check("the crane's hook hangs clear of the roof way", close >= HOOK_CLEAR_M, "%.0f m at the nearest" % close)
	quit(_t.verdict())


func _drive(name: String) -> Dictionary:
	var d: Dictionary = await Drive.drive(self, _game, _lines[name])
	print(Drive.describe(name, d))
	return d


func _two_ways(over: Dictionary) -> void:
	var through: Dictionary = await _drive("through -3 v19")
	_t.check("over leaves by the roof", over.exit_mps > 0.0 and over.exit_y >= HALL_EXIT_Y, "y %.0f" % over.exit_y)
	_t.check("through leaves by the hall door", through.exit_mps > 0.0 and through.exit_y < HALL_EXIT_Y,
		"%.0f m/s at y %.0f" % [through.exit_mps, through.exit_y])
	for way: Array in [["over", over], ["through", through]]:
		_t.check("%s comes down and rolls on at the Warden" % way[0],
			way[1].warden_s > 0.0 and way[1].roll_mps >= ROLL_MPS,
			"%.1f s, rolling %.0f m/s" % [way[1].warden_s, way[1].roll_mps])
	var door := _row("destructible_rows", "hall_door_west")
	door["drop_mps"] = 999.0
	var shut: Dictionary = await _drive("through -3 v19")
	_t.check("planted: a door that will not break keeps the ball from the hall's exit",
		shut.exit_mps == 0.0 or shut.exit_y >= HALL_EXIT_Y, "%.0f m/s at y %.0f" % [shut.exit_mps, shut.exit_y])
	door.erase("drop_mps")


## With no key held at all: the hall carries a careful ball out to the Warden's yard, without making it a passenger.
func _hall_takes_its_time() -> void:
	for mps in CAREFUL_MPS:
		var d: Dictionary = await Drive.hall(self, _game, 470.0, mps)
		_t.check("into the hall at %.0f m/s with no key: %.1f s or more to the lip" % [mps, HALL_S], d.lip_s >= HALL_S and d.top_mps <= HALL_TOP_MPS,
			Drive.describe_hall(d))
		_t.check("into the hall at %.0f m/s with no key: it reaches the Warden's yard" % mps, d.yard_s > 0.0, Drive.describe_hall(d))
	var still: Dictionary = await Drive.hall(self, _game, 500.0, 0.0)
	_t.check("a ball that stopped in the hall's water comes out by itself", still.lip_s > 0.0, Drive.describe_hall(still))
	var race := _row("pipe_rows", "hall_race")
	var plain := race.duplicate()
	race.merge({"flow_mps": 62, "push": 40, "wet_only": false}, true)
	var rushed: Dictionary = await Drive.hall(self, _game, 470.0, CAREFUL_MPS[1])
	_t.check("planted: water at 62 m/s from wall to wall rushes it through", rushed.lip_s < HALL_S, Drive.describe_hall(rushed))
	race.merge({"flow_mps": 0, "push": 0}, true)
	var dead: Dictionary = await Drive.hall(self, _game, 500.0, 0.0)
	_t.check("planted: without running water a stopped ball stays", dead.lip_s < 0.0, Drive.describe_hall(dead))
	race.clear()
	race.merge(plain)


func _bend_keeps_speed() -> void:
	for name in BEND_LANES:
		var d: Dictionary = await _drive(name)
		_t.check("%s keeps its speed round the roof's bend" % name,
			d.exit_mps > 0.0 and d.lost.get("roof", {}).get("share", 0.0) <= MAY_LOSE, Drive.describe_loss(d))
	# Flat and just above the roof, so its underside catches the top of a ball rolling beneath it.
	var road := _row("pipe_rows", "high_road")
	var laid := road.duplicate()
	road.merge({"at": [121.0, 22.0, 508.0], "pitch_deg": 0,
		"legs": [[30, 0, 0, 6, 1.5], [46, -85, 0, 6, 2], [10, 0, 0, 6, 1]]}, true)
	var low: Dictionary = await _drive("over -3 v14")
	road.merge(laid, true)
	_t.check("planted: a high road laid low over the bend pinches the ball",
		low.lost.get("roof", {}).get("share", 0.0) > MAY_LOSE, Drive.describe_loss(low))


func _overshoot() -> void:
	var turned: float = await _westmost()
	var rows: Array = _park["pipe_rows"]
	_park["pipe_rows"] = rows.filter(func(r): return r["id"] != "return_wall")
	var bare: float = await _westmost()
	_park["pipe_rows"] = rows
	_t.check("an overshoot is turned back", turned > TURNED_X, "westmost x %.0f" % turned)
	_t.check("planted: without the banked wall it runs on", bare <= TURNED_X, "westmost x %.0f" % bare)


## A ball thrown far too fast along the roof throw's line, left alone: how far west it gets in six
## seconds.
func _westmost() -> float:
	_game.world.rebuild_pipe_works()
	for i in 3:
		await physics_frame
	var from := Vector3(40.0, 2.0, 578.0)
	_game.player.source.hold = {}
	_game.player.reset_to(from, Vector3(-52.0, 0.0, 12.0))
	var west := from.x
	for i in 6 * Engine.physics_ticks_per_second:
		await physics_frame
		west = minf(west, _game.player.shown_position().x)
	return west


func _grate(over: Dictionary) -> void:
	var broke: Dictionary = await _drive("skill grate")
	_t.eq("a jump and a slam break the grate", _game.ctx.destructibles.state_of("powerhouse_grate"), "shattered")
	_t.check("it drops into the hall and out", broke.exit_mps > 0.0 and broke.exit_y < HALL_EXIT_Y,
		"%.0f m/s at y %.0f" % [broke.exit_mps, broke.exit_y])
	_t.check("the grate pays over holding forward", broke.exit_mps >= over.exit_mps + PAYS_MPS,
		"%.0f against %.0f" % [broke.exit_mps, over.exit_mps])
	_t.check("the slam through it is not anchored", broke.exit_mps >= GRATE_MPS, "%.0f m/s" % broke.exit_mps)
	_t.check("the way out of the hall keeps its speed", broke.lost.get("out", {}).get("share", 1.0) <= MAY_LOSE,
		Drive.describe_loss(broke))
	await _roll_over_grate()
	_t.eq("a ball only rolling over leaves it whole", _game.ctx.destructibles.state_of("powerhouse_grate"), "intact")
	var row := _row("destructible_rows", "powerhouse_grate")
	var weight: float = row["drop_mps"]
	row.erase("drop_mps")
	await _roll_over_grate()
	_t.eq("planted: a grate that asks no weight breaks under it",
		_game.ctx.destructibles.state_of("powerhouse_grate"), "shattered")
	row["drop_mps"] = weight


func _roll_over_grate() -> void:
	_game.world.rebuild_pipe_works()
	_game.world.rebuild_destructibles()
	for i in 3:
		await physics_frame
	var at: Array = _row("destructible_rows", "powerhouse_grate")["at"]
	_game.player.source.hold = {}
	_game.player.reset_to(Vector3(float(at[0]), 21.05, float(at[2]) - 12.0), Vector3(0.0, 0.0, 14.0))
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame


func _high_road(over: Dictionary) -> void:
	var high: Dictionary = await _drive("skill high")
	_t.check("the high road leaves higher than the roof way", high.exit_y >= over.exit_y + HIGHER_M,
		"y %.0f against %.0f" % [high.exit_y, over.exit_y])
	var pays := PAYS_MPS if Engine.physics_ticks_per_second == GAME_HZ else 0.0
	# Read behind both bends: at the building's wall the ball is still in the middle of the high road's.
	_t.check("the high road pays over holding forward", high.past_mps > over.past_mps + pays,
		"%.1f against %.1f" % [high.past_mps, over.past_mps])
	_t.check("the kick puts the ball on the high road", _lowest_beside_road(high) >= ON_ROAD_Y, "y %.0f at its lowest" % _lowest_beside_road(high))
	var rows: Array = _park["pipe_rows"]
	_park["pipe_rows"] = rows.filter(func(r): return r["id"] != "high_kick")
	var low: Dictionary = await _drive("skill high")
	_park["pipe_rows"] = rows
	_t.check("planted: without its kick the same keys do not pay", low.past_mps <= over.past_mps + pays,
		"%.1f against %.1f" % [low.past_mps, over.past_mps])
	_t.check("planted: without its kick the same keys stay low", _lowest_beside_road(low) > 0.0 and _lowest_beside_road(low) < ON_ROAD_Y, "y %.0f" % _lowest_beside_road(low))


## The lowest a drive gets on the high road's stretch; -INF for one that never comes by.
func _lowest_beside_road(d: Dictionary) -> float:
	var lowest := INF
	for at: Array in d.trace:
		var place: Vector3 = at[1]
		if place.x > 99.0 and place.z > ROAD_Z.x and place.z < ROAD_Z.y:
			lowest = minf(lowest, place.y)
	return lowest if lowest < INF else -INF


## A whole drive ends a few metres a second apart from one run to the next. So each pair starts from the same place on the
## roof, where a driver who holds the inside of the bend comes by, and only the boost differs.
func _skill_pays() -> void:
	var gain: float = await _boost_gain()
	_t.check("a boost on the inside of the bend pays over the same keys without it", gain >= PAYS_MPS, "%.1f m/s more" % gain)
	var chute := _row("pipe_rows", "spill_chute")
	var kept := chute.duplicate()
	chute.erase("boost_mps")
	chute.erase("boost_push")
	gain = await _boost_gain()
	chute.merge(kept)
	_t.check("planted: on water that does not answer a boost it does not pay", gain < PAYS_MPS, "%.1f m/s more" % gain)


## What a boost adds to the speed on the way out, on average over the pairs.
func _boost_gain() -> float:
	var gain := 0.0
	for x: float in BOOST_FROM_X:
		var exits := []
		for line: Dictionary in [Lines.over(-3.0, BOOST_FROM_MPS), Lines.boost(-3.0, BOOST_FROM_MPS)]:
			var d: Dictionary = await Drive.drive(self, _game, {"from": Vector2(x, 504.0), "from_y": 21.1, "speed": BOOST_FROM_MPS,
				"via": [[x, 520.0, {"follow": true}]] + line.via.slice(5), "seconds": 6.0})
			exits.append(d.exit_mps)
		print("boost from x %.0f: %.1f, without %.1f" % [x, exits[1], exits[0]])
		gain += (exits[1] - exits[0]) / BOOST_FROM_X.size()
	return gain


## A still ball on the ground under the roof chute stays put. The control is the same ball on the
## chute, which the water carries off.
func _dry_underneath() -> void:
	var under: float = await _drift(Vector3(135.0, 1.3, 508.0))
	var on: float = await _drift(Vector3(135.0, 21.3, 508.0))
	_t.check("the roof's water does not reach the ground under it", under < 0.5, "drifted %.1f m" % under)
	_t.check("control: on the chute the same still ball is carried off", on > 3.0, "drifted %.1f m" % on)


## A ball that leaves the roof late comes down over the high outlet, and flies on through it.
func _past_the_outlet() -> void:
	var player: Node3D = _game.player
	player.source.hold = {}
	player.reset_to(Vector3(92.0, 21.0, 574.0), Vector3(-34.0, 0.0, 2.0))
	var slowest := INF
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if player.shown_position().x < 68.0:
			break
		slowest = minf(slowest, Vector2(player.state.velocity.x, player.state.velocity.z).length())
	_t.check("a ball that comes down on the high outlet keeps its speed", player.shown_position().x < 68.0 and slowest > 28.0,
		"at x %.0f, slowest %.0f m/s" % [player.shown_position().x, slowest])


## How far a ball put down still moves in a second and a half.
func _drift(from: Vector3) -> float:
	_game.world.rebuild_pipe_works()
	for i in 3:
		await physics_frame
	_game.player.source.hold = {}
	_game.player.reset_to(from, Vector3.ZERO)
	for i in int(1.5 * Engine.physics_ticks_per_second):
		await physics_frame
	var at: Vector3 = _game.player.shown_position()
	return Vector2(at.x - from.x, at.z - from.z).length()


## Names of solid-coloured meshes under `from` that would hide the ball.
func _unmarked(from: Node) -> Array[String]:
	var out: Array[String] = []
	for view: MeshInstance3D in from.find_children("*", "MeshInstance3D", true, false):
		var paint := view.material_override as StandardMaterial3D
		if paint != null and paint.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			out.append(str(view.get_parent().name))
	return out


func _ball_in_sight() -> void:
	var bare := _unmarked(_game.world.pipe_works)
	_t.check("every face of the building cuts away between eye and ball", bare.is_empty(), ", ".join(bare.slice(0, 5)))
	var plain := Node3D.new()
	var view := MeshInstance3D.new()
	view.mesh = BoxMesh.new()
	view.material_override = StandardMaterial3D.new()
	plain.add_child(view)
	_t.check("planted: a plain mesh does not", not _unmarked(plain).is_empty())
	plain.free()


func _row(table: String, id: String) -> Dictionary:
	for row: Dictionary in _park[table]:
		if row["id"] == id:
			return row
	return {}
