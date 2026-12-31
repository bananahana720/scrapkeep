# old map: none here, scripts/batch-look.mjs passes --table=beyond: the parks a player gets and the ones behind them
extends "res://tools/look_walk.gd"

# Films the same few moments of the stages in --stages, for scripts/batch-look.mjs, which compares two versions of the
# game. Every place comes from the plan of the old version: --plan=<folder> is where it is written (--lead=1) or read,
# so that a rock that moved does not move the lens with it.
#   --bosses=brindle   the arena of this boss instead of stages   --places=lap   where a won run ends
#   --moments=ram,break   only moments whose name starts so
#   --sparse   draw only what is saved (no graphics card)

@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "unsafe_cast", "return_value_discarded")

const Record := preload("res://tools/arrival_record.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")

const PITCH := -0.2
const DRAWS := 4
const FLOOR := 0.95
const RUN_UP_M := 16.0
const RUN_MPS := 38.0
const RAM_MPS := 30.0
const HIGH_M := 55.0
const DROP_M := 25.0
const FADE := 360
const POST_M := 2.5
const HEADINGS := 12
const MOST_BREAKS := 4
const MOST_HIDDEN := 3
const SAVED := Vector2i(960, 540)
const PLAN_WAIT_MS := 600000

var stages: Array = []
var bosses := PackedStringArray()
var only := PackedStringArray()
var places := PackedStringArray()
var plans := ""
var leads := false
var sparse := false
var plan := {}
var moments: Array[Dictionary] = []
var now := {}
var pilot_hold


func _tool_tag() -> String:
	return "batch_look"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--stages": stages = Array(value.split(",", false)).map(func(text): return int(text))
			"--bosses": bosses = value.split(",", false)
			"--places": places = value.split(",", false)
			"--moments": only = value.split(",", false)
			"--plan": plans = value
			"--lead": leads = value == "1"
			"--sparse": sparse = true
	stage = stages[0] if not stages.is_empty() else Record.stage_of(bosses[0] if not bosses.is_empty() else "brindle")
	super()
	root.size = Vector2i(640, 360) if sparse else Vector2i(1600, 900)
	root.content_scale_size = root.size


# Without a display it plays every moment and draws none: does each still show what it is there for?
func _require_out_dir(_require_display := true, mkdir := true) -> bool:
	return super(false, mkdir)


func _run() -> void:
	if sparse:
		RenderingServer.render_loop_enabled = false
		var _low := GraphicsPreset.apply("low")
	if not await _start():
		return
	if sparse:
		root.msaa_3d = Viewport.MSAA_DISABLED
	pilot_hold = game.player.source
	for number: int in stages:
		await _film_stage(number)
	for boss in bosses:
		await _film_boss(boss)
	for place in places:
		await _film_lap(place)
	print("batch_look: done")
	RenderingServer.render_loop_enabled = true
	game.queue_free()
	await _frames(4)
	quit()


func _film_stage(number: int) -> void:
	var terrain = game.ctx.terrain
	game.flow.force_warden = true
	var map := await _go_to(number, terrain)
	if map.begins_with("failed"):
		_fail("stage %d %s" % [number, map])
		return
	_go_on()
	moments = []
	plan = await _planned("stage%d" % number, _plan_stage.bind(terrain, map))
	if plan.is_empty():
		return
	print("batch_look: planned at %d ms" % Time.get_ticks_msec())
	if _wanted("arrive"):
		await _arrive(terrain)
	for n in plan.road.size():
		if _wanted("road%d" % n):
			await _see("road%d" % n, "a place on the road through the park", plan.road[n], terrain)
	for n in plan.high.size():
		if _wanted("high%d" % n):
			await _high("high%d" % n, plan.high[n], terrain)
	for n in plan.hidden.size():
		if _wanted("behind%d" % n):
			await _see("behind%d" % n, "the ball where something stands between it and the lens", plan.hidden[n], terrain)
	for n in plan.breaks.size():
		if _wanted("break%d" % n):
			await _break_through("break%d" % n, plan.breaks[n], terrain)
	for n in plan.rams.size():
		if _wanted("ram%d" % n):
			await _ram("ram%d" % n, plan.rams[n], terrain)
	if is_instance_valid(game.flow.warden):
		await _warden()
	_save("stage%d" % number, map)


# As _to_stage, but it waits by the clock: without pictures frames go by faster than a park loads.
func _go_to(number: int, terrain) -> String:
	if number == stage and terrain.rows_ready(number):
		return await _to_stage(number, terrain)
	game.flow.enter_stage(number, Vector3.ZERO, false)
	var from := Time.get_ticks_msec()
	while not (terrain.is_ready(number) and terrain.rows_ready(number)):
		if Time.get_ticks_msec() - from > PLAN_WAIT_MS:
			break
		await process_frame
	return await _to_stage(number, terrain)


func _save(id: String, map: String) -> void:
	_write_json(out.path_join(id + ".json"), {"id": id, "map": map, "moments": moments})
	print("batch_look: %s has %d moments" % [id, moments.size()])


# The old version writes its places down before it films them, and the new one waits for them.
func _planned(id: String, make: Callable) -> Dictionary:
	var file := plans.path_join(id + ".plan.json")
	if leads:
		var made: Dictionary = make.call()
		_write_json(file + ".part", made)
		DirAccess.rename_absolute(file + ".part", file)
		return made
	var from := Time.get_ticks_msec()
	while not FileAccess.file_exists(file):
		if Time.get_ticks_msec() - from > PLAN_WAIT_MS:
			_fail("the old version never wrote %s" % file)
			return {}
		paused = true
		OS.delay_msec(200)
		await process_frame
	paused = false
	return JSON.parse_string(FileAccess.get_file_as_string(file))


func _plan_stage(terrain, map: String) -> Dictionary:
	var park: Dictionary = terrain.map().park
	every = 60.0
	picked = []
	var road := _spots(map, terrain)
	var shown := []
	for share: float in [0.3, 0.6, 0.9]:
		var spot := road[int((road.size() - 1) * share)]
		shown.append([spot.x, spot.z, spot.y])
	var middle := road[int(road.size() / 2.0)]
	var mark: Array = park.landmark.at
	return {"road": shown, "high": [[middle.x, middle.z, middle.y], [middle.x, middle.z, middle.y + 180.0]],
		"hidden": _hidden(Vector2(mark[0], mark[1]), road, terrain), "breaks": _breaks(park, terrain),
		"rams": _rams(road, terrain)}


# Places where the lens, at its usual seat behind the ball, has something that stands in the way: first something
# narrow at the landmark, a leg or a post, then whatever comes along the road.
func _hidden(mark: Vector2, road: Array[Vector3], terrain) -> Array:
	var found := []
	var post := _hidden_near(mark, terrain, true)
	if not post.is_empty():
		found.append(post)
	var centres: Array[Vector2] = [mark]
	for spot in road:
		centres.append(Vector2(spot.x, spot.z))
	for centre in centres:
		if found.size() >= MOST_HIDDEN:
			break
		var here := _hidden_near(centre, terrain, false)
		if not here.is_empty() and here not in found:
			found.append(here)
	return found


func _hidden_near(centre: Vector2, terrain, narrow: bool) -> Array:
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	for ring in range(0, 40, 2):
		for k in HEADINGS:
			var at := centre + Vector2.from_angle(TAU * k / HEADINGS) * ring
			var ball := Vector3(at.x, terrain.height(at.x, at.y) + FLOOR, at.y)
			for turn in HEADINGS:
				var way := Vector3.BACK.rotated(Vector3.UP, TAU * turn / HEADINGS)
				var lens := ball - way * 8.0 + Vector3.UP * 2.6
				if lens.y < terrain.height(lens.x, lens.z) + 1.0:
					continue
				var near := ball - way * 2.0 + Vector3.UP * 0.6
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(near, lens, 1))
				if hit.is_empty() or absf(hit.normal.y) > 0.4 or hit.position.y > ball.y + 2.2:
					continue
				var aside := way.cross(Vector3.UP) * POST_M
				if narrow and [aside, -aside].any(func(off: Vector3) -> bool:
						return not space.intersect_ray(PhysicsRayQueryParameters3D.create(near + off, lens + off, 1)).is_empty()):
					continue
				return [at.x, at.y, rad_to_deg(TAU * turn / HEADINGS)]
	return []


# One of each sort of thing here that breaks, and a clear way to it.
func _breaks(park: Dictionary, terrain) -> Array:
	var sorts := {}
	for row: Dictionary in park.get("smash_rows", []):
		var at: Array = row.at[0] if row.at[0] is Array else row.at
		sorts[row.get("piece", row.id)] = [row.id, at[0], at[1]]
	for row: Dictionary in park.get("destructible_rows", []):
		var sort := "%s %s %s" % [row.get("family", ""), row.get("kit", ""), row.get("glb", "")]
		if not sorts.has(sort):
			sorts[sort] = [row.id, row.at[0], row.at[-1]]
	var out_rows := []
	for row in sorts.values():
		var heading := _clear_way(Vector2(row[1], row[2]), terrain)
		if out_rows.size() < MOST_BREAKS and not is_nan(heading):
			out_rows.append(row + [heading])
	return out_rows


func _clear_way(at: Vector2, terrain) -> float:
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var goal: float = terrain.height(at.x, at.y)
	var best := NAN
	var least := 6.0
	for turn in HEADINGS:
		var way := Vector2(0.0, 1.0).rotated(-TAU * turn / HEADINGS)
		var steep := 0.0
		for m in range(2, int(RUN_UP_M) + 8, 2):
			var step: Vector2 = at - way * m
			steep = maxf(steep, absf(terrain.height(step.x, step.y) - goal))
		var from := at - way * RUN_UP_M
		var start := Vector3(from.x, terrain.height(from.x, from.y) + 1.2, from.y)
		var end := at - way * 4.0
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, Vector3(end.x, terrain.height(end.x, end.y) + 1.2, end.y), 1))
		if hit.is_empty() and steep < least:
			least = steep
			best = rad_to_deg(TAU * turn / HEADINGS)
	return best


# Two sorts of machine that live here, on the flattest stretch of road.
func _rams(road: Array[Vector3], terrain) -> Array:
	var kinds: Array = []
	for pack: Dictionary in Parks.of(stage).get("packs", []):
		for kind: String in pack.kinds:
			if kind not in kinds and kind != "lamp_swarm":
				kinds.append(kind)
	if "rammer" not in kinds:
		kinds.push_front("rammer")
	var flattest := road[0]
	var least := INF
	# Far under the start and the goal lies nothing but the drop between islands, and machines end there.
	var lowest: float = minf(terrain.spawn_point(stage).y, terrain.beacon_point(stage).y) - DROP_M
	for spot in road:
		if terrain.height(spot.x, spot.z) < lowest:
			continue
		for turn in HEADINGS:
			var heading := spot.y + 360.0 * turn / HEADINGS
			var rough := _roughness(spot, heading, terrain) + (0.0 if turn == 0 else 0.5)
			if rough < least:
				least = rough
				flattest = Vector3(spot.x, heading, spot.z)
	return kinds.slice(0, 3).map(func(kind): return [kind, flattest.x, flattest.z, flattest.y])


# How far the ground rises or falls on the way of a ram, or INF where it ends or something stands on it.
func _roughness(spot: Vector3, heading: float, terrain) -> float:
	var way := Vector2(0.0, 1.0).rotated(-deg_to_rad(heading))
	var from: float = terrain.height(spot.x, spot.z)
	var rough := 0.0
	for m in range(0, 48, 6):
		var x := spot.x + way.x * m
		var z := spot.z + way.y * m
		if not _floor_at(x, z, terrain):
			return INF
		rough = maxf(rough, absf(terrain.height(x, z) - from))
	var end := Vector3(spot.x + way.x * 42.0, 0.0, spot.z + way.y * 42.0)
	end.y = terrain.height(end.x, end.z) + 1.5
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(spot.x, from + 1.5, spot.z), end, 1))
	return rough if hit.is_empty() else INF


# Beyond the edge of an island there is a height, but nothing to stand on.
func _floor_at(x: float, z: float, terrain) -> bool:
	var top := Vector3(x, terrain.height(x, z) + 1.5, z)
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 3.0, 1)).is_empty()


# --- moments -----------------------------------------------------------------------------------------------------------


func _wanted(id: String) -> bool:
	return only.is_empty() or Array(only).any(func(start): return id.begins_with(start))


func _begin(id: String, shows: String) -> void:
	seed(hash(id))
	game.ctx.rng.seed = hash(id)
	now = {"id": id, "shows": shows, "pictures": [], "facts": {}}


func _end() -> void:
	pilot_hold.hold = {}
	moments.append(now)


func _shoot() -> void:
	if not hud:
		_hide_overlay()
	RenderingServer.render_loop_enabled = true
	var dry := DisplayServer.get_name() == "headless"
	for i in 2 if sparse else DRAWS:
		if dry:
			await process_frame
		else:
			await RenderingServer.frame_post_draw
	var name := "s%d-%s-%s.jpg" % [stage, now.id, String.chr(97 + now.pictures.size())]
	var picture := root.get_texture().get_image() if not dry else null
	if sparse:
		RenderingServer.render_loop_enabled = false
	if picture != null:
		picture.resize(SAVED.x, SAVED.y, Image.INTERPOLATE_LANCZOS)
		picture.save_jpg(out.path_join(name), 0.92)
	print("batch_look: %s at %d ms" % [name, Time.get_ticks_msec()])
	var ball: Vector3 = game.player.shown_position()
	var eye: Vector3 = root.get_camera_3d().global_position
	now.pictures.append({"file": name, "ball": _round(ball), "lens": _round(eye), "mps": snappedf(game.player.state.velocity.length(), 0.1)})



static func _round(at: Vector3) -> Array:
	return [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)]


func _way(heading: float) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, deg_to_rad(heading))


func _stand(x: float, z: float, heading: float, terrain, pitch := PITCH) -> void:
	_go_on()
	await _place(Vector3(x, terrain.height(x, z) + FLOOR, z), _way(heading), SETTLE, pitch)


func _arrive(terrain) -> void:
	_begin("arrive", "the first view of the park, with the instruments")
	var at: Vector3 = terrain.spawn_point(stage)
	var way: Vector3 = terrain.entry_heading(stage)
	await _place(at, way)
	hud = true
	await _shoot()
	hud = false
	await _shoot()
	_end()


func _see(id: String, shows: String, spot: Array, terrain) -> void:
	_begin(id, shows)
	await _stand(spot[0], spot[1], spot[2], terrain)
	await _shoot()
	_end()


func _high(id: String, spot: Array, terrain) -> void:
	_begin(id, "the land out to the horizon, from high up")
	_go_on()
	await _place(Vector3(spot[0], terrain.height(spot[0], spot[1]) + HIGH_M, spot[1]), _way(spot[2]), SETTLE, -0.25)
	await _shoot()
	_end()


# A card for a new part or a word from somebody stops the game until the player answers, and nobody does here.
func _play(frames: int) -> void:
	for i in frames:
		paused = false
		await process_frame


# Whether the ball got anywhere from the first picture to the last.
func _end_run() -> void:
	var first: Array = now.pictures[0].ball
	var last: Array = now.pictures[-1].ball
	now.facts.moved = Vector3(first[0], first[1], first[2]).distance_to(Vector3(last[0], last[1], last[2])) > 0.5
	_end()


func _launch(velocity: Vector3) -> void:
	_go_on()
	var from: Vector3 = game.player.ball_position()
	game.player.body().freeze = false
	game.player.reset_to(from, velocity)


func _break_through(id: String, row: Array, terrain) -> void:
	_begin(id, "the ball breaks through something that stands in the park")
	var way := _way(row[3])
	await _stand(row[1] - way.x * RUN_UP_M, row[2] - way.z * RUN_UP_M, row[3], terrain)
	_hide_overlay()
	_launch(way * RUN_MPS)
	for wait: int in [18, 6, 8, 16]:
		await _play(wait)
		await _shoot()
	if game.ctx.destructibles.has_piece(row[0]):
		now.facts.state = game.ctx.destructibles.state_of(row[0])
	game.player.body().freeze = true
	_end_run()


func _ram(id: String, row: Array, terrain) -> void:
	_begin(id, "the ball breaks a machine and brakes")
	await _stand(row[1], row[2], row[3], terrain)
	var way := _way(row[3])
	var at := Vector3(row[1], 0.0, row[2]) + way * 26.0
	at.y = terrain.height(at.x, at.z) + 2.4
	var foe = game.ctx.spawner.muster({"kind": row[0], "lead": false, "size": PackMuster.size_of(row[0], false), "share": 1.0,
		"nth": 0, "of": 1}, at)
	await _frames(40)
	_hide_overlay()
	if not is_instance_valid(foe):
		now.facts.broke = false
		_end()
		return
	foe.hp = 1.0
	_launch(_flat(foe.global_position - game.player.ball_position()) * RAM_MPS)
	await _until_near(foe, 2.8)
	if is_instance_valid(foe) and not foe.is_dead():
		foe.take_damage(99999.0)
	now.facts.broke = not is_instance_valid(foe) or foe.is_dead()
	pilot_hold.hold = {"move": Vector2(0.0, -1.0)}
	for wait: int in [0, 6, 14, 24, 30]:
		await _play(wait)
		await _shoot()
	if is_instance_valid(foe) and not foe.is_dead():
		foe.queue_free()
	game.player.body().freeze = true
	_end_run()


func _until_near(foe: Node3D, reach: float) -> void:
	for i in 120:
		if not is_instance_valid(foe) or foe.is_dead():
			return
		var aim: Vector3 = foe.global_position - game.player.ball_position()
		if aim.length() < reach:
			return
		if i % 10 == 0 and aim.length() > 5.0:
			game.player.set_velocity_now(_flat(aim) * RAM_MPS + Vector3.UP * game.player.state.velocity.y)
		await _play(1)


func _facing(foe: Node3D, away: float, lower: float) -> Vector3:
	var way: Vector3 = _flat(foe.global_position - game.ctx.terrain.spawn_point(stage))
	var at: Vector3 = foe.global_position - way * away
	at.y = maxf(at.y - lower, game.ctx.terrain.height(at.x, at.z) + FLOOR)
	return at


func _warden() -> void:
	var foe: Node3D = game.flow.warden
	if _wanted("warden-wide"):
		await _warden_wide(foe)
	if _wanted("warden-line"):
		await _warden_line(foe)
	if _wanted("warden-hit") and is_instance_valid(foe):
		await _warden_hit(foe)


func _warden_wide(foe: Node3D) -> void:
	_begin("warden-wide", "the big machine at the end of the park, from its yard")
	for away: float in [45.0, 22.0]:
		var at := _facing(foe, away, 200.0)
		await _place(at, _flat(foe.global_position - at), SETTLE, 0.1)
		await _shoot()
	_end()


func _warden_line(foe: Node3D) -> void:
	_begin("warden-line", "the ball on its line to the big machine")
	var start := _facing(foe, 32.0, 14.0)
	await _place(start, _flat(foe.global_position - start), SETTLE, 0.2)
	_hide_overlay()
	_launch(Vector3.ZERO)
	game.player.grapple_to(foe.global_position, Vector3.UP, foe)
	pilot_hold.hold = {"harpoon_held": true}
	for wait: int in [6, 14, 20]:
		await _play(wait)
		await _shoot()
	pilot_hold.hold = {}
	game.player.body().freeze = true
	_end_run()


# Where such a machine stands no ball reaches it by itself in every park, so the blow is dealt by hand beside it.
func _warden_hit(foe: Node3D) -> void:
	_begin("warden-hit", "the ball hits the big machine hard")
	await _lift_out(foe)
	var way := _flat(foe.global_position - _facing(foe, 8.0, 0.0))
	var at: Vector3 = foe.global_position - way * 4.0 + Vector3.UP * 5.0
	# The blow lands beside the ball in the picture, not behind it.
	await _place(at, way.rotated(Vector3.UP, 0.5), SETTLE, -0.1)
	# Before its fight has begun a machine may be shut: then a blow shows nothing.
	foe.spec.erase("is_shut")
	var told := [0]
	var hear := func(_foe: Node3D, _kind: String, _force: float) -> void: told[0] += 1
	game.events.enemy_struck.connect(hear)
	game.ctx.spawner.strike(foe, "slam", 30.0)
	await _frames(1)
	game.events.enemy_struck.disconnect(hear)
	now.facts.struck = told[0] > 0
	for wait: int in [0, 3, 8]:
		await _frames(wait)
		await _shoot()
	_end()


# The Pit's machine hangs down its shaft until a blow on a skip lifts it.
func _lift_out(foe: Node3D) -> void:
	var driver: Object = foe.get("mount_driver")
	var pit: Object = driver.get("pit") if driver != null else null
	if pit == null:
		return
	var low := foe.global_position.y
	pit.hoist.raise(pit.hoist.slam_speed())
	for i in 240:
		await physics_frame
		if pit.hoist.is_open():
			break
	now.facts.lifted = foe.global_position.y > low + 2.0


func _film_boss(name: String) -> void:
	_go_on()
	stage = Record.stage_of(name)
	if game.run.stage != stage:
		await _to_stage(stage, game.ctx.terrain)
	_go_on()
	moments = []
	game.flow.enter_boss(Vector3.ZERO)
	paused = true
	var boss = game.ctx.boss
	var middle: Node3D = boss.warden if boss.get("warden") != null else boss.arena
	var ahead: Vector3 = _flat(middle.global_position - game.player.shown_position())
	_begin("arena", "the arena of the last fight of a world")
	for turn: float in [0.0, 70.0, 180.0, 290.0]:
		game.camera.snap(ahead.rotated(Vector3.UP, deg_to_rad(turn)), -0.15)
		await _frames(SETTLE)
		await _shoot()
	_end()
	_begin("arena-high", "the same arena from above")
	var lens := Camera3D.new()
	lens.environment = game.camera.cam.environment
	lens.attributes = game.camera.cam.attributes
	lens.cull_mask = game.camera.cam.cull_mask
	lens.far = game.camera.cam.far
	root.add_child(lens)
	lens.look_at_from_position(game.player.shown_position() - ahead * 6.0 + Vector3.UP * 34.0, middle.global_position)
	lens.current = true
	await _shoot()
	game.camera.cam.current = true
	lens.queue_free()
	_end()
	paused = false
	_save(name, name)


# The place where a won run ends, seen from the ball and from high above it.
func _film_lap(name: String) -> void:
	_go_on()
	moments = []
	# The way a run gets there: out of an arena, which has put the park away.
	game.flow.enter_boss(Vector3.ZERO)
	await _play(10)
	game.ctx.boss.exit_arena()
	game.ctx.events.stage_content_cleared.emit("lap")
	var lap: Node3D = load(game.flow.VICTORY_LAP_PATH).new()
	game.add_child(lap)
	if not lap.build(game.ctx):
		_fail("the place did not stand")
		return
	lap.begin(Vector3.ZERO)
	lap.set_process(false)
	# The arena's air and its name card fade first.
	await _play(FADE)
	var home: Vector3 = lap.home_point()
	for row: Array in [["lap", "the last place of a won run", 0.0, -0.1], ["lap-high", "the same place from high above", HIGH_M, -0.25]]:
		_begin(row[0], row[1])
		for turn: float in [0.0, 90.0, 180.0, 270.0]:
			await _place(home + Vector3.UP * row[2], _way(turn), SETTLE, row[3])
			await _shoot()
		_end()
	_save(name, name)
