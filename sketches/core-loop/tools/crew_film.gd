extends SceneTree

# Pictures of Tally's crew (combat/tally_crew.gd) from the player's camera, one for each tenth of a second into --pictures.
# --row: helpers and live machines of the same kinds stand side by side, in one picture.
# Without it: Tally throws a machine, it gets up, a tag sends it, and a whistle brings it home through a row, to be thrown again.
# --kinds=a,b: who stands there. --far=20: how far off. --crew=1: the version.
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")
const Game := preload("res://src/game.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const AllyHusk := preload("res://src/combat/ally_husk.gd")

const FROM := Vector2(-55.0, -30.0)
const MPS := 24.0
const EVERY := 6
const BEAT_S := 0.465
const WALKS_MPS := 12.0


class YardGame extends Game:
	func _chosen_table() -> Script:
		return YardTable


var _game: Game
var _source := Intent.Scripted.new()
var _args := {"--kinds": "chaser,lobber,hooker,plated_brute,linker", "--far": "20", "--crew": "1"}
var _since := 0.0
var _drawn := 0


func _initialize() -> void:
	SimClock.ticks = true
	for arg in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	RenderingServer.render_loop_enabled = false
	_run.call_deferred()


func _spot(x: float, z: float, up: float) -> Vector3:
	return _game.ctx.terrain.drop_point(x, z, up)


func _machine(kind: String, x: float, z: float) -> Node3D:
	var enemy: Node3D = _game.combat.spawn_enemy(kind, _spot(x, z, 1.0))
	enemy.look_at(enemy.global_position + Vector3.RIGHT)
	enemy.set_physics_process(false)
	return enemy


func _helper(kind: String, x: float, z: float) -> void:
	var enemy := _machine(kind, x, z)
	_game.combat.crew.raise({"kind": kind, "elite": false, "radius": enemy.radius, "half_height": enemy.half_height}, _spot(x, z, 0.0))
	enemy.queue_free()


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
	_game.run.class_def = ClassDef.by_id("tally")
	_game.ctx.tuning.set_value("crew", float(_args["--crew"]))
	_game.player.source = _source
	_game.run.set_max_hp(99999.0)
	MusicBeat.heard = func() -> Vector2: return Vector2(fposmod(_since, BEAT_S), BEAT_S)
	GraphicsPreset.apply("low")
	root.msaa_3d = Viewport.MSAA_DISABLED
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_game.player.reset_to(_spot(FROM.x, FROM.y, 1.0))
	_game.camera.snap(Vector3.RIGHT)
	for i in 60:
		await physics_frame
	if _args.has("--row"):
		await _row()
	else:
		await _play()
	MusicBeat.heard = Callable()
	quit()


func _row() -> void:
	var kinds: PackedStringArray = String(_args["--kinds"]).split(",")
	var far := float(_args["--far"])
	var helpers: AllyHusk = _game.combat.ally_husks
	for n in kinds.size():
		var side := (n - (kinds.size() - 1) * 0.5) * 9.0
		_machine(kinds[n], FROM.x + far, FROM.y + side - 2.2)
		_helper(kinds[n], FROM.x + far, FROM.y + side + 2.2)
		# One more than the seats would send the first one away.
		helpers.husks[-1].seat_cost = 0
	for i in 50:
		await physics_frame
		_game.player.reset_to(_spot(FROM.x, FROM.y, 1.0))
	await _picture()


func _play() -> void:
	var first := _machine("chaser", FROM.x + 14.0, FROM.y)
	var row: Array[Node3D] = []
	for n in 3:
		row.append(_machine("chaser", FROM.x + 44.0 + 4.0 * n, FROM.y + 8.0 + 2.6 * n))
	first.hp = 5.0
	await physics_frame
	_game.player.reset_to(_spot(FROM.x, FROM.y, 1.0), Vector3(MPS, 0.0, 0.0))
	var helpers: AllyHusk = _game.combat.ally_husks
	var met := -1
	var stage := 0
	var stage_s := 0.0
	var step := 1.0 / Engine.physics_ticks_per_second
	for i in 900:
		await physics_frame
		_since += step
		stage_s += step
		var on_beat := MusicBeat.on_time()
		var up: Node3D = helpers.husks[0] if not helpers.husks.is_empty() else null
		match stage:
			0:
				if first == null or not is_instance_valid(first) or first.hp < 5.0:
					met = i
					stage = 1
					stage_s = 0.0
			1:
				_looks_at(row[0])
				if stage_s > 0.5 and on_beat:
					stage = _press("fire_pressed", 2)
					stage_s = 0.0
			2:
				_source.press["move"] = Vector2(0.0, 1.0)
				if up != null and stage_s > 1.3:
					stage = 3
					stage_s = 0.0
					for n in 3:
						var at := up.global_position.lerp(_game.player.ball_position(), 0.3 + 0.2 * n)
						_machine("chaser", at.x, at.z + 0.6)
			3:
				_looks_at(up)
				if stage_s > 0.9 and on_beat:
					stage = _press("harpoon_pressed", 4)
					print("WHISTLES at picture %d" % _drawn)
					stage_s = 0.0
			4:
				_looks_at(up)
				if stage_s > 2.5:
					break
		if met >= 0 and i % EVERY == 0:
			await _picture()
	print("CREW called %d, struck %d, home %d" % [_game.combat.crew.calls, _game.combat.crew.struck, _game.combat.crew.homes])


func _press(what: String, next: int) -> int:
	_source.press = {what: true}
	print("%s at picture %d" % [what, _drawn])
	return next


func _looks_at(what: Variant) -> void:
	if is_instance_valid(what):
		_game.camera.snap((what.global_position - _game.player.ball_position()).slide(Vector3.UP).normalized())


func _picture() -> void:
	if not _args.has("--pictures"):
		return
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(String(_args["--pictures"]).path_join("%03d.jpg" % _drawn), 0.9)
	RenderingServer.render_loop_enabled = false
	_drawn += 1
