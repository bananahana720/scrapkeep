# smoke: solo fixed-fps=90 timeout=300s
extends "res://tests/dam_miss_test.gd"

# When the sign of a miss at the Dam's Warden stays silent or goes: after a hit, for a ball that only rolls about in the
# yard, rolls out or shoots, and as the gate opens. His fall is what teaches the picture of the last third.


func _init() -> void:
	t = T.new("dam_quiet_test")


func _cases() -> void:
	await _silence()
	await _learned()
	await _opens()


# The real Warden falls and is freed: from then on this player knows the last third.
func _learned() -> void:
	var picture: Variant = game.hud.way_picture
	picture.knows = func(_name: String) -> bool: return false
	await _fight(-3.0)
	for i in 2 * hz:
		@warning_ignore("unsafe_method_access")
		if picture.shown():
			break
		await process_frame
	@warning_ignore("unsafe_method_access")
	var stood: bool = picture.shown()
	var profile: Variant = game.hud.profile
	@warning_ignore("unsafe_method_access")
	var before: int = profile.uses("way:dam_last")
	# As in play: struck in a step of the game, so he is gone before the screen looks again.
	await physics_frame
	w.hp = 0.0
	@warning_ignore("unsafe_method_access")
	w.take_damage(0.0)
	for i in 5:
		await physics_frame
		await process_frame
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.eq("%d Hz: his fall teaches the last third" % hz, [is_instance_valid(w), profile.uses("way:dam_last")], [false, maxi(before, 1)])
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.eq("%d Hz: he falls while the picture stands, and it goes with him" % hz, [stood, picture.shown(), picture.rect()], [true, false, Rect2()])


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
		@warning_ignore("return_value_discarded")
		t.eq("%d Hz: over the drum %s" % [hz, "from the yard" if from_yard else "from behind"], miss.why, "off" if from_yard else "side")


func _silence() -> void:
	var label := "%d Hz: " % hz
	await _fight(Count.COUNT)
	d.count.duration = 8.0
	_ball(Vector3(0.0, 0.0, -44.0), Vector3.BACK * 30.0, true)
	_hold_in()
	@warning_ignore("unsafe_method_access")
	var pieces: int = w.chunks_left()
	var hit := await _told(3.0)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.eq(label + "a hit costs a piece and says nothing", [w.chunks_left(), hit.words], [pieces - 1, []])
	await _fight(Count.COUNT - 0.8)
	_hold_in()
	_ball(Vector3(0.0, 0.0, -44.0), Vector3.BACK * 24.0, true)
	var rolling := await _told(0.7)
	var taken := false
	for i in hz:
		await physics_frame
		taken = taken or d.riding
	@warning_ignore("return_value_discarded")
	t.eq(label + "who starts at the lamps and is taken by the water on the way is not told off", [rolling.words, taken], [[], true])
	await _fight(-2.0)
	for i in 10:
		@warning_ignore("unsafe_method_access")
		game.ctx.spawner.strike(w, "bolt", 30.0)
	@warning_ignore("return_value_discarded")
	t.eq(label + "shots say nothing", (await _told(1.0)).words, [])
	await _fight(-3.0)
	_ball(Vector3(0.0, 0.0, -44.0), Vector3.BACK * 24.0, true)
	@warning_ignore("return_value_discarded")
	t.eq(label + "a ball that rolls through on the dry ramp unasked says nothing", (await _told(0.8)).words, [])
	await _last_third()
	_ball(Vector3(12.0, 0.0, -14.0), Vector3.FORWARD * 7.0, true)
	game.player.source.hold = {"move": Vector2.UP}
	@warning_ignore("return_value_discarded")
	t.eq(label + "who rolls out from far behind the drum is left alone", (await _told(1.9)).words, [])
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.check(label + "and was still behind it all that time", game.player.shown_position().z > d.crest(w).z)
	_flies_over()
	await _last_third()
	_ball(Vector3(12.0, 0.0, -110.0), Vector3.ZERO, true)
	@warning_ignore("return_value_discarded")
	t.eq(label + "who waits out in the yard is left alone", (await _told(3.0)).words, [])
	await _fight(-3.0)
	_ball(Vector3(-30.0, 0.0, -70.0), Vector3.RIGHT * 24.0, true)
	@warning_ignore("return_value_discarded")
	t.eq(label + "a ball that rolls about in the yard says nothing", (await _told(2.0)).words, [])


# With the water running nobody is too early: that word goes as the gate opens, and never comes after it.
func _opens() -> void:
	var label := "%d Hz: " % hz
	await _fight(-0.5)
	_ball(Vector3(0.0, 10.0, -28.0), Vector3.BACK * 30.0 + Vector3.UP * 5.0)
	var tries := 0
	@warning_ignore("unsafe_method_access")
	while not game.hud.miss_sign.shown() and tries < 2 * hz:
		await process_frame
		tries += 1
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.eq(label + "too early, and it can be read", [game.hud.miss_sign.shown(), d.last_miss().why], [true, "early"])
	d.count.time = Count.COUNT
	for i in 3:
		await physics_frame
	await process_frame
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.eq(label + "it goes as the gate opens", [d.count.live(), game.hud.miss_sign.shown(), d.last_miss().why], [true, false, ""])

	await _fight(Count.COUNT)
	@warning_ignore("unsafe_method_access")
	d.count.lose_chunk()
	@warning_ignore("unsafe_method_access")
	d.count.advance(0.0, 0.0)
	for i in ceili(0.5 * hz):
		d.count.time = Count.COUNT - 0.2
		await physics_frame
	@warning_ignore("unsafe_method_access")
	_ball(d.foot(w) - w.home + Vector3(0.0, 0.0, 5.0), Vector3.ZERO, true)
	var health: float = game.run.hp
	var got := await _told(1.0)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.eq(label + "the wave that breaks over a waiting ball hurts, and does not call it early", [game.run.hp < health, d.count.live(), got.words], [true, true, []])
