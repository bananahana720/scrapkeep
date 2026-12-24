extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const T := preload("res://tests/support/t.gd")

# In a Warden or boss fight a machine counts toward an upgrade only when the player had a hand in its fall: in the last
# four seconds the ball, the line, their own shot, their special or something they set off touched it.
#   hands off  sixty seconds in a woken Warden's fight, a machine felled every two by an automatic shot, a standing
#              device or the weather: scrap as always, no upgrade and no step toward one.
#   by hand    ram, own shot, special, hook, thrown wreck, barrel, set-off machine: every one counts.
#   window     rammed first and finished by an automatic shot counts inside four seconds and not after, at 60/90/120 Hz.
#   outside    before the Warden wakes, an automatic kill counts as it does everywhere.
# smoke: solo timeout=240s fixed-fps=90 (every wait is counted in physics frames)

const HANDS_OFF_S := 60.0
const AUTOMATIC := ["item_proc", "persistent_actor", "trail", "weather", "barrel shot by itself"]
const BY_HAND := ["ram", "own shot", "special", "hook", "debris", "barrel", "set off", "echo of a ram"]

var _t := T.new("grow_by_hand_test")
var _game
var _serial := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	await process_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	Harness.start_run(_game)
	for i in 30:
		await physics_frame
	var pieces := Destructibles.new()
	pieces.build([], {"ctx": _game.ctx, "root": _game, "no_visuals": true})
	_game.ctx.destructibles = pieces
	# The door takes four listeners and this run has no companion.
	_game.combat.door.unhook("hit", "companion_ram")
	# Every counted kill moves the pity count by one and drops nothing, so the count is what was earned.
	_game.build.dropper.scale = 0.0
	_t.check("the Warden sleeps at first", not _game.flow.big_fight_on())
	for how in AUTOMATIC:
		_t.eq("outside a fight, %s counts as always" % how, await _earned_by(how), 1)

	_game.combat.strike(_game.flow.warden, "ram", 1.0)
	_t.check("the Warden is awake", _game.flow.big_fight_on())
	for how in BY_HAND:
		_t.eq("in the fight, %s counts" % how, await _earned_by(how), 1)

	await _window()
	await _hands_off()

	for path in ["res://src/combat/warden.gd", "res://src/boss/boss.gd", "res://src/boss/mind.gd", "res://src/boss/waking.gd"]:
		var fight = load(path).new()
		_t.eq("%s asks for it" % path.get_file(), fight.get("grows_by_hand"), true)
		fight.free()
	_game.free()
	quit(_t.verdict())


func _spawn() -> Node3D:
	_serial += 1
	var at: Vector3 = _game.player.ball_position() + Vector3(60.0 + _serial % 7 * 6.0, 0.0, 60.0)
	at.y = _game.ctx.terrain.height(at.x, at.z) + 1.0
	return _game.combat.spawn_enemy("chaser", at)


func _finish(enemy: Node3D, source := "persistent_actor") -> void:
	_game.combat.deal_proc_hit(enemy, "arc", 100000.0, Vector3.FORWARD, 0.0, "", source)


# What one fall was worth toward the next upgrade. The kill itself and its scrap are checked on the way.
func _earned_by(how: String) -> int:
	var enemy := _spawn()
	var dry: int = _game.build.dropper.dry
	var kills: int = _game.run.kills
	var paid := [0]
	var on_kill := func(_kind: String, _at: Vector3, scrap: int): paid[0] += scrap
	_game.events.enemy_killed.connect(on_kill)
	_fell(enemy, how)
	# An item's answer to a strike lands on the next tick.
	for i in 2:
		await physics_frame
	_game.events.enemy_killed.disconnect(on_kill)
	if _game.run.kills != kills + 1 or paid[0] <= 0:
		_t.check("%s fells the machine and pays its scrap" % how, false, "%d kills, %d scrap" % [_game.run.kills - kills, paid[0]])
	return _game.build.dropper.dry - dry


func _fell(enemy: Node3D, how: String) -> void:
	var combat = _game.combat
	match how:
		"trail":
			combat.trail_deal(enemy, 100000.0)
		"weather":
			_hazard(enemy, true)
		"set off":
			_hazard(enemy, false)
		"ram":
			combat.strike(enemy, "ram", 100000.0)
		"own shot":
			combat.apply_kit_hit(enemy, "arc", 100000.0, Vector3.FORWARD, {"source": "weapon"})
		"special":
			combat.strike(enemy, "arc", 100000.0, "", "special")
		"debris":
			combat.strike(enemy, "debris", 100000.0, "", "debris:beam")
		"hook":
			_game.events.line_state_changed.emit("latched_body", enemy, enemy.global_position, "")
			_finish(enemy)
		"echo of a ram":
			# An item answers a ram inside the same strike: the player set it off.
			var other := _spawn()
			other.hp = 100000.0
			var echo := func(hit: Dictionary):
				if hit["enemy"] == other:
					combat.deal_proc_hit(enemy, "arc", 100000.0, Vector3.FORWARD, 0.0)
			_t.check("the echo listens", combat.door.hook("hit", "echo", echo))
			combat.strike(other, "ram", 1.0)
			combat.door.unhook("hit", "echo")
			other.queue_free()
		"barrel", "barrel shot by itself":
			_barrel(enemy, "ram" if how == "barrel" else "item_proc")
		_:
			_finish(enemy, how)


func _hazard(enemy: Node3D, weather: bool) -> void:
	var here := func(feet: Vector3) -> bool: return feet.distance_to(enemy.global_position) < 3.0
	HazardHits.strike(self, here, "flood", 100000.0, 1.0, {}, Callable(), weather)


func _barrel(enemy: Node3D, source: String) -> void:
	var pieces = _game.ctx.destructibles
	var id := "test_barrel_%d" % _serial
	var at: Vector3 = enemy.global_position + Vector3(1.2, 0.0, 0.0)
	enemy.hp = 0.5
	var row := {"id": id, "kind": "crate", "family": "timber", "tier": 1, "at": at, "size": Vector3.ONE}
	_t.check("the barrel stands", pieces.add_piece(row), str(pieces.refusals().slice(-1)))
	pieces.hit_piece(id, "damage" if source == "item_proc" else "ram", 100.0, at, Vector3.LEFT, 20.0, true, source)


func _window() -> void:
	var usual := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		for case in [[3.8, 1], [4.3, 0]]:
			var enemy := _spawn()
			enemy.hp = 100000.0
			_game.combat.strike(enemy, "ram", 1.0)
			for i in roundi(hz * float(case[0])):
				await physics_frame
			enemy.hp = 1.0
			var dry: int = _game.build.dropper.dry
			_finish(enemy)
			_t.eq("%d Hz: rammed, then finished by itself after %.1f s" % [hz, case[0]], _game.build.dropper.dry - dry, case[1])
	Engine.physics_ticks_per_second = usual


func _hands_off() -> void:
	var dry: int = _game.build.dropper.dry
	var kills: int = _game.run.kills
	var panels: int = _game.run.panels.size()
	_game.build.dropper.scale = 1000.0
	var felled := 0
	for tick in roundi(HANDS_OFF_S * Engine.physics_ticks_per_second):
		if tick % (2 * Engine.physics_ticks_per_second) == 0:
			_fell(_spawn(), AUTOMATIC[felled % AUTOMATIC.size()])
			felled += 1
		_game.run.hp = _game.run.max_hp
		await physics_frame
	_t.eq("hands off: every machine fell", _game.run.kills - kills, felled)
	_t.eq("hands off for 60 s: no step toward an upgrade", _game.build.dropper.dry, dry)
	_t.eq("hands off for 60 s: no upgrade", _game.run.panels.size(), panels)
	var fell_by_hand := _spawn()
	_fell(fell_by_hand, "ram")
	_t.eq("then one ram pays again", _game.build.dropper.dry, 0)
