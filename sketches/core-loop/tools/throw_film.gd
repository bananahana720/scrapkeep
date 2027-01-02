extends SceneTree

# Pictures of a throw from the player's camera: the ball rams a machine, the mark closes in, a press on the beat throws
# the machine at a row of three. One picture for each tenth of a second into --pictures.
# --off: the press comes half a beat late. --wreck: the ram wrecks the machine, so its wreck is thrown.
# --moves=2: the ball brings so many moves, and machines stand beside the row that only those sent on can reach.
# --load: two more machines stand in the ball's way, so that it throws three.
# --bursts: Kest throws, and a second press bursts the machine as it gets to the row.
# --fetches: Tarn throws, the machine comes back and the ball goes where its ring stands.
# --plants: Tally throws, and the ball goes over the beacon.
# --pulls: Patch throws, the ball carves aside, and a second press pulls the machine home through the row.
# --far: a blow breaks one 17 m ahead while the ball carries the first, and it joins.
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")
const Game := preload("res://src/game.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")

const FROM := Vector2(-55.0, -30.0)
const MPS := 24.0
const EVERY := 6.0
const BEAT_S := 0.465
const PRESS_AT_BEAT := 2
# The ring on the flying machine is in two pictures before the burst.
const FLIES_SEEN_S := 0.2


class YardGame extends Game:
	func _chosen_table() -> Script:
		return YardTable


var _game: Game
var _source := Intent.Scripted.new()
var _pictures := ""
var _off := false
var _moves := -1
var _since := 0.0


func _initialize() -> void:
	SimClock.ticks = true
	for arg in OS.get_cmdline_user_args():
		match arg.get_slice("=", 0):
			"--pictures": _pictures = arg.get_slice("=", 1)
			"--off": _off = true
			"--moves": _moves = int(arg.get_slice("=", 1))
	RenderingServer.render_loop_enabled = false
	_run.call_deferred()


func _spot(x: float, z: float, up: float) -> Vector3:
	return _game.ctx.terrain.drop_point(x, z, up)


func _machine(x: float, z: float) -> Node3D:
	var enemy: Node3D = _game.combat.spawn_enemy("chaser", _spot(x, z, 1.0))
	enemy.set_physics_process(false)
	return enemy


func _bring_moves(row: Array[Node3D]) -> void:
	var throws: MachineThrow = _game.combat.machine_throw
	throws.fly_on = func() -> int: return _moves
	throws.take_fly_on = func() -> int:
		var out := _moves
		_moves = 0
		return out
	for n in 4:
		var side := 1.0 if n % 2 == 0 else -1.0
		var beside := _machine(FROM.x + 46.0 + 5.0 * n, FROM.y + 11.0 + 2.6 * n + 5.0 * side)
		beside.set_physics_process(true)
	for enemy in row:
		enemy.set_physics_process(true)


func _run() -> void:
	_game = YardGame.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	var yard: Node = Yard.hook(_game, "one_hooker")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	_game.player.source = _source
	_game.run.set_max_hp(99999.0)
	MusicBeat.heard = func() -> Vector2: return Vector2(fposmod(_since, BEAT_S), BEAT_S)
	var _set: Variant = GraphicsPreset.apply("low")
	root.msaa_3d = Viewport.MSAA_DISABLED
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_game.player.reset_to(_spot(FROM.x, FROM.y, 1.0))
	_game.camera.snap(Vector3.RIGHT)
	for i in 60:
		await physics_frame
	var first := _machine(FROM.x + 14.0, FROM.y)
	var row: Array[Node3D] = []
	var loads := "--load" in OS.get_cmdline_user_args()
	var more: Array[Node3D] = []
	var far := "--far" in OS.get_cmdline_user_args()
	if far:
		more = [_machine(FROM.x + 31.0, FROM.y + 3.0)]
	elif loads:
		more = [_machine(FROM.x + 20.0, FROM.y), _machine(FROM.x + 26.0, FROM.y)]
	for n in 3:
		row.append(_machine(FROM.x + (46.0 if loads else 36.0) + 4.0 * n, FROM.y + 8.0 + 2.6 * n))
	var bursts := "--bursts" in OS.get_cmdline_user_args()
	if bursts:
		_game.combat.machine_throw.style = func() -> String: return MachineThrow.BURSTS
		for enemy in row:
			enemy.set_physics_process(true)
	var fetches := "--fetches" in OS.get_cmdline_user_args()
	if fetches:
		_game.combat.machine_throw.style = func() -> String: return MachineThrow.FETCHES
	var plants := "--plants" in OS.get_cmdline_user_args()
	if plants:
		_game.combat.machine_throw.style = func() -> String: return MachineThrow.PLANTS
		for enemy in row:
			enemy.set_physics_process(true)
		for n in 3:
			_machine(FROM.x + 34.0 + 6.0 * n, FROM.y + 16.0 - 9.0 * (n % 2)).set_physics_process(true)
	var pulls := "--pulls" in OS.get_cmdline_user_args()
	var pulled := false
	if pulls:
		_game.combat.machine_throw.style = func() -> String: return MachineThrow.PULLS
		row.append(_machine(FROM.x + 37.0, FROM.y + 3.0))
		for enemy in row:
			enemy.set_physics_process(true)
	if _moves >= 0:
		_bring_moves(row)
	if "--wreck" in OS.get_cmdline_user_args():
		first.hp = 5.0
	await physics_frame
	_game.player.reset_to(_spot(FROM.x, FROM.y, 1.0), Vector3(MPS, 0.0, 0.0))
	var met := -1
	var step := 1.0 / Engine.physics_ticks_per_second
	var press := PRESS_AT_BEAT * BEAT_S + (BEAT_S * 0.5 if _off else 0.0)
	var pressed := false
	for i in 280:
		await physics_frame
		_since += step
		if met < 0 and (not is_instance_valid(first) or first.is_dead() or first.hp < first.max_hp):
			met = i
			_since = 0.1
			if is_instance_valid(first):
				first.set_physics_process(true)
		if far and met >= 0 and i == met + 6:
			_game.combat.strike(more[0], "slam", 500.0)
		for enemy: Variant in more:
			if is_instance_valid(enemy) and enemy.hp < enemy.max_hp:
				enemy.set_physics_process(true)
		if met >= 0 and not pressed:
			for enemy in row:
				if is_instance_valid(enemy):
					_game.camera.snap((enemy.global_position - _game.player.ball_position()).slide(Vector3.UP).normalized().lerp(Vector3.RIGHT, 1.0 - minf(1.0, _since / press)))
					break
			if _since >= press:
				pressed = true
				_source.press = {"fire_pressed": true}
				print("PRESSED at picture %d" % [floori(i / EVERY)])
		var comes: MachineThrow.Return = _game.combat.machine_throw.coming()
		if comes != null:
			var to: Vector3 = (comes.to - _game.player.ball_position()).slide(Vector3.UP).normalized()
			_game.camera.snap(to)
			_source.press["move"] = Vector2(0.0, 1.0)
			print("COMES %.2f s, %.1f m from its place" % [comes.left, comes.to.distance_to(_game.player.ball_position())])
		if plants and _game.combat.throw_beacon.stands():
			var over: Vector3 = _game.combat.throw_beacon.place() - _game.player.ball_position()
			_game.camera.snap(over.slide(Vector3.UP).normalized())
			_source.press["move"] = Vector2(0.0, 1.0)
			print("BEACON %.1f m ahead, %.1f m/s" % [over.slide(Vector3.UP).length(), _game.player.planar_velocity().length()])
		if pulls and pressed and not pulled:
			_source.press["move"] = Vector2(-0.6, 0.8)
			if _since >= press + BEAT_S:
				pulled = true
				_source.press["fire_pressed"] = true
				print("PULLED at picture %d, flies %s" % [floori(i / EVERY), _game.combat.machine_throw.flying(0) != null])
		if pulled:
			print("HOME %d on the way, carries %s" % [_game.combat.machine_throw.returning.size(), _game.combat.machine_throw.carried(0) != null])
		var flies: MachineThrow.Ring = _game.combat.machine_throw.to_burst(0) if bursts and pressed else null
		if flies != null and _since > press + FLIES_SEEN_S and row.any(func(enemy: Variant) -> bool: return is_instance_valid(enemy) and enemy.global_position.distance_to(flies.at()) < 9.0):
			bursts = false
			_source.press = {"fire_pressed": true}
			print("BURST at picture %d" % [floori(i / EVERY)])
		if i % int(EVERY) == 0 and i > 12 and met >= 0 and i <= met + (114 if "--bursts" in OS.get_cmdline_user_args() else 180 if fetches or plants or pulls else 84):
			if loads or far:
				print("CARRIES at picture %d: %s" % [floori(i / EVERY), range(3).filter(func(n: int) -> bool: return _game.combat.machine_throw.carried(n) != null).size()])
			# --count only tells how many it carries, and draws nothing.
			if "--count" in OS.get_cmdline_user_args():
				if i > met + (190 if fetches or plants or pulls else 130):
					break
				continue
			RenderingServer.render_loop_enabled = true
			await RenderingServer.frame_post_draw
			var _saved := root.get_texture().get_image().save_jpg(_pictures.path_join("%03d.jpg" % [floori(i / EVERY)]), 0.9)
			RenderingServer.render_loop_enabled = false
		if met >= 0 and i > met + (190 if fetches or plants or pulls else 130):
			break
	MusicBeat.heard = Callable()
	quit()
