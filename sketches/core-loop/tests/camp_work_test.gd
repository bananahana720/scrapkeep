# PLANT --plant-saved-fall -> [chaser and chaser: nobody drops like a stone when the ball is noticed, 90 Hz]
# PLANT --plant-snap -> [kite_drone rights itself without a snap, 90 Hz]
extends SceneTree

# A pack at its nest is at work until it notices the ball. Then the news goes
# from neighbour to neighbour, and everybody is a full enemy again.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const CampWork := preload("res://src/combat/camp_work.gd")
const Acts := preload("res://src/combat/camp_acts.gd")
const Roster := preload("res://src/combat/roster.gd")
const PigRun := preload("res://src/world/pig_run.gd")
const FAR := 90.0
# Looks at a track this often for each second of it.
const SAMPLES := 50.0
# Somebody who only nods is busy too.
const TOP := Vector3(0.0, 2.0, 0.0)
const NOSE := Vector3(0.0, 0.0, -2.0)
# No act and no hop off a barrel is faster.
const ACT_TOP_MPS := 22.0
# How upright each still is when it leans far enough to be woken in the middle of it.
const LEANS := {"chaser": 0.5, "kite_drone": -0.5, "hooker": 0.985}
const MEET_MPS := 12.0
# A ball lies this close to a machine that turns up beside it, on so many sides. By itself it creeps down the slope there
# at 0.5 m/s and 0.15 m in this time.
const REST_RADIUS := 1.03
const REST_SIDES := 12
const REST_S := 0.6
const REST_MPS := 0.8
const REST_MOVED_M := 0.25
const TICK_RATES := [60, 90, 120]
const RACE_BALL := Vector2(124.0, 170.0)
# The barrel act where the canal passes it: how far off the ball starts, and how
# fast it comes. The first machines of the game must be easy to see when they stop.
const CANAL_FROM_M := 75.0
const CANAL_SPEEDS := [15.0, 26.0]
const CANAL_LINE_X := 128.0
# As long as the pipe drums need to have rolled past in each of their lanes.
const DRUMS_PASS_S := 24.0
const DRUM_HALF_M := 1.5
const DRUM_AIR_M := 3.0
const PICTURE_PX := 900.0
# The faster the ball, the wider the picture and the smaller they are in it.
const SEEN_PX := {15.0: 60.0, 26.0: 48.0}

var game
var ball: Vector3
var t := T.new("camp_work_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _run() -> void:
	_rows()
	_places()
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 23
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await _frames(0.1)
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	game.player.reset_to(game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	await _frames(1.0)
	ball = game.player.shown_position()
	# A quick look at one scene alone.
	if "--only=snaps" in OS.get_cmdline_user_args() or T.plant_active("--plant-snap"):
		await _nobody_snaps_upright()
		quit(t.verdict())
		return
	if "--only=rests" in OS.get_cmdline_user_args():
		await _a_ball_at_rest_stays()
		quit(t.verdict())
		return
	if "--only=throws" in OS.get_cmdline_user_args():
		await _the_ball_is_not_thrown()
		quit(t.verdict())
		return
	if "--only=falls" in OS.get_cmdline_user_args() or T.plant_active("--plant-saved-fall"):
		await _no_fall_is_saved_up()
		await _the_ball_is_not_thrown()
		quit(t.verdict())
		return
	if "--only=canal" in OS.get_cmdline_user_args():
		await _the_canal_crew()
		quit(t.verdict())
		return
	await _at_work()
	await _no_fall_is_saved_up()
	await _the_ball_is_not_thrown()
	await _nobody_snaps_upright()
	await _a_ball_at_rest_stays()
	await _who_has_no_trade_just_comes()
	await _they_face_their_work()
	await _the_tower_comes_down()
	await _one_tells_the_next()
	await _a_hit_wakes_them()
	await _the_hook_ends_it()
	await _a_slam_is_heard()
	await _quiet_gets_closer()
	await _sent_ones_come()
	await _dead_hands_leave()
	await _who_never_worked_keeps_its_turn()
	await _too_near()
	await _barrel_race()
	await _the_canal_crew()
	await _next_place()
	quit(t.verdict())


# The data: every trade names an act that exists and closes its loop.
func _rows() -> void:
	for kind in Roster.ROWS:
		var row: Dictionary = Roster.row(kind).get("work", {})
		if not row.is_empty():
			t.check("%s has an act of its own" % kind, Acts.ACTS.has(row.act))
			t.check("%s has a sound for it" % kind, ResourceLoader.exists(CampWork.SOUND % row.sound))
	for act_name in Acts.ACTS:
		var act: Dictionary = Acts.ACTS[act_name]
		t.check("%s lands its joke inside the loop" % act_name, act.beat > 0.0 and act.beat < act.loop)
		var tracks: Array = act.cast + act.get("solo", []) + act.props.map(func(prop: Dictionary) -> Array: return prop.keys)
		for i in tracks.size():
			var fastest := 0.0
			var last: Array = Acts.pose(tracks[i], 0.0, act.loop, act.get("smooth", false))
			for step in range(1, int(act.loop * SAMPLES) + 1):
				var now: Array = Acts.pose(tracks[i], step / SAMPLES, act.loop, act.get("smooth", false))
				fastest = maxf(fastest, now[0].distance_to(last[0]) * SAMPLES)
				last = now
			if i < act.cast.size() + act.get("solo", []).size():
				t.check("%s, hand %d never jumps" % [act_name, i], fastest < 22.0, "%.1f m/s" % fastest)


# The fixed places: people with a trade, and no race under a machine on a cable.
func _places() -> void:
	for park in Acts.POSTS:
		for post in Acts.POSTS[park]:
			t.check("%s, %s: everybody has a trade" % [park, post.id], post.kinds.all(func(kind: String) -> bool: return Roster.row(kind).has("work")))
	for park in Acts.RACES:
		var race: Dictionary = Acts.RACES[park]
		var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % park))
		for cable in rows.get("hung_rows", []):
			var half := Vector2.RIGHT.rotated(-deg_to_rad(cable.yaw_deg)) * float(cable.span) * 0.5
			var at := Vector2(cable.at[0], cable.at[1])
			t.check("the race of %s keeps clear of %s" % [park, cable.id],
				Geometry2D.segment_intersects_segment(race.from, race.to, at - half, at + half) == null)
	for park in Acts.LANES:
		var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % park))
		for lane in Acts.LANES[park]:
			_beside(park, lane, rows.destructible_rows)


# In a channel the ball rolls straight at whatever comes down ahead of it. The
# scene is 8 to 12 m to the side of that, and does not stand in a box or a grate.
func _beside(park: String, lane: Dictionary, things: Array) -> void:
	var way: Vector2 = (lane.to - lane.from).normalized()
	var near := INF
	var far := 0.0
	var clear := INF
	var back := 0.0
	for m in range(0, floori(lane.from.distance_to(lane.to)) + 1):
		var down: Vector2 = lane.from + way * m
		var at := CampWork.beside_the_lane([lane], down + way.orthogonal() * 3.0, down - way * FAR)
		near = minf(near, absf((at - lane.from).cross(way)))
		far = maxf(far, absf((at - lane.from).cross(way)))
		back = maxf(back, (down - at).dot(way))
		for thing in things:
			clear = minf(clear, Vector2(thing.at[0], thing.at[2]).distance_to(at) - Vector2(thing.size[0], thing.size[2]).length() * 0.5)
	t.check("%s: a scene is beside the ball's way" % park, near >= 8.0 and far <= 12.0, "%.1f to %.1f m" % [near, far])
	t.check("%s: and never nearer to the ball for it" % park, back < 0.1, "%.1f m" % back)
	t.check("%s: and stands in nothing" % park, clear > 3.0, "%.1f m" % clear)
	var off: Vector2 = lane.from + way * 40.0 + way.orthogonal() * (float(lane.wide) + 1.0)
	t.check("%s: one that is beside it already stays there" % park, CampWork.beside_the_lane([lane], off, lane.from) == off)


# Whoever works at something looks at it, whichever way its body is built, and
# what it lifts goes round with it.
func _they_face_their_work() -> void:
	for kind in ["hooker"]:
		var made: Array = await _pack([kind, kind])
		var lead = made[1][0]
		var load_of: Node3D = made[0].get_node("Fishline")
		var worst := 1.0
		for i in ceili(5.0 * Engine.physics_ticks_per_second):
			await physics_frame
			var out: Vector3 = (load_of.global_position - lead.global_position).slide(Vector3.UP)
			worst = minf(worst, -lead.machine.global_basis.z.slide(Vector3.UP).normalized().dot(out.normalized()))
		t.check("%s looks at its work" % kind, worst > 0.8, "%.2f" % worst)
		lead.notice("seen")
		# As long as the scene still has it. After that it turns by its own rules.
		var best := -1.0
		for i in ceili(CampWork.TURN_S * Engine.physics_ticks_per_second):
			await physics_frame
			var to: Vector3 = (game.player.shown_position() - lead.global_position).slide(Vector3.UP).normalized()
			best = maxf(best, -lead.machine.global_basis.z.slide(Vector3.UP).normalized().dot(to))
		t.check("%s turns to the ball" % kind, best > 0.95, "%.2f" % best)


# Nothing is left hanging in the air when the work stops.
func _the_tower_comes_down() -> void:
	var made: Array = await _pack(["lobber", "lobber"])
	await _frames(4.0)
	var crates: Array = made[0].get_children().filter(func(node) -> bool: return node is MeshInstance3D)
	var heights := func() -> Array: return crates.map(func(crate) -> float: return crate.global_position.y - game.ctx.terrain.height(crate.global_position.x, crate.global_position.z))
	t.check("the tower stands", heights.call().max() > 5.0, "%.1f m" % heights.call().max())
	made[1][0].notice("seen")
	await _frames(2.0)
	t.check("and lies on the ground once they have noticed", heights.call().max() < 1.5, "%.1f m" % heights.call().max())


# Nobody of the last scene is left to stand in the ball's way.
func _start_over() -> void:
	CampWork.clear(self)
	for old in get_nodes_in_group("enemy"):
		old.queue_free()
	game.player.reset_to(ball)
	await _frames(0.1)


func _pack(kinds: Array, away := FAR, patience := INF, way := Vector3.RIGHT, above := 1.5) -> Array:
	await _start_over()
	var out := []
	for i in kinds.size():
		var place: Vector3 = ball + way * away + Vector3(way.z, 0.0, way.x) * 4.0 * i
		out.append(game.combat.spawn_enemy(kinds[i], game.ctx.terrain.drop_point(place.x, place.z, above)))
	var scene := CampWork.gather(out, game.ctx.root, game.ctx.player, game.ctx.terrain, game.events, way, patience)
	await _frames(1.0)
	return [scene, out]


func _at_work() -> void:
	for kinds in [["chaser", "chaser"], ["prop_crew", "prop_crew"], ["kite_drone", "kite_drone"], ["chaser"], ["chaser", "lobber"],
			["lobber", "lobber"], ["hooker", "hooker"], ["plated_brute"]]:
		var told := []
		var made: Array = await _pack(kinds)
		var label := " and ".join(kinds)
		t.check("%s are at work" % label, made[0] != null and made[1].all(func(enemy) -> bool: return enemy.is_at_work()))
		var from: Array = made[1].map(func(enemy) -> Vector3: return enemy.to_global(TOP))
		var moved := 0.0
		var deep := INF
		for i in ceili(6.0 * Engine.physics_ticks_per_second):
			await physics_frame
			for n in made[1].size():
				var enemy = made[1][n]
				moved = maxf(moved, enemy.to_global(TOP).distance_to(from[n]))
				deep = minf(deep, enemy.global_position.y - enemy.half_height - game.ctx.terrain.height(enemy.global_position.x, enemy.global_position.z))
				if enemy.is_telegraphing():
					told.append(enemy.kind)
		t.check("%s do something" % label, moved > 0.5, "%.1f m" % moved)
		t.check("%s stay above the ground" % label, deep > -0.05, "%.2f m" % deep)
		t.eq("%s threaten nobody" % label, told, [])
		t.check("%s are still at it" % label, made[1].all(func(enemy) -> bool: return enemy.is_at_work()))


func _above_ground(enemy) -> float:
	return enemy.global_position.y - enemy.half_height - game.ctx.terrain.height(enemy.global_position.x, enemy.global_position.z)


# The scene takes a machine that has not landed yet and holds it up on its barrel or stack. It must not fall there
# tick after tick and be put back: the ball would touch a body that shoots up a metre, and a machine that is let go would
# hit the ground at once.
func _no_fall_is_saved_up() -> void:
	for hz in TICK_RATES:
		Engine.physics_ticks_per_second = hz
		for kinds in [["chaser", "chaser"], ["lobber", "lobber"], ["hooker", "hooker"], ["plated_brute"]]:
			var pack: Array = (await _pack(kinds, FAR, INF, Vector3.RIGHT, 6.0))[1]
			var label := "%s: %%s, %d Hz" % [" and ".join(kinds), hz]
			var up := 0.0
			var held := 0.0
			for i in 4 * hz:
				await physics_frame
				for enemy in pack:
					up = maxf(up, _above_ground(enemy))
					var pushes: Vector3 = PhysicsServer3D.body_get_state(enemy.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
					held = maxf(held, maxf(pushes.length(), enemy.velocity.length()))
			t.check(label % "at work nobody moves faster than its act", held < ACT_TOP_MPS, "%.1f m/s, up to %.1f m high" % [held, up])
			pack[0].notice("hit")
			var dropped := 0.0
			for i in hz * 2:
				await physics_frame
				for enemy in pack:
					if T.plant_active("--plant-saved-fall") and i == hz / 2:
						enemy.velocity.y = -156.0
						enemy.global_position.y += 2.5
					dropped = maxf(dropped, -enemy.velocity.y)
			t.check(label % "nobody drops like a stone when the ball is noticed", dropped < ACT_TOP_MPS, "%.1f m/s" % dropped)
			var hangs: Array = pack.map(func(enemy) -> float: return _above_ground(enemy))
			t.check(label % "and two seconds later all stand on the ground", hangs.max() < 0.6, "%.1f m" % hangs.max())
	Engine.physics_ticks_per_second = 90


# Woken in the middle of a lean, a machine rights itself, and no part of it snaps through a ball that touches it.
func _nobody_snaps_upright() -> void:
	for hz in TICK_RATES:
		Engine.physics_ticks_per_second = hz
		for kind in ["chaser", "kite_drone", "hooker"]:
			var pack: Array = (await _pack([kind, kind]))[1]
			var leans: Node3D = null
			for i in 14 * hz:
				await physics_frame
				for enemy in pack:
					if leans == null and enemy.global_basis.y.y < LEANS[kind]:
						leans = enemy
				if leans != null:
					break
			t.check("%s leans in its act, %d Hz" % [kind, hz], leans != null)
			if leans == null:
				continue
			var from := leans.global_basis.y.angle_to(Vector3.UP)
			# The ball rolls past behind its back meanwhile, so the shorter way round changes sides.
			var back: Vector3 = leans.global_basis.z.slide(Vector3.UP).normalized()
			var aside := back.cross(Vector3.UP)
			game.player.reset_to(leans.global_position + back * 6.0 - aside * 3.0, aside * 12.0)
			var top: Vector3 = leans.global_basis * TOP
			var nose: Vector3 = leans.global_basis * NOSE
			if T.plant_active("--plant-snap"):
				leans.global_basis = Basis(Vector3.UP, leans.rotation.y)
			leans.notice("hit")
			var fastest := 0.0
			for i in hz:
				await physics_frame
				fastest = maxf(fastest, top.distance_to(leans.global_basis * TOP) * hz)
				# Once it is its own again it turns about its middle at its own pace.
				if leans.is_at_work():
					fastest = maxf(fastest, nose.distance_to(leans.global_basis * NOSE) * hz)
				top = leans.global_basis * TOP
				nose = leans.global_basis * NOSE
			t.check("%s rights itself without a snap, %d Hz" % [kind, hz], fastest < ACT_TOP_MPS and leans.global_basis.y.y > 0.98,
				"from %.0f degrees, %.1f m/s" % [rad_to_deg(from), fastest])
	Engine.physics_ticks_per_second = 90


# A ball that lies right beside a leaning machine stays where it is while the machine turns up. `--hz=90` asks at one rate.
func _a_ball_at_rest_stays() -> void:
	for hz: int in TICK_RATES:
		if Array(OS.get_cmdline_user_args()).any(func(arg: String): return arg.begins_with("--hz=") and arg != "--hz=%d" % hz):
			continue
		Engine.physics_ticks_per_second = hz
		var pushed: Array[String] = []
		var asked := 0
		for side in REST_SIDES:
			var leans: Node3D = await _leaning("chaser", hz)
			if leans == null:
				continue
			asked += 1
			var at := _beside_it(leans, Vector3.FORWARD.rotated(Vector3.UP, TAU * side / REST_SIDES))
			game.player.reset_to(at)
			leans.notice("hit")
			var fastest := 0.0
			for i in ceili(REST_S * hz):
				await physics_frame
				fastest = maxf(fastest, game.player.state.velocity.slide(Vector3.UP).length())
			var moved: float = (game.player.shown_position() - at).slide(Vector3.UP).length()
			if fastest > REST_MPS or moved > REST_MOVED_M:
				pushed.append("side %d: %.1f m/s, %.2f m" % [side * 360 / REST_SIDES, fastest, moved])
		t.check("a ball at rest beside a leaning chaser stays there while it turns up, %d Hz" % hz, asked == REST_SIDES and pushed.is_empty(),
			"%d sides, pushed at %s" % [asked, pushed])
	Engine.physics_ticks_per_second = 90


# One of a fresh pair in the middle of its lean, or null when nobody leans in time.
func _leaning(kind: String, hz: int) -> Node3D:
	var pack: Array = (await _pack([kind, kind]))[1]
	for i in 14 * hz:
		await physics_frame
		for enemy in pack:
			if enemy.global_basis.y.y < LEANS[kind]:
				return enemy
	return null


# The nearest place on the ground on that side where the ball touches nothing.
func _beside_it(body: Node3D, way: Vector3) -> Vector3:
	var round_one := SphereShape3D.new()
	round_one.radius = REST_RADIUS
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = round_one
	ask.exclude = [game.player.body().get_rid()]
	ask.collision_mask = body.collision_layer
	var space: PhysicsDirectSpaceState3D = game.player.body().get_world_3d().direct_space_state
	var out := 0.0
	var at := Vector3.ZERO
	while out < 8.0:
		var spot := body.global_position + way * out
		at = game.ctx.terrain.drop_point(spot.x, spot.z, 1.05)
		ask.transform.origin = at
		if space.intersect_shape(ask, 1).is_empty():
			break
		out += 0.02
	return at


# The ball meets the one on the barrel while it is still up there, from the side and from below.
func _the_ball_is_not_thrown() -> void:
	for hz in TICK_RATES:
		Engine.physics_ticks_per_second = hz
		for way in [Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0)]:
			var pack: Array = (await _pack(["chaser", "chaser"], FAR, INF, Vector3.RIGHT, 6.0))[1]
			await _frames(4.0)
			var rider: Node3D = pack[0]
			var from: Vector3 = rider.global_position - way * (rider.half_height + 1.3)
			game.player.reset_to(from, way * MEET_MPS)
			var fastest := 0.0
			var highest := 0.0
			for i in hz:
				await physics_frame
				fastest = maxf(fastest, game.player.state.velocity.length())
				highest = maxf(highest, game.player.shown_position().y - from.y)
			t.check("a ball that meets the one on the barrel is not thrown, way %s, %d Hz" % [way, hz], fastest < MEET_MPS * 1.25 and highest < 4.0,
				"%.1f m/s, %.1f m up" % [fastest, highest])
	Engine.physics_ticks_per_second = 90


# Its act waits in camp_acts.gd. Until one is in its row, it arrives as before.
func _who_has_no_trade_just_comes() -> void:
	for kind in ["lamp_swarm"]:
		var made: Array = await _pack([kind, kind])
		t.check("a pack of only %s arrives" % kind, made[1].size() == 2 and made[1].all(func(enemy) -> bool: return is_instance_valid(enemy) and not enemy.is_dead()))
		t.check("%s have no scene" % kind, made[0] == null and get_nodes_in_group(CampWork.GROUP).is_empty())
		t.check("no %s is at work" % kind, made[1].all(func(enemy) -> bool: return not enemy.is_at_work()))


func _one_tells_the_next() -> void:
	var made: Array = await _pack(["chaser", "chaser", "lobber", "chaser"])
	var heard := []
	var clock := [0]
	for enemy in made[1]:
		enemy.noticed.connect(func(cause: String): heard.append([cause, clock[0]]))
	made[1][0].notice("seen")
	for i in ceili(2.4 * Engine.physics_ticks_per_second):
		clock[0] += 1
		await physics_frame
	t.eq("one sees it, the others are told", heard.map(func(row: Array) -> String: return row[0]), ["seen", "told", "told", "told"])
	var when: Array = heard.map(func(row: Array) -> float: return float(row[1]) / Engine.physics_ticks_per_second)
	t.check("one after the other, within about a second", when.size() == 4 and when[1] > 0.1 and when[2] > when[1] and when[3] > when[2] and when[3] < 1.3, str(when))
	t.check("then all of them are awake", made[1].all(func(enemy) -> bool: return not enemy.is_at_work()))
	t.check("and the turn runs out", made[1].all(func(enemy) -> bool: return absf(enemy.rotation.x) < 0.02 and absf(enemy.rotation.z) < 0.02))


func _a_hit_wakes_them() -> void:
	var made: Array = await _pack(["prop_crew", "prop_crew"])
	var heard := []
	made[1][1].noticed.connect(func(cause: String): heard.append(cause))
	var hp: float = made[1][1].hp
	made[1][1].take_damage(1.0)
	await _frames(0.1)
	t.eq("a hit is noticed", heard, ["hit"])
	t.check("and counts in full", made[1][1].hp < hp)


func _the_hook_ends_it() -> void:
	var made: Array = await _pack(["hooker", "chaser"])
	made[1][0].drop_everything()
	t.check("a hook in its side ends the work", not made[1][0].is_at_work())
	var up: Vector3 = made[1][1].global_position + Vector3.UP * 6.0
	for i in 20:
		made[1][1].hang(up, Basis.IDENTITY, 1.0 / Engine.physics_ticks_per_second)
		await physics_frame
	t.check("and what is lifted stays where it is held", made[1][1].global_position.distance_to(up) < 0.05)
	made[1][1].unhang(Vector3.ZERO)


func _a_slam_is_heard() -> void:
	var made: Array = await _pack(["chaser", "chaser"], 60.0)
	game.events.slammed.emit(made[1][0].global_position + Vector3(20, 0, 0), 1.0, 1.0)
	await _frames(0.05)
	t.check("a slam near by is heard", made[1].any(func(enemy) -> bool: return not enemy.is_at_work()))
	made = await _pack(["chaser", "chaser"], 100.0)
	game.events.slammed.emit(ball, 1.0, 1.0)
	await _frames(0.05)
	t.check("a slam far off is not", made[1].all(func(enemy) -> bool: return enemy.is_at_work()))


# Rolling up slowly from behind gets nearer than racing in. The ball is led along
# the ground: let go, it leaves the slope and sails over them, and that is
# another way in.
func _quiet_gets_closer() -> void:
	var gaps := []
	for speed in [6.0, 28.0]:
		var made: Array = await _pack(["chaser", "chaser"], FAR, INF, Vector3.BACK)
		var gap := INF
		var at: Vector3 = game.player.shown_position()
		for i in ceili(20.0 * Engine.physics_ticks_per_second):
			if made[1].any(func(enemy) -> bool: return not enemy.is_at_work()):
				break
			var to: Vector3 = made[0].global_position - game.player.shown_position()
			var flat: Vector3 = Vector3(to.x, 0.0, to.z).normalized() * speed
			at += flat / Engine.physics_ticks_per_second
			game.player.reset_to(game.ctx.terrain.drop_point(at.x, at.z, 1.05), flat)
			await physics_frame
			gap = Vector2(to.x, to.z).length()
		gaps.append(gap)
	t.check("a slow ball gets closer than a fast one", gaps[0] < gaps[1] - 3.0, "%.1f m against %.1f m" % gaps)
	t.check("nobody sleeps through a ball at the door", gaps[0] > 6.0)


func _sent_ones_come() -> void:
	var made: Array = await _pack(["chaser", "chaser"], FAR, 2.0)
	await _frames(3.0)
	t.check("a pack that was sent does not stay at it", made[1].all(func(enemy) -> bool: return not enemy.is_at_work()))


func _dead_hands_leave() -> void:
	var made: Array = await _pack(["chaser", "chaser"])
	made[1][0].take_damage(99999.0)
	await _frames(1.6)
	t.check("the other one is not left at work beside it", not is_instance_valid(made[1][1]) or not made[1][1].is_at_work())


# Only somebody who comes from work is turned back. What turns or leans a machine
# in a fight or on a hook is left alone.
func _who_never_worked_keeps_its_turn() -> void:
	await _start_over()
	var way := Vector3(0.2, 1.2, 0.3)
	var at: Vector3 = game.ctx.terrain.drop_point(ball.x + 30.0, ball.z, 1.5)
	var enemy = game.combat.spawn_enemy("chaser", at)
	await _frames(0.5)
	enemy.rotation = way
	await _frames(0.5)
	t.check("a machine that never worked keeps the way it is turned", enemy.rotation.is_equal_approx(way), str(enemy.rotation))


func _too_near() -> void:
	var made: Array = await _pack(["chaser", "chaser"], 14.0)
	await _frames(1.0)
	t.check("nobody pretends right in front of the ball", made[1].all(func(enemy) -> bool: return not is_instance_valid(enemy) or not enemy.is_at_work()))


# On the Dam's own track, the ball coming down beside it as a player does. They
# wait at the line, go when the ball comes, stay beside it, and at the end one
# gets off and one falls off.
func _barrel_race() -> void:
	var row: Dictionary = Acts.RACES.park_dam
	var above: Vector3 = game.ctx.terrain.drop_point(RACE_BALL.x, RACE_BALL.y, 1.05)
	for hz in TICK_RATES:
		var usual := Engine.physics_ticks_per_second
		Engine.physics_ticks_per_second = hz
		await _start_over()
		var pack := await _racers(row, above)
		var race: Node3D = pack.pop_back()
		t.check("nobody starts before the ball comes, %d Hz" % hz, not race.racing() and pack.all(func(enemy) -> bool: return enemy.is_at_work()))
		var beside := 0.0
		var rolled := 0.0
		var kegs := race.get_children().filter(func(node: Node) -> bool: return node is MeshInstance3D and not String(node.name).begins_with("Chequers"))
		var line: Node3D = race.get_node("Chequers")
		var drawn := line.global_position
		var strayed := 0.0
		var highest := 0.0
		game.player.set_frozen(false)
		for i in ceili(9.0 * hz):
			_roll(Vector3(0.0, 0.0, 1.0), 30.0)
			await physics_frame
			var by: float = game.player.shown_position().z
			var on: bool = is_instance_valid(race) and race.racing()
			if on and pack.any(func(enemy) -> bool: return is_instance_valid(enemy) and enemy.is_at_work() and absf(enemy.global_position.z - by) < 30.0):
				beside += 1.0 / hz
			if is_instance_valid(line):
				strayed = maxf(strayed, line.global_position.distance_to(drawn))
			for keg in kegs:
				if is_instance_valid(keg):
					highest = maxf(highest, keg.global_position.y - game.ctx.terrain.height(keg.global_position.x, keg.global_position.z))
			for enemy in pack:
				if is_instance_valid(enemy) and not enemy.is_at_work():
					rolled = maxf(rolled, enemy.global_basis.y.angle_to(Vector3.UP))
			if by > row.to.y + 60.0:
				break
		t.check("they race beside the ball, %d Hz" % hz, beside > 3.0, "%.1f s, the ball came from %.0f to %.0f" % [beside, above.z, game.player.shown_position().z])
		t.check("and are enemies again at the end, %d Hz" % hz, pack.all(func(enemy) -> bool: return not is_instance_valid(enemy) or not enemy.is_at_work()))
		t.check("the last one falls off head over heels, %d Hz" % hz, rolled > 2.0, "%.1f rad" % rolled)
		t.check("the barrels roll on low enough to stay in the picture, %d Hz" % hz, kegs.size() == 2 and highest > 1.5 and highest < 8.0, "%.1f m up" % highest)
		t.check("and the line they start at stays where it is, %d Hz" % hz, strayed < 0.1, "%.1f m" % strayed)
		Engine.physics_ticks_per_second = usual
	# One blow knocks a racer off its barrel, and it pays double.
	await _start_over()
	var pack := await _racers(row, above)
	var race: Node3D = pack.pop_back()
	game.player.set_frozen(false)
	for i in ceili(3.0 * Engine.physics_ticks_per_second):
		_roll(Vector3(0.0, 0.0, 1.0), 30.0)
		await physics_frame
		if race.racing() and i % 10 == 0 and pack[0].global_position.z > row.from.y + 10.0:
			break
	var pays: int = pack[0].scrap_value
	var paid := [0]
	pack[0].died.connect(func(_at: Vector3, scrap: int): paid[0] = scrap)
	t.check("the race is on", race.racing())
	pack[0].take_damage(1.0)
	t.eq("one blow is enough on a barrel, and pays double", paid[0], pays * 2)
	await _ram_a_racer(row, above)
	game.player.reset_to(ball)


# Beside them the ball never catches them. Steered onto their track it does, and
# without going faster than it went.
func _ram_a_racer(row: Dictionary, above: Vector3) -> void:
	await _start_over()
	var pack := await _racers(row, above)
	var race: Node3D = pack.pop_back()
	# The right one passes the foot of the cable that carries the ball away.
	var left: Node3D = pack[0] if pack[0].global_position.x < pack[1].global_position.x else pack[1]
	var causes := []
	var dead := [0]
	for enemy in pack:
		enemy.noticed.connect(func(cause: String): causes.append(cause))
		enemy.died.connect(func(_at: Vector3, _scrap: int): dead[0] += 1)
	var speed := 0.0
	game.player.set_frozen(false)
	for i in ceili(8.0 * Engine.physics_ticks_per_second):
		var at: Vector3 = game.player.shown_position()
		var way := Vector3(0.0, 0.0, 1.0)
		if race.racing() and at.z > row.from.y - 26.0:
			way = (left.global_position - at).slide(Vector3.UP).normalized()
		_roll(way, 25.0)
		await physics_frame
		if not causes.is_empty():
			break
	# From here on nobody pushes: the ball meets the machine by itself.
	await _frames(0.5)
	speed = game.player.planar_velocity().length()
	t.check("a ball that steers at a racer hits it", causes.has("hit"), "%s at z %.0f of %.0f" % [causes, game.player.shown_position().z, row.to.y])
	t.eq("and the one blow is a real one", dead[0], 1)
	t.check("and rolls on", speed > 20.0, "%.1f m/s" % speed)


# At this speed that way, along the ground. In the air it falls as it would.
func _roll(way: Vector3, speed: float) -> void:
	var at: Vector3 = game.player.shown_position()
	var ground: float = game.ctx.terrain.height(at.x, at.z)
	var next: float = game.ctx.terrain.height(at.x + way.x, at.z + way.z)
	var sink: float = game.player.state.velocity.y - 24.0 / Engine.physics_ticks_per_second
	game.player.set_velocity_now(way * speed + Vector3.UP * (sink if at.y > ground + 1.6 else (next - ground) * speed))


# The racers and, last, their race. The ball waits up the slope until the ground is there.
func _racers(row: Dictionary, above: Vector3) -> Array:
	game.player.reset_to(above)
	game.player.set_frozen(true)
	await _frames(0.5)
	var out := []
	for i in 2:
		out.append(game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(row.from.x + 4.0 * i - 2.0, row.from.y, 1.5)))
	out.append(CampWork.line_up(row, out.duplicate(), game.ctx.root, game.ctx.player, game.ctx.terrain, game.events))
	await _frames(2.0)
	return out


# The first machines of the game, reached down the canal. They go on until the ball
# is close, however fast it is. Then the one on the barrel falls off, the barrel
# comes to meet the ball, and both are full enemies.
func _the_canal_crew() -> void:
	var row: Dictionary = Acts.POSTS.park_dam[0]
	var way := Vector3(0.0, 0.0, 1.0)
	await _drums_pass_them(row)
	for hz in TICK_RATES:
		for speed in CANAL_SPEEDS:
			var usual := Engine.physics_ticks_per_second
			Engine.physics_ticks_per_second = hz
			var label := "canal at %.0f m/s, %d Hz" % [speed, hz]
			var made := await _canal_pack(row, speed)
			var rider = made[1][0]
			var mate = made[1][1]
			var keg: MeshInstance3D = made[0].get_node("Keg")
			var heard := []
			for enemy in made[1]:
				enemy.noticed.connect(func(cause: String): heard.append([enemy, cause, enemy.global_position.distance_to(game.player.shown_position()), maxf(_tall(rider), _tall(mate))]))
			var leant := 0.0
			var over := 0.0
			var jumped := 0.0
			var gap := INF
			var before := INF
			var last: Vector3 = rider.global_position
			var left := 2.0
			for i in ceili(9.0 * hz):
				# After the first look nobody pushes: the ball meets the barrel by itself.
				if heard.is_empty():
					_roll(Vector3((CANAL_LINE_X - game.player.shown_position().x) * 0.06, 0.0, 1.0).normalized(), speed)
				await physics_frame
				if not is_instance_valid(rider):
					break
				var step: float = rider.global_position.distance_to(last)
				last = rider.global_position
				if rider.is_at_work() or made[0].works_on(rider):
					jumped = maxf(jumped, step * hz)
				if heard.is_empty():
					continue
				left -= 1.0 / hz
				if made[0].works_on(rider):
					var lean: float = rider.global_basis.y.angle_to(Vector3.UP)
					if keg.top_level:
						over = maxf(over, lean)
					else:
						leant = maxf(leant, lean)
				if before == INF:
					before = keg.global_position.dot(way)
				gap = minf(gap, keg.global_position.dot(way) - before)
				if left <= 0.0:
					break
			t.eq("%s: the one on the barrel sees it, the other is told" % label, heard.map(func(one: Array) -> Array: return [one[0], one[1]]), [[rider, "seen"], [mate, "told"]])
			if not heard.is_empty():
				t.check("%s: not before it is 25 m away" % label, heard[0][2] < 25.1 and heard[0][2] > 20.0, "%.1f m" % heard[0][2])
				t.check("%s: the taller one is tall enough to see what they do" % label, heard[0][3] >= SEEN_PX[speed], "%.0f of %.0f px" % [heard[0][3], PICTURE_PX])
			t.check("%s: it wobbles" % label, leant > 0.2, "%.2f rad" % leant)
			t.check("%s: and goes over" % label, over > 2.5, "%.2f rad" % over)
			t.check("%s: without a jump" % label, jumped < 22.0, "%.1f m/s" % jumped)
			t.check("%s: the barrel comes towards the ball" % label, gap < -2.0, "%.1f m" % gap)
			t.check("%s: then they are enemies again" % label, made[1].all(func(enemy) -> bool: return not is_instance_valid(enemy) or not enemy.is_at_work()))
			Engine.physics_ticks_per_second = usual
	await _what_is_left_has_a_shadow(row)
	game.player.reset_to(ball)


# They go on working while the drums roll by in every lane, and none comes near.
func _drums_pass_them(row: Dictionary) -> void:
	var made := await _canal_pack(row, 0.0)
	game.player.set_frozen(true)
	var air := INF
	var passed := {}
	for i in ceili(DRUMS_PASS_S * Engine.physics_ticks_per_second):
		await physics_frame
		for run in get_nodes_in_group(PigRun.HUMP_GROUP):
			for drum in run.rolling():
				if absf(drum.at.z - row.at.y) < 1.0:
					passed[drum.lane] = true
				var end: Vector3 = (drum.axle * DRUM_HALF_M).slide(Vector3.UP)
				for enemy in made[1]:
					var at: Vector3 = Vector3(enemy.global_position.x, drum.at.y, enemy.global_position.z)
					air = minf(air, at.distance_to(Geometry3D.get_closest_point_to_segment(at, drum.at - end, drum.at + end)) - enemy.radius)
	t.check("the drums roll past the canal's crew in every lane", passed.size() == PigRun.LANES.size(), str(passed.keys()))
	t.check("with air between them", air >= DRUM_AIR_M, "%.1f m" % air)
	t.check("and the crew works on", made[1].all(func(enemy) -> bool: return is_instance_valid(enemy) and enemy.is_at_work()))
	game.player.set_frozen(false)


# As the world does it, with the ball coming down the canal.
func _canal_pack(row: Dictionary, speed: float) -> Array:
	await _start_over()
	game.player.reset_to(game.ctx.terrain.drop_point(CANAL_LINE_X, row.at.y - CANAL_FROM_M, 1.05))
	game.player.set_frozen(true)
	await _frames(0.5)
	var out := []
	for i in row.kinds.size():
		out.append(game.combat.spawn_enemy(row.kinds[i], game.ctx.terrain.drop_point(row.at.x + 4.0 * i - 2.0, row.at.y, 1.5)))
	var scene := CampWork.gather(out, game.ctx.root, game.ctx.player, game.ctx.terrain, game.events, Vector3(row.way.x, 0.0, row.way.y), INF, Vector2.INF, row)
	await _frames(1.0)
	game.player.set_frozen(false)
	game.player.set_velocity_now(Vector3(0.0, 0.0, speed))
	return [scene, out]


# How tall what is drawn of it is in the picture, in pixels.
func _tall(enemy) -> float:
	var camera := root.get_camera_3d()
	var into := camera.global_transform.affine_inverse()
	var low := INF
	var high := -INF
	for part in enemy.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or part.top_level or not part.is_visible_in_tree():
			continue
		for corner in part.mesh.get_faces():
			var at: Vector3 = into * (part.global_transform * corner)
			low = minf(low, at.y / -at.z)
			high = maxf(high, at.y / -at.z)
	return (high - low) / (2.0 * tan(deg_to_rad(camera.fov) * 0.5)) * PICTURE_PX


# Barrel and keg stand in the shade there and seemed to hang.
func _what_is_left_has_a_shadow(row: Dictionary) -> void:
	var made := await _canal_pack(row, 0.0)
	made[1][0].notice("seen")
	await _frames(1.6)
	for name in ["Keg", "Barrel"]:
		var thing: MeshInstance3D = made[0].get_node(name)
		var blot: MeshInstance3D = thing.get_node("GroundBlot")
		var at := thing.global_position
		var off := Vector2(blot.global_position.x - at.x, blot.global_position.z - at.z).length()
		# The round thing itself: a box around it turns with it and reaches into the ground.
		var low := INF
		for corner in thing.mesh.get_faces():
			low = minf(low, (thing.global_transform * corner).y - game.ctx.terrain.height(at.x, at.z))
		t.check("the %s has a shadow on the ground under it" % name, blot.visible and off < 0.3 and blot.global_basis.x.length() > 1.0, "%.2f m off, %.1f m wide" % [off, blot.global_basis.x.length()])
		t.check("and the %s lies on that ground" % name, absf(low) < 0.35, "%.2f m" % low)


func _next_place() -> void:
	await _pack(["chaser", "chaser"])
	game.events.stage_content_cleared.emit("arena")
	await _frames(0.05)
	t.check("the next place starts without a scene", get_nodes_in_group(CampWork.GROUP).is_empty())
