extends "res://tests/graze_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/machine_throw.gd step
# guards: src/combat/machine_throw.gd _throw

# Ram, then answer. The first press after a ram throws the rammed machine where the player looks. On the beat it goes
# through several machines and wrecks them, off the beat it stops in the first. Held fire throws nothing, and the ball
# keeps the speed that it has without the throw.
# PLANT --plant-off -> [a press after a ram throws the machine]: the dial beat.answer stands at 0
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")
const Hands := preload("res://src/movement/intent.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const TornTools := preload("res://src/build/torn_tools.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const RAM_MPS := 24.0
const BEAT_S := 0.4
const WAIT_S := 0.3
const ROW_M := 4.0

var _weak := false
var _sturdy := false
var _source := Hands.Scripted.new()
var _since_beat := 0.0
var _hit: Array[int] = []
var _threw: Array[bool] = []


func _suite() -> String:
	return "machine_throw_test"


func _all() -> void:
	_game.combat.heft_override = 1.0
	_game.player.source = _source
	# The tools torn off the last wrecks would strike the row as well.
	TornTools.on = false
	MusicBeat.heard = func() -> Vector2: return Vector2(_since_beat, BEAT_S)
	ChallengeDials.set_overrides({"beat.answer": 0.0 if T.plant_active("--plant-off") else 1.0}, true)
	_game.events.enemy_pinned.connect(func(victim: Node3D, _damage: float) -> void: _hit.append(victim.get_instance_id()))
	_game.events.machine_thrown.connect(func(_e: Node3D, _f: Vector3, _w: Vector3, on_beat: bool) -> void: _threw.append(on_beat))
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		# To the right the ram wrecks the machine, so its wreck is thrown.
		for side: float in [-30.0, 40.0]:
			_weak = side > 0.0
			var label := "%d Hz, %s, %.0f degrees aside: " % [hz, "a wreck" if _weak else "a machine", side]
			var idle := await _play(hz, side, 0.0, "")
			_t.check(label + "without a press nothing is thrown", idle.threw.is_empty())
			var held := await _play(hz, side, 0.0, "held")
			_t.check(label + "held fire throws nothing", held.threw.is_empty(), str(held.threw))
			var beat := await _play(hz, side, 0.0, "press")
			_t.check(label + "a press after a ram throws the machine", beat.threw == [true], str(beat.threw))
			_t.check(label + "on the beat it goes through several and wrecks", beat.row >= 2 and beat.wrecked >= 2, "%d met, %d wrecked" % [beat.row, beat.wrecked])
			_t.check(label + "the throw does not touch the ball", beat.going.distance_to(idle.going) < 0.6, "%s and %s" % [beat.going, idle.going])
			# A machine that breaks here would roll on into the next one, which is no doing of the throw.
			_sturdy = true
			var off := await _play(hz, side, BEAT_S * 0.5, "press")
			_sturdy = false
			_t.check(label + "off the beat it is thrown too", off.threw == [false], str(off.threw))
			_t.check(label + "and stops in the first machine", off.row == 1 and off.first, "%d met, %d wrecked" % [off.row, off.wrecked])
		await _thrown_back(hz)
		for mps: float in [12.0, 24.0, 34.0]:
			await _wreck_rides(hz, mps)
		await _play_ends(hz)
		for launch: float in [RAM_MPS, 13.0]:
			await _turned_away(hz, launch)
	_window()


func _still(at: Vector3) -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", at + Vector3(0.0, 30.0, 0.0))
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false)
	_stand(enemy, at.x, at.z)
	return enemy


# The row stands beside the ball's own way, or the ball would ram it too. One ram at a machine 9 m off, and one press WAIT_S later at a row of three.
func _play(hz: int, side: float, since: float, does: String) -> Dictionary:
	_source.hold = {}
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var first := _still(spot + Vector3(0.0, 0.0, 9.0))
	if _weak:
		first.hp = 5.0
	for i in 2:
		await physics_frame
	_since_beat = since
	_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
	var met := -1
	var ids: Array[int] = []
	var going := Vector3.ZERO
	var due := int(WAIT_S * hz)
	for i in 3 * hz:
		await physics_frame
		if met < 0:
			if not is_instance_valid(first) or first.is_dead() or first.hp < first.max_hp:
				met = i
				if is_instance_valid(first):
					first.set_physics_process(true)
				_hit.clear()
				_threw.clear()
				if does == "held":
					_source.hold = {"fire_held": true}
			continue
		if i == met + due:
			var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(side))
			var rings: Object = _game.combat.machine_throw.ringing
			var from: Vector3 = rings.at() if rings != null else _game.player.ball_position() + Vector3.BACK * 4.0
			for n in 3:
				var stands := _still(from + way * (6.0 + ROW_M * n))
				if _sturdy:
					stands.max_hp = 1000.0
					stands.hp = 1000.0
				ids.append(stands.get_instance_id())
			_game.camera.snap((instance_from_id(ids[0]).global_position - _game.player.ball_position()).slide(Vector3.UP))
		if i == met + due + 1 and does == "press":
			_source.press = {"fire_pressed": true}
		if i == met + due + int(0.2 * hz):
			going = _game.player.state.velocity
		if i > met + due + int(1.2 * hz):
			break
	_source.hold = {}
	var struck := ids.filter(func(id: int) -> bool: return id in _hit)
	return {"threw": _threw.duplicate(), "row": struck.size(), "first": not ids.is_empty() and ids[0] in struck, "going": going,
		"wrecked": struck.filter(func(id: int) -> bool: return not is_instance_id_valid(id) or instance_from_id(id).is_dead()).size()}


# A machine that the ram wrecks rides before the ball in one piece until its ring ends, however fast the ball is.
func _wreck_rides(hz: int, mps: float) -> void:
	EnemyClips.headless = true
	_source.hold = {}
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var first := _still(spot + Vector3(0.0, 0.0, 9.0))
	first.hp = 5.0
	var body: Array[Node] = []
	first.died.connect(func(_at: Vector3, _worth: int) -> void: body.append(first.seated_clips()))
	for i in 2:
		await physics_frame
	_game.player.reset_to(spot, Vector3(0.0, 0.0, mps))
	var rang := 0.0
	var off := 0.0
	var behind := 0
	for i in 3 * hz:
		await physics_frame
		var ring: RefCounted = _game.combat.machine_throw.ringing
		if ring == null or ring.wreck.is_empty():
			if rang > 0.0:
				break
			continue
		rang += 1.0 / hz
		if not body.is_empty() and is_instance_valid(body[0]):
			# The toss of the ram is over by then.
			var shown := body[0].get_parent() as Node3D
			if not shown.is_visible_in_tree():
				off = INF
			elif rang > 0.8:
				off = maxf(off, (shown.get_parent() as Node3D).global_position.distance_to(ring.at()))
		else:
			off = INF
		behind += int(ring.at().z < _game.player.ball_position().z)
	EnemyClips.headless = false
	_t.check("%d Hz, at %.0f m/s the wreck's ring lasts" % [hz, mps], rang >= 1.1 and behind == 0, "%.2f s, %d steps behind the ball" % [rang, behind])
	_t.check("%d Hz, at %.0f m/s its body rides with it in one piece" % [hz, mps], off < 1.6, "%.1f m apart at most" % off)


# Play ends while a thrown wreck flies: its body breaks up and does not hang in the air.
func _play_ends(hz: int) -> void:
	EnemyClips.headless = true
	_source.hold = {}
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var first := _still(spot + Vector3(0.0, 0.0, 9.0))
	first.hp = 5.0
	var body: Array[Node] = []
	first.died.connect(func(_at: Vector3, _worth: int) -> void: body.append(first.seated_clips()))
	for i in 2:
		await physics_frame
	_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
	_threw.clear()
	var since := 0
	for i in 3 * hz:
		await physics_frame
		since = since + 1 if not body.is_empty() else 0
		if since == int(0.6 * hz):
			_source.press = {"fire_pressed": true}
		if not _threw.is_empty():
			break
	await physics_frame
	var flew: bool = not body.is_empty() and is_instance_valid(body[0]) and (body[0].get_parent() as Node3D).is_visible_in_tree()
	_game.combat.machine_throw.clear()
	for i in int(0.2 * hz):
		await physics_frame
	var hangs: bool = is_instance_valid(body[0]) and (body[0].get_parent() as Node3D).is_visible_in_tree() if not body.is_empty() else true
	EnemyClips.headless = false
	_t.check("%d Hz, when play ends a thrown wreck does not hang in the air" % hz, flew and not hangs, "flew %s, hangs %s" % [flew, hangs])


# The ball turns round right after the ram. The wreck flies out and is gone, and a press after that throws nothing.
func _turned_away(hz: int, launch: float) -> void:
	_source.hold = {}
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var first := _still(spot + Vector3(0.0, 0.0, 9.0))
	first.hp = 5.0
	for i in 2:
		await physics_frame
	_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
	var rang := false
	var gone := false
	var was := Vector3.INF
	for i in 2 * hz:
		await physics_frame
		var ring: RefCounted = _game.combat.machine_throw.ringing
		if ring != null and not rang:
			rang = true
			ring.wreck["vel"] = Vector3(0.0, 0.0, launch)
			_game.player.reset_to(_game.player.ball_position(), Vector3(0.0, 0.0, -RAM_MPS))
		elif ring != null:
			var at: Vector3 = ring.wreck["at"]
			# Combat moves every wreck it still has.
			gone = gone or at == was
			was = at
	_t.check("%d Hz, no ring is left round a wreck that left at %.0f m/s and is gone" % [hz, launch], rang and not gone, "rang %s, left behind %s" % [rang, gone])


# A heavy machine that lives throws the ball back. It is not pulled after the ball, and the ball meets it once.
func _thrown_back(hz: int) -> void:
	var ends: Array[Vector3] = []
	var nearest := INF
	for dial: float in [0.0, 1.0]:
		ChallengeDials.set_overrides({"beat.answer": dial}, true)
		_source.hold = {}
		_game.player.reset_to(_spot("open"))
		_clear_away()
		var spot := _spot("open")
		var heavy: Node3D = _game.ctx.spawner.spawn_enemy("ballast_heavy", spot + Vector3(0.0, 30.0, 9.0))
		heavy.max_hp = 100000.0
		heavy.hp = heavy.max_hp
		heavy.set_physics_process(false)
		_stand(heavy, spot.x, spot.z + 9.0)
		for i in 2:
			await physics_frame
		_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
		var met := false
		for i in 2 * hz:
			await physics_frame
			if not met and heavy.hp < heavy.max_hp:
				met = true
				heavy.set_physics_process(true)
			if met and dial > 0.0 and i > hz * 0.7:
				nearest = minf(nearest, heavy.global_position.distance_to(_game.player.ball_position()))
		ends.append(_game.player.state.velocity)
	ChallengeDials.set_overrides({"beat.answer": 1.0}, true)
	_t.check("%d Hz, a ball that a heavy machine threw back rolls on as it would" % hz, ends[1].distance_to(ends[0]) < 1.5 and nearest > 3.0,
		"%s and %s, %.1f m apart at least" % [ends[0], ends[1], nearest])


func _window() -> void:
	for since: float in [0.0, 0.05, BEAT_S - 0.05]:
		_since_beat = since
		_t.check("%.2f s after a beat of %.1f s is on it" % [since, BEAT_S], MusicBeat.on_time())
	for since: float in [0.09, 0.2, BEAT_S - 0.09]:
		_since_beat = since
		_t.check("%.2f s after a beat is not" % since, not MusicBeat.on_time())
	_since_beat = 0.1
	var ends := MusicBeat.past_a_beat(1.2)
	_t.check("the ring ends just after a beat", ends >= 1.2 and absf(fposmod(_since_beat + ends, BEAT_S) - MusicBeat.window()) < 0.001, "%.2f s" % ends)
	MusicBeat.heard = Callable()
	_t.check("without music no press is on the beat", not MusicBeat.on_time())


func _rates() -> Array:
	var asked := " ".join(OS.get_cmdline_user_args())
	if "--hz" in asked:
		return rates
	# A planted fault shows at one rate already. The real run keeps both.
	return [60] if "--plant" in asked else [60, 120]
