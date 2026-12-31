# smoke: solo timeout=600s fixed-fps=360
# PLANT --plant-own-reckoning -> [floor, 0 m/s, 60 Hz: every arrow points one way]
# PLANT --plant-middle-only -> [wall, 0 m/s, 60 Hz: on the wall the arrow is there]
# PLANT --plant-key-always -> [60 Hz, view 90 degrees off, key free: the boost key shows only where a press leads out]
extends SceneTree

# In a red mark every sign shows one way out: the arrow on the floor, the arrow at the ball (danger_mark.gd, or
# stop_ring.gd while hits are booked on a slow ball), and the lane the pack leaves open (landing_book.gd). The dashes of
# stop_warning.gd stay away. A real Game on stage 1, a red ring over the ball at 0, 5 and 11 m/s, on the floor and up a
# wall, a barrel on one side, at 60, 90 and 120 Hz. Up the wall the arrow is there ALLOWED_S after the ball touches red.
# The big boost key at the ball shows only while a press would take the ball out.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const StopRing := preload("res://src/ui/stop_ring.gd")
const DangerMark := preload("res://src/ui/danger_mark.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const WARN := 1.4
const RING_M := 6.0
const WITHIN := deg_to_rad(15.0)
const TURNED := deg_to_rad(60.0)
const ALLOWED_S := 0.1
const LANE_OFF := deg_to_rad(30.0)
const WALL_UP := Vector2(0.35, 0.72)

var _t := T.new("one_way_out_signs_test")
var _game
var _source := Intent.Scripted.new()
var _frame := _LastInFrame.new()
var _own := OS.get_cmdline_user_args().has("--plant-own-reckoning")


# Runs last in every frame. Before that the camera may stand where its arm's physics put it, a place nobody sees.
class _LastInFrame extends Node:
	signal ended

	func _init() -> void:
		process_priority = 4096

	func _process(_delta: float) -> void:
		ended.emit()


# The ring as it was: it reckons a way of its own.
class _OwnReckoning:
	var camera
	var player
	var flow
	var combat = self
	var way := Vector3.ZERO

	func open_way() -> Vector3:
		return way


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	root.add_child(_frame)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(3)
	_game.world.process_mode = Node.PROCESS_MODE_DISABLED
	if OS.get_cmdline_user_args().has("--plant-middle-only"):
		_game.combat.near_miss.ground = Callable()
	var floor_at := _place(func(up: Vector3) -> bool: return up.y > 0.995)
	var wall_at := _place(func(up: Vector3) -> bool: return up.y > WALL_UP.x and up.y < WALL_UP.y)
	@warning_ignore("return_value_discarded")
	_t.eq("the ring round the ball knows the other marks beside it", _game.hud.stop_ring.beside, [_game.hud.danger_mark, _game.hud.hurt_mark])
	_t.check("stage 1 has an open floor and a wall to ride", floor_at.is_finite() and wall_at.is_finite(), "%s, %s" % [floor_at, wall_at])
	if floor_at.is_finite() and wall_at.is_finite():
		for hz in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			Engine.max_physics_steps_per_frame = 8
			for speed in [0.0, 5.0, 11.0]:
				await _case("floor", floor_at, speed, hz)
				await _case("wall", wall_at, speed, hz)
			await _boost_key(floor_at, hz)
			await _on_a_mount(floor_at, hz)
	_frame.free()
	_game.free()
	quit(_t.verdict())


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _up(x: float, z: float) -> Vector3:
	var land = _game.ctx.terrain
	return Vector3(land.height(x - 0.5, z) - land.height(x + 0.5, z), 1.0, land.height(x, z - 0.5) - land.height(x, z + 0.5)).normalized()


# A place where the ground leans as asked for 3 m around, and nothing stands over it.
func _place(leans: Callable) -> Vector3:
	var land = _game.ctx.terrain
	var space: PhysicsDirectSpaceState3D = _game.player.get_world_3d().direct_space_state
	for z in range(20, 140, 4):
		for x in range(-100, 101, 2):
			var fits := true
			for off: Vector2 in [Vector2.ZERO, Vector2(1.5, 0.0), Vector2(-1.5, 0.0), Vector2(0.0, 3.0), Vector2(0.0, -3.0)]:
				fits = fits and leans.call(_up(x + off.x, z + off.y))
			if not fits:
				continue
			var at := Vector3(x, land.height(x, z), z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12.0, at + Vector3.DOWN, 1))
			if not hit.is_empty() and absf(hit["position"].y - at.y) < 0.2:
				return at
	return Vector3.INF


func _case(where: String, at: Vector3, speed: float, hz: int) -> void:
	var up := _up(at.x, at.z)
	var along := Vector3(0.0, 0.0, 1.0)
	# Up a wall it rolls into the mark from below, as a ball does that is on its way up.
	if where == "wall":
		along = (Vector3.UP - up * up.y).normalized()
	var start := at + up * (Tuning.RADIUS + 0.05)
	var barrel := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CylinderShape3D.new()
	shape.shape.radius = 1.4
	shape.shape.height = 3.0
	barrel.add_child(shape)
	var side := along.cross(up).normalized()
	barrel.position = at + side * 4.0 + Vector3.UP * 1.0
	_game.add_child(barrel)
	# The camera catches up, and the ball counts as stopped.
	for i in int(1.3 * hz):
		_game.player.reset_to(start)
		await physics_frame
	_game.player.reset_to(start, along * speed)
	var out := Vector3(up.x, 0.0, up.z).normalized() if where == "wall" else side
	# Up a wall the mark's lower edge lies between the ball's middle and the spot where it touches.
	var centre: Vector3 = at + (out * -(RING_M - 0.3) if where == "wall" else out * -1.5)
	var mark: Node3D = Telegraph.ring(_game.combat, _game.ctx.terrain, Threat.Type.INSTANT, centre, RING_M)
	var striker := Node3D.new()
	_game.add_child(striker)
	striker.global_position = at + along * 8.0 + Vector3.UP
	LandingBook.claim(striker, WARN)
	var ring = _game.hud.stop_ring
	var own := _OwnReckoning.new()
	if _own:
		own.camera = _game.camera
		own.player = _game.player
		own.flow = _game.flow
		ring.game = own
	var sides := []
	var worst := 0.0
	var signs := 0
	var apart := []
	var dashes := 0
	var lane_off := 0.0
	var bare := 0
	var longest_bare := 0
	var touched := 0
	for tick in int(WARN * hz):
		mark.set_progress(float(tick) / hz / WARN)
		await physics_frame
		await _frame.ended
		var ball: Vector3 = _game.player.shown_position()
		var escape: Dictionary = _game.combat.near_miss.escape()
		var way: Vector3 = escape.get("dir", Vector3.ZERO)
		own.way = -way
		if _touches(mark, ball):
			touched += 1
			bare = bare + 1 if way == Vector3.ZERO else 0
			longest_bare = maxi(longest_bare, bare)
		else:
			bare = 0
		if way == Vector3.ZERO:
			continue
		if sides.is_empty() or sides[-1].angle_to(way) > TURNED:
			sides.append(way)
		var paint: MeshInstance3D = _game.combat.near_miss.get_node("WayOutPaint")
		if not paint.visible or paint.mesh.get_surface_count() == 0:
			continue
		var painted: Vector3 = paint.mesh.get_aabb().get_center() - ball
		painted = Vector3(painted.x, 0.0, painted.z).normalized()
		var cam: Camera3D = _game.camera.cam
		var shown := Vector2.ZERO
		var wanted := Vector2.ZERO
		if ring.shown():
			shown = ring.way
			wanted = StopRing.ground_dir(cam, ball, ball + painted)
		elif _game.hud.danger_mark.visible:
			shown = _game.hud.danger_mark.way
			wanted = DangerMark.screen_dir(cam, ball, ball + painted * 3.0)
		if shown != Vector2.ZERO and wanted != Vector2.ZERO:
			signs += 1
			var off := absf(shown.angle_to(wanted))
			worst = maxf(worst, off)
			if off > WITHIN:
				apart.append([tick, "ring" if ring.shown() else "mark", shown.snappedf(0.01), wanted.snappedf(0.01), way.snappedf(0.01), painted.snappedf(0.01)])
		dashes += int(_game.hud.stop_warning.get_node("WayOut").mesh.get_surface_count() > 0)
		if LandingBook.exit_open():
			lane_off = maxf(lane_off, absf(angle_difference(LandingBook.exit_yaw(), atan2(way.x, way.z))))
	var name := "%s, %d m/s, %d Hz" % [where, int(speed), hz]
	_t.check("%s: every arrow points one way" % name, signs > 0 and worst <= WITHIN, "%d looks, worst %.0f degrees, %d apart: %s" % [signs, rad_to_deg(worst), apart.size(), apart.slice(0, 4)])
	_t.check("%s: it changes at most once" % name, sides.size() in [1, 2], str(sides))
	_t.check("%s: no dashes beside the floor arrow, and the pack leaves that side open" % name, dashes == 0 and lane_off <= LandingBook.EXIT_TURN + 0.01, "%d, %.0f degrees" % [dashes, rad_to_deg(lane_off)])
	_t.check("%s: %s" % [name, "on the wall the arrow is there" if where == "wall" else "the arrow is there"], touched > 0 and longest_bare <= ceili(ALLOWED_S * hz), "%d of %d ticks in red without" % [longest_bare, touched])
	ring.game = _game
	LandingBook.cancel(striker)
	mark.free()
	striker.free()
	barrel.free()
	await _frames(2)


# A slow ball in the red. The view is turned so far off the way out, and the key for that way is held or not. The lane the
# pack leaves may lie LANE_OFF beside the arrow: the key goes by the arrow, which is what the player sees.
func _boost_key(at: Vector3, hz: int) -> void:
	var start := at + Vector3.UP * (Tuning.RADIUS + 0.05)
	var out := Vector3.RIGHT
	var rows := [[0.0, false, true], [90.0, false, false], [90.0, true, true], [40.0, false, true, -LANE_OFF], [65.0, false, false, LANE_OFF]]
	if hz == 60:
		rows.append_array([[30.0, false, true], [-30.0, false, true], [70.0, false, false], [180.0, false, false]])
	for row: Array in rows:
		_source.hold.erase("move")
		for i in int(1.3 * hz):
			_game.player.reset_to(start)
			_game.camera.snap(out.rotated(Vector3.UP, deg_to_rad(row[0])))
			await physics_frame
		if row.size() > 3:
			LandingBook.lead_out(out.rotated(Vector3.UP, row[3]))
		var mark: Node3D = Telegraph.ring(_game.combat, _game.ctx.terrain, Threat.Type.INSTANT, at - out * 2.5, RING_M)
		var striker := Node3D.new()
		_game.add_child(striker)
		striker.global_position = at + Vector3(0.0, 1.0, 8.0)
		LandingBook.claim(striker, WARN)
		if row[1]:
			_source.hold["move"] = Vector2.RIGHT
		var warned := 0
		var shown := 0
		var lane := 0.0
		for tick in int(WARN * hz) - 2:
			mark.set_progress(float(tick) / hz / WARN)
			await physics_frame
			await _frame.ended
			if not LandingBook.exit_open() or not LandingBook.stopped() or not _game.hud.stop_ring.shown():
				continue
			warned += 1
			lane = maxf(lane, absf(angle_difference(LandingBook.exit_yaw(), atan2(out.x, out.z))))
			var key: bool = _game.hud.stop_warning.urgent == "boost"
			shown += int(key or OS.get_cmdline_user_args().has("--plant-key-always"))
		_source.hold.erase("move")
		if row.size() > 3:
			_t.check("%d Hz, view %d degrees off: the pack's lane lies beside the arrow" % [hz, int(row[0])], lane > LANE_OFF * 0.8, "%.0f degrees" % rad_to_deg(lane))
		_t.check("%d Hz, view %d degrees off, key %s: the boost key shows only where a press leads out" % [hz, int(row[0]), "held" if row[1] else "free"],
			warned > 0 and (shown > 0 if row[2] else shown == 0), "%d of %d ticks, press goes %s, way %s" % [shown, warned, _game.player.boost_heading().snappedf(0.01), _game.combat.open_way().snappedf(0.01)])
		LandingBook.cancel(striker)
		mark.free()
		striker.free()
		await _frames(2)


# A ball that hangs on a mount in the red leaves by its launch: ring and lane go that way, and no arrow lies on the floor.
func _on_a_mount(at: Vector3, hz: int) -> void:
	var start := at + Vector3.UP * (Tuning.RADIUS + 0.05)
	for i in int(1.3 * hz):
		_game.player.reset_to(start)
		await physics_frame
	var mark: Node3D = Telegraph.ring(_game.combat, _game.ctx.terrain, Threat.Type.INSTANT, at - Vector3.RIGHT * 2.5, RING_M)
	mark.set_progress(0.2)
	var striker := Node3D.new()
	_game.add_child(striker)
	striker.global_position = at + Vector3(0.0, 1.0, 8.0)
	LandingBook.claim(striker, WARN)
	var paint: MeshInstance3D = _game.combat.near_miss.get_node("WayOutPaint")
	await _frames(int(0.2 * hz))
	await _frame.ended
	_t.check("%d Hz, off the mount: the arrow on the floor is there" % hz, paint.visible)
	# The book as a mount leaves it, asked before the next tick reads the ball again.
	LandingBook.watch(start, 0.0, true, 1, false)
	LandingBook.choose_exit(Vector3.LEFT * 20.0, [], Callable())
	paint._process(0.0)
	_t.check("%d Hz, on a mount: the ring points where the launch goes" % hz, _game.combat.open_way().angle_to(Vector3.LEFT) < 0.01, str(_game.combat.open_way()))
	_t.check("%d Hz, on a mount: no other arrow on the floor" % hz, not paint.visible)
	LandingBook.cancel(striker)
	mark.free()
	striker.free()
	await _frames(2)


# Whether the ball rests on the red: its nearest spot of the ground lies in the mark.
func _touches(mark: Node3D, ball: Vector3) -> bool:
	var up := _up(ball.x, ball.z)
	var gap: float = (ball.y - _game.ctx.terrain.height(ball.x, ball.z)) * up.y
	return mark.contains(ball) or gap < Tuning.RADIUS + 0.3 and mark.contains(ball - up * gap)
