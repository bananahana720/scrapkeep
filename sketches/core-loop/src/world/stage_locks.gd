extends Node3D

const PackMuster := preload("res://src/combat/pack_muster.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Objectives := preload("res://src/core/objectives.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Overtime := preload("res://src/world/overtime.gd")
const StayPlace := preload("res://src/world/stay_place.gd")
const WaveCross := preload("res://src/world/wave_cross.gd")
const Footing := preload("res://src/combat/footing.gd")
const CrewSign := preload("res://src/world/crew_sign.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Palette := preload("res://src/core/palette.gd")
const Worlds := preload("res://src/core/worlds.gd")


static var active := true

const GIVEN := "yard_lock"
const LOCK_SEQ := 900000
const STOP_S := 1.5
# Nobody comes out of nothing in sight: the ground is marked this long before the first crew or the sentry lands on it.
const LEAD_S := 1.5
const LEAVE_M := 40.0
const LEAVE_S := 3.0
const CLOCK_EPS := 0.00000001
const CREW_RING := 0.6
const CREW_SPREAD := 0.45 * PI
const WAVE_TURN := 0.6 * PI
const WALK_MPS := 12.0
const WALK_ORDER_S := 0.3
const UNSEEN_M := 60.0
const GONE_M := 160.0
# Under this name a job that is done keeps new crews out of the Warden's fight.
const HOLDS := "job_done"
# From the Warden: nobody is sent to a ball this near, nor again until it is this far, and whoever stands this near leaves.
const HELP_NEAR_M := 240.0
const HELP_FAR_M := 260.0
const HELP_CLEAR_M := 110.0


class CrewClock:
	var elapsed := 0.0

	func advance(delta: float, qualifies: bool, seconds: float) -> bool:
		elapsed = elapsed + delta if qualifies else 0.0
		return elapsed + CLOCK_EPS >= seconds


var ctx: Object
var row := {}
var lock_state := ""
var lock_centre := Vector3.ZERO
var lock_won := false
var _crew: Array = []
var _wave := 0
var _wave_marks: Node3D
var _wave_wait := -1.0
var _facing := 0.0
var _sentry_landed := false
var _sentry: WeakRef = null
# Where the sentry comes down and in how many seconds, while its place is marked.
var _sentry_due := {}
var _job_left: Array = []
var _first_stop := ""
# A Warden woke before its time: the crew and its job stay until the ball is where it would have woken by itself.
var _kept := false
var _clock := CrewClock.new()
var _tunnels: Array = []
var _leaving: Array = []
var _leave_from := Vector3.ZERO
var overtime: Node3D
# The jobs that are done and changed something here.
var _helped: Array = []
# Nobody is sent now, and those that stood in the yard were sent away.
var _held := false
var _cleared := false
var _sign: Node3D


func setup(ctx_ref: Object) -> void:
	ctx = ctx_ref
	name = "StageLocks"
	ctx.flow.gate = self
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.warden_engaged.connect(_on_warden_engaged)
	ctx.events.activity_done.connect(_on_activity_done)
	ctx.events.flow_changed.connect(_on_flow_changed)
	if ctx.get("given") != null:
		ctx.given.keep(GIVEN, _as_left)
	overtime = Overtime.new()
	add_child(overtime)
	overtime.setup(ctx)


func lock_row() -> Dictionary:
	return row.get("lock", {})


# Where a run left in the Warden's fight comes back, by the row of this park. INF without one.
func before_warden() -> Vector2:
	var map = ctx.terrain.map()
	return LockRows.before_warden(String(map.title)) if map != null and "title" in map else Vector2.INF


func lock_active() -> bool:
	return lock_state == "fighting"


func yard_ahead() -> bool:
	return lock_state in ["armed", "fighting"]


# Does the crew go before a Warden that a shift wakes early? One that fights does, and one that lands for a ball that
# stopped. A ball that rolls on has passed it by.
func crew_first(ball: Vector3) -> bool:
	return lock_active() or crew_stop(ball)


func crew_alive() -> Array:
	return _crew.filter(_alive)


# Crew and sentry that stood down and are still on their way out.
func leaving() -> Array:
	return _leaving.filter(_alive)


func yard_fraction() -> float:
	if not lock_active():
		return 0.0
	var waves := _waves()
	var total := 0
	var down := 0
	for i in waves.size():
		var size: int = waves[i].size()
		total += size
		if i < _wave:
			down += size
		elif i == _wave:
			down += maxi(0, size - crew_alive().size())
	return clampf(float(down) / float(total), 0.0, 1.0) if total > 0 else 0.0


func yard_crew(ball: Vector3) -> Node3D:
	var best: Node3D = null
	var near := INF
	for enemy: Node3D in crew_alive():
		var d := _flat(enemy.global_position, ball)
		if d < near:
			near = d
			best = enemy
	return best


# The park's card promised this pay, so a crew that came and went does not end it. Only the Warden waking does, and not
# before its time.
func job_remaining() -> Array:
	return _job_left.duplicate()


func job_words() -> String:
	if _job_left.size() == 1 and _first_stop.is_empty():
		return Objectives.yard_job(job_remaining())
	var stop := open_part()
	return "" if stop.is_empty() else Objectives.yard_step(stop)


# What the marks on the screen show of the job. Nothing while the goal lamp leads through the park by itself.
func job_target() -> Dictionary:
	return {} if ctx.flow.leads_alone() else open_part()


# One part of two is done and the other can still be: from here on this job leads.
func second_part() -> Dictionary:
	return {} if _first_stop.is_empty() else open_part()


# The part to do now. Either order counts. Follow the live carrier, never an empty starting pad.
func open_part() -> Dictionary:
	if _job_left.size() != 2 and _first_stop.is_empty():
		return {}
	if lock_active() or not ctx.flow.sealed or not ctx.flow.in_stage():
		return {}
	var root = ctx.get("root")
	var world = root.get("world") if root != null else null
	if world == null or world.activities == null:
		return {}
	for id in _job_left:
		for site in world.activities.sites:
			if not is_instance_valid(site) or site.id != id or not site.visible or site.is_queued_for_deletion():
				continue
			if site.done or site.failed or site.pending_drop.is_finite():
				continue
			var target = site.brute if id == "hauler_bounty" else site
			if target != site and (not _alive(target) or target.is_queued_for_deletion()):
				continue
			return {"kind": id, "step": 1 if _first_stop.is_empty() else 2,
				"after": _first_stop, "at": target.global_position}
	return {}


func objective() -> String:
	return Objectives.words("break_yard_crew") if lock_active() else ""


func _on_stage_entered(_stage: int, _retry: bool) -> void:
	_clear()
	row = {}
	var enabled: bool = active and not ctx.calm and ctx.stages == ParkDefs
	var run = ctx.get("run")
	if run != null:
		run.set_meta("yard_jobs_enabled", enabled)
	if not enabled:
		return
	var map = ctx.terrain.map()
	if map == null or not "title" in map:
		return
	row = LockRows.row(String(map.title))
	if run != null:
		_job_left = LockRows.job(String(map.title), ParkDefs.rotation_seed(run)).get("needs", []).duplicate()
	if "park" in map:
		for site in map.park.get("park_rows", []):
			if site.element == "tunnel":
				_tunnels.append(site)
	lock_state = "armed" if not lock_row().is_empty() else ""
	_stand_as_left()
	_stand_sign()


func _as_left() -> Dictionary:
	return {"needs": _job_left.duplicate(), "first": _first_stop, "spent": lock_state in ["spent", "fighting"], "won": lock_won, "helped": _helped.duplicate()}


# A run that is continued finds the yard as it was. A crew in the middle of its fight has gone, as when the ball rolls away.
func _stand_as_left() -> void:
	var left: Variant = ctx.given.kept(GIVEN) if ctx.get("given") != null else null
	if not left is Dictionary or not left.get("needs") is Array:
		return
	_job_left = _job_left.filter(func(id): return id in left.needs)
	_first_stop = String(left.get("first", ""))
	lock_won = bool(left.get("won", false))
	var helped: Variant = left.get("helped")
	if helped is Array:
		_helped = helped.filter(func(id): return id in row.get("helps", {}))
	if bool(left.get("spent", false)) and lock_state == "armed":
		lock_state = "spent"


func _clear() -> void:
	_retire_crew()
	_leaving.clear()
	lock_state = ""
	lock_won = false
	_sentry_landed = false
	_sentry = null
	_job_left.clear()
	_first_stop = ""
	_kept = false
	_tunnels.clear()
	_clock.elapsed = 0.0
	_helped.clear()
	_let_crews_come()
	if is_instance_valid(_sign):
		_sign.queue_free()
	_sign = null
	overtime.clear()


# The sign of the crew that waits for the Warden's call: a lit machine, seen from far off.
func _stand_sign() -> void:
	if not row.has("help_sign"):
		return
	var at: Vector2 = row.help_sign
	_sign = CrewSign.make(_shape_of("enemy_camp"), Palette.LEDGER_CREAM, CrewSign.WIDTH_M, CrewSign.CENTRE_M,
		Worlds.row(ctx.stages.world_of(ctx.run.stage)))
	_sign.name = "YardSign"
	add_child(_sign)
	_sign.global_position = Vector3(at.x, ctx.terrain.height(at.x, at.y), at.y)
	for id in _helped:
		_tag_sign(id)


func yard_sign() -> Node3D:
	return _sign


# It turns to a ball that rolls up, and leans or falls when the ball runs into it. It has no body.
func _step_sign(ball: Vector3, velocity: Vector3) -> void:
	_sign.turn_to(ball)
	if _sign.brush(ball, velocity):
		var fact: String = _sign.knock_fact()
		if not fact.is_empty():
			ctx.events.world_fact.emit(fact, _sign.global_position)


# Its lamp is out, it hangs by one bolt, and under it is the player's own tag with the picture of the job.
func _tag_sign(id: String) -> void:
	if is_instance_valid(_sign):
		_sign.set_state(CrewSign.DONE)
		_sign.flag(_shape_of(id), Palette.ARC, true)


static func _shape_of(id: String) -> String:
	return String(EventKinds.activity_row(id).get("shape", "none"))


# What the finished jobs have changed, by the names in the row.
func helps_won() -> Array:
	return _helped.map(func(id): return row.helps[id])


func _take_help(id: String) -> void:
	if not id in row.get("helps", {}) or id in _helped or not ctx.flow.sealed or not ctx.flow.in_stage():
		return
	_helped.append(id)
	_tag_sign(id)
	if "nobody_comes" in helps_won() and lock_state == "armed":
		_retire_crew()
		ctx.flow.show_start_card()


# While the ball is near the Warden, awake or not, no machine is sent. From his first blow on those that are there walk off.
func _step_help(ball: Vector3) -> void:
	if _helped.is_empty() or not ctx.flow.sealed or not is_instance_valid(ctx.flow.warden):
		return
	var won := helps_won()
	var driver = ctx.flow.warden.mount_driver
	if driver != null and driver.has_method("help"):
		driver.help(won)
	if not "nobody_comes" in won:
		return
	var at: Vector3 = ctx.flow.warden.global_position
	var fights: bool = ctx.flow.engaged()
	if fights and not _cleared:
		send_off(at, HELP_CLEAR_M)
	_cleared = fights
	var near: bool = fights or _flat(ball, at) <= (HELP_FAR_M if _held else HELP_NEAR_M)
	if near != _held:
		_held = near
		ctx.root.world.director.hold_crews(HOLDS, near)


func _let_crews_come() -> void:
	_held = false
	_cleared = false
	var world = ctx.root.get("world") if ctx.get("root") != null else null
	if world != null and world.director != null:
		world.director.hold_crews(HOLDS, false)


func _on_warden_engaged(_stage: int) -> void:
	_kept = ctx.flow.woke_early()
	if not _kept:
		_make_way()


func _make_way() -> void:
	_job_left.clear()
	_first_stop = ""
	if yard_ahead():
		if bool(lock_row().get("walks_off", false)) and is_instance_valid(ctx.flow.warden):
			_walk_off(ctx.flow.warden.global_position)
		_retire_crew()


# A place that needs its ground for the fight sends the crew away from it, in view, on foot.
func _walk_off(from: Vector3) -> void:
	_leave_from = from
	_leaving = crew_alive()
	var sentry = _sentry.get_ref() if _sentry != null else null
	_sentry = null
	if _alive(sentry):
		_leaving.append(sentry)


# Every pack machine within `within` metres of `from` stands down and leaves, in view, on foot.
func send_off(from: Vector3, within: float) -> void:
	_leave_from = from
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.has_meta("pack_seq") and _alive(enemy) and not enemy in _leaving and _flat(enemy.global_position, from) <= within:
			_leaving.append(enemy)


func _step_leaving(ball: Vector3) -> void:
	var camera = ctx.get("camera")
	for i in range(_leaving.size() - 1, -1, -1):
		var enemy = _leaving[i]
		if not _alive(enemy):
			_leaving.remove_at(i)
			continue
		var away := Vector3(enemy.global_position.x - _leave_from.x, 0.0, enemy.global_position.z - _leave_from.z)
		away = Vector3.FORWARD if away.length() < 0.1 else away.normalized()
		var spot: Vector3 = enemy.global_position + away * WALK_MPS * WALK_ORDER_S
		enemy.break_attack()
		if enemy.has_method("work_at"):
			enemy.work_at(spot, spot)
		else:
			enemy.rally_to(spot, WALK_ORDER_S)
		var unseen: bool = camera == null or not camera.shows(enemy.global_position)
		if _flat(enemy.global_position, _leave_from) > GONE_M or (unseen and _flat(enemy.global_position, ball) > UNSEEN_M):
			_leaving.remove_at(i)
			ctx.root.world.dismiss(enemy)


func _on_flow_changed(state: String) -> void:
	if state in ["dead", "gates", "launch", "summary", "title", "victory"]:
		if yard_ahead():
			_retire_crew()
		_let_crews_come()
		overtime.clear()


func job_pays(id: String) -> bool:
	return id in _job_left and ctx.flow.sealed and ctx.flow.in_stage()


func _on_activity_done(id: String, _at: Vector3) -> void:
	_take_help(id)
	if not job_pays(id):
		return
	_job_left.erase(id)
	if not _job_left.is_empty():
		_first_stop = id
		return
	if lock_state == "armed":
		_retire_crew()
		ctx.flow.show_start_card()


func _physics_process(delta: float) -> void:
	if not _leaving.is_empty():
		_step_leaving(ctx.player.shown_position())
	if _kept and not ctx.flow.woke_early():
		_kept = false
		var waited := yard_ahead()
		_make_way()
		if waited:
			ctx.flow.show_start_card()
	_step_help(ctx.player.shown_position())
	if is_instance_valid(_sign):
		_step_sign(ctx.player.shown_position(), ctx.player.body().linear_velocity)
	if not yard_ahead() or not ctx.flow.in_stage():
		return
	if not ctx.flow.sealed or not is_instance_valid(ctx.flow.warden):
		_retire_crew()
		return
	if ctx.flow.warden_held():
		return
	var ball: Vector3 = ctx.player.shown_position()
	if lock_active():
		_step_crew(delta, ball)
		return
	if not _sentry_due.is_empty():
		_step_sentry(delta, ball)
	elif ctx.player.state.grounded:
		_mark_sentry(ball, ctx.flow.warden.global_position)
	if _clock.advance(delta, crew_stop(ball), STOP_S):
		_start_crew(ball, ctx.flow.warden.global_position)


func crew_stop(ball: Vector3) -> bool:
	if lock_state != "armed" or not ctx.flow.sealed or not is_instance_valid(ctx.flow.warden):
		return false
	if not ctx.player.state.grounded or ctx.player.state.velocity.length() >= ctx.player.tuning.tier_cruise() / 3.0:
		return false
	if _flat(ball, ctx.flow.warden.global_position) > float(lock_row().within_m):
		return false
	var world = ctx.root.world
	if not ctx.can_spawn() or ctx.player.kit.mounted or world.ride != null or world.launch.flying():
		return false
	if world.activities.event_in_progress():
		return false
	for site in _tunnels:
		if ParkMap.footprint_contains(site, Vector2(ball.x, ball.z)):
			if site.y == null or absf(ball.y - float(site.y)) <= absf(float(site.size[1])) + ctx.player.Tuning.RADIUS:
				return false
	return true


func _start_crew(ball: Vector3, target: Vector3) -> void:
	_clock.elapsed = 0.0
	lock_centre = ball
	lock_state = "fighting"
	_retire_sentry(float(lock_row().radius_m))
	_facing = atan2(target.z - ball.z, target.x - ball.x)
	_wave = -1
	_wave_wait = LEAD_S
	_mark_wave()
	ctx.events.world_fact.emit("arena_wave", lock_centre)


func _step_crew(delta: float, ball: Vector3) -> void:
	if _clock.advance(delta, ball.distance_to(lock_centre) > LEAVE_M, LEAVE_S):
		_retire_crew()
		ctx.flow.wait_for_start_pick()
	elif _wave_wait >= 0.0:
		_wave_wait -= delta
		if _wave_wait <= CLOCK_EPS:
			_wave += 1
			_wave_wait = -1.0
			_land_wave()
			if _wave == 0 and lock_active():
				ctx.events.world_fact.emit("yard_started", lock_centre)
	elif _crew.is_empty():
		if _wave + 1 >= _waves().size():
			_pay_crew()
		else:
			_wave_wait = float(lock_row().wave_gap_s)
			_mark_wave()
			ctx.events.world_fact.emit("arena_wave", lock_centre)
	elif crew_alive().is_empty():
		# A despawn is not a kill.
		_retire_crew()


# Its place lies ahead of where the ball will be when it lands.
func _mark_sentry(ball: Vector3, warden: Vector3) -> void:
	var sentry: Dictionary = lock_row().get("sentry", {})
	if _sentry_landed or sentry.is_empty() or _flat(ball, warden) > float(sentry.get("within_m", 0.0)) or not ctx.can_spawn():
		return
	var toward := Vector3(warden.x - ball.x, 0.0, warden.z - ball.z).normalized()
	var on := maxf(0.0, ctx.player.state.velocity.dot(toward)) * LEAD_S
	_sentry_landed = true
	# A camp broken while the cross is up strikes its kind from the row (stand_down), but this one is on its way.
	_sentry_due = {"at": _sentry_spot(ball + toward * on, toward), "left": LEAD_S, "kind": String(sentry["kind"])}
	_sentry_due.mark = WaveCross.mark(self, [_sentry_due.at], LEAD_S)


func _step_sentry(delta: float, ball: Vector3) -> void:
	_sentry_due.left -= delta
	if _sentry_due.left > CLOCK_EPS:
		return
	var at: Vector3 = _sentry_due.at
	var kind: String = _sentry_due.kind
	_drop_sentry_mark()
	if ctx.can_spawn() and _flat(at, ball) >= Footing.MIN_GAP:
		_land_sentry(at, kind)


func _drop_sentry_mark() -> void:
	if is_instance_valid(_sentry_due.get("mark")):
		_sentry_due.mark.free()
	_sentry_due = {}


func _sentry_spot(from: Vector3, toward: Vector3) -> Vector3:
	var sentry: Dictionary = lock_row().sentry
	var spot := from + toward * float(sentry.get("ahead_m", 0.0)) + toward.cross(Vector3.UP) * float(sentry.get("side_m", 0.0))
	return ctx.terrain.drop_point(spot.x, spot.z, 2.4)


func _land_sentry(at: Vector3, kind: String) -> void:
	var enemy = PackMuster.send(ctx.spawner, _muster([kind])[0], at)
	if enemy is Node3D:
		_sentry = weakref(enemy)
		enemy.died.connect(func(_at, _scrap):
			if _sentry != null and _sentry.get_ref() == enemy:
				_sentry = null, CONNECT_ONE_SHOT)


func _retire_sentry(radius: float) -> void:
	_drop_sentry_mark()
	var enemy = _sentry.get_ref() if _sentry != null else null
	_sentry = null
	if _alive(enemy) and _flat(enemy.global_position, lock_centre) > radius:
		enemy.queue_free()


# The director removes ambient reinforcements. A yard has its own authored
# muster, so remove the same crew there before the player reaches the lock.
func stand_down(kind: String) -> void:
	if not yard_ahead() or lock_active():
		return
	row = row.duplicate(true)
	var lock := lock_row()
	if lock.get("sentry", {}).get("kind") == kind:
		lock.erase("sentry")
	var remaining := []
	for wave in _waves():
		var crew: Array = wave.filter(func(member): return member != kind)
		if not crew.is_empty():
			remaining.append(crew)
	lock.waves = remaining


func _waves() -> Array:
	return lock_row().get("waves", [])


func _muster(kinds: Array) -> Array[Dictionary]:
	var stage := int(ctx.run.stage)
	return PackMuster.form(kinds, int(ctx.stages.world_of(stage)), stage)


func wave_count() -> int:
	return _waves().size()


# Lands one wave or the sentry now, around a point.
func call_wave(wave: int, at: Vector3) -> void:
	lock_centre = at
	_wave = wave
	_land_wave()


func call_sentry(at: Vector3) -> void:
	if not lock_row().has("sentry") or not ctx.can_spawn():
		return
	_sentry_landed = true
	_land_sentry(_sentry_spot(at, Vector3.FORWARD), String(lock_row().sentry["kind"]))


func _wave_crew(wave: int) -> Array[Dictionary]:
	return _muster(_waves()[wave] if wave < _waves().size() else [])


func _land_wave() -> void:
	var kinds := _wave_crew(_wave)
	var seq := LOCK_SEQ + int(ctx.run.stage)
	_drop_wave_marks()
	if not ctx.can_spawn() or kinds.is_empty():
		_retire_crew()
		return
	var spots := _wave_spots(_wave)
	for i in kinds.size():
		var enemy = PackMuster.send(ctx.spawner, kinds[i], spots[i])
		if enemy is Node3D:
			enemy.set_meta("pack_seq", seq)
			enemy.set_meta("yard_crew", true)
			_crew.append(enemy)
			enemy.died.connect(func(_at, _scrap): _crew.erase(enemy), CONNECT_ONE_SHOT)
	if _crew.size() != kinds.size():
		_retire_crew()


func _wave_spots(wave: int) -> Array[Vector3]:
	var kinds := _wave_crew(wave)
	var radius := float(lock_row().get("radius_m", 26.0))
	var facing := _facing + WAVE_TURN * wave
	var out: Array[Vector3] = []
	for i in kinds.size():
		var a := facing + (float(i) - (kinds.size() - 1) * 0.5) * CREW_SPREAD / maxf(1.0, kinds.size() - 1) * 2.0
		var spot := lock_centre + Vector3(cos(a), 0.0, sin(a)) * radius * CREW_RING
		out.append(ctx.terrain.drop_point(spot.x, spot.z, 2.4))
	return out


func _mark_wave() -> void:
	_drop_wave_marks()
	_wave_marks = WaveCross.mark(self, _wave_spots(_wave + 1), _wave_wait)


func has_wave_marks() -> bool:
	return _wave_marks != null and is_instance_valid(_wave_marks) and _wave_marks.get_child_count() > 0


func _drop_wave_marks() -> void:
	if _wave_marks != null and is_instance_valid(_wave_marks):
		_wave_marks.free()
	_wave_marks = null


func _retire_crew() -> void:
	lock_state = "spent"
	_drop_wave_marks()
	_drop_sentry_mark()
	for enemy in crew_alive():
		enemy.remove_meta("yard_crew")
	_crew.clear()


func _pay_crew() -> void:
	_retire_crew()
	lock_won = true
	ctx.events.world_fact.emit("yard_won", lock_centre)
	ctx.build.yard_cleared(lock_centre)
	if offers_bell():
		overtime.offer(lock_centre, _facing, lock_row())
	ctx.flow.show_start_card()


# A park has one pot. Where a stay row holds it, the yard offers no bell of its own.
func offers_bell() -> bool:
	var map = ctx.terrain.map()
	return not "park" in map or StayPlace.rows_in(map.park).is_empty()


static func _alive(enemy: Node3D) -> bool:
	return enemy != null and is_instance_valid(enemy) and enemy.is_inside_tree() and not enemy.is_dead()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
