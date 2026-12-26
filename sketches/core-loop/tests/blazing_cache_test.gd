extends SceneTree
# smoke: timeout=600s fixed-fps=90 (the live dam, every pilot, 60, 90 and 120 Hz)

const Game := preload("res://src/game.gd")
const Activities := preload("res://src/world/activities.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")
const Augments := preload("res://src/movement/augments.gd")

# W1-76, the dam's blazing cache: the park row's `bar: "blazing"` raises the cracked cache's wall to
# a ram at the blazing tier of the unmodded cruise or, on a slope, at the row's own CACHE_BAR_X above it (ram_bar and
# the rows are read here, not copied). On the live dam: the bar is that row's and every other cache keeps the ordinary bar; a slam well
# over cruise's strength leaves the wall; a ram just under the bar leaves it and plays the roll's
# refused cue. On the line itself, a roll from the incline's top at cruise is refused and the same roll
# after a surge breaks it, and one part waits on the pedestal. A plain roll that meets the face at 24 m/s leaves it too.
# PLANT --plant-fast-roll -> [a plain roll at cruising speed does not open it]

const RAM_FRAMES := 150
const UNDER := 0.9
# A plain roll's speed at the face, and how far below the bar it has to lie to be a clear question.
const CRUISING := 24.0
const CLEAR := 2.0
# The refused cue rests three seconds after each time (activities.gd, gap_s).
const CUE_REST := 90 * 4
const ROLL_M := 50.0
const ROLL_FRAMES := 90 * 5

var _t := T.new("blazing_cache_test")
var _game
var _refused := 0
var _done: Array = []


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.events.activity_done.connect(func(id: String, _at: Vector3): _done.append(id))
	_game.events.verb_failed.connect(func(verb: String, _reason: String, _at: Vector3):
		if verb == "roll":
			_refused += 1)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.ctx.calm = true
	var acts = _game.world.activities
	var waited := 0
	while waited < 600 and not acts.is_built():
		await process_frame
		waited += 1
	await _frames(30)
	var barred: Array = acts.sites.filter(func(x): return x.rule.has("bar_tier"))
	var plain: Array = acts.sites.filter(func(x): return x.id == "cracked_cache" and not x.rule.has("bar_tier"))
	_t.check("the dam stands one blazing cache beside its plain ones", barred.size() == 1 and plain.size() >= 1,
		"%d barred, %d plain" % [barred.size(), plain.size()])
	if barred.size() != 1 or plain.is_empty():
		quit(_t.verdict())
		return
	var s = barred[0]
	var bar: float = acts.ram_bar(s)
	var blazing: float = _game.ctx.tuning.tier_cruise() * SpeedTier.MULTIPLES[Activities.BARS["blazing"]]
	var row_bar: float = _game.ctx.tuning.tier_cruise() * Activities.CACHE_BAR_X[s.row_id]
	_t.check("the bar is the cache's own row and never under the blazing tier", is_equal_approx(bar, row_bar) and bar >= blazing
		and Activities.BARS["blazing"] == SpeedTier.BLAZING, "bar %.2f m/s, row %.2f m/s, blazing %.2f m/s" % [bar, row_bar, blazing])
	var ordinary: float = _game.ctx.tuning.f("cruise") * Activities.RAM_MIN_PER_CRUISE
	_t.check("every plain cache keeps the ordinary bar", plain.all(func(x): return is_equal_approx(acts.ram_bar(x), ordinary)), "%.2f m/s" % ordinary)
	var back: Vector3 = s.global_basis.z
	var heading := -back
	# A slam half again over the strength that breaks an ordinary wall.
	var slam_at: Vector3 = s.global_position + back * 3.0
	_put(_ground(s.global_position + back * 40.0))
	await _frames(3)
	var cruise: float = _game.ctx.tuning.f("cruise")
	acts._slammed(slam_at, _game.player.slam_strength(cruise) * Activities.SLAM_MIN_PER_CRUISE * 1.5)
	await _frames(2)
	_t.check("a slam does not break it", not s.done and s.wall.visible, "done %s" % s.done)
	await _ram(s, _ground(s.global_position + back * 16.0), heading * bar * UNDER)
	_t.check("a ram just under the bar leaves it", not s.done and s.wall.visible, "ram %.1f m/s against %.1f" % [bar * UNDER, bar])
	# A plain roll that meets the face at CRUISING, clear of the bar on the low side.
	_t.check("the plain roll is asked clear of the bar", CRUISING <= bar - CLEAR, "%.1f m/s against %.1f" % [CRUISING, bar])
	await _frames(CUE_REST)
	var told_before := _refused
	await _ram(s, _ground(s.global_position + back * 16.0), heading * (bar + 1.0 if T.plant_active("--plant-fast-roll") else CRUISING))
	_t.check("a plain roll at cruising speed does not open it", not s.done and s.wall.visible, "%.1f m/s against %.1f" % [CRUISING, bar])
	_t.check("and is told so", _refused > told_before, "%d cues" % (_refused - told_before))
	if s.done:
		quit(_t.verdict())
		return
	# The line itself (W1-76): the cache stands ROLL_M down the construction incline. A ball that tops the
	# incline at cruise and rolls with no input meets the face under the bar and hears the refused cue; the
	# same roll after a Shift's surge breaks it.
	var tier: float = _game.ctx.tuning.tier_cruise()
	# The refused cue rests for 3 s after the ram above.
	await _frames(300)
	var refused_before := _refused
	await _roll(s, back, tier)
	_t.check("a roll down the incline at cruise is refused", not s.done and s.wall.visible and _refused > refused_before,
		"done %s, %d cues" % [s.done, _refused - refused_before])
	# A Shift's surge leaves the ball at the dash floor times SURGE_SCALE (augments.gd), 20.8 m/s at base.
	var surge: float = _game.ctx.tuning.f("dash_impulse") * Augments.SURGE_SCALE
	await _roll(s, back, surge)
	_t.check("the same roll after a surge breaks it", s.done and not s.wall.visible and _done.count("cracked_cache") == 1,
		"start %.1f m/s: done %s" % [surge, s.done])
	_t.check("one part waits on the pedestal", s.pickup != null, "pickup %s" % [s.pickup])
	_game.free()
	await process_frame
	for def in ClassDef.all():
		await _pilot(def.id)
	quit(_t.verdict())


# Both rolls for every pilot at every rate: the row's bar stands between them.
func _pilot(id: String) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(_game.flow.classes.find_custom(func(def): return def.id == id))
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		_game.flow.enter_stage(1, Vector3.ZERO, false)
		var acts = _game.world.activities
		await _frames(3)
		var waited := 0
		while waited < 600 and not acts.is_built():
			await physics_frame
			waited += 1
		var s = acts.sites.filter(func(x): return x.rule.has("bar_tier"))[0]
		var back: Vector3 = s.global_basis.z
		await _roll(s, back, _game.ctx.tuning.tier_cruise())
		_t.check("%s, %d Hz: a roll at cruise is refused" % [id, hz], not s.done)
		await _roll(s, back, _game.ctx.tuning.f("dash_impulse") * Augments.SURGE_SCALE)
		_t.check("%s, %d Hz: the roll after a surge breaks it" % [id, hz], s.done)
	Engine.physics_ticks_per_second = rate
	_game.free()
	await process_frame


func _ground(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, 1.05)


func _put(at: Vector3, velocity := Vector3.ZERO) -> void:
	_game.player.reset_to(at, velocity)
	_game.player.set_velocity_now(velocity)


# Holds the ram's speed until the ball is 6 m from the face, as activities_test does.
func _ram(s, start: Vector3, velocity: Vector3) -> void:
	_put(start, velocity)
	await physics_frame
	for i in RAM_FRAMES:
		if s.to_local(_game.player.ball_position()).z > 6.0:
			_game.player.set_velocity_now(velocity)
		await physics_frame
		var l: Vector3 = s.to_local(_game.player.ball_position())
		if l.z < -1.0 or s.done:
			break


# A roll from ROLL_M up the line at `speed`, then no input until the wall breaks or the ball stops.
func _roll(s, back: Vector3, speed: float) -> void:
	var dir := Vector3(-back.x, 0.0, -back.z).normalized()
	_put(_ground(s.global_position + back * ROLL_M), dir * speed)
	for i in ROLL_FRAMES * Engine.physics_ticks_per_second / 90:
		await physics_frame
		if s.done or (i > 30 and _game.player.planar_velocity().length() < 1.0):
			break
