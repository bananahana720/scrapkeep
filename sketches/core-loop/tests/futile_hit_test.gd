extends SceneTree
# guards: src/presentation/audio.gd _is_futile _on_deflected _on_struck
# guards: src/presentation/machine_fx.gd _on_struck
# guards: src/presentation/dull_hit.gd _on_deflected setup

# A hit that changes nothing at all: no spray, no stop, no shake, but a pale puff and a scuff where it struck, and for
# a heavy blow a bump of at most a seventh. It is heard as one dull sound and never pays as a hit on the beat. The same blow on the
# same machine, when it counts, is answered as ever.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")

var _t := T.new("futile_hit_test")
var _game
var _stops := 0
var _deflected := 0
var _beats := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): _stops += 1
	_game.events.strike_deflected.connect(func(_e, _k, _p, _pl): _deflected += 1)
	_game.presentation.audio.sound_ready = true
	# Every blow lands exactly on the beat.
	_game.presentation.audio.beat_offset_hook = func() -> float: return 0.0
	_game.presentation.audio.hit_on_beat.connect(func(_e, _k): _beats += 1)
	for i in 3:
		await physics_frame
	var boss = _spawn("miniboss")
	var good := {}
	for kind in ["slam", "ram", "cannon"]:
		boss.hp = boss.max_hp
		good[kind] = await _answers(boss, kind)
		_t.check("%s that counts: takes health and is no deflection" % kind, boss.hp < boss.max_hp and good[kind].deflected == 0)
		_t.check("%s that counts: the picture stops, and a heavy blow sprays" % kind, good[kind].loud.has("stop")
			and good[kind].loud.has("spray") == (kind != "cannon"), str(good[kind].loud))
		_t.check("%s that counts: sounds like a hit, not dull, and pays on the beat" % kind, good[kind].heard.size() > 0
			and "armor_holds" not in good[kind].heard and good[kind].beats == 1, "%s, %d" % [good[kind].heard, good[kind].beats])
	boss.enter_phase(2)
	for kind in ["slam", "ram", "cannon"]:
		var health: float = boss.hp
		var dull := await _answers(boss, kind)
		_t.check("%s while it turns: no health lost, announced as deflected" % kind, boss.hp == health
			and boss.state == Miniboss.State.TURN and dull.deflected == 1, str(dull))
		_t.eq("%s while it turns: no spray, stop or shake" % kind, dull.loud, [])
		_t.check("%s: metal flies only when it counts" % kind, good[kind].scraps > 0 and dull.scraps == 0, str([good[kind].scraps, dull.scraps]))
		_t.check("%s while it turns: a puff and a scuff where it met it" % kind, dull.puffs == 1 and dull.scuffs == 1,
			"%d puffs, %d scuffs" % [dull.puffs, dull.scuffs])
		_t.eq("%s while it turns: one dull sound and no more" % kind, dull.heard, ["armor_holds"])
		_t.eq("%s while it turns: nothing paid on the beat" % kind, dull.beats, 0)
		if kind != "cannon":
			_t.check("%s while it turns: a bump, at most a seventh" % kind, dull.kick > 0.01 and dull.kick <= good[kind].kick / 7.0,
				"%.3f of %.3f" % [dull.kick, good[kind].kick])
		_t.check("%s while it turns: the ball rolls on as it did" % kind, dull.pushed == 0.0, str(dull.pushed))
	boss.queue_free()
	var plated = _spawn("miniboss")
	plated.plating = 1000.0
	var short_of_it := await _answers(plated, "slam")
	_t.check("a blow the plating turns away keeps its clank", short_of_it.deflected == 1 and "clank" in short_of_it.heard
		and "armor_holds" not in short_of_it.heard, str(short_of_it.heard))
	plated.queue_free()
	var brute = _spawn("plated_brute")
	var plates: int = brute.plates
	var peeled := await _answers(brute, "slam")
	_t.check("a blow that takes only a plate still counts", brute.plates == plates - 1 and peeled.loud.has("spray")
		and peeled.deflected == 0, str(peeled))
	quit(_t.verdict())


func _scraps() -> int:
	return _game.presentation.machine_fx.spawned.values().reduce(func(sum, more): return sum + more, 0)


func _spawn(kind: String):
	var ball: Vector3 = _game.player.shown_position()
	var enemy = _game.ctx.spawner.spawn_enemy(kind, ball + Vector3.FORWARD * 6.0)
	enemy.set_physics_process(false)
	# Every blow is strong enough to count.
	enemy.plating = 0.0
	return enemy


# What picture and camera did for one blow.
func _answers(enemy, kind: String) -> Dictionary:
	var juice = _game.presentation.juice
	var vfx = _game.presentation.vfx
	var camera = _game.camera
	for i in 90:
		await physics_frame
	juice.flush()
	juice.reset_stops()
	_stops = 0
	_deflected = 0
	var shake: float = camera.shake_amplitude()
	var spray: int = vfx.spawned.get("impact_spray", 0)
	var marks = _game.presentation.dull_hit.marks
	marks.clear()
	var rest: Vector3 = camera.kick_offset()
	var speed: Vector3 = _game.player.body().linear_velocity
	var scraps := _scraps()
	var audio = _game.presentation.audio
	audio.clear_sound_gap()
	audio.cue_log.clear()
	_beats = 0
	_game.ctx.spawner.strike(enemy, kind, 40.0)
	juice.flush()
	var loud := []
	if vfx.spawned.get("impact_spray", 0) > spray:
		loud.append("spray")
	if _stops > 0:
		loud.append("stop")
	if camera.shake_amplitude() > shake:
		loud.append("shake")
	var heard: Array = audio.cue_log.filter(func(cue): return cue[2] == "now").map(func(cue): return cue[1])
	return {"scraps": _scraps() - scraps, "loud": loud, "heard": heard, "beats": _beats, "puffs": marks.puffs(), "scuffs": marks.scuffs(), "deflected": _deflected,
		"kick": (camera.kick_offset() - rest).length(), "pushed": (_game.player.body().linear_velocity - speed).length()}
