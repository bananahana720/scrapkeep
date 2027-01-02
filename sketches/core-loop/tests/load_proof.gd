extends "res://tests/graze_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# Is it a choice, when to throw? Players of a fixed kind roll for a few seconds through the same field of light machines.
# - first: throws on the first beat it can. three: rams until it carries three, or the time is nearly out, and then
#   throws on the beat. masher: presses all the time. rams: never throws.
# In a thick field the machines stand 5 m apart, in a thin one 15 m. --load=N sets the dial beat.load, 1 is one machine.
# Prints what each player broke. --trials=N, --luck=FIRST_SEED, --tempo=BPM, --player=NAME, --field=thick|thin
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")
const Hands := preload("res://src/movement/intent.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")

const PLAYERS := ["first", "three", "masher", "rams"]
# In the heavy field plated brutes stand beside a lane of light ones, and the throws go for the brutes.
const FIELDS := {"thick": 5.0, "thin": 15.0, "heavy": 7.0}
const HAND_S := 0.04
const HAND_DEG := 4.0
const REACT_S := 0.25
const SHOOTS_S := 0.25
const PLAY_S := 4.0
const WIDE_M := 12.0
const LONG_M := 110.0
const ROLLS_MPS := 24.0

var _trials := 2
var _load := 3.0
var _tempo := 172.0
var _source := Hands.Scripted.new()
var _fell := Callable()
var _luck := RandomNumberGenerator.new()


func _suite() -> String:
	return "load_proof"


func _word(key: String, usual: String) -> String:
	for word in OS.get_cmdline_user_args():
		if word.begins_with(key):
			return word.trim_prefix(key)
	return usual


func _clock() -> float:
	return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second


func _heard() -> Vector2:
	var beat := 60.0 / _tempo
	return Vector2(fposmod(_clock(), beat), beat)


func _all() -> void:
	_trials = int(_word("--trials=", str(_trials)))
	_tempo = float(_word("--tempo=", str(_tempo)))
	_game.combat.heft_override = 1.0
	_load = float(_word("--load=", "3"))
	Engine.physics_ticks_per_second = 60
	MusicBeat.heard = _heard
	_game.player.source = _source
	ChallengeDials.set_overrides({"beat.load": _load}, true)
	for field: String in FIELDS:
		for who: String in PLAYERS:
			if _word("--field=", field) == field and _word("--player=", who) == who:
				await _plays(who, field)


func _still(at: Vector3, kind := "chaser") -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy(kind, at + Vector3(0.0, 30.0, 0.0))
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false)
	_stand(enemy, at.x, at.z)
	enemy.died.connect(_tell_fell.bind(enemy).unbind(2), CONNECT_ONE_SHOT)
	return enemy


func _tell_fell(enemy: Node3D) -> void:
	_fell.call(enemy)


static func _stands(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and not enemy.is_dead()


func _plays(who: String, field: String) -> void:
	var sum := {"broke": 0, "heavy": 0, "hurt": 0.0, "by": {}, "throws": 0, "beat": 0, "flew": 0, "rams": 0, "lost": 0, "slow": 0}
	var last := [-1.0]
	var note := func(_e: Node3D, _f: Vector3, _w: Vector3, on_beat: bool) -> void:
		sum["flew"] += 1
		if last[0] != _clock():
			sum["throws"] += 1
			sum["beat"] += int(on_beat)
		last[0] = _clock()
	var rams := func(enemy: Node3D, kind: String, _force: float) -> void:
		sum["rams"] += int(kind == "ram")
		if is_instance_valid(enemy):
			enemy.set_meta("load_proof", kind)
		# The hand sets it going: until then it only stands there.
		if kind == "ram" and is_instance_valid(enemy):
			enemy.set_physics_process(true)
	var fell := func(enemy: Node3D) -> void:
		var kind: String = enemy.get_meta("load_proof", "?")
		sum["by"][kind] = int(sum["by"].get(kind, 0)) + 1
	_fell = fell
	_game.events.machine_thrown.connect(note)
	_game.events.enemy_struck.connect(rams)
	for n in _trials:
		await _play_once(who, FIELDS[field], field == "heavy", int(_word("--luck=", "100")) + n, sum)
	_game.events.machine_thrown.disconnect(note)
	_game.events.enemy_struck.disconnect(rams)
	_source.hold = {}
	var per := float(_trials)
	print("PROOF load %d, %s field, %s: broke %.1f (%s), rams %.1f, throws %.1f, on the beat %.1f, machines thrown %.1f, brutes broken %.1f, damage to brutes %.0f, speed at the end %.1f" % [
		int(_load), field, who, sum["broke"] / per, str(sum["by"]), sum["rams"] / per, sum["throws"] / per, sum["beat"] / per, sum["flew"] / per, sum["heavy"] / per, sum["hurt"] / per, sum["slow"] / per])
	_t.check("%s played in the %s field" % [who, field], sum["rams"] > 0)


func _play_once(who: String, apart: float, brutes: bool, luck_seed: int, sum: Dictionary) -> void:
	_luck.seed = luck_seed
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var field: Array = []
	var heavies: Array = []
	var along := 12.0
	while along < LONG_M:
		var wide := 4.0 if brutes else WIDE_M
		var across := -wide + _luck.randf_range(0.0, apart)
		while across < wide:
			field.append(_still(spot + Vector3(across, 0.0, along + _luck.randf_range(-1.0, 1.0))))
			across += apart
		if brutes and along > 20.0:
			var side := (-1.0 if heavies.size() % 2 == 0 else 1.0) * _luck.randf_range(9.0, 11.0)
			heavies.append(_still(spot + Vector3(side, 0.0, along + apart * 0.5), "plated_brute"))
		along += apart
	for i in 2:
		await physics_frame
	var full: float = heavies[0].hp if brutes else 0.0
	_game.camera.snap(Vector3.BACK)
	_game.player.reset_to(spot, Vector3(0.0, 0.0, ROLLS_MPS))
	_source.hold = {"move": Vector2(0.0, 1.0)}
	var throws: RefCounted = _game.combat.machine_throw
	var beat := 60.0 / _tempo
	var due := INF
	var rang: Variant = null
	var count := 0
	var shot := 0.0
	for i in int(PLAY_S * Engine.physics_ticks_per_second):
		await physics_frame
		var now := _clock()
		var ring: RefCounted = throws.ringing
		var carries := 0 if ring == null else 1 + int(throws.carried(1) != null) + int(throws.carried(2) != null)
		if ring == null:
			# With nothing to throw they shoot, all but the one who only rams.
			due = INF
			count = 0
			if who != "rams" and now > shot + (0.12 if who == "masher" else SHOOTS_S):
				_source.press = {"fire_pressed": true}
				shot = now
		elif who == "masher":
			due = minf(due, now + 0.05)
		elif who != "rams" and (carries != count or not is_same(ring, rang)):
			var enough: bool = who == "first" or carries >= 3
			# One who wants more throws on the last beat there is.
			var on: float = ceilf((now + REACT_S) / beat) * beat if enough else floorf((now + ring.left - 0.1) / beat) * beat
			if enough or due == INF or carries != count:
				due = on + _luck.randfn(0.0, HAND_S)
		rang = ring
		count = carries
		var ball: Vector3 = _game.player.ball_position()
		if now >= due - 0.1 and who != "rams":
			_look_at(_ahead(heavies if brutes else field, ball, 9.0 if not brutes else 5.0, 30.0), ball)
		else:
			_look_at(_ahead(field, ball, 2.5, 30.0), ball)
		if now >= due:
			_source.press = {"fire_pressed": true}
			due = INF if who != "masher" else now + 0.12
	for brute: Variant in heavies:
		sum["heavy"] += int(not _stands(brute))
		sum["hurt"] += full - (brute.hp if _stands(brute) else 0.0)
	sum["broke"] += field.filter(func(e: Variant) -> bool: return not _stands(e)).size()
	sum["slow"] += _game.player.state.velocity.slide(Vector3.UP).length()


# The nearest machine in view that the ball does not have yet.
func _ahead(field: Array, ball: Vector3, least: float, most: float) -> Node3D:
	var best: Node3D = null
	var nearest := most
	for enemy: Variant in field:
		if not _stands(enemy) or _game.combat.machine_throw.carries(enemy.get_instance_id()):
			continue
		var to: Vector3 = (enemy.global_position - ball).slide(Vector3.UP)
		if to.z > 0.0 and to.length() > least and to.length() < nearest and absf(to.x) < to.z * 1.2:
			nearest = to.length()
			best = enemy
	return best


func _look_at(enemy: Node3D, ball: Vector3) -> void:
	var way := (enemy.global_position - ball).slide(Vector3.UP).normalized() if enemy != null else Vector3.BACK
	_game.camera.snap(way.rotated(Vector3.UP, _luck.randfn(0.0, deg_to_rad(HAND_DEG))))
