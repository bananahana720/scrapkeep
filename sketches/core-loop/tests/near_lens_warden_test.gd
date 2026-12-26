extends SceneTree
# smoke: solo timeout=180s fixed-fps=60
# Rolls over the Pit's Warden, with the game's own camera. The player looks up or aside, so the lens hangs low and comes
# right up to it or inside: then all of it is gone together, plates and shell, or it fills the picture half in dots and
# half solid. Its shadow does not count.
# PLANT --plant=off -> [roll 1: all of it is gone while the lens is inside]: it is only opened round the ball, as before

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const PIT := 3
# Where the ball starts, how fast it goes, and how far the player looks aside from its way, in degrees. The view looks up.
const ROLLS := [
	[Vector2(2.0, 240.0), Vector3(0.0, 0.0, 21.0), 0.0], [Vector2(15.0, 257.0), Vector3(-23.0, 0.0, 0.0), 0.0],
	[Vector2(0.0, 270.0), Vector3(0.0, 0.0, -20.0), 90.0], [Vector2(0.0, 270.0), Vector3(0.0, 0.0, -20.0), 180.0]]
const LOOKS_UP := 20.0
# From here to the lens its paint is thinned to nothing by itself, and the rule has had its tenth of a second.
const INSIDE := 2.5

var _t := T.new("near_lens_warden_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.flow.force_warden = true
	_game.flow.press_start()
	_game.run.set_max_hp(99999.0)
	if T.plant_active("--plant=off"):
		_game.combat.near_lens.near_at = Vector2.ZERO
		_game.combat.near_lens.beside = Vector2.ONE * -9.0
	for i in ROLLS.size():
		await _roll(i + 1, ROLLS[i][0], ROLLS[i][1], ROLLS[i][2])
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _roll(number: int, from: Vector2, velocity: Vector3, aside: float) -> void:
	_game.flow.enter_stage(PIT, Vector3.ZERO, false)
	for i in 6000:
		if _game.ctx.terrain.rows_ready(PIT) and _game.ctx.terrain.is_ready(PIT) and _game.flow.state_name() == "stage":
			break
		await physics_frame
	_game.flow.wake_warden()
	for i in 20:
		await physics_frame
	var warden: Enemy = _game.flow.warden
	print("roll %d: the Warden stands at %s" % [number, warden.global_position])
	var ground: Vector3 = _game.ctx.terrain.drop_point(from.x, from.y, 1.05)
	# On what stands there, but not on a roof far over it.
	var ray := PhysicsRayQueryParameters3D.create(ground + Vector3.UP * 5.0, ground + Vector3.DOWN * 2.0, 1)
	var hit: Dictionary = root.world_3d.direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		ground.y = maxf(ground.y, hit.position.y + 1.05)
	_game.player.reset_to(ground, velocity)
	_game.ctx.camera.snap(velocity.rotated(Vector3.UP, deg_to_rad(aside)), deg_to_rad(LOOKS_UP))
	var inside := 0
	var since := 0
	var touches := 0
	var left := 0
	var most := 0.0
	var nearest := INF
	var hp := warden.hp
	for i in 150:
		await process_frame
		var near := _nearest(warden)
		nearest = minf(nearest, near)
		if T.plant_active("--trace") and i % 4 == 0:
			print("trace %d: ball %s speed %.1f lens %s near %.1f terrain %.1f" % [i, _game.player.shown_position().snappedf(0.1), _game.player.state.velocity.length(), _game.ctx.camera.cam.global_position.snappedf(0.1), near, _game.ctx.terrain.height(_game.player.shown_position().x, _game.player.shown_position().z)])
		if near > INSIDE:
			since = 0
			touches = 0
			continue
		since += 1
		inside += 1
		# It takes a tenth of a second to go, from when the lens touches it.
		touches = touches + 1 if near < NearLens.TOUCHES else 0
		if touches > 7:
			left += int(not warden.gone_at_lens)
		if not DisplayServer.get_name() == "headless" and since > 7 and since % 4 == 0:
			most = maxf(most, await _share(warden))
	print("roll %d: the lens came to %.1f m, %d pictures inside, not gone in %d, at most %.1f %% of the picture is Warden, %.0f hp lost" % [number, nearest, inside, left, most * 100.0, hp - warden.hp])
	_t.check("roll %d: the lens gets inside the Warden" % number, inside > 0, "%.1f m" % nearest)
	_t.check("roll %d: all of it is gone while the lens is inside" % number, left == 0, "%d of %d pictures" % [left, inside])
	_t.check("roll %d: less than a twentieth of the picture is Warden" % number, most < 0.05, "%.1f %%" % (most * 100.0))


func _nearest(warden: Enemy) -> float:
	var eye: Vector3 = _game.ctx.camera.cam.global_position
	var near := INF
	for part: Variant in warden.hull_parts():
		if is_instance_valid(part) and not part.top_level and part.is_visible_in_tree():
			var box: AABB = part.global_transform * part.get_aabb()
			if box.size.length() < 30.0:
				near = minf(near, eye.clamp(box.position, box.end).distance_to(eye))
	return near


# Everything stands still, one picture is taken as it is and one with only its shadow.
func _share(warden: Enemy) -> float:
	paused = true
	var layers := []
	for glass: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		if glass.visible:
			glass.visible = false
			layers.append(glass)
	var with := await _shot()
	var again := await _shot()
	var parts := warden.drawn_parts().filter(func(part): return is_instance_valid(part))
	for part: GeometryInstance3D in parts:
		if part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			RenderingServer.instance_set_layer_mask(part.get_instance(), 0)
		else:
			RenderingServer.instance_geometry_set_cast_shadows_setting(part.get_instance(), RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	var without := await _shot()
	if not warden.gone_at_lens:
		for part: GeometryInstance3D in parts:
			RenderingServer.instance_geometry_set_cast_shadows_setting(part.get_instance(), part.cast_shadow as int)
			RenderingServer.instance_set_layer_mask(part.get_instance(), part.layers)
	for glass: CanvasLayer in layers:
		glass.visible = true
	paused = false
	# What moves by itself, such as smoke and light, is not the Warden.
	return maxf(0.0, _other(with, without) - _other(with, again))


func _shot() -> Image:
	for i in 3:
		await process_frame
	var shot := root.get_texture().get_image()
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			_n += 1
			shot.save_jpg(word.trim_prefix("--out=").path_join("w%03d.jpg" % _n))
	return shot


var _n := 0


func _other(shot: Image, without: Image) -> float:
	var other := 0
	var all := 0
	for y in range(0, shot.get_height(), 3):
		for x in range(0, shot.get_width(), 3):
			all += 1
			var a := shot.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			other += int(absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.08)
	return float(other) / all
