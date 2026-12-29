# smoke: fixed-fps=90
extends SceneTree

# A site that is far from the ball is left out of the step (Activities.REST_M). The ball must never find that out: the
# same rides at 130 m/s, straight through every site, start, open, warn and pay the same things in the same steps whether
# sites rest or not. So does a ball that is put down on a site out of nowhere.
# PLANT --plant-late -> [stage 3, 90 Hz: every ride gives the same]: a resting site wakes only when the ball is all but there
# PLANT --plant-never -> [stage 3, 90 Hz: sites rest on the way]: none rests, so the rides would prove nothing

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RUNS := [[3, 60], [3, 90], [3, 120], [5, 90]]
const SPEED := 130.0
const FROM_M := 100.0
const LATE_M := 3.0
const PUT_STEPS := 4

var _t := T.new("sites_at_rest_test")
var _game
var _acts
var _step := 0
var _rested := 0
var _seen := {}
var _log := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(9999999.0)
	_acts = _game.world.activities
	var at_stage := 1
	var checked_locks := false
	for row: Array in RUNS:
		if row[0] != at_stage:
			if at_stage == 3 and not checked_locks:
				checked_locks = true
				Engine.physics_ticks_per_second = 90
				await _lock_checks()
			at_stage = row[0]
			_game.flow.enter_stage(at_stage, Vector3.ZERO, false)
		_game.world.director.paused = true
		Engine.physics_ticks_per_second = row[1]
		await _compare(at_stage, row[1])
	Engine.physics_ticks_per_second = 90
	_game.free()
	quit(_t.verdict())


func _compare(stage: int, hz: int) -> void:
	var name := "stage %d, %d Hz" % [stage, hz]
	# An outpost's machine stays broken in the park, so it is broken before the first ride that counts.
	for site in _acts.sites:
		if site.id == "enemy_camp":
			await _ride(site.global_position, -site.global_basis.z, hz)
	var awake := await _rides(hz, false)
	var resting := await _rides(hz, not T.plant_active("--plant-never"))
	_t.check(name + ": sites rest on the way", _rested > awake.size(), "%d times" % _rested)
	_t.check(name + ": the rides set something off", awake.size() >= _acts.sites.size() * 2, "%d things" % awake.size())
	var part := 0
	while part < mini(awake.size(), resting.size()) and awake[part] == resting[part]:
		part += 1
	_t.check(name + ": every ride gives the same", awake == resting, "%d and %d things%s" % [awake.size(), resting.size(),
		"" if awake == resting else ", first apart: %s / %s" % [awake[part] if part < awake.size() else "-", resting[part] if part < resting.size() else "-"]])


func _rides(hz: int, rests: bool) -> PackedStringArray:
	# Site signs read every second physics frame (`Engine.get_physics_frames()`), so start both passes on the same parity.
	await physics_frame
	if Engine.get_physics_frames() & 1 != 0:
		await physics_frame
	_game.ctx.given.begin()
	_acts.may_rest = rests
	_acts.rebuild_stage_sites()
	_acts.finish_build()
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_step = 0
	_rested = 0
	_seen = {}
	_log = PackedStringArray()
	var places := []
	for site in _acts.sites:
		places.append([site.global_position, site.global_basis.z])
	for place: Array in places:
		await _ride(place[0], -(place[1] as Vector3), hz)
	places.reverse()
	for place: Array in places:
		for i in PUT_STEPS:
			await _put(place[0], Vector3.ZERO)
	return _log


func _ride(through: Vector3, way: Vector3, hz: int) -> void:
	for i in ceili(2.0 * FROM_M / SPEED * hz):
		await _put(through + way * (i * SPEED / hz - FROM_M), way * SPEED)


func _put(at: Vector3, velocity: Vector3) -> void:
	at.y = _game.ctx.terrain.height(at.x, at.z) + Tuning.RADIUS
	_game.player.reset_to(at, velocity)
	await physics_frame
	_step += 1
	for i in _acts.sites.size():
		var site = _acts.sites[i]
		_rested += int(site.rest_m > 0.0)
		if site.rest_m > 0.0 and T.plant_active("--plant-late"):
			site.rest_m = LATE_M
		# How a fight goes on is chance, and so is where a lone machine walks. That a fight starts, and when, is not.
		if site.rule.finishes == "brute_dead":
			continue
		var fights: bool = site.rule.has("pack") and site.started
		var now := "started %s, done %s, part %s, warned %s, gate %s, word %s, stay %s" % [site.started, site.done and not fights, site.pickup != null and not fights,
			site.warning_left >= 0.0, not site.gate_layers.is_empty(), site.view.speaking, site.relay_stay > 0.0]
		if _seen.get(i, "") != now:
			_seen[i] = now
			_log.append("%d: %s %d: %s" % [_step, site.id, i, now])


func _place(at: Vector3, velocity: Vector3) -> void:
	at.y = _game.ctx.terrain.height(at.x, at.z) + Tuning.RADIUS
	_game.player.reset_to(at, velocity)
	await physics_frame


func _lock_checks() -> void:
	_game.ctx.given.begin()
	_acts.may_rest = true
	_acts.rebuild_stage_sites()
	_acts.finish_build()
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	var lock_site = null
	for site in _acts.sites:
		if site.lock != null:
			lock_site = site
			break
	_t.check("lock: stage 3 has boost-lock cache", lock_site != null, "")
	if lock_site == null:
		return
	var hz := 90
	var front: Vector3 = lock_site.global_basis.z
	var far: Vector3 = lock_site.global_position + front * 200.0
	await _place(far, Vector3.ZERO)
	await _place(far, Vector3.ZERO)
	_t.check("lock: rests when ball is far", lock_site.rest_m > 0.0, "rest_m=%.1f" % lock_site.rest_m)
	# Across-the-map boost while resting must expire over 2 s and not arm BoostLock on fast re-entry.
	_game.ctx.events.boosted.emit(Vector3.FORWARD)
	await _place(far, Vector3.ZERO)
	_t.check("lock: stays at rest on far boost", lock_site.rest_m > 0.0, "rest_m=%.1f" % lock_site.rest_m)
	for i in hz * 2:
		await _place(far, Vector3.ZERO)
	var d: float = lock_site.rest_m + 6.0
	while d >= 25.0:
		await _place(lock_site.global_position + front * d, -front * 50.0)
		d -= 50.0 / hz
	_t.check("lock: ancient far boost does not arm on fast re-entry", not lock_site.lock.armed() and not lock_site.lock.counts(),
		"armed=%s counts=%s" % [lock_site.lock.armed(), lock_site.lock.counts()])
	# Conversely, a boost just outside rest_m before fast entry still arms on reaching asks() within 1.6 s.
	await _place(far, Vector3.ZERO)
	await _place(far, Vector3.ZERO)
	_game.ctx.events.boosted.emit(-front)
	d = lock_site.rest_m + 2.0
	while d >= 25.0:
		await _place(lock_site.global_position + front * d, -front * 50.0)
		d -= 50.0 / hz
	_t.check("lock: fresh boost outside rest_m still arms on fast entry", lock_site.lock.armed(), "armed=%s" % lock_site.lock.armed())
	# Active swing/glow must finish instead of freezing when the ball leaves > rest_m.
	lock_site.lock.refuse(-front * 20.0)
	_t.check("lock: busy while armed and swinging", lock_site.lock.busy() and lock_site.lock.swinging(),
		"busy=%s swinging=%s" % [lock_site.lock.busy(), lock_site.lock.swinging()])
	for i in 10:
		await _place(far, Vector3.ZERO)
	_t.check("lock: does not rest while swing/glow active", lock_site.rest_m == 0.0 and lock_site.lock.busy(),
		"rest_m=%.1f busy=%s" % [lock_site.rest_m, lock_site.lock.busy()])
	for i in hz * 4:
		await _place(far, Vector3.ZERO)
		if not lock_site.lock.busy() and lock_site.rest_m > 0.0:
			break
	_t.check("lock: settles and rests once swing and glow finish",
		not lock_site.lock.busy() and not lock_site.lock.swinging() and not lock_site.lock.armed() and lock_site.rest_m > 0.0,
		"busy=%s swinging=%s armed=%s rest_m=%.1f" % [lock_site.lock.busy(), lock_site.lock.swinging(), lock_site.lock.armed(), lock_site.rest_m])
