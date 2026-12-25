# smoke: solo fixed-fps=90 timeout=900s
extends SceneTree

# A side job never takes the way to the Warden from the player, nor his fight, nor his fall. In every park with a
# Warden, at 60, 90 and 120 Hz:
# (a) while a job runs, and while the rogue of the park is out, the goal's lamp shows as it does with no job at all;
#     The rogue's bar has a name on it, and its head points to it, so the goal's words stay as long as either is up;
# (b) a ball that only rolls through a relay's ring starts nothing, and one that stays in it starts it once;
# (c) a Warden's fight calls a running relay and a crew on its way off, and none starts by itself while it runs;
# (d) neither his fight nor the line that says he is beaten is written over by how a job went, and no bar of a rogue
#     comes in place of his. That bar is back once the line has gone;
# (e) the post and the ring of a relay show that it wakes, then how full it is: they fill while the ball stays, stand
#     still while it is away and empty when the job is lost. Its line, where the lamp leads to nothing else, stands on the
#     screen while its numbers change, inside the ring and outside it. Its ring is no goal's: cream, then the player's own.
#     One that made way for the Warden keeps its charge and its stake;
# (f) with more than five moving messages the chain counter gives way first, then the rogue's head, then a job's mark;
#     in a fight a job's mark goes before that head.
# --stage=N plays one park only, --hz=N one rate.
# (g) the ring of every side job is cream while it waits and the player's own while it runs. Amber is the goal's.
# PLANT --plant-amber-jobs -> [park_dam 90 Hz: enemy_camp: before it: its ring is cream]
# PLANT --plant-each-number -> [park_pit 90 Hz: in the ring its line stands while its numbers change], [park_pit 90 Hz: outside it its line stands while its numbers change]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const Objectives := preload("res://src/core/objectives.gd")
const ObjectiveView := preload("res://src/ui/objective_view.gd")
const MessageRoom := preload("res://src/ui/message_room.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := 6
const HEALTH := 1.0e6
# This run asks for the job of two parts where a park has one.
const RUN_SEED := 1
const START_S := 5.0
const PASS_MPS := 20.0
const AWAY_M := 40.0
const AHEAD_M := 9.0
const SETTLE_S := 1.0
const LOOK_S := 2.0
# Longer than the bar is remembered, and the words are read once more after it.
const HEAD_S := 10.0
const TURNS := 8
const SAME_WAY := 0.05
const CHARGE := 0.5
const FILL_S := 4.0
# Longer than two orders lie apart.
const LINE_S := 8.0

var _t := T.new("side_job_goal_test")
var _game
var _size := Vector2.ZERO
var _begun: Array[String] = []
var _ended: Array[String] = []


func _initialize() -> void:
	if T.plant_active("--plant-each-number"):
		var hud: GDScript = load("res://src/ui/hud.gd")
		var bent := hud.source_code.replace('return String(reading["job"]) if', 'return String(reading["words"]) if')
		assert(bent != hud.source_code)
		hud.source_code = bent
		hud.reload()
	if T.plant_active("--plant-amber-jobs"):
		var view: GDScript = load("res://src/world/activity_view.gd")
		var amber := view.source_code.replace("EventKinds.JOB_WAITS", '"amber"')
		assert(amber != view.source_code)
		view.source_code = amber
		view.reload()
	_run.call_deferred()


func _asked(name: String, all: Array) -> Array:
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with("--%s=" % name):
			return [int(arg.get_slice("=", 1))]
	return all


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.events.event_started.connect(func(id: String): _begun.append(id))
	_game.events.event_ended.connect(func(id: String, outcome: String): _ended.append("%s %s" % [id, outcome]))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.run_seed_override = RUN_SEED
	_game.run.run_seed = RUN_SEED
	_size = root.get_visible_rect().size
	var usual := Engine.physics_ticks_per_second
	for hz in _asked("hz", [60, 90, 120]):
		Engine.physics_ticks_per_second = hz
		for stage in _asked("stage", range(1, PARKS + 1)):
			await _park(stage, hz)
	Engine.physics_ticks_per_second = usual
	_game.free()
	quit(_t.verdict())


func _seconds(s: float) -> void:
	for i in ceili(s * Engine.physics_ticks_per_second):
		await physics_frame


func _until(done: Callable, s: float) -> bool:
	for i in ceili(s * Engine.physics_ticks_per_second):
		if done.call():
			return true
		await physics_frame
	return done.call()


func _enter(stage: int) -> void:
	_game.run.pocket_draw_cache = {}
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	# Each park begins with the ball's own health.
	_game.run.set_max_hp(HEALTH)
	_game.run.hp = HEALTH
	await _until(func() -> bool: return _game.ctx.terrain.rows_ready(stage) and _game.world.activities.is_built() and _game.flow.in_play(), 30.0)
	ClearScreen.now(_game)
	await _seconds(0.3)
	_begun.clear()
	_ended.clear()


func _put(at: Vector3, velocity := Vector3.ZERO) -> void:
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, Tuning.RADIUS + 0.05), velocity)


func _park(stage: int, hz: int) -> void:
	await _enter(stage)
	var tag := "%s %d Hz: " % [String(_game.ctx.terrain.map().park.map), hz]
	if not _t.check(tag + "(premise) a Warden is the goal", _game.flow.sealed and is_instance_valid(_game.flow.warden)):
		return
	_crowd(tag)
	await _beside_rogue(tag)
	_clear_machines()
	for site in _game.world.activities.sites.duplicate():
		if site.rule.starts != "none" and site.visible:
			await _beside_job(tag, site)
	var relay = _game.world.activities.site("hold_the_relay")
	if relay != null:
		await _enter(stage)
		await _pass(tag)
	await _enter(stage)
	await _fight(tag)


# (a)
func _beside_job(tag: String, site) -> void:
	var name := "%s%s: " % [tag, site.id]
	_ring_fits(name + "before it: ", site)
	if site.id == "hauler_bounty":
		await _until(func() -> bool: return is_instance_valid(site.brute), START_S)
		_put(site.brute.global_position + Vector3(12.0, 0.0, 0.0))
		site.brute.note_player_bait()
	else:
		_put(site.global_position + Vector3(6.0, 0.0, 0.0))
	var runs := func() -> bool: return site.bounty_active if site.id == "hauler_bounty" else site.started
	if not await _until(runs, START_S):
		# A race that has to be entered in one place, or a crew whose door the ball covers.
		site.started = true
		site.surge_wait = INF
	_t.check(name + "(premise) it runs", runs.call() and _game.world.activities.event_in_progress(), "started %s, bounty %s %s" % [site.started, site.bounty_active, site.brute])
	# Clear of its machines.
	_put(site.global_position + Vector3(AWAY_M, 0.0, 0.0))
	await _lamp_stays(name, true)
	_ring_fits(name + "while it runs: ", site)
	site.done = true
	site.bounty_active = false
	_clear_machines()
	await _seconds(0.1)


# Cream while the job waits, the player's own while it runs, never the goal's. The way out of a yard is the player's own
# only while its gate stands open.
func _ring_fits(name: String, site) -> void:
	var own: bool = site.yard.gate_open if site.yard != null else site.started or site.bounty_active
	var paint: Color = site.view.ring.material_override.albedo_color
	_t.check(name + "its ring is %s" % ("the player's own" if own else "cream"), paint.is_equal_approx(Palette.live() if own else Palette.LEDGER_CREAM), str(paint))


# Only the Warden and the haulers that still wait stay.
func _clear_machines() -> void:
	for enemy in get_nodes_in_group("enemy"):
		if enemy != _game.flow.warden and not _game.world.activities.sites.any(func(site): return site.brute == enemy and not site.done):
			enemy.queue_free()


func _beside_rogue(tag: String) -> void:
	var name := tag + "rogue: "
	_rogue_at(_game.player.shown_position() + Vector3(AWAY_M, 0.0, 0.0))
	var out := func() -> bool: return is_instance_valid(_game.hud.edge_markers.foe)
	if not _t.check(name + "(premise) it is out, with its bar", await _until(out, START_S)):
		return
	await _line_stays(name)
	await _lamp_stays(name, false)
	_game.world.rogue.queue_free()
	_game.world.rogue = null
	await _line_goes(name)


# A rogue has a name on the screen, so the goal keeps its own: without it a player takes the rogue for the goal.
func _line_stays(name: String) -> void:
	var hud = _game.hud
	var line := _goal_line()
	var here: Vector3 = _game.player.shown_position()
	# It stands where it is held and touches nothing: the test puts it from place to place, which no machine of the game does.
	var rogue: CollisionObject3D = _game.world.rogue
	var solid := rogue.collision_layer
	rogue.collision_layer = 0
	rogue.set_physics_process(false)
	var up := 0
	var gone := 0
	var over := 0
	for i in ceili((ObjectiveView.SAY_S + ObjectiveView.FADE_S + SETTLE_S + LOOK_S) * Engine.physics_ticks_per_second):
		_put(here)
		_hold_rogue(AHEAD_M)
		await physics_frame
		if i < (ObjectiveView.SAY_S + ObjectiveView.FADE_S + SETTLE_S) * Engine.physics_ticks_per_second or not hud.rogue_bar_up():
			continue
		up += 1
		gone += int(line.drawn_words().is_empty() or not line.is_visible_in_tree() or line.modulate.a < 1.0)
		over += int(line.get_global_rect().intersects(hud.boss_plate.get_global_rect()))
	_t.check(name + "the goal's words stay as long as its bar is up", up > LOOK_S * 0.9 * Engine.physics_ticks_per_second and gone == 0, "gone %d of %d ticks: %s" % [gone, up, line.drawn_words()])
	_t.eq(name + "beside its bar, not on it", over, 0)
	_crowd_in_fight(name)
	# Out of the picture it has only its head at the edge, which points somewhere else than the goal.
	gone = 0
	var heads := 0
	for i in ceili((HEAD_S + LOOK_S) * Engine.physics_ticks_per_second):
		_put(here)
		_hold_rogue(-AWAY_M)
		await physics_frame
		if i > HEAD_S * Engine.physics_ticks_per_second and not hud.rogue_bar_up() and hud.edge_markers.shown().any(func(mark): return mark.has("head")):
			heads += 1
			gone += int(line.drawn_words().is_empty() or line.modulate.a < 1.0)
	_t.check(name + "and while its head points to it", heads > Engine.physics_ticks_per_second and gone == 0, "gone %d of %d ticks" % [gone, heads])
	rogue.set_physics_process(true)
	rogue.collision_layer = solid
	_t.eq(name + "(premise) the ball is whole and in the park", _game.flow.state_name(), "stage")


# With the rogue gone they are read once more and go.
func _line_goes(name: String) -> void:
	var line := _goal_line()
	var quiet := func() -> bool: return not _game.hud.rogue_asks() and line.modulate.a < 0.1
	_t.check(name + "once it has left they go again", await _until(quiet, START_S * 2.0), "asks %s, words %.2f" % [_game.hud.rogue_asks(), line.modulate.a])


func _goal_line() -> Control:
	return _game.hud.find_children("*", "Control", true, false).filter(func(piece): return piece is ObjectiveView)[0]


# So far before the lens, or behind it, wherever ball and rogue go.
func _hold_rogue(ahead_m: float) -> void:
	var ahead: Vector3 = -root.get_camera_3d().global_basis.z
	_game.world.rogue.global_position = _game.player.shown_position() + Vector3(ahead.x, 0.0, ahead.z).normalized() * ahead_m + Vector3.UP


# A rogue that fights from the first moment.
func _rogue_at(at: Vector3) -> Node3D:
	_game.world.rogue_plan = {}
	_game.world.rogue = _game.ctx.spawner.spawn_enemy("rogue_skip", _game.ctx.terrain.drop_point(at.x, at.z, 3.0))
	return _game.world.rogue


# The lamp on every side the camera can look to, against the same look with no rogue and, for a job, with no jobs.
func _lamp_stays(name: String, no_jobs: bool) -> void:
	var marks = _game.hud.edge_markers
	# A lead that began before the job did has had its time.
	await _seconds(marks.LEAD_S + 0.1)
	var cam: Camera3D = root.get_camera_3d()
	var was := cam.global_transform
	var with_job := _look_round(marks, cam)
	var activities = _game.world.activities
	var sites: Array = activities.sites
	var foe = marks.foe
	if no_jobs:
		activities.sites = []
	marks.foe = null
	var alone := _look_round(marks, cam)
	activities.sites = sites
	marks.foe = foe
	cam.global_transform = was
	var wrong: Array[String] = []
	for turn in TURNS:
		if with_job[turn].is_finite() != alone[turn].is_finite() or (alone[turn].is_finite() and absf(alone[turn].angle_to(with_job[turn])) > SAME_WAY):
			wrong.append("%d: %s, alone %s" % [turn, with_job[turn], alone[turn]])
	_t.check(name + "the goal's lamp shows as with no job", wrong.is_empty(), "; ".join(wrong.slice(0, 3)))


func _look_round(marks, cam: Camera3D) -> Array[Vector2]:
	var ball: Vector3 = _game.player.shown_position()
	var out: Array[Vector2] = []
	for turn in TURNS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / TURNS)
		cam.look_at_from_position(ball - way * 12.0 + Vector3.UP * 5.0, ball + way * 10.0)
		out.append(_lamp(marks))
	return out


# The lamp of the goal in this look: over the goal in the picture, or at the edge on the way to it.
func _lamp(marks) -> Vector2:
	for mark in marks.markers(_size):
		if mark.has("lamp"):
			return Vector2.UP
		if mark.has("at") and not mark.has("head"):
			return mark.dir
	return Vector2.INF


# (b)
func _pass(tag: String) -> void:
	var relay = _game.world.activities.site("hold_the_relay")
	var ring := float(relay.rule.ring)
	var at: Vector3 = relay.global_position
	# On its line each tick: the ground there is not the matter here.
	var gone := -ring - 10.0
	var inside := 0
	var woke := 0
	while gone < ring + 10.0:
		_put(at + Vector3(gone, 0.0, 6.0), Vector3(PASS_MPS, 0.0, 0.0))
		await physics_frame
		inside += int(absf(gone) < ring - 6.0)
		woke = maxi(woke, relay.view.sign_post.bands_lit())
		gone += PASS_MPS / Engine.physics_ticks_per_second
	_t.check(tag + "a ball that rolls through the relay's ring starts nothing", inside > 0 and not relay.started and _begun.is_empty(), str(_begun))
	await _seconds(0.6)
	_t.check(tag + "its post lights up band by band for that ball and goes dark again behind it", woke > 1 and relay.view.sign_post.bands_lit() == 0 and relay.view.ring.woken == 0, "%d, then %d" % [woke, relay.view.sign_post.bands_lit()])
	var near := at + Vector3(6.0, 0.0, 0.0)
	await _stay(near, float(relay.rule.stay_s) * 0.5)
	var half: int = relay.view.ring.woken
	var bands: int = relay.view.sign_post.bands_lit()
	await _stay(near, float(relay.rule.stay_s) * 0.5 + 0.1)
	_t.check(tag + "the post and the ring fill until the job starts", bands in [2, 3] and relay.view.sign_post.bands_lit() == 5 and half in range(6, 15) and relay.view.ring.woken == relay.view.ring.multimesh.instance_count, "%d dashes, %d bands half way" % [half, bands])
	_t.eq(tag + "a ball that stays in it starts it once", _begun.count("hold_the_relay"), 1)
	var early := _shows(relay)
	_t.check(tag + "a relay that has only woken shows itself empty", early[0] < 0.1 and early[1] == 0, str(early))
	await _stay(near, FILL_S)
	var full := _shows(relay)
	var held: float = relay.relay.progress()
	_t.check(tag + "the post and the ring fill while the ball stays", held > 0.15 and _fits(relay, full), "%s at %.2f" % [full, held])
	await _stay(at + Vector3(ring + 16.0, 0.0, 0.0), FILL_S)
	_t.check(tag + "and stand still while it is away", not relay.relay.inside and relay.relay.progress() >= held and _fits(relay, _shows(relay)), "%s after %s" % [_shows(relay), full])
	var line: Dictionary = _game.hud.objective_reading()
	# Where the lamp leads to another thing of the park, the line names that one: its post and ring say how full it is.
	var led: Dictionary = _game.world.park_lead.leading()
	var said: String = "%d%%" % int(relay.relay.progress() * 100.0) if led.is_empty() else Objectives.lead_words(led.kind)
	_t.check(tag + "the goal line goes on saying how full it is, far outside the ring, or what the lamp shows", line.id == ("find_activity" if led.is_empty() else "park_first") and line.words.contains(said), line.words)
	await _line_stands(tag, relay, near)
	relay.relay.elapsed = 1000.0
	await _seconds(0.7)
	var paint: Color = relay.view.ring.material_override.albedo_color
	_t.check(tag + "and its ring is cream again", paint.is_equal_approx(Palette.LEDGER_CREAM), str(paint))
	_t.check(tag + "a lost one stands dark and open", not relay.started and _shows(relay) == [0.0, 0] and relay.view.sign_post.bands_lit() == 0 and relay.view.ring.woken == 0, str(_shows(relay)))
	relay.relay_cooldown = 0.0


# In a park as a player has it, past its first goal: what is really drawn, tick by tick.
func _line_stands(tag: String, relay, near: Vector3) -> void:
	var lead = _game.world.park_lead
	lead.begin("", {})
	# A ball held in one place is no match for a rogue that rams it.
	_game.world.rogue_plan = {}
	if is_instance_valid(_game.world.rogue):
		_game.world.rogue.queue_free()
	_game.world.rogue = null
	_game.hud.first_words.begin(LockRows.QUIET_START, true)
	_game.hud.first_words.goal_given()
	_t.check(tag + "(premise) the relay runs and this park's first words are ruled", relay.started and _game.hud.first_words.ruled())
	var line := _goal_line()
	for place in [["in the ring", near], ["outside it", relay.global_position + Vector3(float(relay.rule.ring) + 16.0, 0.0, 0.0)]]:
		await _stay(place[1], SETTLE_S)
		var ticks := ceili(LINE_S * Engine.physics_ticks_per_second)
		var up := 0
		var said := {}
		for i in ticks:
			_put(place[1])
			await physics_frame
			var words: String = " ".join(line.drawn_words())
			if words.begins_with("Relay ") and words.contains("%") and line.is_visible_in_tree() and line.modulate.a > 0.9:
				up += 1
				said[words] = true
		_t.check(tag + "%s its line stands while its numbers change" % place[0], up == ticks and said.size() > 3, "up %d of %d ticks, %d wordings" % [up, ticks, said.size()])
	var paint: Color = relay.view.ring.material_override.albedo_color
	_t.check(tag + "a relay that runs has the player's own colour on its ring, not the goal's", paint.is_equal_approx(Palette.live()), str(paint))
	lead.begin(String(_game.ctx.stages.of(_game.run.stage).get("map", "")), LockRows.park_first(String(_game.ctx.stages.of(_game.run.stage).get("map", ""))))


# The ball stays there whatever a machine or the ground does to it.
func _stay(at: Vector3, seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		_put(at)
		await physics_frame


# How full a relay looks: its post from 0 to 1, and the closed gaps of its ring.
func _shows(relay) -> Array:
	return [relay.view.sign_post.filled(), relay.view.ring.closed]


func _fits(relay, shown: Array) -> bool:
	var full: float = relay.relay.progress()
	return absf(shown[0] - full) < 0.02 and absf(shown[1] - full * relay.view.ring.multimesh.instance_count) <= 1.0


# (c), (d)
func _fight(tag: String) -> void:
	var activities = _game.world.activities
	var warden = _game.flow.warden
	var relay = activities.site("hold_the_relay")
	if relay != null:
		_put(relay.global_position + Vector3(6.0, 0.0, 0.0))
		await _until(func() -> bool: return relay.started, START_S)
		_t.check(tag + "(premise) the relay runs when the fight begins", relay.started)
		relay.relay.held = float(relay.relay.rule["T"]) * CHARGE
	var camp = activities.site("enemy_camp")
	if camp != null:
		camp.warning_left = 0.5
	_game.flow.begin_fight()
	_t.check(tag + "(premise) the fight runs", _game.flow.big_fight_on())
	await _seconds(0.2)
	if relay != null:
		_t.check(tag + "it keeps its charge, and its stake is fixed", relay.relay.progress() >= CHARGE and not relay.relay.set_stakes(2) and not relay.stake_post.ready_now() and _fits(relay, _shows(relay)),
			"%.2f" % relay.relay.progress())
		_t.check(tag + "the relay steps back without a word of loss", not relay.started and _ended.has("hold_the_relay canceled"), str(_ended))
	# Every job is offered a ball in its ring, long enough for any to start.
	_begun.clear()
	var began: Array[String] = []
	for site in activities.sites.duplicate():
		if site.rule.starts == "none" or site.rule.finishes == "brute_dead" or not site.visible or site.started:
			continue
		site.relay_cooldown = 0.0
		_put(site.global_position + Vector3(3.0, 0.0, 0.0))
		await _seconds(3.0)
		if site.started or site.warning_left >= 0.0:
			began.append(site.id)
	_t.check(tag + "no job starts by itself in his fight", began.is_empty() and _begun.filter(func(id): return id in Objectives.ACTIVITY_WORDS).is_empty(), "%s %s" % [began, _begun])
	_game.events.event_ended.emit("hold_the_relay", "lost")
	_game.events.activity_done.emit("enemy_camp", Vector3.ZERO)
	_t.check(tag + "how a job went is not written into his fight", not _game.hud.plate_shown().has("done"), str(_game.hud.plate_shown()))
	# Whatever is out when he falls: here a rogue that fights and is in the picture.
	var at: Vector3 = warden.global_position
	_put(at + Vector3(40.0, 0.0, 0.0))
	var rogue := _rogue_at(at + Vector3(60.0, 0.0, 0.0))
	await physics_frame
	_game.flow.unseal()
	var beaten: String = Objectives.done_words("warden")
	_t.eq(tag + "(premise) his fall is said", _game.hud.plate_shown()["words"], beaten)
	_game.events.event_ended.emit("hold_the_relay", "lost")
	_game.events.activity_done.emit("enemy_camp", Vector3.ZERO)
	_t.eq(tag + "and a job that ends then does not take its place", _game.hud.plate_shown()["words"], beaten)
	var plate = _game.hud.boss_plate
	_t.check(tag + "nor does the bar of a rogue take the place of his", is_instance_valid(rogue) and rogue.in_the_fight() and (plate == null or not plate.rogue()),
		"out %s, plate %s" % [is_instance_valid(rogue) and rogue.in_the_fight(), plate != null and plate.rogue()])
	_put(at + Vector3(40.0, 0.0, 0.0))
	await _until(func() -> bool: return _game.hud.boss_plate != null and _game.hud.boss_plate.rogue(), START_S)
	plate = _game.hud.boss_plate
	_t.check(tag + "once that line has gone the rogue's bar is back", not _game.hud.plate_shown().has("done") and is_instance_valid(rogue) and plate != null and plate.rogue(),
		"plate %s" % [plate != null])
	if relay == null or relay.started:
		return
	relay.relay_cooldown = 0.0
	_put(relay.global_position + Vector3(6.0, 0.0, 0.0))
	await _until(func() -> bool: return relay.started, START_S)
	_t.check(tag + "the relay goes on with the charge it had", relay.started and relay.relay.progress() >= CHARGE, "%s %.2f" % [relay.started, relay.relay.progress()])


# (f)
# (f) in a fight, with a rogue's bar up: its own marks and every warning stay, a job's mark goes first, then the rogue's head.
func _crowd_in_fight(name: String) -> void:
	var hud = _game.hud
	var marks = hud.edge_markers
	var was: bool = marks.engaged
	marks.engaged = true
	var up: int = hud.moving_messages().size()
	var job := {"box": Rect2(), "job": true}
	var head := {"at": Vector2.ZERO, "dir": Vector2.UP, "head": "31"}
	var kept: Array[Dictionary] = [{"at": Vector2.ZERO, "dir": Vector2.UP, "head": marks.BLOW}, {"box": Rect2(), "job": false}]
	for i in MessageRoom.LIMIT - 1 - up - kept.size():
		kept.append({"box": Rect2(), "job": false, "ring": true})
	var all := kept.duplicate()
	all.append_array([job, head])
	var drawn: Array = marks.make_room.call(all, 0.1)
	_t.check(name + "in a fight a job's mark gives way before the rogue's head", drawn == kept + [head], "%d up, drawn %s" % [up, drawn])
	all.append({"at": Vector2.ZERO, "dir": Vector2.DOWN, "head": marks.BLOW})
	drawn = marks.make_room.call(all, 0.1)
	_t.check(name + "then that head, and never a warning or the fight's own mark", drawn == kept + [all.back()], "%d up, drawn %s" % [up, drawn])
	marks.engaged = was


func _crowd(tag: String) -> void:
	var hud = _game.hud
	var up: int = hud.moving_messages().size()
	var goal: Array[Dictionary] = []
	for i in MessageRoom.LIMIT - 1 - up:
		goal.append({"lamp": Vector2.ZERO})
	var all := goal.duplicate()
	all.append({"at": Vector2.ZERO, "dir": Vector2.UP, "head": "31"})
	all.append({"box": Rect2()})
	var drawn: Array = hud.edge_markers.make_room.call(all, 0.1)
	_t.check(tag + "above five moving messages the rogue's head gives way, the goal and the job's mark stay",
		drawn.size() + up == MessageRoom.LIMIT and not drawn.any(func(mark): return mark.has("head")) and goal.all(func(mark): return mark in drawn), "%d up, drawn %s" % [up, drawn])
	drawn = hud.edge_markers.make_room.call(all.slice(1), 0.1)
	_t.check(tag + "with room again it waits a moment, so that nothing blinks", not drawn.any(func(mark): return mark.has("head")), str(drawn))
	drawn = hud.edge_markers.make_room.call(all.slice(1), MessageRoom.BACK_S)
	_t.check(tag + "and then it is back", drawn.any(func(mark): return mark.has("head")), str(drawn))
	var room := MessageRoom.new()
	room.step(0.1, MessageRoom.LIMIT - 1, [MessageRoom.ROGUE, MessageRoom.CHAIN])
	_t.check(tag + "the chain counter goes before the rogue's head", room.shows(MessageRoom.ROGUE) and not room.shows(MessageRoom.CHAIN))
