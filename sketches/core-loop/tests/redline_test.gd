extends SceneTree
# guards: src/world/director.gd _over_a_wall

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Redline := preload("res://src/combat/redline.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const RunState := preload("res://src/core/run_state.gd")
# A machine heavier than a fresh ball, so the ram rebounds.
const HEAVY_KIND := "plated_brute"

# Heat on the shell (src/combat/redline.gd, docs/design/loops.md Spec 1). The rule on its own
# (fill, hold, drain, skim, spend, cook-off, the three modes), then the wiring in a real Game:
# the flag can be switched off, a hit costs the same however hot the shell is, a
# blast strikes inside its radius and not outside it, and a cook-off takes its share of the hull.
# Evidence limit: the rule and its numbers, not a played run; whether it makes a player stay hot
# is the kill line's question (loops.md "The prototype").

var _failures := 0
var _count := 0
var _game
var _player
var _combat
var _hits: Array = []


func _check(label: String, ok: bool, detail: String) -> void:
	_count += 1
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _initialize() -> void:
	_rules()
	_run()


func _rules() -> void:
	var r := Redline.new()
	r.tick(1.0, SpeedTier.BLAZING)
	r.skim(SpeedTier.BLAZING)
	_check("off", r.value == 0.0 and r.blazing_s == 0.0 and r.skims == 0,
		"off: value %.1f, blazing %.1f s, skims %d" % [r.value, r.blazing_s, r.skims])
	r.set_mode(Redline.WATCH)
	r.tick(1.0, SpeedTier.BLAZING)
	r.skim(SpeedTier.CRUISE)
	_check("watch counts only", r.value == 0.0 and r.blazing_s == 1.0 and r.rolled_s == 1.0 and r.skims == 1,
		"watch: value %.1f, blazing %.1f s, rolled %.1f s, skims %d" % [r.value, r.blazing_s, r.rolled_s, r.skims])
	r.set_mode(Redline.ON)
	r.reset_counts()
	r.tick(1.0, SpeedTier.BLAZING)
	_check("blazing fills", is_equal_approx(r.value, Redline.FILL_BLAZING_PER_S), "1 s at blazing: %.1f" % r.value)
	r.tick(1.0, SpeedTier.FAST)
	_check("fast holds", is_equal_approx(r.value, Redline.FILL_BLAZING_PER_S), "1 s at fast: %.1f" % r.value)
	r.tick(0.5, SpeedTier.CRUISE)
	_check("cruise drains", is_equal_approx(r.value, Redline.FILL_BLAZING_PER_S - Redline.DRAIN_PER_S * 0.5),
		"0.5 s at cruise: %.1f" % r.value)
	var stall := r.skim(SpeedTier.WALK)
	_check("no skim for the stall", not stall and r.skims == 0, "a skim at walk counted %s" % stall)
	r.skim(SpeedTier.CRUISE)
	r.skim(SpeedTier.CRUISE)
	_check("skims fill and heat", is_equal_approx(r.value, 2.0 + 2.0 * Redline.FILL_SKIM) and r.hot(),
		"two skims: %.1f, hot %s" % [r.value, r.hot()])
	_check("no spend below redline", r.spend("ram", Vector3.ZERO, 40.0) == 0.0, "a ram at %.1f spent nothing" % r.value)
	var redlined := [0]
	r.redlined.connect(func(): redlined[0] += 1)
	r.skim(SpeedTier.CRUISE)
	r.skim(SpeedTier.CRUISE)
	_check("redline", r.redline() and redlined[0] == 1, "value %.1f, redlined %d" % [r.value, redlined[0]])
	_check("only contacts spend", r.spend("weapon", Vector3.ZERO, 40.0) == 0.0 and r.redline(), "a weapon hit left it at redline")
	var blast := r.spend("ram", Vector3.ZERO, 40.0)
	_check("ram detonates", is_equal_approx(blast, 40.0 * Redline.BLAST_FORCE) and r.value == 0.0 and r.detonations == 1,
		"blast %.1f, value after %.1f" % [blast, r.value])
	r.value = Redline.MAX
	r.tick(1.0, SpeedTier.BLAZING)
	r.quench(1.0)
	_check("water cools at any speed", r.value < Redline.MAX and r.waited == 0.0, "1 s of water at redline left %.1f" % r.value)
	r.clear()
	var cooked := []
	r.cooked_off.connect(func(_at: Vector3, force: float): cooked.append(force))
	r.value = Redline.MAX
	r.tick(Redline.COOK_OFF_S - 0.1, SpeedTier.FAST, Vector3.ZERO, 20.0)
	var waiting := cooked.is_empty() and r.redline()
	r.tick(0.2, SpeedTier.FAST, Vector3.ZERO, 20.0)
	_check("cook-off", waiting and cooked.size() == 1 and is_equal_approx(cooked[0], 20.0 * Redline.COOK_OFF_FORCE)
			and r.value == 0.0 and r.cook_offs == 1,
		"held %.1f s then blew at force %s" % [Redline.COOK_OFF_S + 0.1, str(cooked)])
	for hz: int in [60, 90, 120]:
		_earned_heat(hz)
		_skim_hold(hz)


# Rolling alone never blows the shell up, slowing down always ends the fuse, and neither takes the smash's reward away.
func _earned_heat(hz: int) -> void:
	var r := Redline.new()
	r.set_mode(Redline.ON)
	var step := 1.0 / hz
	for i in 120 * hz:
		r.tick(step, SpeedTier.BLAZING)
	_check("rolling alone stops short at %d Hz" % hz, is_equal_approx(r.value, Redline.ROLL_FILL_CAP) and r.cook_offs == 0,
		"2 minutes at blazing: %.1f, %d cook-offs" % [r.value, r.cook_offs])
	r.skim(SpeedTier.BLAZING)
	var one_short := not r.redline()
	r.tick(step, SpeedTier.BLAZING)
	var kept := r.value > Redline.ROLL_FILL_CAP
	r.skim(SpeedTier.BLAZING)
	_check("near misses fill the rest at %d Hz" % hz, one_short and kept and r.redline(), "two on top of rolling: %.1f" % r.value)
	r.tick(1.0, SpeedTier.FAST)
	r.tick(step, SpeedTier.CRUISE)
	_check("slowing down ends the fuse at %d Hz" % hz, r.fuse_left() < 0.0 and r.waited == 0.0 and r.value < Redline.MAX,
		"one slow tick: %.1f, fuse %.1f" % [r.value, r.fuse_left()])
	for i in 2 * hz:
		r.tick(step, SpeedTier.CRUISE)
	_check("a slam still pays while it cools at %d Hz" % hz, is_equal_approx(r.spend("slam", Vector3.ZERO, 20.0), 20.0 * Redline.BLAST_FORCE)
			and r.spend("slam", Vector3.ZERO, 20.0) == 0.0, "one blast, then none")
	for i in 4:
		r.skim(SpeedTier.CRUISE)
	for i in roundi((Redline.COOK_OFF_S + 0.1) * hz):
		r.tick(step, SpeedTier.CRUISE)
	_check("the reward lasts no longer than the fuse at %d Hz" % hz, r.spend("slam", Vector3.ZERO, 20.0) == 0.0 and r.cook_offs == 0,
		"value %.1f" % r.value)


# A near miss keeps a slow ball's shell from cooling for a while, so that the next one can build on it.
func _skim_hold(hz: int) -> void:
	var r := Redline.new()
	r.set_mode(Redline.ON)
	_near_miss(r)
	_cruise(r, Redline.SKIM_HOLD_S - 0.1, hz)
	var held := r.value
	_cruise(r, 0.2, hz)
	_check("a skim holds the heat, then it cools at %d Hz" % hz,
		is_equal_approx(held, Redline.FILL_SKIM) and r.value < held and r.value > held - Redline.DRAIN_PER_S * 0.2,
		"%.1f just inside the hold, %.1f just after it" % [held, r.value])
	r.clear()
	_near_miss(r)
	_cruise(r, Redline.SKIM_HOLD_S * 0.75, hz)
	_near_miss(r)
	_cruise(r, Redline.SKIM_HOLD_S - 0.1, hz)
	_check("a second skim starts the time again at %d Hz" % hz, is_equal_approx(r.value, 2.0 * Redline.FILL_SKIM),
		"%.1f" % r.value)
	r.quench(1.0 / hz)
	_check("water cools during the hold at %d Hz" % hz, r.value < 2.0 * Redline.FILL_SKIM, "%.1f" % r.value)
	var wet := r.value
	r.tick(1.0 / hz, SpeedTier.CRUISE)
	_check("and ends it at %d Hz" % hz, r.value < wet, "%.1f, was %.1f" % [r.value, wet])
	_heat(r, Redline.MAX - Redline.FILL_SKIM - r.value)
	_near_miss(r)
	var full := r.redline()
	_cruise(r, 1.0, hz)
	_check("a full shell cools at once at %d Hz" % hz, full and is_equal_approx(r.value, Redline.MAX - Redline.DRAIN_PER_S),
		"%.1f a second after the near miss that filled it" % r.value)
	_near_miss(r)
	var _blast := r.spend("slam", Vector3.ZERO, 20.0)
	_heat(r, Redline.FILL_SKIM)
	r.tick(1.0 / hz, SpeedTier.CRUISE)
	_check("a blast ends the hold at %d Hz" % hz, _blast > 0.0 and r.value < Redline.FILL_SKIM, "%.1f" % r.value)
	_near_miss(r)
	r.clear()
	_heat(r, Redline.FILL_SKIM)
	r.tick(1.0 / hz, SpeedTier.CRUISE)
	_check("clearing ends the hold at %d Hz" % hz, r.value < Redline.FILL_SKIM, "%.1f" % r.value)


func _near_miss(r: Redline) -> void:
	var _filled := r.skim(SpeedTier.CRUISE)


func _heat(r: Redline, amount: float) -> void:
	var _filled := r.add_heat(amount)


func _cruise(r: Redline, seconds: float, hz: int) -> void:
	for i in roundi(seconds * hz):
		r.tick(1.0 / hz, SpeedTier.CRUISE)


# What a blow of `amount` costs in this run: as hard as the run's hurt dial, capped as run_state.gd caps a grown one.
func _lands(amount: float) -> float:
	var grown: float = amount * ChallengeDials.blow_size()
	return maxf(amount, minf(grown, _game.ctx.run.max_hp * RunState.GROWN_BLOW_SHARE))


func _sim(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _never() -> bool:
	return false


func _enemy(offset: Vector3, kind := "chaser") -> Node3D:
	var ball: Vector3 = _player.ball_position()
	var at: Vector3 = _game.ctx.terrain.drop_point(ball.x + offset.x, ball.z + offset.z, 1.0)
	var enemy: Node3D = _combat.spawn_enemy(kind, at)
	enemy.live = Callable(self, "_never")
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	enemy.plating = 0.0
	return enemy


func _start(flags: PackedStringArray) -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.ctx.spawner
	_player.source = Intent.Scripted.new()
	_player.tuning.apply_args(flags)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _sim(0.6)


# The run log's last line after the run ends in a death (run_log.gd writes it on player_died).
func _log_line() -> Dictionary:
	var log = _game.run_log
	_game.ctx.events.player_died.emit()
	var lines := FileAccess.get_file_as_string(log.storage_dir.path_join(log.LOG_FILE)).strip_edges().split("\n")
	var parsed = JSON.parse_string(lines[lines.size() - 1]) if lines.size() > 0 else null
	return parsed if parsed is Dictionary else {}


func _run() -> void:
	await _start(PackedStringArray(["--heat=off"]))
	_check("explicitly disabled", _player.redline.mode == Redline.OFF, "mode %s" % _player.redline.mode)
	var off_line := _log_line()
	_check("a flag-off log line has no redline key", not off_line.is_empty() and not off_line.has("redline"),
		"keys %d, redline %s" % [off_line.size(), off_line.has("redline")])
	_game.queue_free()
	await process_frame

	await _start(PackedStringArray())
	var red: Redline = _player.redline
	_check("the flag sets the mode at the run's start", red.mode == Redline.ON, "mode %s" % red.mode)

	# The player's tick fills it at blazing; a near miss at speed is a skim.
	var ball: Vector3 = _player.ball_position()
	var blazing: float = _player.tuning.tier_cruise() * 2.6
	_player.reset_to(_game.ctx.terrain.drop_point(ball.x, ball.z, 1.0), Vector3(blazing, 0.0, 0.0))
	await _sim(0.15)
	_check("the player's tick fills it", red.value > 0.0 and red.blazing_s > 0.0, "value %.1f, blazing %.2f s" % [red.value, red.blazing_s])
	var skims := red.skims
	_game.ctx.events.near_miss.emit("test", _player.ball_position())
	_check("a near miss at speed skims", red.skims == skims + 1, "skims %d to %d" % [skims, red.skims])

	# A real ram at redline detonates through the player's contact (a plain chaser, lighter than the ball).
	var target := _enemy(Vector3(8.0, 0.0, 0.0))
	var start: Vector3 = _game.ctx.terrain.drop_point(target.global_position.x - 8.0, target.global_position.z, 1.0)
	_player.reset_to(start, Vector3(blazing, 0.0, 0.0))
	red.value = Redline.MAX
	var before_det := red.detonations
	await _sim(1.0)
	_check("a ram at redline detonates", red.detonations == before_det + 1, "detonations %d to %d, value %.1f" % [before_det, red.detonations, red.value])
	target.queue_free()

	# A ram into a body at least the ball's weight rebounds (player_ball _rebound) and still spends.
	var heavy := _enemy(Vector3(8.0, 0.0, 0.0), HEAVY_KIND)
	var rebounds := [0]
	_game.ctx.events.enemy_rebounded.connect(func(_e: Node3D, _speed: float): rebounds[0] += 1)
	start = _game.ctx.terrain.drop_point(heavy.global_position.x - 8.0, heavy.global_position.z, 1.0)
	_player.reset_to(start, Vector3(blazing, 0.0, 0.0))
	red.value = Redline.MAX
	before_det = red.detonations
	await _sim(1.0)
	_check("a rebounding ram at redline detonates", rebounds[0] >= 1 and red.detonations == before_det + 1,
		"rebounds %d, detonations %d to %d" % [rebounds[0], before_det, red.detonations])
	heavy.queue_free()

	_player.set_physics_process(false)
	_game.ctx.events.player_hit.connect(func(amount: float, source: String): _hits.append([amount, source]))
	_hits.clear()
	for heat: float in [0.0, 49.0, 70.0, 100.0]:
		red.value = heat
		_game.ctx.run.damage(10.0, "test")
	var costs: Array = _hits.map(func(h: Array): return float(h[0]))
	_check("a hit costs the same at any heat", costs.size() == 4 and costs.all(func(c: float): return is_equal_approx(c, _lands(10.0))),
		"10 damage at heat 0, 49, 70 and 100 cost %s" % str(costs))

	# The redline buzz runs for COOK_OFF_S, and stops when redline ends without a blast (a stage
	# change or a death clears the shell).
	var juice = _game.presentation.juice
	var wait := 0
	while juice.rumbling() != "" and wait < 2000:
		await physics_frame
		wait += 1
	red.value = Redline.MAX
	juice.rumble("heat_redline")
	var buzzing: String = juice.rumbling()
	red.clear()
	_check("the redline buzz stops when redline ends", buzzing == "heat_redline" and juice.rumbling() == "",
		"buzzing %s, after clear %s" % [buzzing, juice.rumbling()])

	var near := _enemy(Vector3(3.0, 0.0, 0.0))
	var far := _enemy(Vector3(0.0, 0.0, Redline.BLAST_RADIUS + 4.0))
	var near_before: float = near.hp
	var far_before: float = far.hp
	red.value = Redline.MAX
	# The ball stands where the test left it, perhaps in the air; the blast's centre is on the ground under it.
	var centre := Vector3(_player.ball_position().x, near.global_position.y, _player.ball_position().z)
	var pads: Array = _game.presentation.juice.rumble_log
	pads.clear()
	red.spend("ram", centre, 40.0)
	_check("the blast thumps the pad through juice's row", pads.any(func(r: Array): return r[0] == "heat_blast"), str(pads))
	_check("a spend blasts inside its radius only", near.hp < near_before and is_equal_approx(far.hp, far_before)
			and red.value == 0.0 and red.detonations == before_det + 2,
		"near lost %.1f, far lost %.1f, detonations %d" % [near_before - near.hp, far_before - far.hp, red.detonations])

	_hits.clear()
	near_before = near.hp
	red.value = Redline.MAX
	near.global_position = centre + Vector3(2.0, 0.0, 0.0)
	red.tick(Redline.COOK_OFF_S + 0.1, SpeedTier.FAST, centre, 0.0)
	var cook: Array = _hits.filter(func(h: Array): return h[1] == Redline.COOK_OFF_SOURCE)
	_check("a cook-off takes its share of the hull", cook.size() == 1
			and is_equal_approx(float(cook[0][0]), _lands(_game.ctx.run.max_hp * Redline.COOK_OFF_SELF_HULL)),
		"cook-off hits %s, max hull %.1f" % [str(cook), _game.ctx.run.max_hp])
	_check("a cook-off without force still blasts", near.hp < near_before, "near lost %.1f" % (near_before - near.hp))

	near.queue_free()
	far.queue_free()
	_check("a heat-on log line has the counts", _log_line().has("redline"), "redline key")
	print("redline_test: %s (%d checks, %d failures)" % ["FAIL" if _failures > 0 else "PASS", _count, _failures])
	quit(1 if _failures > 0 else 0)
