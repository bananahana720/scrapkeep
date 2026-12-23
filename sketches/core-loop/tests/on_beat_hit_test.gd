extends SceneTree

# Hitting on the beat pays in sound and look only (Andrew, Q10 "Sound only", 17 Oct 22:12Z):
# through the real game, an on-beat hit fires the on-beat clap cue and, for the ball's own blows, two rings on the thing hit, deals
# exactly what the same hit deals off the beat, and its own hit sound still plays on the
# frame of the hit (inside the 5 ms contract), ahead of the stab. The beat clock is stood in
# for by audio.beat_offset_hook, so this pins the decision, not the band's timing.
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Density := preload("res://src/presentation/density.gd")
const Palette := preload("res://src/core/palette.gd")

const STURDY_HP := 100000.0
# 5 ms at the band's rate: the hit sound's budget from the hit.
const HIT_BUDGET := int(0.005 * Harmony.RATE)

var t := T.new("on_beat_hit_test")
var _game
var _offset := 0.0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= _game.get_process_delta_time()


# Past the gap between two bursts. A frame's time is counted here before the effects add it to their own clock, so
# one more frame has to pass, or a single slow one leaves the effects short of the gap.
func _next_beat() -> void:
	await _wait(PlayerFx.BEAT_GAP_S + 0.05)
	await process_frame


func _run() -> void:
	await _frames(2)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(5)
	Density.live().reset()
	var audio = _game.presentation.audio
	var fx = _game.presentation.player_fx
	audio.bake_now()
	audio.beat_offset_hook = func() -> float: return _offset

	t.check("the window is narrow: 80 ms either side", Audio.ONBEAT_WINDOW_S <= 0.08)
	_offset = 0.3
	var off := await _hit(audio, fx)
	_offset = -0.05
	var on := await _hit(audio, fx)

	t.near("an on-beat hit deals what the same hit deals off the beat", on["dealt"], off["dealt"])
	t.check("the hit dealt damage at all", off["dealt"] > 0.0, str(off["dealt"]))
	t.check("off the beat: no stab, no burst", not off["stab"] and off["beat"] == 0 and off["burst"] == 0)
	t.check("on the beat: the clap cue fires", on["stab"])
	t.check("on the beat: the thing hit bursts", on["beat"] == 1 and on["burst"] == 1, str(on))
	for row in [off, on]:
		t.check("the hit sound plays on the hit's frame, within 5 ms", row["hit_delay"] >= 0 and row["hit_delay"] <= HIT_BUDGET,
			"%d samples" % row["hit_delay"])
	t.check("the hit sound plays before the stab", on["hit_index"] >= 0 and on["hit_index"] < on["stab_index"])

	t.eq("a second hit on the same beat adds no second stab", on["stabs"], 1)

	# Every hit on the beat bursts, but never more than three times a second.
	await _next_beat()
	var struck := _target()
	var bursts: int = fx.spawned.get("beat_burst", 0)
	for i in 5:
		fx.on_beat_hit(struck, "ram")
	await _frames(1)
	t.eq("five at once are one burst", fx.spawned.get("beat_burst", 0) - bursts, 1)
	await _next_beat()
	fx.on_beat_hit(struck, "ram")
	await _frames(1)
	t.eq("the next one a third of a second later bursts again", fx.spawned.get("beat_burst", 0) - bursts, 2)
	await _next_beat()
	fx.on_beat_hit(struck, "turret")
	await _frames(1)
	t.eq("a gun round on the beat draws no burst over its machine", fx.spawned.get("beat_burst", 0) - bursts, 2)

	await _who_gets_two_rings(audio, fx)
	t.check("and that is three a second at most", 1.0 / PlayerFx.BEAT_GAP_S <= 3.0)
	struck.queue_free()
	await _next_beat()

	# A foe freed on the tick of its on-beat hit: the deferred burst still runs and finds no one,
	# where a typed parameter had Godot refuse the call with an ERROR line.
	audio._onbeat_at = -(1 << 40)
	var beats_before: int = fx.spawned.get("on_beat", 0)
	bursts = fx.spawned.get("beat_burst", 0)
	var gone := _target()
	_game.combat.strike(gone, "ram", 20.0)
	gone.free()
	await _frames(1)
	t.eq("a foe freed on the hit's tick: the beat fact still arrives", fx.spawned.get("on_beat", 0) - beats_before, 1)
	t.eq("a foe freed on the hit's tick: nothing bursts", fx.spawned.get("beat_burst", 0) - bursts, 0)

	# No music, no window: the beat never pays.
	audio.beat_offset_hook = Callable()
	t.check("with no band playing there is no beat", audio.beat_offset_s() == INF or audio.engine.mode == audio.MusicEngine.PLAY)
	quit(t.verdict())


# Two rings mean the ball's own blow landed on the beat, or a pin streak. One row per caller.
func _who_gets_two_rings(audio, fx) -> void:
	var vfx = _game.presentation.vfx
	for row in [["ram", true], ["stomp", true], ["slam", true], ["sticky", false], ["cannon", false], ["turret", false]]:
		await _next_beat()
		vfx.hit_ring.clear()
		var enemy := _target()
		var counted: int = fx.spawned.get("beat_burst", 0)
		fx.on_beat_hit(enemy, row[0])
		await _wait(0.12)
		var doubled: bool = vfx.hit_ring.runner_m() > 0.0
		t.check("%s on the beat: %s" % [row[0], "two rings" if row[1] else "no extra picture"],
			doubled == row[1] and fx.spawned.get("beat_burst", 0) - counted == int(row[1]), "rings %s" % doubled)
		enemy.queue_free()

	await _next_beat()
	vfx.hit_ring.clear()
	var pinned: Array = [_target(), _target(), _target()]
	# Held still: a falling machine moves on between the ring's last frame and the read below.
	for enemy: Node3D in pinned:
		enemy.set_physics_process(false)
	for i in 3:
		_game.ctx.events.enemy_pinned.emit(pinned[i], 1.0)
		if i == 1:
			await _wait(0.12)
			t.check("two pins are no streak yet", is_zero_approx(vfx.hit_ring.runner_m()))
	await _wait(0.12)
	t.check("the third machine of a pin streak: two rings in brass, round it", vfx.hit_ring.runner_m() > 0.0
		and vfx.hit_ring.colour().is_equal_approx(Color(Palette.BRASS, 1.0))
		and vfx.hit_ring.centre().is_equal_approx(pinned[2].global_position),
		"%s, a %.2f m runner, %.3f m off its machine" % [vfx.hit_ring.colour(), vfx.hit_ring.runner_m(),
			vfx.hit_ring.centre().distance_to(pinned[2].global_position)])
	for enemy in pinned:
		enemy.queue_free()

	await _next_beat()
	vfx.hit_ring.clear()
	var doomed := _target(1.0)
	_game.combat.strike(doomed, "ram", 500.0)
	fx.on_beat_hit(doomed, "ram")
	await _wait(0.12)
	t.check("a kill on the beat shows its stamp and no rings", is_zero_approx(vfx.hit_ring.runner_m()))
	# The stamp takes the dead machine's spot either way; the next hit shows whether the kill counted.
	var next := _target()
	_game.combat.strike(next, "ram", 20.0)
	fx.on_beat_hit(next, "ram")
	await _wait(0.12)
	t.check("and leaves the next hit on the beat its two rings", vfx.hit_ring.runner_m() > 0.0)
	next.queue_free()

	await _next_beat()
	vfx.hit_ring.clear()
	var stomped: Array = [_target(), _target()]
	# A ball that has rolled long runs hot, and its blow's ring takes the heat's amber. Off the beat: the beat's two
	# rings are cream themselves.
	_offset = 0.3
	vfx.heat = 1.0
	for enemy: Node3D in stomped:
		_game.combat.strike(enemy, "stomp", 20.0)
	vfx.heat = 0.0
	_offset = -0.05
	await _frames(1)
	var cream := Color(Palette.LEDGER_CREAM, 1.0)
	t.check("after a stomp the second machine's thin ring is cream, not the stomp's colour",
		vfx.hit_ring.beside_colour(stomped[1]).is_equal_approx(cream) and not vfx.hit_ring.colour().is_equal_approx(cream),
		"%s beside %s" % [vfx.hit_ring.beside_colour(stomped[1]), vfx.hit_ring.colour()])
	for enemy: Node3D in stomped:
		enemy.queue_free()

	# Ten rammed in one frame in a horde, then ten more every tenth of a second.
	await _next_beat()
	_game.ctx.root.set_meta("horde_active", true)
	var crowd: Array = []
	for i in 10:
		crowd.append(_target())
	var counted: int = fx.spawned.get("beat_burst", 0)
	for enemy in crowd:
		_game.combat.strike(enemy, "ram", 20.0)
		fx.on_beat_hit(enemy, "ram")
	await _frames(1)
	t.eq("ten machines rammed at once in a horde are one mark", fx.spawned.get("beat_burst", 0) - counted, 1)
	var spent := 0.0
	while spent < 0.9:
		for enemy in crowd:
			fx.on_beat_hit(enemy, "ram")
		await process_frame
		spent += _game.get_process_delta_time()
	t.check("and never more than three marks in a second", fx.spawned.get("beat_burst", 0) - counted <= 3,
		"%d" % (fx.spawned.get("beat_burst", 0) - counted))
	_game.ctx.root.set_meta("horde_active", false)
	for enemy in crowd:
		enemy.queue_free()


# One ram on a fresh sturdy chaser: what it dealt and what the sound and the picture did. A second chaser is
# rammed in the same tick: the band's clock runs on between two frames, so a later hit may be on the next beat.
func _hit(audio, fx) -> Dictionary:
	audio._last_start.clear()
	audio._onbeat_at = -(1 << 40)
	audio.cue_log.clear()
	var beats_before: int = fx.spawned.get("on_beat", 0)
	var bursts_before: int = fx.spawned.get("beat_burst", 0)
	var enemy := _target()
	var hp: float = enemy.hp
	var at: int = audio.engine.clock
	_game.combat.strike(enemy, "ram", 20.0)
	var dealt: float = hp - enemy.hp
	var second := _target()
	_game.combat.strike(second, "ram", 20.0)
	await _frames(1)
	var row := {"dealt": dealt, "stab": _stabs(audio) > 0, "stabs": _stabs(audio), "beat": fx.spawned.get("on_beat", 0) - beats_before,
		"burst": fx.spawned.get("beat_burst", 0) - bursts_before, "hit_delay": -1, "hit_index": -1, "stab_index": -1}
	for i in audio.cue_log.size():
		var cue: Array = audio.cue_log[i]
		if cue[0] == "enemy_struck" and cue[2] == "now" and row["hit_index"] < 0:
			row["hit_index"] = i
			row["hit_delay"] = int(cue[3]) - at
		if cue[0] == "hit_on_beat" and row["stab_index"] < 0:
			row["stab_index"] = i
	second.queue_free()
	enemy.queue_free()
	await _frames(1)
	return row


func _stabs(audio) -> int:
	var n := 0
	for cue in audio.cue_log:
		if cue[0] == "hit_on_beat":
			n += 1
	return n


func _target(hp := STURDY_HP) -> Node3D:
	var ball: Vector3 = _game.player.shown_position()
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", ball + Vector3(4, 0, 0))
	enemy._set_health(hp)
	return enemy
