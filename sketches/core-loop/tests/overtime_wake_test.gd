# smoke: solo timeout=300s
extends SceneTree
# guards: src/boss/waking_floors.gd _idles _climb _no_ride

# The Overtime shift says that Wardens wake early. In every park a player gets, a ball that rolls up to the Warden
# wakes it from clearly farther off with the shift than without, with the yard's crew still waiting, and the ball
# rolls on unhurt and unslowed through the ground that is gained. A crew that fights, or that lands for a ball that
# stopped, still goes first, and a yard nobody has met keeps its crew and its job until the ball is where the Warden
# would have woken by itself. Until then the goal line says what it says without the shift, and with all the machines of
# the park there nothing hurts a ball that rolls on at a pace at which blows cost health. --hz=60, 90 or 120.
# Plants, each must turn this red: --plant-ring-only (the Pit does not say from how far it calls the ball),
# --plant-yard-holds (a waiting crew keeps the Warden asleep), --plant-yard-goes (the early wake sends it home and
# has the goal line speak of the fight), --plant-blow (the Warden strikes on the ground that is gained).

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")
const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")

const PARKS := ["", "park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]
# Told over two files, each with parks of its own. The crews' own checks go with the second.
const FILES := ["overtime_wake_test", "overtime_wake_late_test"]
const STAGES := [[1, 2, 3], [4, 5, 6]]
const SPEED := 26.0
# The yard's job goes by it. With this one the Crown's is the camp, which stands on the straight line.
const SEED := 2
# What counts as early: half as far again as without the shift.
const EARLIER := 1.5
# At this speed an ordinary blow costs health.
const SLOW := 10.0
# A line that passes a camp by less rolls into it. Other lines are turned by so much, the nearest first.
const CAMP_M := 45.0
const ASIDE: Array[float] = [0.0, 0.1, -0.1, 0.2, -0.2, 0.3, -0.3]
# What the goal line says once there is something to break.
const FIGHT_GOALS := ["break_guard", "smash_core", "grow_return", "break_warden", "line_fight", "ride_sheet"]

var t := T.new(Shares.suite(self))
var game
var sighted_at := -1.0
var away := 0.0


class HeldYard extends "res://src/world/stage_locks.gd":
	func yard_ahead() -> bool:
		return true

	func crew_first(_ball: Vector3) -> bool:
		return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("--hz="))
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.events.warden_sighted.connect(func(_stage): sighted_at = away)
	# --stages=3,4 looks at those only.
	var share := Shares.mine(self, FILES)
	if share == 0:
		Shares.all_there(t, FILES, STAGES.size())
		var _every := t.eq("the files together roll up in every park", STAGES[0] + STAGES[1], range(1, PARKS.size()))
	var stages: Array = STAGES[share]
	for arg in args:
		if arg.begins_with("--stages="):
			stages = Array(arg.trim_prefix("--stages=").split_floats(",")).map(func(n): return int(n))
	var others := 0
	var jobs := {}
	for stage: int in stages:
		var usual: Dictionary = await _roll_up(stage, [])
		var early: Dictionary = await _roll_up(stage, [ShiftVariants.OVERTIME])
		var tag: String = PARKS[stage]
		jobs[stage] = early.yard[1]
		t.eq("%s is the park of its place" % tag, usual.park, tag)
		t.check("%s: a ball that rolls up wakes the Warden" % tag, usual.woke > 0.0)
		t.check("%s: with Overtime it wakes clearly earlier" % tag, early.woke >= usual.woke * EARLIER,
			"at %.1f m, without the shift at %.1f m" % [early.woke, usual.woke])
		var said := _said(early, early.woke, usual.woke)
		var usually := _said(usual, early.woke, usual.woke)
		t.check("%s: up early, it asks for what it asks for without the shift" % tag, not said.is_empty() and said.all(func(id): return id in usually and id not in FIGHT_GOALS),
			"%s, without the shift %s" % [said, usually])
		var hits: Dictionary = await _slow_ground(stage, [ShiftVariants.OVERTIME], early.woke, usual.woke)
		t.check("%s: nothing hurts a slow ball on the ground that is gained, with the other machines there" % tag, hits.hurt.is_empty(), str(hits))
		others += hits.machines
		t.check("%s: it is announced before it wakes" % tag, early.sighted > early.woke and usual.sighted > usual.woke,
			"seen %.1f woke %.1f, without the shift %.1f and %.1f" % [early.sighted, early.woke, usual.sighted, usual.woke])
		t.check("%s: the crew and its job outlast the early wake" % tag, early.kept, str(early.yard))
		t.check("%s: and go where the Warden would have woken by itself" % tag, early.gone > 0.0 and early.gone <= usual.woke + 1.0,
			"at %.1f m, without the shift at %.1f m" % [early.gone, usual.woke])
	t.check("other machines were on that ground", others > 0, str(others))
	if 6 in stages:
		t.check("the Crown's job was its camp", jobs.get(6) == ["enemy_camp"], str(jobs))
	if share == 1:
		await _crew_goes_first()
		await _crew_comes_after_the_wake()
	ShiftVariants.clear_force()
	game.queue_free()
	await process_frame
	quit(t.verdict())


func _enter(stage: int, shifts: Array) -> void:
	ShiftVariants.force(shifts)
	game.ctx.calm = false
	game.run.run_seed_override = SEED
	game.flow.show_title()
	game.flow.press_start()
	game.flow.choose_class(0)
	if stage > 1:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
	sighted_at = -1.0


func _place(distance: float, speed: float) -> void:
	var w: Vector3 = game.beacon.global_position
	var way := _line()
	away = distance
	game.player.reset_to(game.ctx.terrain.drop_point(w.x - way.x * distance, w.z - way.z * distance, 1.1))
	game.player.set_velocity_now(way * speed)
	game.camera.snap(way)


# Which way the ball rolls to the Warden: straight up the park, or beside that where a camp lies on the way. Where the
# camp is the yard's job, a ball that rolls through it ends the job and sends the crew home.
func _line() -> Vector3:
	var camps: Array = game.world.activities.sites.filter(func(s) -> bool: return is_instance_valid(s) and s.id == "enemy_camp").map(func(s) -> Vector3:
		return (s.global_position - game.beacon.global_position).slide(Vector3.UP))
	for turn: float in ASIDE:
		var way := Vector3.BACK.rotated(Vector3.UP, turn)
		if camps.all(func(to_camp: Vector3) -> bool: return to_camp.dot(way) > 0.0 or to_camp.slide(way).length() > CAMP_M):
			return way
	return Vector3.BACK


# The ball comes along the straight line to the Warden at a steady speed, so only the distance decides.
func _roll_up(stage: int, shifts: Array) -> Dictionary:
	_enter(stage, shifts)
	await physics_frame
	var args := OS.get_cmdline_user_args()
	var flow = game.flow
	var held := "--plant-yard-holds" in args
	var yard = flow.gate
	t.eq("%s: the crew waits in the yard" % PARKS[stage], yard.lock_state, "armed")
	if "--plant-ring-only" in args:
		flow.warden.remove_meta("calls_from")
	var stub := HeldYard.new()
	if held:
		flow.gate = stub
	var woke := -1.0
	var gone := -1.0
	var job: Array = yard.job_remaining()
	var kept := false
	var goals := []
	# From well outside until the fight has begun, or to well inside the ring.
	var distance := maxf(maxf(game.beacon.radius * 2.0, float(flow.warden.get_meta("engage_radius", 0.0)) * 2.0 + 60.0), 260.0) + 40.0
	while distance > game.beacon.radius * 0.5 and is_instance_valid(flow.warden):
		if "--trace" in args and Engine.get_physics_frames() % 15 == 0:
			print("T %.0f y %.1f ground %.1f beacon %s r %.0f high %.1f warden %s low %s phase %s first %s engaged %s speed %.1f" % [distance, game.player.ball_position().y, game.ctx.terrain.height(game.player.ball_position().x, game.player.ball_position().z), game.beacon.global_position, game.beacon.radius, game.beacon.start_high_m, flow.warden.global_position, flow.ball_is_low(), game.beacon.phase, yard.crew_first(game.player.ball_position()), flow.engaged(), game.player.body().linear_velocity.length()])
		_place(distance, SPEED)
		await physics_frame
		game.run.hp = game.run.max_hp
		if woke < 0.0 and flow.engaged():
			woke = distance
			if "--plant-yard-goes" in args:
				flow.begin_fight()
		if woke > 0.0 and distance > woke - 5.0:
			kept = yard.lock_state == "armed" and yard.job_remaining() == job
		var goal: String = game.hud.objective_reading().id
		if goals.is_empty() or goals[-1][1] != goal:
			goals.append([distance, goal])
		if gone < 0.0 and not yard.yard_ahead():
			gone = distance
		distance -= SPEED / Engine.physics_ticks_per_second
	flow.gate = yard
	stub.free()
	return {"woke": woke, "goals": goals, "sighted": sighted_at, "kept": kept, "gone": gone, "yard": [yard.lock_state, job], "park": String(game.world.terrain.map().park.map)}


# What the goal line said on the way from `from` to `to`, the places themselves left out.
func _said(way: Dictionary, from: float, to: float) -> Array:
	var out := []
	for i in way.goals.size():
		var until: float = way.goals[i + 1][0] if i + 1 < way.goals.size() else 0.0
		if way.goals[i][0] > to + 2.0 and until < from - 2.0:
			out.append(way.goals[i][1])
	return out


# The ground between the early wake and the usual one, at a pace at which blows cost health, with every other machine of
# the park there. Damage by its source.
func _slow_ground(stage: int, shifts: Array, from: float, to: float) -> Dictionary:
	_enter(stage, shifts)
	await physics_frame
	var hurt := {}
	var machines := 0
	var struck := false
	var note := func(amount: float, source: String) -> void: hurt[source] = float(hurt.get(source, 0.0)) + amount
	game.events.player_hit.connect(note)
	var distance := from + 10.0
	while distance > to:
		_place(distance, SLOW)
		await physics_frame
		game.run.hp = game.run.max_hp
		machines = maxi(machines, get_nodes_in_group("enemy").size() - 1)
		if not struck and distance < (from + to) * 0.5 and "--plant-blow" in OS.get_cmdline_user_args():
			struck = true
			game.flow.warden.deal_big_hit(Vector3.ZERO)
		distance -= SLOW / Engine.physics_ticks_per_second
	game.events.player_hit.disconnect(note)
	return {"hurt": hurt, "machines": machines}


func _crew_goes_first() -> void:
	_enter(2, [ShiftVariants.OVERTIME])
	await physics_frame
	var yard = game.flow.gate
	var distance: float = game.beacon.radius * ShiftVariants.OVERTIME_WAKE_SCALE - 8.0
	t.check("a crew that lands for a ball that stopped goes first", not _wakes_at(distance, 0.0))
	yard.lock_state = "fighting"
	t.check("and so does one that fights", not _wakes_at(distance, SPEED))
	yard.lock_state = "spent"
	t.check("with the crew gone the Warden wakes there", _wakes_at(distance, 0.0))


# The Pit's Warden is up from 120 m for a ball that rolls on, its crew lands within 190 m for one that stops, and by
# itself the Warden would wake at 60 m.
func _crew_comes_after_the_wake() -> void:
	_enter(3, [ShiftVariants.OVERTIME])
	await physics_frame
	var yard = game.flow.gate
	t.check("the Pit's Warden is up with the crew still unmet", _wakes_at(110.0, SPEED) and yard.lock_state == "armed")
	_place(160.0, 0.0)
	for i in 6 * Engine.physics_ticks_per_second:
		if yard.lock_active():
			break
		await physics_frame
	t.check("the crew still lands for a ball that stops", yard.lock_active() and game.flow.engaged(), yard.lock_state)
	t.eq("with one bar on the screen, the Warden's", game.hud.objective_reading().progress, -1.0)
	for i in 60 * Engine.physics_ticks_per_second:
		if not yard.lock_active():
			break
		for enemy in yard.crew_alive():
			enemy.take_damage(1e6)
		game.run.hp = game.run.max_hp
		await physics_frame
	t.check("and it still pays", yard.lock_won, yard.lock_state)


# One look of the flow at a ball on the ground, with nothing else having moved.
func _wakes_at(distance: float, speed: float) -> bool:
	_place(distance, speed)
	game.player.state.grounded = true
	game.player.state.velocity = Vector3.BACK * speed
	game.flow.physics_step(1.0 / Engine.physics_ticks_per_second)
	return game.flow.engaged()
