# smoke: solo timeout=300s fixed-fps=120
extends SceneTree
# guards: src/presentation/machine_body.gd daze _physics_process
# guards: src/combat/combat.gd warden_fell

# When a Warden falls his fight is over. The guard he brought goes dark, drops and is gone within a second, without
# pay. The crews of the park live on, but what they had begun is called off, and for eight seconds they have their lamps
# out. They go on moving, and a hit on them counts. Nothing pulls, hits, marks the ground or warns meanwhile. Afterwards they fight again. A pack that
# presses a ball at rest beside the fallen Warden stops too.
# PLANT --plant-hold-off -> [120 Hz, a pack round a ball at rest: nothing marks the ground for eight seconds]
# PLANT --plant-guard-stays -> [120 Hz, his lure runs: a second later only a crew of the park still stands]
# Evidence limit: the Warden is a second one, set up beside the ball and killed by its own last breath, not by a ram.

const Game := preload("res://src/game.gd")
const Warden := preload("res://src/combat/warden.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const KnockWatch := preload("res://tests/support/knock_watch.gd")
const LevelGround := preload("res://tests/support/level_ground.gd")
const T := preload("res://tests/support/t.gd")

const PACK := ["chaser", "chaser", "chaser", "lobber", "line_cutter", "hooker"]
const PACK_M := 9.0
const MOVES_M := 1.0
# More than this in one tick, beyond a bump, is a knock.
const KNOCK_MPS := 3.0
const IN_RING_M := 5.0
const STRAYS_M := 3.0
# The spawn itself is level this far round.
const LEVEL_M := 8
const BESIDE := Vector3(12.0, 0.0, 0.0)

const LAMP := "lamp_swarm"
const AWAY := Vector3(26.0, 0.0, 0.0)
const NEAR_M := 6.0
const BEGINS_S := 30.0
const PEACE_S := 8.0

var t := T.new("warden_guard_goes_test")
var _game
var _combat
var _level := Vector3.ZERO
var _ball := Vector3.ZERO
var _warnings := {}


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var rate := Engine.physics_ticks_per_second
	# Without a picture a machine's body stands still, and its lamp with it, unless it is asked to move.
	EnemyClips.headless = true
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	# Nobody comes on their own: whoever is there was put there.
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _pass(0.5)
	_game.run.set_max_hp(100000.0)
	_combat = _game.ctx.spawner
	_ball = LevelGround.near_spawn(_game.ctx.terrain, 1, LEVEL_M)
	_game.player.reset_to(_ball, Vector3.ZERO)
	await _pass(1.0)
	_level = _game.player.ball_position()
	var audio = _game.presentation.audio
	audio.bake_now()
	audio.allow_spatial_without_live_output = true
	for kind in EventKinds.THREAT_ROWS:
		_warnings[EventKinds.THREAT_ROWS[kind]["sound"]] = true
	for kind in WindupRows.ROWS:
		_warnings[WindupRows.ROWS[kind]["sound"]] = true
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		await _falls("%d Hz, his lure runs" % hz, "bloom", true)
		await _falls("%d Hz, his flash is marked" % hz, "flash_beam", true)
		await _falls("%d Hz, his guard is idle" % hz, "", true)
		await _falls("%d Hz, no guard, a crew's lure runs" % hz, "bloom", false)
		await _pressed("%d Hz, a pack round a ball at rest" % hz)
	Engine.physics_ticks_per_second = rate
	_game.free()
	EnemyClips.headless = false
	quit(t.verdict())


# `attack` is what the lamps are doing when he falls, `his` whether they are his guard or a crew of the park.
func _falls(label: String, attack: String, his: bool) -> void:
	_game.run.set_max_hp(100000.0)
	for foe in get_nodes_in_group("enemy"):
		if foe.kind != "warden":
			foe.withdraw()
	_ball = _level
	_game.player.reset_to(_ball, Vector3.ZERO)
	await _pass(0.2)
	var warden := _stand(AWAY)
	var lamps := _lamps(warden, his)
	if attack != "":
		lamps.next_attack = attack
		if attack == "bloom" and await _until(BEGINS_S, func() -> bool: return lamps.telegraph() != null):
			# The lamps keep their distance, so the ball comes to rest inside the ring they have marked.
			var off: Vector3 = (_level - lamps.global_position).slide(Vector3.UP).limit_length(IN_RING_M)
			_ball = _game.ctx.terrain.drop_point(lamps.global_position.x + off.x, lamps.global_position.z + off.z, 1.05)
			_game.player.reset_to(_ball, Vector3.ZERO)
		var began: bool = await _until(BEGINS_S, func() -> bool:
			return is_instance_valid(lamps) and (lamps.lured_ticks > 0 if attack == "bloom" else lamps.telegraph() != null))
		if not t.check(label + ": it has begun", began, _state(lamps)):
			return
	var mark = lamps.telegraph()
	var blows := []
	lamps.hit_player.connect(func(_amount: float, _shove: Vector3) -> void: blows.append(1))
	var kills := []
	lamps.died.connect(func(_at: Vector3, _scrap: int) -> void: kills.append(1))
	_game.player.reset_to(_ball, Vector3.ZERO)
	_fell(warden)
	await _pass(0.3)
	t.check(label + ": the mark is gone", not is_instance_valid(mark))
	t.eq(label + ": its warning is quiet", _heard(), [])
	t.check(label + ": the lamps are still in the picture, and out", is_instance_valid(lamps) and lamps.is_visible_in_tree() and lamps.machine.dark(),
		"" if not is_instance_valid(lamps) else "seen %s, dark %s, its body moves %s" % [lamps.is_visible_in_tree(), lamps.machine.dark(), lamps.machine.is_physics_processing()])
	await _pass(0.7)
	t.eq(label + ": a second later only a crew of the park still stands", is_instance_valid(lamps), not his)
	await _peace(label, PEACE_S - 1.2)
	t.eq(label + ": it neither pulls nor strikes", blows.size(), 0)
	t.eq(label + ": nobody is paid for it", kills.size(), 0)
	if not his:
		t.check(label + ": then the crew fights again, lamps lit", await _until(BEGINS_S, func() -> bool:
			return lamps.telegraph() != null and not lamps.machine.dark()))


# The crews round a ball that lies still beside him, some of them warning, when he falls.
func _pressed(label: String) -> void:
	_game.run.set_max_hp(100000.0)
	for foe in get_nodes_in_group("enemy"):
		if foe.kind != "warden":
			foe.withdraw()
	_ball = _level
	_game.player.reset_to(_ball, Vector3.ZERO)
	await _pass(0.2)
	var warden := _stand(BESIDE)
	for i in PACK.size():
		var at := _ball + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / PACK.size()) * PACK_M
		_combat.spawn_enemy(PACK[i], _game.ctx.terrain.drop_point(at.x, at.z, 1.4))
	if not t.check(label + ": it presses the ball", await _until(BEGINS_S, func() -> bool: return _marks() > 0 and not _heard().is_empty())):
		return
	_game.player.reset_to(_ball, Vector3.ZERO)
	_fell(warden)
	await _pass(0.3)
	t.eq(label + ": every warning is quiet", _heard(), [])
	var crew := get_nodes_in_group("enemy").filter(func(foe: Node) -> bool: return foe.kind == "chaser")
	var stood := crew.map(func(foe: Node3D) -> Vector3: return foe.global_position)
	await _peace(label, 4.0)
	var gone := range(crew.size()).map(func(i: int) -> float:
		return (crew[i].global_position - stood[i]).slide(Vector3.UP).length() if is_instance_valid(crew[i]) else 0.0)
	t.check(label + ": the crew near the ball still moves", gone.max() > MOVES_M, str(gone))
	if not is_instance_valid(crew[0]):
		t.check(label + ": the crew is still there to be hit", false)
		return
	var struck = crew[0]
	var had: float = struck.hp
	_combat.strike(struck, "ram", 20.0)
	t.check(label + ": a hit on one of them counts", not is_instance_valid(struck) or struck.is_dead() or struck.hp < had)
	await _peace(label + ", later", PEACE_S - 4.5)
	t.check(label + ": then it presses again", await _until(BEGINS_S, func() -> bool: return _marks() > 0))


func _fell(warden: Node3D) -> void:
	if T.plant_active("--plant-guard-stays"):
		warden.guard = null
	if T.plant_active("--plant-hold-off"):
		warden.fleet = null
	warden.give_out()


func _peace(label: String, seconds: float) -> void:
	var marks := 0
	var signs := 0
	var said := []
	var far := 0.0
	var hurts := []
	var hurt := func(_amount: float, source: String) -> void: hurts.append(source)
	_game.events.player_hit.connect(hurt)
	var knocks := KnockWatch.new(_game.player)
	for i in _ticks(seconds):
		await physics_frame
		marks = maxi(marks, _marks())
		signs = maxi(signs, _game.presentation.windups_shown())
		for sound in _heard():
			if sound not in said:
				said.append(sound)
		var off: Vector3 = _game.player.ball_position() - _ball
		far = maxf(far, Vector2(off.x, off.z).length())
		knocks.step(_game.player, get_nodes_in_group("enemy"))
	t.eq(label + ": nothing marks the ground for eight seconds", marks, 0)
	t.eq(label + ": no sign of a warning is up", signs, 0)
	t.eq(label + ": no warning is heard", said, [])
	_game.events.player_hit.disconnect(hurt)
	t.check(label + ": nothing knocks the ball", knocks.worst < KNOCK_MPS, "%.1f m/s in one tick, %s, %.2f m off" % [knocks.worst, knocks.by, far])
	t.eq(label + ": the pilot loses nothing", hurts, [])


func _state(lamps) -> String:
	if not is_instance_valid(lamps):
		return "the lamps are gone"
	return "%s, %d blooms, %.1f m off" % [lamps.state_name(), lamps.blooms, lamps.global_position.distance_to(_game.player.ball_position())]


# The warnings that sound now, by name.
func _heard() -> Array:
	return _game.presentation.audio.spatial_slots().filter(func(slot: Dictionary) -> bool:
		return slot["playing"] and slot["player"].playing and _warnings.has(slot["sound"])).map(func(slot: Dictionary) -> String: return slot["sound"])


func _stand(off: Vector3) -> Node3D:
	var warden := Warden.new()
	_game.ctx.root.add_child(warden)
	warden.global_position = _game.ctx.terrain.drop_point(_ball.x + off.x, _ball.z + off.z, 6.0)
	var spec: Dictionary = _combat.fleet.dress("warden", {"family": "reactor", "stage": 1, "plating": 90.0, "hp": 650.0, "reach": 12.0})
	spec.merge({"family": "reactor", "mounting": "", "variant": ""}, true)
	warden.setup(_game.player, _game.ctx.terrain, _game.ctx.root, Callable(_game.flow, "in_play"), 1.0, spec)
	return warden


func _lamps(warden: Node3D, his: bool) -> Node3D:
	var at: Vector3 = _game.ctx.terrain.drop_point(_ball.x + NEAR_M, _ball.z, 1.4)
	if not his:
		return _combat.spawn_enemy(LAMP, at)
	warden.guard = _combat.fleet.spawn_guard(warden.global_position, at, LAMP)
	return warden.guard.alive()[0]


func _marks() -> int:
	return get_nodes_in_group("enemy").filter(func(foe: Node) -> bool: return foe.kind != "warden" and foe.telegraph() != null).size() \
		+ get_nodes_in_group("enemy_shot").size()


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)


func _pass(seconds: float) -> void:
	for i in _ticks(seconds):
		await physics_frame


# The ball stays by the machines it waits for, whatever pulls at it.
func _until(seconds: float, met: Callable) -> bool:
	for i in _ticks(seconds):
		if _game.player.ball_position().distance_to(_ball) > STRAYS_M:
			_game.player.reset_to(_ball, Vector3.ZERO)
		await physics_frame
		if met.call():
			return true
	return false
