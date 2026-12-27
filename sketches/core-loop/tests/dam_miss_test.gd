# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# A try at the drum of the Dam's Warden that comes to nothing says why, once: too early, too late, too slow or off the
# wave. The sign stands beside the fight, clear of the ball and the drum. A hit says nothing, and neither does a ball
# that only rolls about in the yard or shoots.
# `-- --plant-mute` keeps every reason to itself and must turn this red.

const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Miss := preload("res://src/combat/dam_miss.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")


class Mute extends Miss:
	func tell(_reason: String) -> void:
		pass


var t := T.new("dam_miss_test")
var game
var w
var d
var hz := 90


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	for rate in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		_sides()
		_beside_it()
		await _misses()
		await _silence()
		await _learned()
		await _opens()
	game.free()
	quit(t.verdict())


# A running fight with the gate's clock set to `time`, the ball waiting in the yard.
func _fight(time: float) -> void:
	game.player.source.hold = {}
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	if "--plant-mute" in OS.get_cmdline_user_args():
		d.misses = Mute.new()
	_ball(Vector3(0.0, 0.0, -90.0), Vector3.ZERO, true)
	game.ctx.spawner.strike(w, "bolt", 1.0)
	# Past the first opening, which runs ahead for a ball that comes in fast.
	d.count.turns = 1
	for i in ceili(0.5 * hz):
		d.count.time = time
		await physics_frame


# Puts the ball down, measured from the middle of the Warden's place.
func _ball(at: Vector3, speed: Vector3, ground := false) -> void:
	var spot: Vector3 = w.home + at
	spot.y = game.ctx.terrain.drop_point(spot.x, spot.z, 1.05).y if ground else at.y
	game.player.reset_to(spot, speed)
	game.camera.snap(Vector3.BACK)


# The words told in so many seconds, and whether the sign was up and clear of the ball and the drum.
func _told(seconds: float) -> Dictionary:
	var out := {"words": [], "sign": false, "clear": true}
	var before: int = d.last_miss().told
	var up := false
	# In steps of the game: a drawn frame can hold two of them at the fastest rate.
	var last := Engine.get_physics_frames() + ceili(seconds * hz)
	while Engine.get_physics_frames() < last:
		await physics_frame
		var miss: Dictionary = d.last_miss()
		if miss.told != before:
			before = miss.told
			out.words.append(miss.why)
		await process_frame
		var hud = game.hud
		if hud.miss_sign.shown():
			out.sign = true
			var box: Rect2 = hud.miss_sign.rect()
			out.clear = out.clear and Rect2(Vector2.ZERO, hud.miss_sign.size).encloses(box)
			# Where it is put; while it stands the ball may roll on.
			if not up:
				var drum: Vector2 = game.camera.cam.unproject_position(d.drawn_at(w))
				out.clear = out.clear and not box.intersects(hud.ball_rect()) and not box.grow(20.0).has_point(drum)
		up = hud.miss_sign.shown()
	return out


func _misses() -> void:
	var label := "%d Hz: " % hz
	await _fight(-0.5)
	_ball(Vector3(0.0, 10.0, -28.0), Vector3.BACK * 30.0 + Vector3.UP * 5.0)
	_say(label + "a leap into the drum before the water", await _told(1.5), "early")

	await _fight(Count.COUNT + 0.5)
	d.count.duration = 0.6
	for i in ceili(0.4 * hz):
		await physics_frame
	_ball(Vector3(0.0, 10.0, -28.0), Vector3.BACK * 30.0 + Vector3.UP * 5.0)
	_say(label + "the same leap just after it", await _told(1.2), "late")

	await _fight(-3.0)
	_hold_in()
	_ball(Vector3(0.0, 0.0, -44.0), Vector3.BACK * 24.0, true)
	_say(label + "a roll up the dry ramp", await _told(1.5), "early")

	await _fight(Count.COUNT)
	d.count.duration = 1.4
	_hold_in()
	for i in ceili(1.3 * hz):
		_ball(Vector3(0.0, 0.0, -38.0), Vector3.BACK * 5.0, true)
		await physics_frame
	_ball(Vector3(0.0, 0.0, -90.0), Vector3.ZERO, true)
	_say(label + "pushing on at 5 m/s until the gate shuts", await _told(1.0), "slow")

	await _fight(Count.COUNT)
	_ball(Vector3(0.0, 0.0, -44.0), Vector3.BACK * 24.0, true)
	for i in 8:
		await physics_frame
	var rode: bool = d.riding
	_ball(Vector3(30.0, 0.0, -30.0), Vector3.BACK * 5.0, true)
	var off := await _told(1.0)
	_say(label + "a ride that leaves the wave (rode %s)" % rode, off, "off")


	await _fight(Count.COUNT)
	_ball(Vector3(0.0, 0.0, -44.0), Vector3.BACK * 24.0, true)
	for i in 8:
		await physics_frame
	rode = d.riding
	_ball(Vector3(0.0, 9.0, -9.0), Vector3.BACK * 20.0)
	_say(label + "a ride over the crest, past the drum (rode %s)" % rode, await _told(1.0), "past")

	await _fight(Count.COUNT)
	_ball(Vector3(24.0, 0.0, -44.0), Vector3.BACK * 24.0, true)
	_hold_in()
	_say(label + "up the ground at the next gate while the water runs at this one", await _told(2.4), "off")
	game.player.source.hold = {}

	await _fight(Count.COUNT)
	d.count.duration = 8.0
	_ball(Vector3(12.0, 0.0, -3.0), Vector3.ZERO, true)
	_say(label + "waiting between the drum and the gates while the water runs", await _told(6.0), "side")

	await _last_third()
	_ball(Vector3(12.0, 0.0, -30.0), Vector3.ZERO, true)
	_say(label + "the same in the last third, where the drum hangs farther out", await _told(6.0), "side")


func _last_third() -> void:
	await _fight(Count.COUNT)
	for i in 2:
		d.count.lose_chunk()
	d.count.advance(0.0, 0.0)
	for i in ceili(0.5 * hz):
		d.count.time = Count.COUNT
		await physics_frame


func _hold_in() -> void:
	game.player.source.hold = {"move": Vector2.DOWN}


func _say(what: String, got: Dictionary, want: String) -> void:
	t.eq(what + " says why, once", got.words, [want])
	t.check(what + ": the sign is up and whole", got.sign and got.clear, str(got))


# The same ball at the side of the water: beside the narrow one, on the wide one of the last phase.
func _sides() -> void:
	for wide: float in [12.0, 42.0]:
		var miss := Miss.new()
		var count := Count.new()
		count.time = Count.COUNT + 0.5
		for i in hz:
			miss.watch(1.0 / hz, Vector3(14.0, 0.0, 15.0), Vector3(20.0, 0.0, 5.0), Vector3.BACK, count, wide, false)
		count.time = 0.0
		miss.watch(1.0 / hz, Vector3(14.0, 0.0, 15.0), Vector3.ZERO, Vector3.ZERO, count, wide, false)
		t.eq("%d Hz: 14 m from the middle with water to %d m" % [hz, int(wide)], miss.why, "off" if wide < 14.0 else "")


# The real Warden falls and is freed: from then on this player knows the last third.
func _learned() -> void:
	await _fight(-3.0)
	for i in 3:
		await process_frame
	var profile = game.hud.profile
	var before: int = profile.uses("way:dam_last")
	w.hp = 0.0
	w.take_damage(0.0)
	for i in 5:
		await physics_frame
		await process_frame
	t.eq("%d Hz: his fall teaches the last third" % hz, [is_instance_valid(w), profile.uses("way:dam_last")], [false, maxi(before, 1)])


# Over the drum from the yard with the water running, not carried: that ball did not wait on the wrong side.
func _flies_over() -> void:
	for from_yard: bool in [true, false]:
		var miss := Miss.new()
		var count := Count.new()
		count.time = Count.COUNT + 0.5
		var way := 1.0 if from_yard else -1.0
		for i in hz:
			var z := Count.RUN + (float(i) / hz - 0.9) * 25.0 * way
			miss.watch(1.0 / hz, Vector3(0.0, 14.0, z), Vector3.BACK * 25.0 * way, Vector3.ZERO, count, 42.0, false)
		miss.went_for_it(count)
		t.eq("%d Hz: over the drum %s" % [hz, "from the yard" if from_yard else "from behind"], miss.why, "off" if from_yard else "side")


# Water at the middle gate: who comes up elsewhere, or over it, was not on it. Who only passes by was not trying.
func _beside_it() -> void:
	for row in [
		["up the ground at the next gate", Vector3(24.0, 1.0, 0.0), Vector3.BACK * 20.0, Vector3.BACK, "off"],
		["the same at 6 m/s", Vector3(-24.0, 1.0, 0.0), Vector3.BACK * 6.0, Vector3.BACK, "off"],
		["over the water", Vector3(0.0, 14.0, 0.0), Vector3.BACK * 24.0, Vector3.BACK, "off"],
		["the same with no key held", Vector3(24.0, 1.0, 0.0), Vector3.BACK * 20.0, Vector3.ZERO, ""],
		["across in front of it", Vector3(24.0, 1.0, 0.0), Vector3(-20.0, 0.0, 1.0), Vector3.BACK, ""],
		["past it at an angle", Vector3(24.0, 1.0, 0.0), Vector3(-14.0, 0.0, 9.0), Vector3.BACK, ""],
		["far out at the side", Vector3(40.0, 1.0, 0.0), Vector3.BACK * 20.0, Vector3.BACK, ""],
	]:
		var miss := Miss.new()
		var count := Count.new()
		count.time = Count.COUNT + 0.1
		for i in hz:
			miss.watch(1.0 / hz, row[1] + Vector3.BACK * (12.0 + 15.0 * i / hz), row[2], row[3], count, 12.0, false)
		miss.watch(1.0 / hz, row[1] + Vector3.BACK * 40.0, row[2], row[3], count, 12.0, false)
		t.eq("%d Hz: %s" % [hz, row[0]], [miss.why, miss.told], [row[4], 1 if row[4] else 0])


func _silence() -> void:
	var label := "%d Hz: " % hz
	await _fight(Count.COUNT)
	d.count.duration = 8.0
	_ball(Vector3(0.0, 0.0, -44.0), Vector3.BACK * 30.0, true)
	_hold_in()
	var pieces: int = w.chunks_left()
	var hit := await _told(3.0)
	t.eq(label + "a hit costs a piece and says nothing", [w.chunks_left(), hit.words], [pieces - 1, []])
	await _fight(Count.COUNT - 0.8)
	_hold_in()
	_ball(Vector3(0.0, 0.0, -44.0), Vector3.BACK * 24.0, true)
	var rolling := await _told(0.7)
	var taken := false
	for i in hz:
		await physics_frame
		taken = taken or d.riding
	t.eq(label + "who starts at the lamps and is taken by the water on the way is not told off", [rolling.words, taken], [[], true])
	await _fight(-2.0)
	for i in 10:
		game.ctx.spawner.strike(w, "bolt", 30.0)
	t.eq(label + "shots say nothing", (await _told(1.0)).words, [])
	await _fight(-3.0)
	_ball(Vector3(0.0, 0.0, -44.0), Vector3.BACK * 24.0, true)
	t.eq(label + "a ball that rolls through on the dry ramp unasked says nothing", (await _told(0.8)).words, [])
	await _last_third()
	_ball(Vector3(12.0, 0.0, -14.0), Vector3.FORWARD * 7.0, true)
	game.player.source.hold = {"move": Vector2.UP}
	t.eq(label + "who rolls out from far behind the drum is left alone", (await _told(1.9)).words, [])
	t.check(label + "and was still behind it all that time", game.player.shown_position().z > d.crest(w).z)
	_flies_over()
	await _last_third()
	_ball(Vector3(12.0, 0.0, -110.0), Vector3.ZERO, true)
	t.eq(label + "who waits out in the yard is left alone", (await _told(3.0)).words, [])
	await _fight(-3.0)
	_ball(Vector3(-30.0, 0.0, -70.0), Vector3.RIGHT * 24.0, true)
	t.eq(label + "a ball that rolls about in the yard says nothing", (await _told(2.0)).words, [])


# With the water running nobody is too early: that word goes as the gate opens, and never comes after it.
func _opens() -> void:
	var label := "%d Hz: " % hz
	await _fight(-0.5)
	_ball(Vector3(0.0, 10.0, -28.0), Vector3.BACK * 30.0 + Vector3.UP * 5.0)
	var tries := 0
	while not game.hud.miss_sign.shown() and tries < 2 * hz:
		await process_frame
		tries += 1
	t.eq(label + "too early, and it can be read", [game.hud.miss_sign.shown(), d.last_miss().why], [true, "early"])
	d.count.time = Count.COUNT
	for i in 3:
		await physics_frame
	await process_frame
	t.eq(label + "it goes as the gate opens", [d.count.live(), game.hud.miss_sign.shown(), d.last_miss().why], [true, false, ""])

	await _fight(Count.COUNT)
	d.count.lose_chunk()
	d.count.advance(0.0, 0.0)
	for i in ceili(0.5 * hz):
		d.count.time = Count.COUNT - 0.2
		await physics_frame
	_ball(d.foot(w) - w.home + Vector3(0.0, 0.0, 5.0), Vector3.ZERO, true)
	var health: float = game.run.hp
	var got := await _told(1.0)
	t.eq(label + "the wave that breaks over a waiting ball hurts, and does not call it early", [game.run.hp < health, d.count.live(), got.words], [true, true, []])
