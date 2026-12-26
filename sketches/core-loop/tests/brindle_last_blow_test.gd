extends SceneTree
# A blow of Brindle's that ends the run takes the bowl away in the middle of his step. Each attack that can deal it does
# so here on the game's own path, at every rate: no script error, the bowl leaves once and leaves nothing behind, and
# the next fight starts clean.
#   ring    a slag ring in the furnace phase
#   crate   the crate he throws from the deck
#   pour    the slag on the bank, which his vents let go
#   crane   the sweep of a crane
#   run     his own run
#   rush    the scooter's cut across the bowl

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Flood := preload("res://src/boss/bank_flood.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Toss := preload("res://src/boss/crate_toss.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://brindle_last_blow_test/"
const PATH := DIR + "run.json"
# Which phase each attack belongs to, and what its blow is called.
const BLOWS := {
	"ring": [2, "brindle_slag"],
	"crate": [2, "brindle_crate"],
	"pour": [3, "brindle_slag"],
	"crane": [1, "crane"],
	"run": [3, "brindle_charge"],
	"rush": [4, "brindle_charge"],
}
const WAIT_S := 60.0
# Where the ball waits: on the flat floor, out of reach of the bank.
const WAIT_R := 20.0

var _t := T.new("brindle_last_blow_test")
var _log := ErrorLog.new()
var _game
var _deaths := 0
var _sources: Array[String] = []


class ErrorLog:
	extends Logger
	var errors: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String,
			rationale: String, _editor_notify: bool, error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type in [Logger.ERROR_TYPE_SCRIPT, Logger.ERROR_TYPE_ERROR]:
			errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = PATH
	root.add_child(_game)
	OS.add_logger(_log)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.events.player_died.connect(func() -> void: _deaths += 1)
	_game.ctx.events.player_blow.connect(func(blow: Dictionary) -> void: _sources.append(blow.source))
	var original := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for how: String in BLOWS:
			await _enter("%d Hz before the %s" % [hz, how], hz)
			await _die(how, hz)
	await _enter("after the last of them", original)
	Engine.physics_ticks_per_second = original
	OS.remove_logger(_log)
	_game.free()
	DirAccess.remove_absolute(PATH)
	quit(_t.verdict())


# A new run and a new fight, also right after a lost one.
func _enter(label: String, hz: int) -> void:
	_log.errors.clear()
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_game.ctx.calm = false
	var boss = _game.boss
	boss.set_physics_process(false)
	var clean: bool = boss.active() and boss.phase == 1 and boss.hazards.is_empty() and boss.pickups_left().is_empty() and boss.clock == 0.0
	for i in hz:
		boss.advance(1.0 / hz)
		if i % 8 == 0:
			await physics_frame
	_t.check("the next fight starts clean", clean and boss.active() and _game.flow.state_name() == "boss" and _log.errors.is_empty(),
		"%s: %s" % [label, " | ".join(_log.errors)])


func _die(how: String, hz: int) -> void:
	var boss = _game.boss
	var phase: int = BLOWS[how][0]
	if phase > 1:
		boss.jump_to_phase(phase)
	var left := [0]
	boss.arena.tree_exited.connect(func() -> void: left[0] += 1)
	_deaths = 0
	_sources.clear()
	_log.errors.clear()
	_game.run.max_hp = 1000.0
	for i in roundi(WAIT_S * hz):
		if i % 8 == 0:
			await physics_frame
			Harness.put_ball(_game, boss.arena.point_at(0.5, WAIT_R, 1.05))
		# Healthy until the blow that is asked for: nothing else may end the run.
		_game.run.hp = 999.0
		var spot := _spot(boss, how)
		if spot.is_finite() and _game.run.big_hit_open():
			Harness.put_ball(_game, spot)
			_game.run.hp = 1.0
		boss.advance(1.0 / hz)
		if not _game.flow.in_play():
			break
	var errors := " | ".join(_log.errors)
	_t.check("%s: its blow ends the run, once" % how, _deaths == 1 and not _sources.is_empty() and _sources.back() == BLOWS[how][1],
		"%d Hz: %d deaths, last blow %s" % [hz, _deaths, _sources.back() if not _sources.is_empty() else "none"])
	_t.check("%s: no error in the rest of the step" % how, _log.errors.is_empty(), "%d Hz: %s" % [hz, errors])
	_t.check("%s: the bowl leaves once and leaves nothing behind" % how, left[0] == 1 and boss.arena == null and boss.hazards.is_empty(),
		"%d Hz: left %d times, %d hazards kept" % [hz, left[0], boss.hazards.size()])
	for i in 3:
		await physics_frame
	_t.eq("%s: the run is over" % how, _game.flow.state_name(), "summary")


# Where the ball has to be for this attack's blow in this step, or INF while there is none.
func _spot(boss, how: String) -> Vector3:
	var here: Vector3 = _game.player.shown_position()
	for h in boss.active_hazards():
		# A crate strikes in the very step it goes live.
		var lands: bool = how == "crate" and h.attack_id == Toss.ATTACK and h.age + 1.5 / Engine.physics_ticks_per_second >= h.warn_seconds
		if not h.is_live() and not lands:
			continue
		match how:
			"ring", "pour":
				if (h is Flood) == (how == "pour") and h.attack_id.begins_with("slag_ring_"):
					return _inside(boss, h)
			"crate":
				if h.attack_id == Toss.ATTACK:
					return Vector3(h.centre.x, boss.arena.ground(h.centre) + 1.0, h.centre.z)
			"crane":
				if h.type == Hazard.Threat.Type.WAVE:
					var at: Vector3 = h.centre + boss.arena.dir(h.sweep_angle()) * (h.r_in + h.r_out) * 0.5
					return Vector3(at.x, boss.arena.ground(at) + 1.0, at.z)
			"run", "rush":
				# He aimed at the ball that waits, and it stays where it is.
				if h.shape == Hazard.Shape.LANE:
					return here
	return Vector3.INF


func _inside(boss, h) -> Vector3:
	for r in range(6, 60, 2):
		for k in 24:
			var at: Vector3 = boss.arena.point_at(TAU * k / 24.0, r, 1.0)
			if h.contains(at):
				return at
	return Vector3.INF
