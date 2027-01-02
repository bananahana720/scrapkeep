extends SceneTree

# Films machines breaking, from the rolling ball, at the camera the player has:
# one ram for each of --kinds at --speed, --brake seconds later the brakes.
# --dozen=1 puts twelve of each kind in the way and beats them all at the first touch.
# --back=1.6 looks back that long after the hit, for a second and a half.
# --size=800x450 --looks=low: for a computer without a graphics card.
# --yard=1 films in the plain test yard, which such a computer can draw in minutes.
# Numbered pictures (60 for each second) and notes.txt go to --out.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
var _size := Vector2i(1600, 900)
var _looks := "high"
var _yard := false
var _stage := 1
var _kinds: Array = ["chaser"]
var _lead := false
var _dozen := false
var _speed := 30.0
var _after := 3.2
var _log := ""
var _dir := ""
var _shot := 0
var _rec := false
var _near := 0
var _brake := 0.0
var _brake_after := 0.0
var _brake_at := 0
var _back := 0.0
var _lines := []
var _game
var _src

class YardGame extends Game:
	func _chosen_table() -> Script:
		return YardTable


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var v := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--stage": _stage = int(v)
			"--kinds": _kinds = Array(v.split(","))
			"--lead": _lead = v == "1"
			"--dozen": _dozen = v == "1"
			"--speed": _speed = float(v)
			"--brake": _brake_after = float(v)
			"--back": _back = float(v)
			"--after": _after = float(v)
			"--size": _size = Vector2i(int(v.get_slice("x", 0)), int(v.get_slice("x", 1)))
			"--yard": _yard = v == "1"
			"--looks": _looks = v
			"--out": _dir = v
	DirAccess.make_dir_recursive_absolute(_dir)
	_log = _dir.path_join("notes.txt")
	root.size = _size
	root.content_scale_size = _size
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
	# Nothing is drawn until the film starts: without a graphics card that is most of the wait. Needs --fixed-fps.
	RenderingServer.render_loop_enabled = false
	seed(7)
	GraphicsPreset.apply(_looks)
	if _looks == "low":
		root.scaling_3d_scale = 0.6
	_game = YardGame.new() if _yard else Game.new()
	_game.test_mode = true
	if not _yard: _game.table = "park"
	root.add_child(_game)
	while _game.flow == null: await process_frame
	if _yard:
		await _in_the_yard()
		return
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
	var spot := _open_spot()
	if spot.is_empty():
		print("NO SPOT")
		quit(1)
		return
	await _film(spot[0], spot[1])


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument", "untyped_declaration", "inferred_declaration")
func _in_the_yard() -> void:
	var yard: Node = Yard.hook(_game, "one_hooker")
	while yard.pack.is_empty(): await process_frame
	yard.set_physics_process(false)
	_game.ctx.calm = true
	_src = Intent.Scripted.new()
	_game.player.source = _src
	_game.run.set_max_hp(999999.0)
	for enemy in get_nodes_in_group("enemy"): enemy.queue_free()
	var at: Vector3 = _game.player.shown_position()
	await _film(Vector2(at.x, at.z), Vector2(0.0, -1.0))


func _film(base: Vector2, d: Vector2) -> void:
	await _smashes(base, d)
	var f := FileAccess.open(_log, FileAccess.WRITE)
	f.store_string("\n".join(_lines))
	f.close()
	print("FILMED ", _shot, " pictures")
	quit(0)
@warning_ignore_restore("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument", "untyped_declaration", "inferred_declaration")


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
		if _looks == "low": root.msaa_3d = Viewport.MSAA_DISABLED
		_rec = true
		RenderingServer.render_loop_enabled = true
		for i in 10: await process_frame
		if not is_instance_valid(e): note("%s lost early" % kind); continue
		e.hp = 1.0
		var crowd := []
		for i in 11 if _dozen else 0:
			crowd.append(_game.combat.spawn_enemy(kind, _ground(at + d * (3.5 * (1 + i / 4)) + d.orthogonal() * (3.5 * (i % 4) - 5.0)) + Vector3.UP * 2.0))
		var to: Vector3 = e.global_position - _game.player.shown_position()
		to.y = 0.0
		_game.player.set_frozen(false)
		_game.player.set_velocity_now(to.normalized() * _speed)
		_src.hold = {"move": Vector2(0.0, 1.0)}
		_brake = _brake_after
		var gone := false
		var back_at := 0
		_near = 0
		var left := 400
		while left > 0:
			await process_frame
			left -= 1
			# It moves while the ball is on its way: aim again until it is close.
			if not gone and left % 12 == 0 and is_instance_valid(e) and not e.is_dead():
				var aim: Vector3 = (e.global_position - _game.player.shown_position()).slide(Vector3.UP)
				if aim.length() > 4.0:
					_game.player.set_velocity_now(aim.normalized() * _speed + Vector3.UP * _game.player.state.velocity.y)
			if back_at > 0 and _shot == back_at:
				_game.ctx.camera.snap(-d3)
				note("%s looking back" % kind)
			elif back_at > 0 and _shot == back_at + 90:
				_game.ctx.camera.snap(d3)
			if gone and _brake_at > 0 and _shot >= _brake_at: _src.hold = {"move": Vector2(0.0, -1.0)}
			if not gone and is_instance_valid(e) and not e.is_dead() and (e.global_position - _game.player.shown_position()).length() < 2.6:
				_near += 1
				if _near == 5:
					note("%s finished by hand" % kind)
					e.take_damage(99999.0)
			if not gone and (not is_instance_valid(e) or e.is_dead()):
				gone = true
				for other in crowd:
					if is_instance_valid(other): other.take_damage(999999.0)
				left = int(_after * 60)
				if _back > 0.0: back_at = _shot + int(_back * 60)
				if _brake_after > 0.0: _brake_at = _shot + int(_brake_after * 60)
				note("%s down speed %.1f" % [kind, _game.player.planar_velocity().length()])
		if not gone:
			note("%s MISSED" % kind)
			if is_instance_valid(e): e.queue_free()
		_rec = false
		RenderingServer.render_loop_enabled = false
		_src.hold = {}
		n += 1


func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, _game.ctx.terrain.height(p.x, p.y), p.y)

func _open_spot() -> Array:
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
