extends SceneTree

# A heavy blow that changes nothing at all: no spray, no stop, no shake, but grey dust where the ball met it and a
# bump of at most a third. The same blow on the same machine, when it counts, is answered as ever.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")

var _t := T.new("futile_hit_test")
var _game
var _stops := 0
var _deflected := 0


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
	boss.enter_phase(2)
	for kind in ["slam", "ram", "cannon"]:
		var health: float = boss.hp
		var dull := await _answers(boss, kind)
		_t.check("%s while it turns: no health lost, announced as deflected" % kind, boss.hp == health
			and boss.state == Miniboss.State.TURN and dull.deflected == 1, str(dull))
		_t.eq("%s while it turns: no spray, stop or shake" % kind, dull.loud, [])
<<<<<<< HEAD
=======
		_t.check("%s: metal flies only when it counts" % kind, good[kind].scraps > 0 and dull.scraps == 0, str([good[kind].scraps, dull.scraps]))
>>>>>>> wip/dam-eleven
		_t.check("%s while it turns: grey dust only where something heavy met it" % kind, (dull.dust > 0) == (kind != "cannon"), str(dull.dust))
		if kind != "cannon":
			_t.check("%s while it turns: a bump, at most a third" % kind, dull.kick > 0.01 and dull.kick <= good[kind].kick / 3.0,
				"%.3f of %.3f" % [dull.kick, good[kind].kick])
		_t.check("%s while it turns: the ball rolls on as it did" % kind, dull.pushed == 0.0, str(dull.pushed))
	boss.queue_free()
	var brute = _spawn("plated_brute")
	var plates: int = brute.plates
	var peeled := await _answers(brute, "slam")
	_t.check("a blow that takes only a plate still counts", brute.plates == plates - 1 and peeled.loud.has("spray")
		and peeled.deflected == 0, str(peeled))
	quit(_t.verdict())


<<<<<<< HEAD
=======
func _scraps() -> int:
	return _game.presentation.machine_fx.spawned.values().reduce(func(sum, more): return sum + more, 0)


>>>>>>> wip/dam-eleven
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
	var dust: int = vfx.spawned.get("burst_dust", 0)
	var rest: Vector3 = camera.kick_offset()
	var speed: Vector3 = _game.player.body().linear_velocity
<<<<<<< HEAD
=======
	var scraps := _scraps()
>>>>>>> wip/dam-eleven
	_game.ctx.spawner.strike(enemy, kind, 40.0)
	juice.flush()
	var loud := []
	if vfx.spawned.get("impact_spray", 0) > spray:
		loud.append("spray")
	if _stops > 0:
		loud.append("stop")
	if camera.shake_amplitude() > shake:
		loud.append("shake")
<<<<<<< HEAD
	return {"loud": loud, "dust": int(vfx.spawned.get("burst_dust", 0)) - dust, "deflected": _deflected,
=======
	return {"scraps": _scraps() - scraps, "loud": loud, "dust": int(vfx.spawned.get("burst_dust", 0)) - dust, "deflected": _deflected,
>>>>>>> wip/dam-eleven
		"kick": (camera.kick_offset() - rest).length(), "pushed": (_game.player.body().linear_velocity - speed).length()}
