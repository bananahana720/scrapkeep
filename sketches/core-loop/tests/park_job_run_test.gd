extends SceneTree
# smoke: solo timeout=300s

const Game := preload("res://src/game.gd")
const Sample := preload("res://tests/support/park_sample.gd")
const Intent := preload("res://src/movement/intent.gd")
const Modifier := preload("res://src/world/events/stage_modifier.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("park_job_run_test")
var jobs := []
var kills := []
var gates := []
var clears := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.events.activity_done.connect(func(id, _at): jobs.append(id))
	game.events.enemy_killed.connect(func(kind, _at, _value): kills.append(kind))
	game.events.beacon_unsealed.connect(func(stage): gates.append(stage))
	game.events.stage_cleared.connect(func(stage): clears.append(stage))
	game.flow.press_start()
	game.flow.choose_class(0)
	var hz_before := Engine.physics_ticks_per_second
	var seed_n := 0
	var authored := Modifier.authored(game.ctx.terrain.map_for(4))
	while seed_n < 64:
		if LockRows.job("park_sinkhole", seed_n) == LockRows.HAULER and Modifier.pick(seed_n, 4, authored).get("fx", "") != "":
			break
		seed_n += 1
	game.run.run_seed = seed_n
	game.run.pocket_draw_cache = {}
	# The shipped monsoon row is off (park_events.gd); switch this run's copy on as the sample.
	Sample.switch_on(game.ctx.terrain.map_for(4).park, ["afternoon_monsoon"])
	game.world.set_physics_process(false)
	game.player.set_physics_process(false)
	game.camera.set_physics_process(false)
	game.presentation.process_mode = Node.PROCESS_MODE_DISABLED
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _intercept(game, hz)
		_front(game, hz)
	Engine.physics_ticks_per_second = hz_before
	# The real posture model and spawner, including the Warden's last shatter.
	for frame in 900:
		if not game.flow.sealed:
			break
		# Only his own machine opens the Sinkhole's Warden; a slam on the closed hull does nothing.
		if not game.flow.warden.staggered():
			game.flow.warden.open_guard(6.0)
		game.player.smash_landing = game.flow.warden
		game.ctx.spawner.strike(game.flow.warden, "slam", 1.0e6)
		game.player.smash_landing = null
		await physics_frame
	t.eq("one genuine kill opens one beacon", [kills.count("warden"), gates, game.flow.state_name()], [1, [4], "gates"])
	t.eq("choosing a gate is still required", clears, [])
	game.free()
	quit(t.verdict())


func _intercept(game, hz: int) -> void:
	var tag := "%d Hz " % hz
	game.flow.enter_stage(4, Vector3.ZERO, hz != 60)
	game.player.set_frozen(true)
	for frame in 4:
		await physics_frame
	var site = game.world.activities.site("hauler_bounty")
	if not t.check(tag + "a real bounty is on the map", site != null and is_instance_valid(site.brute)):
		return
	var warden = game.flow.warden
	var locks = game.world.locks
	t.check(tag + "the route is offered beside the Warden", game.flow.objective_text().contains("bounty hauler") and locks.yard_ahead())
	var before := jobs.size()
	var pay: int = site.rule.pay.cogs
	var speed := Vector3(33.0, 0.0, -19.0)
	game.player.set_velocity_now(speed)
	var yaw: float = game.camera.yaw
	site.brute.take_damage(100000.0)
	for frame in 3:
		await physics_frame
	t.eq(tag + "one intercept, one job", [jobs.size() - before, jobs.back() if not jobs.is_empty() else ""], [1, "hauler_bounty"])
	t.check(tag + "the crew stands down", not locks.yard_ahead() and not game.flow.objective_text().contains("bounty hauler"))
	t.eq(tag + "no change to ball or aim", [game.player.state.velocity, game.camera.yaw], [speed, yaw])
	t.check(tag + "the same Warden still holds the gate", is_instance_valid(warden) and game.flow.warden == warden and game.flow.sealed and gates.is_empty() and kills.count("warden") == 0)
	# The first crate keeps the bonus even though completing the job removed its marker.
	if t.check(tag + "the hauler drops its crate", is_instance_valid(site.pickup)):
		var cogs: int = game.run.cogs
		game.player.reset_to(site.pickup.global_position)
		for frame in 3:
			await physics_frame
		t.eq(tag + "the first crate pays double cogs once", game.run.cogs - cogs, 2 * pay)


func _front(game, hz: int) -> void:
	var tag := "%d Hz " % hz
	var env: Environment = game.ctx.terrain.environment
	var before := [env.fog_enabled, env.fog_density, env.fog_light_color]
	var modifier: String = game.world.activities.stage_modifier.get("fx", "")
	var director = game.world.events
	var front: Dictionary = game.ctx.terrain.map().park.weather_rows[1]
	var landed := false
	var ended := false
	var ambient_ok := true
	var at := Vector3(3000, 1, 3000)
	for frame in 150 * hz:
		for fact in director.advance(1.0 / hz, at, Vector3.ZERO, {"clock_tier": 3, "pilot_lines": []}):
			if fact.id != front.id:
				continue
			if fact.kind == "announced":
				ambient_ok = before == [env.fog_enabled, env.fog_density, env.fog_light_color]
			elif fact.kind == "started":
				landed = env.fog_enabled and is_equal_approx(env.fog_density, float(front.fog.density)) and env.fog_light_color.is_equal_approx(Color(front.fog.color))
			elif fact.kind == "ended":
				ended = true
		if ended or (landed and hz != 60):
			break
	t.check(tag + "a warning leaves the park sky alone", ambient_ok)
	t.check(tag + "the live monsoon applies its authored fog", landed)
	if hz == 90:
		director.end_all()
	elif hz == 120:
		game.world.event_families.weather.release()
	else:
		t.check(tag + "the monsoon finishes naturally", ended)
	t.eq(tag + "the previous environment returns", [env.fog_enabled, env.fog_density, env.fog_light_color], before)
	t.check(tag + "the modifier returns", modifier != "" and is_instance_valid(WorldFx.current) and WorldFx.current.overlay_kind == modifier, modifier)
