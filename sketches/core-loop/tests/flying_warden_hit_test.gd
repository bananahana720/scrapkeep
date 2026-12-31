# old map: the Wardens fly over warden_solid_test's open yard, only their bodies are asked
extends "res://tests/warden_solid_test.gd"
# smoke: solo fixed-fps=90 timeout=900s

# The player throws the ball at a Warden while he flies between his posts, in turn from ahead, the side, above and
# behind. A ball that gets more than 0.4 m into his picture has hit him. It goes through nothing that is drawn: a ball
# that sits on his body may have a thin part of him beside it, any other is out again within STANDS_S. No tick of the
# contact gives it more than GAINS_MPS, the most a touch of his may give.
# `-- only=under_island` another Warden, `-- hz=60` another clock, `-- tries=16` fewer throws.

const SolidWatch := preload("res://src/movement/solid_watch.gd")
const FLIES_MPS := 14.0
const THROW_MPS := 24.0
const LEAD_S := 0.2
const LASTS_S := 0.9
const INSIDE_M := 0.4
const STANDS_S := 0.1
const GAINS_MPS := SolidWatch.THROWS_MPS
const FROM := ["ahead", "side", "above", "behind"]


func _run() -> void:
	_t.suite = "flying_warden_hit_test"
	var only := "spires"
	var tries := 32
	var hz := 90
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("only="):
			only = arg.trim_prefix("only=")
		elif arg.begins_with("hz="):
			hz = int(arg.trim_prefix("hz="))
		elif arg.begins_with("tries="):
			tries = int(arg.trim_prefix("tries="))
	var before := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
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
	_game.run.set_max_hp(999999.0)
	for enemy in get_nodes_in_group("enemy"):
		if enemy != _game.flow.warden:
			enemy.queue_free()
	await _ticks(0.1)
	var case: Dictionary = CASES.filter(func(row): return row.mounting == only)[0]
	var warden = _spawn(case, 45.0)
	await _ticks(0.3)
	var picture := Picture.new(warden.get_node("HeroWarden"), _game.ctx.root)
	var hits := []
	_player.struck.connect(func(enemy, kind, _force):
		if enemy == warden:
			hits.append(kind))
	var thrown := 0
	var inside := 0
	var lost := []
	var stood := []
	var flung := []
	for i in 150 * hz:
		if thrown >= tries:
			break
		_player.reset_to(warden.global_position + Vector3(40.0, 10.0, 0.0))
		await physics_frame
		var way: Vector3 = warden.mount_velocity
		if way.length() < FLIES_MPS:
			continue
		var side: String = FROM[thrown % FROM.size()]
		thrown += 1
		var got := await _throw(warden, picture, case, side, way, thrown, hits)
		var label := "%s, he flies at %.0f m/s: hits %s, inside for %.2f s, gains %.0f m/s in a tick" % [side, way.length(), got.hits, got.inside_s, got.gains]
		print("FLY ", label)
		inside += int(got.inside_s > 0.02)
		if got.inside_s > 0.02 and got.hits.is_empty():
			lost.append(label)
		if got.inside_s > STANDS_S:
			stood.append(label)
		if got.gains > GAINS_MPS:
			flung.append(label)
	print("%s at %d Hz: %d throws, %d got inside, %d of them without a hit, %d stood there too long, %d flung the ball" % [only, hz, thrown,
		inside, lost.size(), stood.size(), flung.size()])
	_t.check(only + ": he flew often enough", thrown == tries, "%d of %d" % [thrown, tries])
	_t.check(only + ": no ball goes through his picture without a hit", lost.is_empty(), "\n  ".join(lost))
	_t.check(only + ": no ball stands in his picture", stood.is_empty(), "\n  ".join(stood))
	_t.check(only + ": he does not fling the ball", flung.is_empty(), "\n  ".join(flung))
	_game.free()
	Engine.physics_ticks_per_second = before
	quit(_t.verdict())


func _throw(warden, picture: Picture, case: Dictionary, side: String, way: Vector3, turn: int, hits: Array) -> Dictionary:
	var out: Vector3 = {"ahead": way.normalized(), "side": way.cross(Vector3.UP).normalized(), "above": Vector3.UP, "behind": -way.normalized()}[side]
	var go: Vector3 = -out * THROW_MPS + (Vector3.ZERO if side == "ahead" else way)
	var middle: Vector3 = warden.global_position + Vector3.UP * lerpf(case.low, case.high, fmod(turn * 0.618034, 1.0)) * 0.6
	var ahead: Vector3 = way * LEAD_S if side == "ahead" else Vector3.ZERO
	_player.reset_to(middle + ahead + out * (THROW_MPS * LEAD_S + 4.0), go)
	hits.clear()
	var got := {"inside_s": 0.0, "gains": 0.0, "hits": []}
	var run := 0
	var last: float = go.length()
	for i in roundi(LASTS_S * Engine.physics_ticks_per_second):
		await physics_frame
		picture.follow()
		var speed: float = _player.state.velocity.length()
		if i > 1:
			got.gains = maxf(got.gains, speed - last)
		last = speed
		run = run + 1 if picture.near(_player.body().global_position, _player.tuning.RADIUS - INSIDE_M) \
			and not _player.body().touching(warden) else 0
		got.inside_s = maxf(got.inside_s, run / float(Engine.physics_ticks_per_second))
	got.hits = hits.duplicate()
	return got
