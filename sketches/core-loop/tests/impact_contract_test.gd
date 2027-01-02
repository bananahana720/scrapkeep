extends SceneTree

# One blow is one event in every channel. Through the real game, at 60, 90 and 120 physics ticks a second:
# the struck machine stands still for as long as ContactHold says, and the hit-stop slider shortens that in a straight
# line down to nothing; the lens is kicked once for one blow, whoever sends it; a gun's recoil follows the shake slider
# in a straight line; every gun keeps its own weight on the two motors of the pad; one switch calms every channel.
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument", "untyped_declaration", "inferred_declaration")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const CountingCamera := preload("res://tools/support/counting_camera.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const ContactHold := preload("res://src/core/contact_hold.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Registry := preload("res://src/core/weapon_feel_registry.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")

const RATES: Array[int] = [60, 90, 120]
const LEVELS: Array[float] = [0.0, 0.25, 0.5, 1.0]
const STURDY_HP := 100000.0

var t := T.new("impact_contract_test")
var _game: Game
var _juice: Node
var _lens: CountingCamera
var _nth := 0


func _initialize() -> void:
	SimClock.ticks = true
	_hold_rule()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	await process_frame
	await process_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(20)
	_juice = _game.presentation.juice
	_lens = CountingCamera.put_on(_game.camera)
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await _ticks(5)
		await _holds(hz)
	Engine.physics_ticks_per_second = 90
	await _ticks(5)
	_pictures()
	await _gun_recoil()
	await _gun_rumble()
	_one_switch()
	_juice.set_comfort("hitstop", 1.0)
	MotionPrefs.reduced_motion = false
	Registry.reset_for_tests()
	ContactHold.reset_for_tests()
	SimClock.reset_for_tests()
	_game.queue_free()
	await process_frame
	quit(t.verdict())


func _hold_rule() -> void:
	for asked: float in [0.01, 0.035, 0.05, 0.06]:
		var whole := ContactHold.seconds(asked, asked)
		t.check("a whole %d ms stop holds a machine 54 to 80 ms" % roundi(asked * 1000.0), whole >= 0.054 and whole <= 0.08, "%.4f s" % whole)
		for level in LEVELS:
			t.near("its hold at %d%% is that share of it" % roundi(level * 100.0), ContactHold.seconds(asked, asked * level), whole * level, 0.00001)


# What is drawn waits by the same slider as the body, for both makes of machine.
func _pictures() -> void:
	var clips := EnemyClips.new()
	var body := MachineBody.new()
	var enemy: Node3D = _game.combat.spawn_enemy("chaser", _game.player.ball_position() + Vector3(12.0, 1.0, 6.0))
	enemy.add_child(clips)
	body.enemy = enemy
	for level in LEVELS:
		_juice.set_comfort("hitstop", level)
		clips.hold_contact(0.08)
		body.hold_contact(0.08)
		t.near("hit-stop %d%%: an old machine's picture waits that share" % roundi(level * 100.0), clips.contact_held_s(), 0.08 * level, 0.0001)
		t.near("hit-stop %d%%: a new machine's picture waits that share" % roundi(level * 100.0), body.contact_held_s(), 0.08 * level, 0.0001)
	# The last second of a wreck waits by the same slider.
	EnemyClips.headless = true
	var waits: Array[float] = []
	for level: float in [1.0, 0.5, 0.0]:
		_juice.set_comfort("hitstop", level)
		var last := EnemyClips.last_second(enemy)
		if last != null:
			last.die(Vector3.FORWARD)
			waits.append(last.contact_held_s())
			last.free()
	EnemyClips.reset_for_tests()
	t.check("a wreck's picture waits by the slider as well", waits.size() == 3 and waits[0] > 0.01
		and absf(waits[1] - waits[0] * 0.5) < 0.0001 and waits[2] == 0.0, str(waits))
	body.free()
	enemy.queue_free()


# One ram on one machine: how long its body is held, and how often the lens is kicked for it.
func _holds(hz: int) -> void:
	var whole := 0
	for level: float in [1.0, 0.5, 0.25, 0.0]:
		_juice.set_comfort("hitstop", level)
		_juice.reset_stops()
		_juice.hit_stop_log.clear()
		_nth += 1
		var enemy: Node3D = _game.combat.spawn_enemy("chaser", _game.player.ball_position() + Vector3(12.0 + _nth % 3, 1.0, 6.0))
		enemy.hp = STURDY_HP
		await _ticks(3)
		_lens.sent.clear()
		_game.combat.strike(enemy, "ram", 20.0)
		_juice.flush()
		t.eq("%d Hz, hit-stop %d%%: one ram is one kick of the lens" % [hz, roundi(level * 100.0)], _lens.sent.size(), 1)
		var held := 0
		while _game.machines_held() > 0 and held < hz:
			held += 1
			await physics_frame
		if level == 1.0:
			whole = held
			t.check("%d Hz: at full the machine stands 54 to 80 ms" % hz, held >= floori(0.054 * hz) and held <= ceili(0.08 * hz) + 1, "%d ticks" % held)
		else:
			t.check("%d Hz: at %d%% it stands that share of it" % [hz, roundi(level * 100.0)], absf(held - whole * level) <= 1.0, "%d of %d ticks" % [held, whole])
			if level == 0.0:
				t.eq("%d Hz: at 0%% it never stands" % hz, held, 0)
		enemy.queue_free()
		await _ticks(2)


# One shot with everything of the last one settled.
func _shot(weapon: String, level: float) -> float:
	await _ticks(90)
	_juice.set_comfort("shake", level)
	var from: Vector3 = _game.player.shown_position()
	_game.ctx.events.shot_fired.emit(weapon, from, from + Vector3.FORWARD * 10.0)
	return _lens.weapon_kick_offset().length()


func _gun_recoil() -> void:
	var _mode := Registry.set_mode(Registry.MODE_NEW)
	var whole := await _shot("cannon_lane", 1.0)
	t.check("the new cannon moves the lens", whole > 0.001, "%.4f m" % whole)
	for level in LEVELS:
		t.near("shake %d%%: the gun's recoil is that share" % roundi(level * 100.0), await _shot("cannon_lane", level), whole * level, whole * 0.01)
	_juice.set_comfort("shake", 1.0)


func _gun_rumble() -> void:
	_juice.set_comfort("rumble", 1.0)
	for weapon: String in Registry.PROFILE_PATHS:
		var profile: Resource = Registry.profile_for(weapon)
		_juice.rumble_log.clear()
		await _shot(weapon, 1.0)
		var ticks: Array = _juice.rumble_log.filter(func(row: Array) -> bool: return row[0] == "shot_fired" and row[4])
		if not t.check("%s: the pad ticks" % weapon, ticks.size() == 1, str(_juice.rumble_log)):
			continue
		var felt: Array = ticks[0]
		t.near("%s: the light and the heavy motor keep the gun's own balance" % weapon, felt[2] / felt[1], profile.rumble_strong / profile.rumble_weak, 0.001)
	var _mode := Registry.set_mode(Registry.MODE_OLD)


func _one_switch() -> void:
	var fx: Node = _game.presentation.player_fx
	for on: bool in [true, false]:
		_juice.set_reduced_motion(on)
		t.check("calm motion %s: the lens and the ball's effects agree" % ("on" if on else "off"),
			_lens.reduced_motion == on and fx.reduced_motion == on and MotionPrefs.reduced_motion == on)
