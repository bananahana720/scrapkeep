extends SceneTree

# Films the enemies from the rolling ball, at the camera the player has.
#   --film=smash  one ram for each of --kinds, then --brake seconds later the brakes
#   --film=scene  the --kinds at work, reached once at each of --speed
#   --film=race   the barrel race in the Dam, with --ram=1 the ball steers into one
#   --film=canal  the first machines of the Dam, reached once at each of --speed
#   --film=lane   the --kinds come down in the Dam's channel, the ball rolls at them
# Numbered pictures (60 for each second) and notes.txt go to --out.
const Game := preload("res://src/game.gd")
const CampWork := preload("res://src/combat/camp_work.gd")
const Intent := preload("res://src/movement/intent.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const SIZE := Vector2i(1600, 900)
# Where the search finds no open ground: start and way of the roll.
const SPOTS := {5: [Vector2(-40.0, 420.0), Vector2(0.0, 1.0)]}
var _stage := 1
var _kinds: Array = ["chaser"]
var _lead := false
var _speed := 20.0
var _after := 3.2
var _log := ""
var _dir := ""
var _shot := 0
var _rec := false
var _near := 0
var _brake := 0.0
var _brake_after := 0.0
var _brake_at := 0
var _film := "smash"
var _ram := false
var _speeds := []
var _lines := []
var _game
var _src

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var v := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--stage": _stage = int(v)
			"--kinds": _kinds = Array(v.split(","))
			"--lead": _lead = v == "1"
			"--film": _film = v
			"--ram": _ram = v == "1"
			"--speed": _speeds = Array(v.split(",")).map(func(one: String) -> float: return float(one))
			"--brake": _brake_after = float(v)
			"--after": _after = float(v)
			"--out": _dir = v
	if _speeds.is_empty(): _speeds = [30.0]
	_speed = _speeds[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	_log = _dir.path_join("notes.txt")
	root.size = SIZE
	root.content_scale_size = SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_main.call_deferred()

func note(text: String) -> void:
	var line := "%.3f %s" % [_shot / 60.0, text]
	_lines.append(line)
	print("NOTE ", line)

func _snap() -> void:
	if not _rec: return
	root.get_texture().get_image().save_jpg(_dir.path_join("%05d.jpg" % _shot), 0.92)
	_shot += 1

func _main() -> void:
	RenderingServer.frame_post_draw.connect(_snap)
	seed(7)
	GraphicsPreset.apply("high")
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null: await process_frame
	_game.run.run_seed_override = 1
	_game.ctx.calm = true
	_src = Intent.Scripted.new()
	_game.player.source = _src
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	if _stage != 1: _game.flow.enter_stage(_stage, Vector3.ZERO, false)
	var terrain = _game.ctx.terrain
	for i in 3000:
		await process_frame
		if terrain.rows_ready(_stage) and terrain.is_ready(_stage) and _game.flow.in_play() and i > 120: break
	if _film == "race":
		await _race()
	elif _film == "canal":
		await _canal()
	elif _film == "lane":
		await _lane()
	else:
		var spot := _open_spot()
		if spot.is_empty():
			print("NO SPOT")
			quit(1)
			return
		if _film == "scene":
			await _scenes(spot[0], spot[1])
		else:
			await _smashes(spot[0], spot[1])
	var f := FileAccess.open(_log, FileAccess.WRITE)
	f.store_string("\n".join(_lines))
	f.close()
	print("FILMED ", _shot, " pictures")
	quit(0)


func _smashes(base: Vector2, d: Vector2) -> void:
	var d3 := Vector3(d.x, 0, d.y)
	var n := 0
	for kind in _kinds:
		var at := base + d * 34.0 + d.orthogonal() * (4.0 * (n % 3 - 1))
		var e = _game.ctx.spawner.muster({"kind": kind, "lead": _lead, "size": PackMuster.size_of(kind, _lead), "share": 1.0, "nth": 0, "of": 1}, _ground(at) + Vector3.UP * 2.4)
		var line := at
		_game.player.set_frozen(true)
		_game.player.reset_to(_ground(line - d * 30.0) + Vector3.UP * 1.02, Vector3.ZERO)
		_game.ctx.camera.snap(d3)
		for i in 40:
			await process_frame
			if i % 8 == 0 and is_instance_valid(e): print("%s y %.1f ground %.1f hp %.0f" % [kind, e.global_position.y, _game.ctx.terrain.height(e.global_position.x, e.global_position.z), e.hp])
		_rec = true
		for i in 10: await process_frame
		if not is_instance_valid(e): note("%s lost early" % kind); continue
		e.hp = 1.0
		var to: Vector3 = e.global_position - _game.player.shown_position()
		to.y = 0.0
		_game.player.set_frozen(false)
		_game.player.set_velocity_now(to.normalized() * _speed)
		_src.hold = {"move": Vector2(0.0, 1.0)}
		_brake = _brake_after
		var gone := false
		_near = 0
		var left := 400
		while left > 0:
			await process_frame
			left -= 1
			if gone and _brake_at > 0 and _shot >= _brake_at: _src.hold = {"move": Vector2(0.0, -1.0)}
			if not gone and is_instance_valid(e) and not e.is_dead() and (e.global_position - _game.player.shown_position()).length() < 2.6:
				_near += 1
				if _near == 5:
					note("%s finished by hand" % kind)
					e.take_damage(99999.0)
			if not gone and (not is_instance_valid(e) or e.is_dead()):
				gone = true
				left = int(_after * 60)
				if _brake_after > 0.0: _brake_at = _shot + int(_brake_after * 60)
				note("%s down speed %.1f" % [kind, _game.player.planar_velocity().length()])
		if not gone:
			note("%s MISSED" % kind)
			if is_instance_valid(e): e.queue_free()
		_rec = false
		_src.hold = {}
		n += 1


func _scenes(base: Vector2, d: Vector2) -> void:
	var d3 := Vector3(d.x, 0, d.y)
	var terrain = _game.ctx.terrain
	for speed in _speeds:
		CampWork.clear(self)
		for old in get_nodes_in_group("enemy"): old.queue_free()
		await process_frame
		var pack := []
		for i in _kinds.size():
			pack.append(_game.combat.spawn_enemy(_kinds[i], _ground(base + d * 90.0 + d.orthogonal() * (3.0 * i)) + Vector3.UP * 2.0))
		CampWork.gather(pack, _game.ctx.root, _game.ctx.player, terrain, _game.events, d3)
		for e in pack:
			e.noticed.connect(func(cause: String): note("%s %s at %.0f m" % [e.kind, cause, e.global_position.distance_to(_game.player.shown_position())]))
		_game.player.set_frozen(true)
		_game.player.reset_to(_ground(base) + Vector3.UP * 1.02, Vector3.ZERO)
		_game.ctx.camera.snap(d3)
		for i in 150: await process_frame
		_rec = true
		_game.player.set_frozen(false)
		note("roll at %.0f m/s" % speed)
		var after := 120
		for i in 700:
			await process_frame
			var to: Vector3 = _ground(base + d * 90.0) - _game.player.shown_position()
			if to.dot(d3) > 0.0:
				_game.player.set_velocity_now(d3 * speed + Vector3.UP * _game.player.state.velocity.y)
			else:
				after -= 1
				if after <= 0: break
			if i % 30 == 0: note("gap %.0f" % to.length())
		_rec = false


func _race() -> void:
	_game.ctx.calm = false
	_game.player.set_frozen(true)
	_game.player.reset_to(_ground(Vector2(124, 170)) + Vector3.UP * 1.02, Vector3.ZERO)
	_game.ctx.camera.snap(Vector3(0, 0, 1))
	for i in 60: await process_frame
	_rec = true
	_game.player.set_frozen(false)
	_game.player.set_velocity_now(Vector3(0, 0, _speed))
	_src.hold = {"move": Vector2(0.0, 1.0)}
	var hit := 0
	for i in 900:
		await process_frame
		if _ram: hit = _steer_at_racer(hit)
		if hit > 0 and _shot > hit + 180: break
		if _game.player.shown_position().z > 430.0: break
		if i % 15 == 0:
			var p: Vector3 = _game.player.shown_position()
			for race in get_nodes_in_group("camp_work"):
				if race.name.begins_with("CampRace"): note("race on %s at z %.0f" % [race.racing(), race.global_position.z])
			note("ball %.0f %.1f %.0f speed %.1f" % [p.x, p.y, p.z, _game.player.planar_velocity().length()])
	_rec = false


# Holds the speed and turns towards the left racer: the right one passes the foot
# of the cable that carries the ball away. Returns the picture of the blow.
func _steer_at_racer(hit: int) -> int:
	if hit > 0: return hit
	var p: Vector3 = _game.player.shown_position()
	var best: Node3D = null
	for e in get_nodes_in_group("enemy"):
		if e.is_dead() or not e.is_at_work() or absf(e.global_position.x - 107.0) > 7.0: continue
		if best == null or e.global_position.x < best.global_position.x: best = e
	if best == null: return 0
	if not best.has_meta("filmed"):
		best.set_meta("filmed", true)
		best.died.connect(func(_at: Vector3, scrap: int): best.set_meta("paid", scrap))
		best.noticed.connect(func(cause: String): note("racer %s, ball speed %.1f" % [cause, _game.player.planar_velocity().length()]))
	var to: Vector3 = (best.global_position - p).slide(Vector3.UP)
	if to.length() < 2.8: return _shot
	if p.z > 236.0:
		_roll(to.normalized())
	return 0


# At the speed of the film that way, along the ground. In the air it falls.
func _roll(way: Vector3) -> void:
	var at: Vector3 = _game.player.shown_position()
	var ground: float = _ground(Vector2(at.x, at.z)).y
	var next: float = _ground(Vector2(at.x + way.x, at.z + way.z)).y
	_game.player.set_velocity_now(way * _speed + Vector3.UP * (_game.player.state.velocity.y - 0.4 if at.y > ground + 1.6 else (next - ground) * _speed))


func _canal() -> void:
	var row: Dictionary = CampWork.Acts.POSTS.park_dam[0]
	for speed in _speeds:
		_speed = speed
		CampWork.clear(self)
		for old in get_nodes_in_group("enemy"): old.queue_free()
		await process_frame
		_game.player.set_frozen(true)
		_game.player.reset_to(_ground(row.at - row.way * 75.0) + Vector3.UP * 1.02, Vector3.ZERO)
		_game.ctx.camera.snap(Vector3(row.way.x, 0, row.way.y))
		var pack := []
		for i in row.kinds.size():
			pack.append(_game.combat.spawn_enemy(row.kinds[i], _ground(row.at + Vector2(4.0 * i - 2.0, 0.0)) + Vector3.UP * 1.5))
		CampWork.gather(pack, _game.ctx.root, _game.ctx.player, _game.ctx.terrain, _game.events, Vector3(row.way.x, 0.0, row.way.y), INF, Vector2.INF, row)
		var seen := [false]
		for e in pack:
			e.noticed.connect(func(cause: String):
				seen[0] = true
				note("%s %s at %.0f m" % [e.kind, cause, e.global_position.distance_to(_game.player.shown_position())]))
		for i in 150: await process_frame
		_rec = true
		_game.player.set_frozen(false)
		note("roll at %.0f m/s" % speed)
		_src.hold = {"move": Vector2(0.0, 1.0)}
		var left := 150
		for i in 900:
			await process_frame
			if not seen[0]: _roll(Vector3((row.at.x - _game.player.shown_position().x) * 0.06, 0.0, 1.0).normalized())
			else: left -= 1
			if left <= 0: break
		_src.hold = {}
		_rec = false


func _lane() -> void:
	var terrain = _game.ctx.terrain
	var pack := []
	for i in _kinds.size():
		pack.append(_game.combat.spawn_enemy(_kinds[i], _ground(Vector2(126.0 + 4.0 * i, -200.0)) + Vector3.UP * 2.0))
	var place: Vector2 = CampWork.beside_the_lane(CampWork.Acts.LANES.park_dam, Vector2(128.0, -200.0), Vector2(128.0, -270.0))
	CampWork.gather(pack, _game.ctx.root, _game.ctx.player, terrain, _game.events, Vector3(128.0 - place.x, 0.0, 70.0).normalized() * Vector3(-1.0, 0.0, 1.0), INF, place)
	for e in pack:
		e.noticed.connect(func(cause: String): note("%s %s at %.0f m" % [e.kind, cause, e.global_position.distance_to(_game.player.shown_position())]))
	_game.player.set_frozen(true)
	_game.player.reset_to(_ground(Vector2(128.0, -270.0)) + Vector3.UP * 1.02, Vector3.ZERO)
	_game.ctx.camera.snap(Vector3(0, 0, 1))
	for i in 150: await process_frame
	_rec = true
	_game.player.set_frozen(false)
	for i in 900:
		await process_frame
		var p: Vector3 = _game.player.shown_position()
		if p.z > -180.0: break
		_roll(Vector3((128.0 - p.x) * 0.06, 0.0, 1.0).normalized())
		if i % 30 == 0: note("ball z %.0f, %.0f m to go" % [p.z, place.y - p.z])
	_rec = false


func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, _game.ctx.terrain.height(p.x, p.y), p.y)

func _open_spot() -> Array:
	if SPOTS.has(_stage): return SPOTS[_stage]
	var terrain = _game.ctx.terrain
	var map = terrain.map()
	var best := []
	var score := INF
	var from: Vector3 = terrain.spawn_point(_stage)
	var sites: Array = map.park.park_rows.duplicate()
	sites.append({"at": [from.x, from.z]})
	for site in sites:
		var c := Vector2(float(site.at[0]), float(site.at[1]))
		for k in 8:
			var d := Vector2.from_angle(TAU * k / 8.0)
			var base: Vector2 = c + d * 40.0
			var lo := INF
			var hi := -INF
			var blocked := false
			for m in range(-6, 120, 6):
				for side in [-6.0, 0.0, 6.0]:
					var p: Vector2 = base + d * m + d.orthogonal() * side
					if not map.play_rect.has_point(p): blocked = true; break
					var h: float = terrain.height(p.x, p.y)
					lo = minf(lo, h); hi = maxf(hi, h)
					var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 30.0, p.y), Vector3(p.x, h + 1.0, p.y), 1)
					if not _game.get_world_3d().direct_space_state.intersect_ray(q).is_empty(): blocked = true; break
					var g := PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 1.0, p.y), Vector3(p.x, h - 1.5, p.y), 1)
					var floor_hit: Dictionary = _game.get_world_3d().direct_space_state.intersect_ray(g)
					if floor_hit.is_empty() or absf(floor_hit.position.y - h) > 0.4: blocked = true; break
					if absf(h - from.y) > 14.0: blocked = true; break
				if blocked: break
			if not blocked and hi - lo < score:
				score = hi - lo
				best = [base, d]
	print("spot ", best, " relief ", score)
	return best
