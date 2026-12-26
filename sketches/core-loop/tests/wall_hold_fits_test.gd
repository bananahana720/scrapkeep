extends SceneTree
# smoke: solo fixed-fps=60 timeout=600s (all six parks are entered, one after the other)

# A wall hold hangs the ball only where the whole ball has room above the ground, and a shot from there never ends under
# the world. Asked at the foot of what is steep near the ways of all six parks, and played at the places where the ball
# does not fit at the usual distance from the face, mostly under faces that lean over it. Everywhere else the ball hangs
# where it always did.
# A jump from a hold never goes lower than the look, whichever way the player looks, and is as fast as ever.
# A kick off the same walls in the air keeps the same rule.
# Looking a little beside straight away sends the ball nearly the same way.
# PLANT --plant-usual-place -> [park_dam: the ball has room wherever it hangs]: the ball hangs at the usual distance, whatever is there.
# PLANT --plant-low-jump -> [no jump goes lower than the look], [no kick goes lower than the look]: a jump or a kick straight away from a face that slopes back goes down along it.

const Augments := preload("res://src/movement/augments.gd")
const Game := preload("res://src/game.gd")
const GraphLoader := preload("res://src/world/park/park_graph.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Survey := preload("res://tools/qa/drawn_without_body.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WonRun := preload("res://tests/support/won_run.gd")

const RATES := [60, 90, 120]
const WAYS := 6000
const LOOK_M := 8.0
# From the ball's skin to the face.
const GAP_M := 0.3
const PLAYED := 4
const LOOKS := 48
const JUMPS := 2
const BESIDE_DEG := 7.0
const NEAR_DEG := 20.0
const KICK_UP_M := 2.0
const KICK_IN := 20.0
const LEVEL := 0.001
const HOLD_S := 0.5
const CHARGE_S := 0.3
const FLY_S := 1.5
# A ball that lies on the ground touches it.
const SLACK_M := 0.1
const DEEP_M := 200.0
# A solid body that leans over a ball on the ground, as a machine's skirt does: the way out of its face points down.
const LEAN_MAP := "park_dam"
const LEAN_AT := Vector2(-27.7, 590.0)
# Below whatever stands over the yard.
const LEAN_TOP := 3.0
const LEAN_OUT := Vector3(0.0, -0.577, 0.8167)
const LEAN_M := 1.3

var _t := T.new("wall_hold_fits_test")
var _game
var _space: PhysicsDirectSpaceState3D
var _ball := SphereShape3D.new()
var _usual := false
var _low := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_usual = T.plant_active("--plant-usual-place")
	_low = T.plant_active("--plant-low-jump")
	_ball.radius = Tuning.RADIUS - SLACK_M
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	if not _t.check("the game loads", await WonRun.until(_game, func(): return _game.flow != null and _game.gameplay_ready())):
		quit(_t.verdict())
		return
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.player.fit_class(ClassDef.by_id("pylon_engineer"))
	var cramped := 0
	for def: Dictionary in Parks.DEFS:
		_game.run.set_max_hp(99999.0)
		if def["stage"] != 1:
			_game.flow.enter_stage(def["stage"], Vector3.ZERO, false)
		if not _t.check("%s is built" % def["map"], await Survey.whole(_game, def["stage"])):
			continue
		await WonRun.frames(_game, 30)
		cramped += await _park(def["map"])
		if def["map"] == LEAN_MAP:
			await _leaning()
	_t.check("places where the usual distance does not fit were found", cramped > 0, str(cramped))
	Engine.physics_ticks_per_second = 90
	_game.free()
	quit(_t.verdict())


func _park(map: String) -> int:
	_space = _game.player.get_world_3d().direct_space_state
	var feet := _feet(map)
	var held := 0
	var moved := 0
	var wrong := []
	var down := []
	var refused := 0
	var cramped := []
	var low := []
	var low_away := 0
	var sloping := []
	var was_low := 0
	var turned := 0
	var kicks_low := []
	var kicks_were_low := 0
	var kicks_turned := 0
	var kicks_in := 0
	for foot: Vector3 in feet:
		var face := _steepest(foot)
		if face.is_empty():
			continue
		var usual: Vector3 = face["point"] + face["normal"] * Augments.MOUNT_OFFSET
		var spot := Augments.mount_face(_game.player.kit, _space, foot)
		var free := _free(foot, usual)
		if not free:
			cramped.append(foot)
		if spot.is_empty():
			refused += 1
			moved += int(free)
			continue
		held += 1
		var at: Vector3 = usual if _usual else spot.get("at", usual)
		if not _free(foot, at):
			wrong.append(foot.snapped(Vector3.ONE * 0.1))
		elif free and not at.is_equal_approx(usual):
			moved += 1
		var into := -Vector3(face["normal"].x, 0.0, face["normal"].z).normalized()
		if Augments.mount_exit_direction(face["normal"], Basis.looking_at(into)).y <= 0.0:
			down.append(foot.snapped(Vector3.ONE * 0.1))
		if face["normal"].y > 0.1 and face["normal"].y < Augments.WALKABLE_Y:
			sloping.append(foot)
		for i in LOOKS:
			var look := Basis.looking_at((-into).rotated(Vector3.UP, TAU * i / LOOKS))
			var before := _before(face["normal"], look)
			var jump := before if _low else Augments.mount_exit_direction(face["normal"], look)
			if before.y < -LEVEL:
				was_low += 1
				if i == 0:
					low_away += 1
			elif jump.distance_to(before) > 2.0 * LEVEL:
				turned += 1
			if jump.y < -LEVEL:
				low.append(foot.snapped(Vector3.ONE * 0.1))
			var kick_before := Augments.eject_direction(face["normal"], look)
			var kick := kick_before if _low else Augments.wall_jump_direction(face["normal"], look)
			if kick_before.y < -LEVEL:
				kicks_were_low += 1
			elif kick.distance_to(kick_before) > 2.0 * LEVEL:
				kicks_turned += 1
			if kick.y < -LEVEL:
				kicks_low.append(foot.snapped(Vector3.ONE * 0.1))
			kicks_in += int(kick.dot(face["normal"]) <= 0.0)
	_t.check("%s: no wall in reach is refused" % map, refused == 0, "%d of %d refused" % [refused, held + refused])
	print("HOLD %s: %d feet, %d hold, %d places cramped at the usual distance, %d refused" % [map, feet.size(), held, cramped.size(), refused])
	_t.check("%s: the ball has room wherever it hangs" % map, held > 0 and wrong.is_empty(), "%d of %d without, %s" % [wrong.size(), held, wrong.slice(0, 6)])
	_t.check("%s: where it had room it hangs as before" % map, moved == 0, "%d moved" % moved)
	print("JUMP %s: straight away %d of %d went down before, all looks %d of %d" % [map, low_away, held, was_low, held * LOOKS])
	_t.check("%s: no jump goes lower than the look" % map, low.is_empty(), "%d of %d lower, %s" % [low.size(), held * LOOKS, low.slice(0, 6)])
	_t.check("%s: every other jump goes where it went" % map, turned == 0, "%d turned" % turned)
	print("KICK %s: all looks %d of %d went down before, %d others turned off a face that leans over" % [map, kicks_were_low, held * LOOKS, kicks_turned])
	_t.check("%s: no kick goes lower than the look" % map, kicks_low.is_empty(), "%d of %d lower, %s" % [kicks_low.size(), held * LOOKS, kicks_low.slice(0, 6)])
	_t.check("%s: every kick leaves the wall" % map, kicks_in == 0, "%d into it" % kicks_in)
	_t.check("%s: a level look at the face shoots no ball down" % map, down.is_empty(), "%d of %d down, %s" % [down.size(), held, down.slice(0, 6)])
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for i in mini(PLAYED, cramped.size()):
			await _play(map, cramped[i * cramped.size() / mini(PLAYED, cramped.size())], hz)
		for i in mini(JUMPS, sloping.size()):
			var foot: Vector3 = sloping[i * sloping.size() / mini(JUMPS, sloping.size())]
			var straight: Vector3 = await _jump_away(map, foot, hz)
			var beside: Vector3 = await _jump_away(map, foot, hz, BESIDE_DEG)
			_t.check("%s, %d Hz, %d degrees beside straight away at %s: nearly the same way" % [map, hz, BESIDE_DEG, foot.snapped(Vector3.ONE * 0.1)],
					straight.angle_to(beside) < deg_to_rad(NEAR_DEG), "%.1f degrees apart" % rad_to_deg(straight.angle_to(beside)))
			await _kick_away(map, foot, hz)
	return cramped.size()


# Where a jump went before it was kept from going lower than the look.
func _before(normal: Vector3, look: Basis) -> Vector3:
	if normal.y >= Augments.WALKABLE_Y:
		return Augments.mount_exit_direction(normal, look)
	var out := Vector3(normal.x, 0.0, normal.z).normalized()
	return Augments.eject_direction(out if normal.y < 0.0 else normal, look)


func _jump_away(map: String, foot: Vector3, hz: int, beside := 0.0) -> Vector3:
	var player = _game.player
	var kit = player.kit
	kit.mounted = false
	kit.mount_block = 0.0
	player.source.hold = {}
	player.reset_to(foot, Vector3.ZERO)
	await physics_frame
	player.source.press = {"mount_pressed": true}
	for i in int(HOLD_S * hz):
		await physics_frame
		if kit.mounted:
			_game.camera.yaw = atan2(-kit.mount_normal.x, -kit.mount_normal.z) + deg_to_rad(beside)
	var normal: Vector3 = kit.mount_normal
	var hung: bool = kit.mounted
	player.source.press = {"jump_pressed": true}
	for i in hz:
		await physics_frame
		if not kit.mounted:
			break
	var shot: Vector3 = kit.dismount_velocity
	var jump: float = player.tuning.f("jump_speed")
	_t.check("%s, %d Hz, jump %d degrees beside straight away at %s: not lower than the look, not slower" % [map, hz, beside, foot.snapped(Vector3.ONE * 0.1)],
			hung and not kit.mounted and shot.y >= -LEVEL * shot.length() and shot.length() >= jump - 0.01 and shot.normalized().dot(normal) > 0.5,
			"hung %s, %.1f m/s, %.1f degrees up" % [hung, shot.length(), rad_to_deg(asin(clampf(shot.normalized().y, -1.0, 1.0)))])
	return shot


func _leaning() -> void:
	var ground := _ray(Vector3(LEAN_AT.x, LEAN_TOP, LEAN_AT.y), Vector3(LEAN_AT.x, -20.0, LEAN_AT.y))
	if not _t.check("the yard has ground", not ground.is_empty(), "%s" % ground.get("position")):
		return
	var foot: Vector3 = ground["position"] + Vector3.UP * (Tuning.RADIUS + 0.05)
	_t.check("the ball has room in the yard", _free(foot, foot), "%s" % foot)
	var body := AnimatableBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(8.0, 4.0, 2.0)
	body.add_child(shape)
	_game.player.get_parent().add_child(body)
	body.global_transform = Transform3D(Basis.looking_at(-LEAN_OUT), foot + Vector3.FORWARD * LEAN_M - LEAN_OUT)
	await physics_frame
	await physics_frame
	var face := _steepest(foot)
	if _t.check("the body leans over the ball", not face.is_empty() and face["normal"].y < -0.5, "%s" % face):
		_t.check("the usual distance is in the ground there", not _free(foot, face["point"] + face["normal"] * Augments.MOUNT_OFFSET))
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _play("under a leaning body", foot, hz)
	body.free()


# Free places for a ball on the ground, a hand's width from something steep.
func _feet(map: String) -> Array:
	var graph = GraphLoader.read("res://assets/park/%s/graph.bin" % map)
	var step: int = maxi(1, graph.node_count() / WAYS)
	var seen := {}
	for n in range(0, graph.node_count(), step):
		if graph.flags(n) & GraphLoader.OPEN == 0 or not is_finite(graph.d_from[n]):
			continue
		var from: Vector3 = graph.position(n) + Vector3.UP * (Tuning.RADIUS + 0.05)
		if not _free(from, from):
			continue
		for i in Augments.FACE_RAYS:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / Augments.FACE_RAYS)
			var hit := _ray(from, from + way * LOOK_M)
			if hit.is_empty() or absf(hit["normal"].y) >= Augments.FACE_MAX_TILT:
				continue
			var near: Vector3 = hit["position"] - way * (Tuning.RADIUS + GAP_M)
			var ground := _ray(near, near + Vector3.DOWN * 4.0)
			if ground.is_empty():
				continue
			var foot: Vector3 = ground["position"] + Vector3.UP * (Tuning.RADIUS + 0.05)
			var key := Vector3i((foot / 1.5).floor())
			if not seen.has(key) and _free(from, foot):
				seen[key] = foot
	return seen.values()


# The face that a hold takes, by itself, so that a hold that was refused is seen too.
func _steepest(foot: Vector3) -> Dictionary:
	var best := {}
	for i in Augments.FACE_RAYS:
		var way := Vector3(cos(TAU * i / Augments.FACE_RAYS), 0.0, sin(TAU * i / Augments.FACE_RAYS))
		var hit := _ray(foot, foot + way * (Tuning.RADIUS + Augments.FACE_REACH))
		if hit.is_empty() or absf(hit["normal"].y) >= Augments.FACE_MAX_TILT:
			continue
		if best.is_empty() or absf(hit["normal"].y) < absf(best["normal"].y):
			best = {"point": hit["position"], "normal": hit["normal"]}
	return best


func _play(map: String, foot: Vector3, hz: int) -> void:
	var player = _game.player
	var kit = player.kit
	kit.mounted = false
	kit.mount_block = 0.0
	player.source.hold = {}
	player.reset_to(foot, Vector3.ZERO)
	await physics_frame
	player.source.press = {"mount_pressed": true}
	var bad := ""
	var hung := false
	for i in int(HOLD_S * hz):
		await physics_frame
		if kit.mounted and _usual:
			kit.mount_point = kit.mount_face + kit.mount_normal * Augments.MOUNT_OFFSET
		hung = hung or kit.mounted
		if kit.mounted and i > 2 and bad == "" and not _free(foot, player.ball_position()):
			bad = "hangs without room at %s" % player.ball_position()
	player.source.press = {"jump_pressed": true}
	player.source.hold = {"jump_held": true}
	for i in int(CHARGE_S * hz):
		await physics_frame
	player.source.hold = {}
	for i in int(FLY_S * hz):
		await physics_frame
		var at: Vector3 = player.ball_position()
		if bad == "" and _ray(at, at + Vector3.DOWN * DEEP_M).is_empty():
			bad = "nothing under it at %s" % at
	_t.check("%s, %d Hz, held at %s: it stays over the ground" % [map, hz, foot.snapped(Vector3.ONE * 0.1)], bad == "", bad if bad != "" else ("hung" if hung else "did not hang"))


func _free(from: Vector3, at: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _ball
	query.transform.origin = at
	query.collision_mask = Augments.WORLD_MASK
	return _space.intersect_shape(query, 1).is_empty() and (from == at or _ray(from, at).is_empty())


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Augments.WORLD_MASK))


# In the air beside the wall, rolling into it, Space pressed with the look straight away from it.
func _kick_away(map: String, foot: Vector3, hz: int) -> void:
	var player = _game.player
	var kit = player.kit
	var face := _steepest(foot + Vector3.UP * KICK_UP_M)
	if face.is_empty() or not _free(foot, foot + Vector3.UP * KICK_UP_M):
		print("NO KICK %s at %s: nothing steep above it" % [map, foot.snapped(Vector3.ONE * 0.1)])
		return
	var out := Vector3(face["normal"].x, 0.0, face["normal"].z).normalized()
	kit.mounted = false
	kit.vault_faces.clear()
	player.source.hold = {}
	_game.camera.yaw = atan2(-out.x, -out.z)
	player.reset_to(foot + Vector3.UP * KICK_UP_M, -out * KICK_IN)
	await physics_frame
	player.source.press = {"jump_pressed": true}
	var fired := false
	var shot := Vector3.ZERO
	for i in 6:
		await physics_frame
		if not kit.vault_faces.is_empty():
			fired = true
			shot = player.state.velocity
			break
	var fall: float = 40.0 / hz
	_t.check("%s, %d Hz, kick straight away at %s: not lower than the look, not slower" % [map, hz, foot.snapped(Vector3.ONE * 0.1)],
			fired and shot.y >= -fall and shot.length() >= KICK_IN - 1.0 and shot.dot(out) > 0.0,
			"fired %s, %.1f m/s, %.1f degrees up" % [fired, shot.length(), rad_to_deg(asin(clampf(shot.normalized().y, -1.0, 1.0)))])
