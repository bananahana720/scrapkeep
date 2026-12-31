# smoke: solo timeout=360s fixed-fps=60
extends SceneTree

# For eight seconds after a Warden falls no machine starts a blow and none lands, whatever its kind. Every kind of the
# roster and every rogue that has an attack is met alone, by a ball at rest or one that rolls round it, and stopped once
# while it warns and once in its blow. The kinds come from the tables, so a new one is met too.
# A nudge from a machine that walks by is no blow: it takes no health and does not knock the ball.
# The gate crane chooses its blows by itself, so it is also stopped twice while it is about to begin one: before a throw
# and before a cast.
# Each of the FILES meets its share of the kinds. `--part=1/4` meets a quarter of them, `--only=chaser` one.
# PLANT --plant-no-peace -> [chaser, stopped in its windup: starts no blow for eight seconds], [chaser, stopped in its strike: none lands]
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Roster := preload("res://src/combat/roster.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const KnockWatch := preload("res://tests/support/knock_watch.gd")
const LevelGround := preload("res://tests/support/level_ground.gd")
const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")

const FILES := ["warden_peace_kinds_test", "warden_peace_kinds_2_test", "warden_peace_kinds_3_test"]

const CRANE := "rogue_crane"
# Two throws and the leaps between them come before its first cast.
const CASTS_S := 70.0
const PEACE_S := 8.0
# How long a kind may take to show that it strikes at all, for each way the ball behaves.
const SHOWS_S := 25.0
const AT_M := 9.0
const KNOCK_MPS := 3.0

var t := T.new(Shares.suite(self))
var _game
var _ball := Vector3.ZERO
var _phases: Array[String] = []
var _rolls := false


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	seed(1)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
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
	_ball = LevelGround.near_spawn(_game.ctx.terrain)
	_game.player.reset_to(_ball, Vector3.ZERO)
	await _pass(1.0)
	_ball = _game.player.ball_position()
	var kinds := (Roster.ROWS.keys() + Rogue.ROWS.keys()).filter(_strikes)
	t.check("the tables name the kinds that strike", kinds.size() > 25, "%d" % kinds.size())
	var part := _part()
	if Shares.mine(self, FILES) == 0:
		Shares.all_there(t, FILES)
	for i in kinds.size():
		if i % part.y == part.x and _asked(kinds[i]):
			await _meets(kinds[i], "windup")
			await _meets(kinds[i], "strike")
	if CRANE in kinds and part.x == 0 and _asked(CRANE):
		await _meets(CRANE, "wait before a throw", _is_aiming)
		await _meets(CRANE, "leap before a cast", _leaps_to_cast, CASTS_S)
	_game.free()
	quit(t.verdict())


func _strikes(kind: String) -> bool:
	return kind != "warden" and Roster.built(kind) and WindupRows.ROWS.has(kind) and not WindupRows.ROWS[kind].attacks.has(EventKinds.NONE)


func _asked(kind: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			return arg.trim_prefix("--only=") == kind
	return true


func _is_aiming(crane: Node3D) -> bool:
	return crane.act == crane.Act.AIM


func _leaps_to_cast(crane: Node3D) -> bool:
	return _phases.count("strike") >= 2 and crane.act == crane.Act.LEAP


func _part() -> Vector2i:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			var split := arg.trim_prefix("--part=").split("/")
			return Vector2i(int(split[0]) - 1, int(split[1]))
		if arg.begins_with("--only="):
			return Vector2i(0, 1)
	return Vector2i(Shares.mine(self, FILES), FILES.size())


# `now` says when it is stopped, and without it the phase of its attack does.
func _meets(kind: String, stopped_in: String, now := Callable(), longest := SHOWS_S) -> void:
	var label := "%s, stopped in its %s" % [kind, stopped_in]
	_game.run.set_max_hp(100000.0)
	var shown := false
	for rolls: bool in [false, true]:
		_clear()
		# The Mind's hand braces against a habit and strikes at nobody who has none.
		_game.combat.fleet.habits.reset()
		_game.combat.fleet.habits.add("ram", 8.0)
		_rolls = rolls
		_set_ball()
		await _pass(0.2)
		var foe = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(_ball.x + AT_M, _ball.z, 1.5))
		# By its number: a machine that is gone cannot be held by the callable.
		var id: int = foe.get_instance_id()
		shown = await _until(longest, func() -> bool:
			return stopped_in in _phases if now.is_null() else is_instance_id_valid(id) and now.call(instance_from_id(id)))
		if shown:
			break
	if not t.check(label + ": it strikes at a ball", shown, "" if shown else str(_phases.slice(-12))):
		return
	_rolls = false
	_set_ball()
	var blows := []
	var hurt := func(_amount: float, source: String) -> void: blows.append(source)
	_game.events.player_hit.connect(hurt)
	if not T.plant_active("--plant-no-peace"):
		_game.combat.warden_fell(_ball + Vector3(20.0, 0.0, 0.0))
	_listen()
	_phases.clear()
	var marks := 0
	var started := []
	var knocks := KnockWatch.new(_game.player)
	for i in _ticks(PEACE_S - 0.1):
		await physics_frame
		_listen()
		for phase in _phases:
			if phase in ["windup", "strike"]:
				started.append("%s at %.2f s" % [phase, float(i) / Engine.physics_ticks_per_second])
		_phases.clear()
		knocks.step(_game.player, get_nodes_in_group("enemy"))
		if i > _ticks(0.1):
			marks = maxi(marks, _marks())
	_game.events.player_hit.disconnect(hurt)
	t.eq(label + ": starts no blow for eight seconds", started, [])
	t.eq(label + ": nothing marks the ground or flies", marks, 0)
	t.eq(label + ": none lands", blows, [])
	t.check(label + ": the ball is not knocked", knocks.worst < KNOCK_MPS, "%.1f m/s in one tick, %s" % [knocks.worst, knocks.by])


func _clear() -> void:
	for foe in get_nodes_in_group("enemy"):
		if foe.kind != "warden":
			foe.withdraw()
	for shot in get_nodes_in_group("enemy_shot"):
		shot.call_off()
	AttackBudget.reset_tree(self)
	_phases.clear()


func _set_ball() -> void:
	_game.player.reset_to(_ball, Vector3.BACK * 12.0 if _rolls else Vector3.ZERO)


# Hears every machine that is there, also the ones another one brings.
func _listen() -> void:
	for foe in get_nodes_in_group("enemy"):
		if foe.kind != "warden" and not foe.attack_phase.is_connected(_on_phase):
			foe.attack_phase.connect(_on_phase)


func _on_phase(facts: Dictionary) -> void:
	_phases.append(String(facts.phase))


func _marks() -> int:
	return get_nodes_in_group("enemy").filter(func(foe: Node) -> bool: return foe.kind != "warden" and foe.telegraph() != null).size() \
		+ get_nodes_in_group("enemy_shot").size()


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)


func _pass(seconds: float) -> void:
	for i in _ticks(seconds):
		await physics_frame


# A ball that rolls starts again from its place every second, so it stays near the machine.
func _until(seconds: float, met: Callable) -> bool:
	for i in _ticks(seconds):
		_listen()
		await physics_frame
		if met.call():
			return true
		if _rolls and i % _ticks(1.0) == 0:
			_set_ball()
	return false
