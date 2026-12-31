extends SceneTree
# smoke: timeout=360s fixed-fps=90 (60 and 120 Hz play here too)
# The short fuse (src/world/short_fuse.gd) in the parks the player gets.
# (a) Every park has places, each on open ground with room beside it, away from the start and the beacon; each run gets one.
# (b) Rolling through leaves the roll as it was, lights the charge and calls a pack; passing beside it does nothing.
# (c) A machine broken adds a stick, burns the fuse faster and draws the ring closer.
# (d) A slam breaks what is in the ring and nothing beyond it, and pays each once per stick, at 60, 90 and 120 Hz.
# (e) Held too long it costs a blow and half the scrap, at 60, 90 and 120 Hz after the same time.
# (f) It waits while something carries the ball. A Warden's fight takes it away for nothing.
# (g) Used up it does not come back when the run is continued; closed with the fuse burning it stands again.
# PLANT --plant-shove -> [the frame leaves the roll as it was]
# PLANT --plant-wide -> [a machine beyond the ring stands]
# PLANT --plant-runs-on -> [the fuse waits while a ride carries the ball]
# PLANT --plant-forgets -> [used up it stays away when the run is continued]
# PLANT --plant-in-wall -> [every park: every place is open ground]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Fuse := preload("res://src/world/short_fuse.gd")
const Rows := preload("res://src/world/fuse_rows.gd")
const Posts := preload("res://src/world/survey_posts.gd")

const RATES := [90, 60, 120]
const SCRAP := 200
const WORLD_MASK := 1
const ROOM_M := 9.0
const AWAY_M := 120.0

var _t := T.new("short_fuse_test")
var _game
var _fuse: Fuse


func _initialize() -> void:
	if not _t.refused:
		_run()


func _planted(name: String) -> bool:
	return ("--plant-" + name) in OS.get_cmdline_user_args()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = 23
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	_fuse = _game.world.short_fuse
	for stage in range(1, 7):
		await _enter(stage)
		_places()
	_draws()
	await _enter(1)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _roll_through("%d Hz: " % hz)
		await _slam("%d Hz: " % hz)
		await _late("%d Hz: " % hz, hz)
	Engine.physics_ticks_per_second = 90
	await _ride()
	await _given()
	await _warden()
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _enter(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _ticks(3)
	while _game.flow.state == _game.flow.LAUNCH or not _game.flow.in_stage():
		await physics_frame


func _on_floor(at: Vector2, up := 1.2) -> Vector3:
	return Vector3(at.x, _game.ctx.terrain.height(at.x, at.y) + up, at.y)


# --- (a) ---

func _places() -> void:
	var map = _game.ctx.terrain.map()
	var id := String(map.park.map)
	var rows: Array = Rows.of(id)
	if _planted("in-wall"):
		rows = [{"at": rows[0].at + rows[0].way.orthogonal() * 55.0, "way": rows[0].way}]
	_t.check(id + ": it has more than one place", rows.size() > 1 or _planted("in-wall"))
	var bad := rows.filter(func(row: Dictionary) -> bool: return not _open_ground(row.at, row.way.normalized()))
	_t.check(id + ": every place is open ground", bad.is_empty(), str(bad))
	var clear := Posts.keep_clear(map).map(func(c: Dictionary) -> Dictionary: return c.merged({"r": minf(c.r, 24.0)}, true)) + Posts.machine_lanes(map.park)
	var near := rows.filter(func(row: Dictionary) -> bool:
		return row.at.distance_to(map.spawn) < AWAY_M or row.at.distance_to(map.beacon) < AWAY_M or clear.any(func(c: Dictionary) -> bool: return Posts.near(c, row.at)))
	_t.check(id + ": none is at the start, the beacon, a fight or a lane", near.is_empty(), str(near))


# From two ball's lengths before the frame to as far behind it, and as far to both sides.
func _open_ground(at: Vector2, way: Vector2) -> bool:
	var space: PhysicsDirectSpaceState3D = _fuse.get_world_3d().direct_space_state
	for to: Vector2 in [way * 18.0, way * -18.0, way.orthogonal() * ROOM_M, way.orthogonal() * -ROOM_M]:
		var ray := PhysicsRayQueryParameters3D.create(_on_floor(at, 1.9), _on_floor(at + to, 1.9), WORLD_MASK)
		if not space.intersect_ray(ray).is_empty():
			return false
		for share: float in [0.0, 0.5, 1.0]:
			var spot := at + to * share
			var down := PhysicsRayQueryParameters3D.create(_on_floor(spot, 3.0), _on_floor(spot, -1.5), WORLD_MASK)
			var hit := space.intersect_ray(down)
			if hit.is_empty() or absf(hit.position.y - _on_floor(spot, 0.0).y) > 0.6:
				return false
	return true


func _draws() -> void:
	var seen := {}
	for i in 40:
		seen[Fuse.place(Rows.Parks.PARKS[0].map, hash(i)).at] = true
	_t.eq("runs do not all get the same place", seen.size(), Rows.PLACES[0].size())
	_t.check("a map without places gets none", Fuse.place("spillway", 7).is_empty())


# --- the ball at the frame ---

func _lay() -> void:
	var row: Dictionary = Rows.PLACES[0][0]
	_fuse.lay(row.at, row.way)
	_game.ctx.run.heal(1000.0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _ticks(2)


# Rolls down the middle, or so far `beside` it. Without a `frame` the same way over the bare ground.
func _light(beside := 0.0, framed := true) -> Dictionary:
	await _lay()
	var way := -_fuse.frame.basis.z
	var from := _fuse.frame.origin - way * 6.0 + _fuse.frame.basis.x * beside
	_game.player.reset_to(_on_floor(Vector2(from.x, from.z)), way * 20.0)
	if framed:
		_fuse.lay(Rows.PLACES[0][0].at, Rows.PLACES[0][0].way)
	else:
		_fuse.clear()
	await _ticks(2)
	var hz: float = Engine.physics_ticks_per_second
	var before: Vector3 = _game.player.planar_velocity()
	var most := 0.0
	for i in int(hz * 0.6):
		await physics_frame
		if framed and _planted("shove") and i == int(hz * 0.2):
			_game.player.set_velocity_now(before * 0.6, "plant")
		var now: Vector3 = _game.player.planar_velocity()
		most = maxf(most, before.length() - now.length())
	return {"lost": most, "turned": rad_to_deg(before.angle_to(_game.player.planar_velocity()))}


func _roll_through(at: String) -> void:
	await _light(Fuse.GATE_HALF_M + 4.0)
	_t.eq(at + "beside the frame nothing happens", _fuse.state, "offered")
	var bare := await _light(0.0, false)
	var through := await _light()
	_t.eq(at + "rolling through lights it", _fuse.state, "lit")
	_t.check(at + "the frame leaves the roll as it was", absf(through.lost - bare.lost) < 0.5 and absf(through.turned - bare.turned) < 1.0, "%s, without it %s" % [through, bare])
	var came := func() -> int: return _game.world.director.on_the_way(Fuse.TAG) + get_nodes_in_group("enemy").filter(func(e): return e.get_meta("called_by", "") == Fuse.TAG).size()
	_t.check(at + "and a pack is called", came.call() >= Fuse.PACK - 1, str(came.call()))
	var wide := _fuse.radius()
	var left := _fuse.seconds_left()
	_game.ctx.events.enemy_killed.emit("chaser", Vector3.ZERO, 2)
	_t.eq(at + "a broken machine adds a stick", _fuse.sticks, Fuse.FIRST_STICKS + 1)
	_t.check(at + "draws the ring closer and burns the fuse faster", _fuse.radius() < wide and _fuse.seconds_left() < left)
	for i in 20:
		_game.ctx.events.enemy_killed.emit("chaser", Vector3.ZERO, 2)
	_t.check(at + "the last ring is still wider than a ball", _fuse.radius() > 8.0, str(_fuse.radius()))


# --- (d) ---

func _machine(away: float) -> Node3D:
	var ball: Vector3 = _game.player.shown_position()
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _on_floor(Vector2(ball.x + away, ball.z)))
	enemy.set_physics_process(false)
	return enemy


func _slam(at: String) -> void:
	await _light()
	_game.world.director.call_off(Fuse.TAG)
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _ticks(2)
	var paid := [0, 0]
	var told := func(_at: Vector3, _reach: float, beaten: int, cogs: int): paid.assign([beaten, cogs])
	_fuse.went_off.connect(told)
	var inside := _machine(6.0)
	var beyond := _machine(_fuse.radius() + (-6.0 if _planted("wide") else 6.0))
	var worth: int = inside.scrap_value
	await physics_frame
	_game.ctx.events.slammed.emit(_game.player.shown_position(), 0.8, 1.0)
	_fuse.went_off.disconnect(told)
	_t.check(at + "the slam breaks a machine in the ring", not is_instance_valid(inside) or inside.is_dead())
	_t.check(at + "a machine beyond the ring stands", is_instance_valid(beyond) and not beyond.is_dead())
	_t.eq(at + "it pays once per stick", paid, [1, roundi(worth * Fuse.FIRST_STICKS * float(_game.flow.stage_def().get("kill_scrap", 1.0)))])
	_t.eq(at + "and is used up", _fuse.state, "spent")


# --- (e) ---

func _late(at: String, hz: int) -> void:
	await _light()
	_game.world.director.call_off(Fuse.TAG)
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	var run = _game.ctx.run
	run.add_scrap(SCRAP, _game.player.shown_position())
	var had: float = run.mass
	var left := _fuse.seconds_left()
	var steps := 0
	while _fuse.state == "lit" and steps < hz * 20:
		had = run.mass
		await physics_frame
		steps += 1
	_t.near(at + "it goes off when the rope is burnt down", float(steps) / hz, left, 0.1)
	_t.near(at + "and tears off half the scrap", run.mass / had, 0.5, 0.04)
	_t.check(at + "the ball lives", run.alive())


# --- (f) ---

func _ride() -> void:
	await _light()
	var left := _fuse.fuse_left
	if not _planted("runs-on"):
		_game.ctx.carry.ride("test", true)
	await _ticks(90)
	_t.near("the fuse waits while a ride carries the ball", _fuse.fuse_left, left, 0.05)
	_game.ctx.carry.ride("test", false)
	await _ticks(90)
	_t.near("and burns on after it", _fuse.fuse_left, left - 1.0, 0.1)


func _warden() -> void:
	await _light()
	var had: float = _game.ctx.run.mass
	_game.ctx.events.warden_engaged.emit(1)
	_t.eq("a Warden's fight takes it away", _fuse.state, "")
	_t.near("for nothing", _game.ctx.run.mass, had, 0.01)


# --- (g) ---

func _given() -> void:
	_game.ctx.calm = false
	_game.ctx.given.begin()
	_fuse.stand(1)
	_t.eq("a park stands one up", _fuse.state, "offered")
	_game.ctx.calm = true
	await _light()
	_t.check("closed with the fuse burning it stands again", not _game.ctx.given.taken(Fuse.GIVEN))
	_game.ctx.events.slammed.emit(_game.player.shown_position(), 0.8, 1.0)
	if _planted("forgets"):
		_game.ctx.given.begin()
	_game.ctx.calm = false
	_fuse.stand(1)
	_t.eq("used up it stays away when the run is continued", _fuse.state, "")
	_game.ctx.calm = true
