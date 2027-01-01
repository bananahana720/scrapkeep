extends "res://tests/graze_test.gd"
# smoke: solo fixed-fps=60 timeout=180s

# Is the throw of a rammed machine a shot that a player can place? Players of a fixed kind ram a light machine among
# twenty others and answer. Each picks one machine 8 to 14 m off, up to 70 degrees to the side.
# - aims_beat / aims_off: aim with a hand's error, press on the beat with a hand's error, or half a beat beside it.
# - random: looks and presses anywhere. masher: aims, presses from the first moment on. never: does not press.
# --player=NAME, --trials=N, --tempo=BPM, --speed=MPS
# --throws=skips or lobs: as the pilot does that throws so, core/class_def.gd.
# --mouth=METRES: no machines stand there. Each picks the mouth of a shot that wide, 12 to 28 m off, up to 70 degrees to
# the side, and it counts when the thrown machine flies through it.
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")
const Hands := preload("res://src/movement/intent.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")

const PLAYERS := ["aims_beat", "aims_off", "random", "masher", "never"]
const HAND_S := 0.04
const HAND_DEG := 4.0
const REACT_S := 0.3

# Few by default, so that a run with no words ends well within a minute or two. A number to quote needs --trials=60.
var _trials := 4
var _tempo := 172.0
var _mouth := 0.0
var _mps := 24.0
var _source := Hands.Scripted.new()


func _suite() -> String:
	return "throw_proof"


func _word(key: String, usual: float) -> float:
	for word in OS.get_cmdline_user_args():
		if word.begins_with(key):
			return float(word.trim_prefix(key))
	return usual


func _clock() -> float:
	return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second


func _heard() -> Vector2:
	var beat := 60.0 / _tempo
	return Vector2(fposmod(_clock(), beat), beat)


func _all() -> void:
	_trials = int(_word("--trials=", _trials))
	_tempo = _word("--tempo=", _tempo)
	_mps = _word("--speed=", _mps)
	_mouth = _word("--mouth=", _mouth)
	_game.combat.heft_override = 1.0
	Engine.physics_ticks_per_second = 60
	MusicBeat.heard = _heard
	_game.player.source = _source
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--throws="):
			_game.combat.machine_throw.style = func() -> String: return word.trim_prefix("--throws=")
	for who: String in PLAYERS:
		if "--player=" + who not in OS.get_cmdline_user_args() and Array(OS.get_cmdline_user_args()).any(func(w: String) -> bool: return w.begins_with("--player=")):
			continue
		if _mouth > 0.0:
			await _aims_at_a_mouth(who)
		else:
			await _plays(who)


func _still(at: Vector3) -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", at + Vector3(0.0, 30.0, 0.0))
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false)
	_stand(enemy, at.x, at.z)
	return enemy


func _aims_at_a_mouth(who: String) -> void:
	var luck := RandomNumberGenerator.new()
	var through := 0
	var fell_short := 0
	var threw := [0]
	var note := func(_e: Node3D, _f: Vector3, _w: Vector3, _on_beat: bool) -> void: threw[0] += 1
	_game.events.machine_thrown.connect(note)
	for n in _trials:
		luck.seed = 100 + n
		_game.player.reset_to(_spot("open"))
		_clear_away()
		var spot := _spot("open")
		var first := _still(spot + Vector3(0.0, 0.0, 9.0))
		var side := luck.randf_range(-70.0, 70.0)
		var far := luck.randf_range(12.0, 28.0)
		var strays := luck.randfn(0.0, deg_to_rad(HAND_DEG))
		var late := luck.randfn(0.0, HAND_S)
		var anywhere := luck.randf_range(-PI / 2.0, PI / 2.0)
		var anytime := luck.randf_range(0.02, 1.2)
		for i in 2:
			await physics_frame
		_game.camera.snap(Vector3.BACK)
		_game.player.reset_to(spot, Vector3(0.0, 0.0, _mps))
		var met := -1.0
		var due := INF
		var wreck := {}
		var mouth := Vector3.INF
		var way := Vector3.ZERO
		var was := Vector3.INF
		var state := "short"
		var flown: int = threw[0]
		for i in 200:
			await physics_frame
			var now := _clock()
			var ring: RefCounted = _game.combat.machine_throw.ringing
			if ring != null and not ring.wreck.is_empty():
				wreck = ring.wreck
			if met < 0.0:
				if ring != null:
					met = now
					if is_instance_valid(first):
						first.set_physics_process(true)
					var beat := 60.0 / _tempo
					match who:
						"aims_beat", "aims_off":
							due = ceilf((now + REACT_S) / beat) * beat + late + (beat * 0.5 if who == "aims_off" else 0.0)
						"random":
							due = now + anytime
						"masher":
							due = now + 0.05
				continue
			if mouth == Vector3.INF and now >= minf(due, met + 0.6) - 1.0 / Engine.physics_ticks_per_second:
				var ball: Vector3 = _game.player.ball_position()
				way = Vector3.BACK.rotated(Vector3.UP, deg_to_rad(side))
				mouth = ball + way * far
				_game.camera.snap(Vector3.BACK.rotated(Vector3.UP, anywhere) if who == "random" else way.rotated(Vector3.UP, strays))
			if now >= due:
				_source.press = {"fire_pressed": true}
				due = INF
			if threw[0] > flown:
				var alive: bool = is_instance_valid(first) and not first.is_dead()
				if not alive and (wreck.is_empty() or not wreck.has("whole")):
					break
				var at: Vector3 = first.global_position if alive else wreck["at"]
				if was != Vector3.INF and (was - mouth).dot(way) < 0.0 and (at - mouth).dot(way) >= 0.0:
					var beside := absf((at - mouth).dot(way.cross(Vector3.UP)))
					state = "through" if beside <= _mouth * 0.5 else "beside by %.1f m" % beside
					break
				was = at
			if now > met + 2.6:
				break
		through += int(state == "through")
		fell_short += int(state == "short")
		print("PLAY %d %s, mouth %.0f m off, %.0f degrees aside" % [n, state, far, side])
	_game.events.machine_thrown.disconnect(note)
	print("PROOF %s into a mouth %.0f m wide: %d of %d through, %d never got that far, %d thrown" % [who, _mouth, through, _trials, fell_short, threw[0]])
	_t.check(who + " played", _trials > 0)


func _plays(who: String) -> void:
	var luck := RandomNumberGenerator.new()
	var sum := {"thrown": 0, "beat": 0, "hit": 0, "bodies": 0, "wrecked": 0, "hurt": 0.0, "slowed": 0, "rode": 0, "nobody": 0}
	var last := [false, false]
	var note := func(_e: Node3D, _f: Vector3, _w: Vector3, on_beat: bool) -> void:
		last[0] = true
		last[1] = on_beat
	_game.events.machine_thrown.connect(note)
	# The gun fires with the same press: only what a machine did to another counts.
	var struck := {}
	var pinned := func(victim: Node3D, _damage: float) -> void:
		struck[victim] = victim.hp
	_game.events.enemy_pinned.connect(pinned)
	for n in _trials:
		luck.seed = 100 + n
		last[0] = false
		last[1] = false
		_game.player.reset_to(_spot("open"))
		_clear_away()
		var spot := _spot("open")
		var first := _still(spot + Vector3(0.0, 0.0, 9.0))
		var field: Array[Node3D] = []
		while field.size() < 20:
			var at := Vector3(luck.randf_range(-22.0, 22.0), 0.0, luck.randf_range(13.0, 45.0))
			if absf(at.x) > 3.5 and field.all(func(e: Node3D) -> bool: return (e.global_position - spot - at).slide(Vector3.UP).length() > 4.5):
				field.append(_still(spot + at))
		var picks := luck.randf()
		var strays := luck.randfn(0.0, deg_to_rad(HAND_DEG))
		var late := luck.randfn(0.0, HAND_S)
		var anywhere := luck.randf_range(-PI / 2.0, PI / 2.0)
		var anytime := luck.randf_range(0.02, 1.2)
		await physics_frame
		await physics_frame
		_game.camera.snap(Vector3.BACK)
		_game.player.reset_to(spot, Vector3(0.0, 0.0, _mps))
		struck.clear()
		var met := -1.0
		var due := INF
		var target: Node3D = null
		var dist := 0.0
		var health := {}
		var least := INF
		for i in 180:
			await physics_frame
			var now := _clock()
			if met < 0.0:
				if not is_instance_valid(first) or first.is_dead() or first.hp < first.max_hp:
					met = now
					if is_instance_valid(first):
						first.set_physics_process(true)
					var beat := 60.0 / _tempo
					match who:
						"aims_beat", "aims_off":
							due = ceilf((now + REACT_S) / beat) * beat + late + (beat * 0.5 if who == "aims_off" else 0.0)
						"random":
							due = now + anytime
						"masher":
							due = now + 0.05
				continue
			least = minf(least, _game.player.state.velocity.slide(Vector3.UP).length())
			if target == null and now >= minf(due, met + 0.6) - 1.0 / Engine.physics_ticks_per_second:
				var ball: Vector3 = _game.player.ball_position()
				var near := field.filter(func(e: Variant) -> bool:
					if not is_instance_valid(e) or e.is_dead():
						return false
					var to: Vector3 = (e.global_position - ball).slide(Vector3.UP)
					return to.length() >= 8.0 and to.length() <= 14.0 and to.angle_to(Vector3.BACK) < deg_to_rad(70.0))
				if near.is_empty():
					print("NOBODY near %s" % (ball - spot))
					sum["nobody"] += 1
					break
				target = near[int(picks * near.size())]
				# What the ram itself did to the field is no throw.
				struck.clear()
				dist = (target.global_position - ball).slide(Vector3.UP).length()
				for e in field:
					if is_instance_valid(e):
						health[e] = e.hp if not e.is_dead() else 0.0
				var way := (target.global_position - ball).slide(Vector3.UP).normalized().rotated(Vector3.UP, strays)
				_game.camera.snap(Vector3.BACK.rotated(Vector3.UP, anywhere) if who == "random" else way)
			if now >= due:
				_source.press = {"fire_pressed": true}
				due = now + 0.12 if who == "masher" else INF
			if now > met + 1.9:
				break
		if target == null:
			continue
		print("PLAY %d hit %s late %.0f ms at %.1f m, bodies %d" % [n, struck.has(target), late * 1000.0, dist, struck.size()])
		sum["thrown"] += int(last[0])
		sum["beat"] += int(last[1])
		sum["slowed"] += int(least < _mps * 0.9)
		var gone := func(e: Variant) -> bool: return not is_instance_valid(e) or e.is_dead()
		sum["hit"] += int(struck.has(target))
		for e: Variant in field:
			if not struck.has(e):
				continue
			var left: float = 0.0 if gone.call(e) else e.hp
			sum["bodies"] += 1
			sum["wrecked"] += int(left <= 0.0)
			sum["hurt"] += float(struck[e]) - left
		sum["rode"] += 1
	_game.events.machine_thrown.disconnect(note)
	_game.events.enemy_pinned.disconnect(pinned)
	var n := maxf(1.0, sum["rode"])
	print("PROOF %s: %d plays, thrown %d, on beat %d, its machine hit %.0f %%, machines hit %.2f, wrecked %.2f, damage %.0f, ball slowed %d, nobody near %d" % [who, sum["rode"], sum["thrown"], sum["beat"],
		100.0 * sum["hit"] / n, sum["bodies"] / n, sum["wrecked"] / n, sum["hurt"] / n, sum["slowed"], sum["nobody"]])
	_t.check(who + " played", sum["rode"] > 0)
