# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# What you see is what you hit. The real ball flies through and beside a dressed Warden from eight sides at 14, 24 and
# 30 m/s. Every tick compares it with the drawn mesh: half a metre into the picture must be a contact, half a metre
# clear of it must not. `-- hz=60` runs another clock, `-- only=spires` one Warden, `-- speed=24` one speed without the
# slow rolls, `-- speed=0` the slow rolls alone, `-- drum` puts the old drum back.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Warden := preload("res://src/combat/warden.gd")
const Picture := preload("res://tests/support/picture_body.gd")
const T := preload("res://tests/support/t.gd")

const SLACK := 0.5
const OUT := 16.0
const SPEEDS := [14.0, 24.0, 30.0]
# Side and height of the aimed point from the Warden's centre.
const CASES := [
	{"family": "mind", "stage": 5, "mounting": "under_island", "low": -9.5, "high": 3.5},
	{"family": "mind", "stage": 6, "mounting": "spires", "low": -2.5, "high": 8.5},
]
const SIDES := [0.0, -1.6, 2.4, -3.4, 4.6]

var _t := T.new("warden_solid_test")
var _game
var _player
var _drum := false
var _speeds: Array = SPEEDS
var _rolls := true


func _initialize() -> void:
	_run()


func _run() -> void:
	var before := Engine.physics_ticks_per_second
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hz="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("hz="))
		elif arg.begins_with("only="):
			only = arg.trim_prefix("only=")
		elif arg.begins_with("speed="):
			var speed := float(arg.trim_prefix("speed="))
			_speeds = [speed] if speed > 0.0 else []
			_rolls = speed <= 0.0
		_drum = _drum or arg == "drum"
	_game = Game.new()
	_game.test_mode = true
	_game.table = "alpha"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _ticks(0.4)
	_game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		if enemy != _game.flow.warden:
			enemy.queue_free()
	await _ticks(0.1)
	for case in CASES:
		if only == "" or only == case.mounting:
			if not _speeds.is_empty():
				await _fly(case)
			if _rolls:
				await _roll(case)
	_game.free()
	Engine.physics_ticks_per_second = before
	quit(_t.verdict())


func _ticks(seconds: float) -> void:
	for i in maxi(1, roundi(seconds * Engine.physics_ticks_per_second)):
		await physics_frame


func _spawn(case: Dictionary, up: float) -> Node3D:
	var warden = Warden.new()
	_game.ctx.root.add_child(warden)
	var at := Vector3(70.0, 0.0, 70.0)
	var spec: Dictionary = _game.ctx.spawner.fleet.dress("warden", {"family": case.family, "stage": case.stage, "plating": 90.0,
		"hp": 9999.0, "reach": 0.5})
	spec.merge({"harpoon_anchor": true, "family": case.family, "mounting": case.mounting, "variant": "", "park_landmark": true,
		"anchor": [at.x, _game.ctx.terrain.height(at.x, at.z) + up, at.z]}, true)
	warden.setup(_player, _game.ctx.terrain, _game.ctx.root, Callable(_game.flow, "in_play"), 1.0, spec)
	return warden


func _fly(case: Dictionary) -> void:
	var warden := _spawn(case, 45.0)
	await _ticks(0.2)
	if _drum:
		for owner in warden.get_shape_owners():
			warden.shape_owner_set_disabled(owner, warden.shape_owner_get_owner(owner) == warden)
	var picture := Picture.new(warden, _game.ctx.root)
	_t.check(case.mounting + ": the drawn body was read", picture.size() > 10, str(picture.size()))
	var missed := []
	var beside := []
	var met := 0
	var clear := 0
	var turn := 0
	for speed: float in _speeds:
		for k in 8:
			var out := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
			for i in SIDES.size():
				turn += 1
				var height := lerpf(case.low, case.high, fmod(turn * 0.618034, 1.0))
				var got := await _pass(warden, picture, out, speed, SIDES[i], height)
				var label := "%d m/s from %d deg, %.1f m aside, %.1f m high: %s" % [speed, k * 45, SIDES[i], height, got]
				met += int(got.met)
				clear += int(not got.met and not got.deep)
				if got.deep and not got.met:
					missed.append(label)
				if got.met and not got.close:
					beside.append(label)
	print("%s at %d Hz: %d passes, %d contacts, %d clear, %d through the picture without a contact, %d contacts beside it" % [case.mounting,
		Engine.physics_ticks_per_second, turn, met, clear, missed.size(), beside.size()])
	_t.check(case.mounting + ": no pass through the picture without a contact", missed.is_empty(), "\n  ".join(missed.slice(0, 12)))
	_t.check(case.mounting + ": no contact beside the picture", beside.is_empty(), "\n  ".join(beside.slice(0, 12)))
	_t.check(case.mounting + ": both kinds of pass were flown", met >= 6 * _speeds.size() and clear >= 3 * _speeds.size(), "%d met, %d clear" % [met, clear])
	picture.free_all()
	warden.queue_free()
	await _ticks(0.1)


func _pass(warden, picture: Picture, out: Vector3, speed: float, side: float, height: float) -> Dictionary:
	warden.posture_model().step(99.0)
	var fall := 0.5 * float(ProjectSettings.get_setting("physics/3d/default_gravity")) * pow(OUT / speed, 2.0)
	var aim: Vector3 = warden.global_position + out.cross(Vector3.UP) * side + Vector3.UP * height
	_player.reset_to(aim + out * OUT + Vector3.UP * fall, -out * speed)
	var got := {"met": false, "deep": false, "close": false}
	for i in ceili((1.6 * OUT / speed) * Engine.physics_ticks_per_second):
		await physics_frame
		picture.follow()
		var ball: Vector3 = _player.body().global_position
		if _player.body().touching(warden):
			got.met = true
			got.close = picture.near(ball, _player.tuning.RADIUS + SLACK)
			return got
		got.deep = got.deep or picture.near(ball, _player.tuning.RADIUS - SLACK)
	return got


# The lowest part hangs a hand above the ground: a slow ball bounces off it or passes, and never sticks.
func _roll(case: Dictionary) -> void:
	var warden := _spawn(case, 0.4 - case.low)
	await _ticks(0.2)
	var stuck := []
	for k in 8:
		var out := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
		var from: Vector3 = warden.global_position + out * 6.0
		_player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.05), -out * 5.0)
		_player.source.hold = {"move": Vector2(0, 1)}
		_game.camera.snap(-out)
		await _ticks(1.5)
		_player.source.hold = {"move": Vector2(0, -1)}
		var at: Vector3 = _player.shown_position()
		await _ticks(1.5)
		if _player.shown_position().distance_to(at) < 2.0:
			stuck.append("%d deg moved %.2f m" % [k * 45, _player.shown_position().distance_to(at)])
	_player.source.hold = {}
	_t.check(case.mounting + ": a slow ball rolls in under him and out again", stuck.is_empty(), str(stuck))
	warden.queue_free()
	await _ticks(0.1)
