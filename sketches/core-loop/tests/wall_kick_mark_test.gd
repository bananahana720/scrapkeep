extends SceneTree

# PLANT --plant-early -> [no arrow in the air before the push]
# A push off a wall answers with the ball's own arrow (player_ball.gd show_kick): in the pilot's colour, from outside
# the ball and its tools along the flight, soon gone, and no ring stays behind. It is the same for the three pilots
# who can push and for both ways to do it: Space beside a wall in the air, and Space on a wall the ball holds on to. The
# first one of a run is larger. The arrow shows only while its whole head stands clear of the ball. `--plant-no-kick` keeps the arrow away,
# `--plant-into-wall` turns it round, `--plant-long` lets it stay, `--plant-early` shows one that offers
# the push beforehand, `--plant-cut-head` draws it where the ball cuts it: each must turn its check red.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

# From the start of the first park to open, level ground beside it. The wall stands this far to the left of there.
const TO_SHELF := Vector3(60.0, 0.0, 60.0)
const TO_WALL := 7.0
# Only their tools hold on to a wall or kick off it.
const PUSHERS := ["pylon_engineer", "demolitions_caster", "line_splicer"]

var _t := T.new("wall_kick_mark_test")
var _game
var _player
var _source := Intent.Scripted.new()
var _pushes := 0
var _shelf := Vector3.ZERO
var _wall_x := 0.0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run()


func _sim(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _wall() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 60.0, 80.0)
	shape.shape = box
	body.add_child(shape)
	_game.add_child(body)
	body.global_position = Vector3(_wall_x - 1.0, _shelf.y + 15.0, _shelf.z)


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _sim(0.6)
	_game.run.set_max_hp(99999.0)
	_shelf = _game.ctx.terrain.spawn_point(1) + TO_SHELF
	_shelf.y = _game.ctx.terrain.height(_shelf.x, _shelf.z)
	_wall_x = _shelf.x - TO_WALL
	_wall()
	_game.events.vault_kicked.connect(func(_at: Vector3, _speed: float): _pushes += 1)
	_game.events.dismounted.connect(func(_v: Vector3): _pushes += 1)
	var first: Dictionary = {}
	for def in ClassDef.all():
		_game.run.class_def = def
		_player.fit_class(def)
		for hold in [false, true]:
			var seen := await _push(hold)
			var name := "%s, %s" % [def.display_name, "off a hold" if hold else "from the air"]
			if not String(def.id) in PUSHERS:
				_t.check(name + ": no push and no arrow", seen["pushes"] == 0 and seen["frames"] == 0, "%d pushes, %d frames" % [seen["pushes"], seen["frames"]])
				continue
			_t.check(name + ": one arrow along the flight, away from the wall", seen["pushes"] == 1 and seen["frames"] > 3 and seen["along"] > 0.9 and seen["out"] > 0.2,
				"%d pushes, %d frames, along %.2f, out %.2f" % [seen["pushes"], seen["frames"], seen["along"], seen["out"]])
			_t.check(name + ": no arrow in the air before the push", not seen["early"])
			_t.check(name + ": it stays outside the ball and its tools", seen["near"] >= Indicator.TOOLS - 0.06, "%.2f m" % seen["near"])
			_t.check(name + ": it wears the player's tone for that pilot and a dark edge", seen["colours"] == 2 and seen["own"], "%d colours" % seen["colours"])
			_t.check(name + ": nothing of it is left after a second", not seen["left"], "%.2f s" % seen["seconds"])
			if first.is_empty():
				first = seen
			else:
				_t.check(name + ": it is smaller than the first of the run", seen["far"] < first["far"] and seen["seconds"] < first["seconds"],
					"%.1f m and %.2f s, first %.1f m and %.2f s" % [seen["far"], seen["seconds"], first["far"], first["seconds"]])
	await _straight_away()
	_t.check("every pilot was asked", ClassDef.all().size() == 7 and PUSHERS.all(func(id: String): return ClassDef.by_id(id) != null))
	_game.events.run_started.emit("pylon_engineer")
	await _sim(0.2)
	var again := await _push(true)
	_t.check("the first push of the next run is the large one again", again["far"] > 7.0, "%.1f m" % again["far"])
	_game.free()
	quit(_t.verdict())


# A push straight away from the lens: the ball hides the head all the while, so no part of the arrow is drawn.
func _straight_away() -> void:
	_source.press = {}
	_player.reset_to(_game.ctx.terrain.drop_point(_shelf.x + 8.0, _shelf.z, 6.0))
	_game.camera.snap(Vector3.FORWARD, -0.2)
	await _sim(0.2)
	if T.plant_active("--plant-cut-head"):
		_player.indicator.ball_at = Callable()
	var camera: Camera3D = root.get_camera_3d()
	_player.show_kick(camera.global_position.direction_to(_player.ball_position()))
	var asked := 0
	var drawn := 0
	while _player.kick_shown() and asked < Engine.physics_ticks_per_second:
		_player._process(1.0 / Engine.physics_ticks_per_second)
		_alone(_player.indicator)
		asked += 1
		drawn += _player.indicator.get_child(0).mesh.get_surface_count()
		await physics_frame
	_t.check("straight away from the lens no splinter of the arrow shows", asked > 3 and drawn == 0, "drawn in %d of %d frames" % [drawn, asked])


func _alone(ind) -> void:
	for layer in ind.shapes.keys():
		if layer != "kick":
			ind.clear(layer)
	ind._process(0.0)


func _push(hold: bool) -> Dictionary:
	var ind = _player.indicator
	_source.press = {}
	_source.hold = {}
	_player.abilities.refill()
	_player.reset_to(_game.ctx.terrain.drop_point(_wall_x + 1.8, _shelf.z, 9.0))
	# The wall stands to the left: the ball looks along it.
	_game.camera.snap(Vector3.FORWARD, -0.2)
	await _sim(1.3 if _player.kit.vault_faces.size() > 0 else 0.2)
	_player.reset_to(_game.ctx.terrain.drop_point(_wall_x + 1.8, _shelf.z, 9.0))
	await _sim(0.15)
	if hold:
		_source.press = {"mount_pressed": true}
		await _sim(0.4)
	_pushes = 0
	# With the plant, what the wall offers counts as drawn.
	var drawn: Dictionary = ind.shapes
	var offer: Dictionary = _player.kit.vault_aim
	var early: bool = not hold and (drawn.values().any(Indicator.is_aim) or T.plant_active("--plant-early") and not offer.is_empty())
	_source.press = {"jump_pressed": true}
	var out := {"early": early, "pushes": 0, "frames": 0, "along": 1.0, "out": 1.0, "near": INF, "far": 0.0, "colours": 0, "own": true, "seconds": 0.0, "left": false}
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if T.plant_active("--plant-long") and _player.kick_shown() and i % 10 == 9:
			_player.show_kick(_player.state.velocity)
		_player._process(1.0 / Engine.physics_ticks_per_second)
		var kick: Dictionary = {} if T.plant_active("--plant-no-kick") else ind.shapes.get("kick", {})
		out["left"] = not kick.is_empty()
		if kick.is_empty():
			continue
		_alone(ind)
		out["seconds"] += 1.0 / Engine.physics_ticks_per_second
		if ind.get_child(0).mesh.get_surface_count() == 0:
			continue
		out["frames"] += 1
		var way: Vector3 = kick["dir"] * (-1.0 if T.plant_active("--plant-into-wall") else 1.0)
		if out["frames"] == 2:
			out["along"] = way.dot(_player.state.velocity.normalized())
			out["out"] = way.dot(Vector3.RIGHT)
		var tones := {}
		var arrays: Array = ind.get_child(0).mesh.surface_get_arrays(0)
		for v in arrays[Mesh.ARRAY_VERTEX]:
			var off: float = (v - Vector3.UP * Indicator.LIFT).distance_to(kick["apex"])
			out["near"] = minf(out["near"], off)
			out["far"] = maxf(out["far"], off)
		for tone in arrays[Mesh.ARRAY_COLOR]:
			tones[Color(tone, 1.0).to_html(false)] = true
		out["colours"] = tones.size()
		out["own"] = out["own"] and tones.has(Palette.mine(_player.class_color()).to_html(false))
	out["pushes"] = _pushes
	return out
