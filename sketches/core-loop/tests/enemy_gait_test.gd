extends SceneTree

# A walking crew turns its model to watch the ball, leans with its weight and steps instead of
# sliding (enemy_gait.gd, W1-82); it notices a crewmate going down and the ball being hit (W1-85);
# and its death pieces land (enemy_motion.gd, W1-86). All of it is on the model's pivot: the body's yaw and colliders do not
# move, a commit snap leaves the model's heading continuous and closes within the wind-up, and a
# headless run (tests, bots) or reduced motion keeps the old exact body.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyGait := preload("res://src/presentation/enemy_gait.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Combat := preload("res://src/combat/combat.gd")
const Counter := preload("res://src/combat/counter.gd")
const PitJaw := preload("res://src/combat/pit_jaw.gd")
const FloorRule := preload("res://src/combat/floor_rule.gd")
const T := preload("res://tests/support/t.gd")

var _game
var _t := T.new("enemy_gait_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_unit()
	_grounding()
	await _boot()
	await _headless_off()
	EnemyMotion.headless_idle = true
	for kind in ["anchor_crew", "deflector"]:
		await _own_heading(kind)
	await _keeps_to_mark()
	await _forgets_old_mark()
	await _walking()
	EnemyMotion.headless_idle = false
	quit(_t.verdict())


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _spawn(kind: String, at: Vector3):
	var enemy = _game.combat.spawn_enemy(kind, at)
	enemy.hp = 100000.0
	# Hold its attack so the whole read is the walk.
	enemy._rest = 999.0
	return enemy


func _shapes(enemy: Node) -> Array:
	var out := []
	for child in enemy.get_children():
		if child is CollisionShape3D:
			out.append(child.transform)
	return out


func _heading(enemy: Node3D) -> float:
	return enemy.rotation.y + enemy._gait.yaw()


# The module alone: the turn rate, a commit snap kept continuous and closed, reduced motion.
func _unit() -> void:
	EnemyMotion.headless_idle = true
	var body := Node3D.new()
	root.add_child(body)
	var gait := EnemyGait.new()
	var dt := 1.0 / 60.0
	for i in 10:
		gait.aim(2.0)
		gait.step(dt, body, Vector3.ZERO, 0.6)
	# A wind-up drops a glance and holds its heading; it never snaps back to the body.
	var wound := EnemyGait.new()
	for i in 10:
		wound.aim(1.0)
		wound.step(dt, body, Vector3.ZERO, 0.6)
	var held := wound.yaw()
	wound.glance(-1.5)
	wound.hold()
	for i in 20:
		wound.step(dt, body, Vector3.ZERO, 0.6)
	_t.check("a wind-up drops the glance and holds its heading", absf(wound.yaw() - held) < 0.001 and held > 0.5, "%.3f -> %.3f rad" % [held, wound.yaw()])
	_t.check("turns at its rate, never snaps", absf(gait.yaw() - EnemyGait.TURN_RATE * dt * 10.0) < 0.001, "%.3f rad after 10 ticks toward 2.0" % gait.yaw())
	for i in 60:
		gait.aim(1.0)
		gait.step(dt, body, Vector3.ZERO, 0.6)
	_t.check("reaches its aim", absf(gait.yaw() - 1.0) < 0.001, "%.3f rad" % gait.yaw())
	# The commit faces the led aim, half a radian past where the model was watching.
	body.rotation.y = 1.5
	gait.committed()
	gait.step(dt, body, Vector3.ZERO, 0.6)
	var after_snap := body.rotation.y + gait.yaw()
	var one_ease := 0.5 * (1.0 - exp(-dt / EnemyGait.CATCH))
	_t.check("a commit snap eases the model's heading, never jumps", after_snap >= 1.0 and after_snap - 1.0 <= one_ease + 0.001, "heading %.4f rad, one tick's ease %.4f" % [after_snap, one_ease])
	var ticks := 0
	while absf(gait.yaw()) > deg_to_rad(1.0) and ticks < 60:
		gait.step(dt, body, Vector3.ZERO, 0.6)
		ticks += 1
	_t.check("the model closes on the committed yaw inside the wind-up", ticks * dt <= 0.15, "%d ticks" % ticks)
	gait.aim(1.0)
	body.rotation.y = 0.0
	var lean := 0.0
	var lift := 0.0
	for i in 150:
		gait.step(dt, body, Vector3(0.0, 0.0, 3.8) if i < 45 else Vector3.ZERO, 0.6)
		lean = maxf(lean, gait.tilt.basis.get_rotation_quaternion().get_angle())
		lift = maxf(lift, gait.turn.origin.y)
	_t.check("leans with its weight, never past the cap", lean > 0.05 and lean <= EnemyGait.LEAN_MAX + 0.001, "peak %.1f deg" % rad_to_deg(lean))
	_t.check("steps instead of sliding", lift > EnemyGait.STEP_LIFT * 0.5 and lift <= EnemyGait.STEP_LIFT + 0.0001, "peak lift %.3f m" % lift)
	_t.check("stands upright once stopped", gait.tilt.is_equal_approx(Transform3D.IDENTITY), str(gait.tilt))
	EnemyMotion.motion_scale = 0.0
	var still := true
	for i in 45:
		gait.step(dt, body, Vector3(0.0, 0.0, 3.8 if i % 10 < 5 else 0.0), 0.6)
		still = still and gait.tilt.is_equal_approx(Transform3D.IDENTITY) and gait.turn.origin == Vector3.ZERO
	_t.check("reduced motion drops the lean and steps", still)
	var before := gait.yaw()
	for i in 10:
		gait.aim(before + 1.0)
		gait.step(dt, body, Vector3.ZERO, 0.6)
	_t.check("reduced motion keeps the turn", absf(gait.yaw() - before - EnemyGait.TURN_RATE * dt * 10.0) < 0.001, "%.3f rad" % (gait.yaw() - before))
	var lifted := 0.0
	for i in 30:
		gait.step(dt, body, Vector3(10.0, 0.0, 0.0), 0.6, false)
		lifted = maxf(lifted, gait.turn.origin.y)
	EnemyMotion.motion_scale = 1.0
	for i in 30:
		gait.step(dt, body, Vector3(10.0, 0.0, 0.0), 0.6, false)
		lifted = maxf(lifted, gait.turn.origin.y)
	_t.check("a knocked or falling body does not step", lifted == 0.0, "peak lift %.3f m" % lifted)
	EnemyMotion.motion_scale = 1.0
	# W1-85: a glance takes the look from the aim for a beat; a hop is a small cheer.
	var aimed := gait.yaw()
	gait.glance(aimed + 1.5)
	for i in 20:
		gait.aim(aimed)
		gait.step(dt, body, Vector3.ZERO, 0.6)
	var glanced := angle_difference(aimed, gait.yaw())
	_t.check("a glance turns the head from its aim", glanced > 1.0, "%.2f rad toward the glance" % glanced)
	for i in 60:
		gait.aim(aimed)
		gait.step(dt, body, Vector3.ZERO, 0.6)
	_t.check("then the aim takes it back", absf(angle_difference(aimed, gait.yaw())) < 0.01, "%.3f rad off" % absf(angle_difference(aimed, gait.yaw())))
	gait.hop()
	var hop := 0.0
	for i in 30:
		gait.step(dt, body, Vector3.ZERO, 0.6)
		hop = maxf(hop, gait.turn.origin.y)
	_t.check("a hop lifts and comes down", hop > EnemyGait.HOP_LIFT * 0.9 and gait.turn.origin.y < 0.001, "peak %.3f m" % hop)
	EnemyMotion.headless_idle = false
	gait.step(dt, body, Vector3(0.0, 0.0, 3.8), 0.6)
	_t.check("off in a headless run", gait.tilt == Transform3D.IDENTITY and gait.turn == Transform3D.IDENTITY)
	body.free()


# A headless run keeps the exact body: the pivot carries nothing while the crew walks.
func _headless_off() -> void:
	var ball: Vector3 = _game.player.ball_position()
	var enemy = _spawn("hooker", ball + Vector3(30.0, 2.0, 0.0))
	var exact := true
	for i in 60:
		await physics_frame
		exact = exact and enemy.reaction_pivot.transform == Transform3D.IDENTITY
	_t.check("headless pivot stays exact", exact and enemy._gait != null, str(enemy.reaction_pivot.transform))
	enemy.free()


# The real crew on the slice: it turns its model to the ball while it walks, and only the pivot moves.
func _walking() -> void:
	var ball: Vector3 = _game.player.ball_position()
	var enemy = _spawn("hooker", ball + Vector3(30.0, 2.0, 0.0))
	await _frames(2)
	var body_yaw: float = enemy.rotation.y
	var shapes := _shapes(enemy)
	var moved := 0.0
	var start: Vector3 = enemy.global_position
	await _frames(90)
	moved = start.distance_to(enemy.global_position)
	var to_ball: Vector3 = _game.player.ball_position() - enemy.global_position
	var want := atan2(to_ball.x, to_ball.z)
	var off := absf(angle_difference(_heading(enemy), want))
	_t.check("the crew walked", moved > 1.0, "%.1f m" % moved)
	_t.check("its model watches the ball", off < deg_to_rad(15.0), "%.1f deg off" % rad_to_deg(off))
	# Its solid parts lie where they are drawn, so all of it turns and the picture keeps no heading of its own.
	var apart: float = _heading(enemy) - enemy.rotation.y
	_t.check("it turns whole", absf(enemy.rotation.y - body_yaw) > 0.1 and is_zero_approx(apart), "%.4f -> %.4f, picture %.4f" % [body_yaw, enemy.rotation.y, apart])
	_t.check("its colliders do not move", _shapes(enemy) == shapes)
	await _notices(enemy)
	await _lands(enemy)


# A machine without fitted parts turns only its picture to the ball.
func _own_heading(kind: String) -> void:
	var ball: Vector3 = _game.player.ball_position()
	var enemy = _spawn(kind, ball + Vector3(30.0, 2.0, 0.0))
	await _frames(2)
	var body_yaw: float = enemy.rotation.y
	await _frames(90)
	var apart: float = _heading(enemy) - enemy.rotation.y
	_t.check(kind + ": its body keeps its own yaw", absf(enemy.rotation.y - body_yaw) < 0.0001 and absf(apart) > 0.1,
		"%.4f -> %.4f, picture %.4f" % [body_yaw, enemy.rotation.y, apart])
	enemy.free()


# On the walk the solid lags behind the model that watches the ball. A warning brings the solid round, and the model
# must not swing away with it.
func _keeps_to_mark() -> void:
	# The ball stands, or it rolls off down the slope before the brute's first blow.
	var player: PlayerBall = _game.player
	var terrain: Terrain = _game.ctx.terrain
	var before: Vector3 = player.ball_position()
	player.reset_to(terrain.drop_point(-20.0, -20.0, 1.0))
	player.set_physics_process(false)
	var ball: Vector3 = player.ball_position()
	var fight: Combat = _game.combat
	var brute: Counter = fight.spawn_enemy("plated_brute", terrain.drop_point(ball.x + 5.0, ball.z, 1.0))
	var body: Node3D = brute.find_child("BruteBody", true, false)
	brute.rotation.y = _yaw_to_ball(brute) + PI * 0.5
	var lag := 0.0
	var watched := INF
	var ticks := 0
	while brute.phase == brute.Phase.ROAM and ticks < 600:
		lag = absf(angle_difference(brute.rotation.y, _yaw_to_ball(brute)))
		watched = absf(angle_difference(_drawn_yaw(body), _yaw_to_ball(brute)))
		await physics_frame
		ticks += 1
	var _set := _t.check("a brute begins its warning with its model on the ball and its solid far off", brute.phase == brute.Phase.WARN
		and lag > deg_to_rad(60.0) and watched < deg_to_rad(10.0), "solid %.0f, model %.0f deg off, %d ticks" % [rad_to_deg(lag), rad_to_deg(watched), ticks])
	var strayed := 0.0
	while brute.phase == brute.Phase.WARN:
		strayed = maxf(strayed, absf(angle_difference(_drawn_yaw(body), _yaw_to_ball(brute))))
		await physics_frame
	var _kept := _t.check("its model stays on its mark through the whole warning", strayed < deg_to_rad(15.0), "%.1f deg at most" % rad_to_deg(strayed))
	var apart := absf(angle_difference(_drawn_yaw(body), brute.rotation.y))
	var _agree := _t.check("solid and model agree at the hit", brute.phase == brute.Phase.LIVE and apart < deg_to_rad(5.0), "%.1f deg apart" % rad_to_deg(apart))
	brute.free()
	player.set_physics_process(true)
	player.reset_to(before)
	await _frames(2)


# A pit jaw turns to the ball for its bite and to nothing for its spit. What the bite was aimed at is no mark for the spit.
func _forgets_old_mark() -> void:
	var player: PlayerBall = _game.player
	var before := player.ball_position()
	await _stand_ball(-20.0, -20.0)
	var fight: Combat = _game.combat
	var terrain: Terrain = _game.ctx.terrain
	var ball := player.ball_position()
	var jaw: PitJaw = fight.spawn_enemy("pit_jaw", terrain.drop_point(ball.x + 8.0, ball.z, 1.0))
	jaw.next_attack = "bite"
	await _until_phase(jaw, Counter.Phase.WARN)
	var old := _yaw_to_ball(jaw)
	await _until_phase(jaw, Counter.Phase.ROAM)
	jaw.next_attack = "spring_spit"
	# While it rests the ball goes a quarter of the way round it.
	var side := Vector3(sin(old + PI * 0.5), 0.0, cos(old + PI * 0.5)) * 8.0
	await _stand_ball(jaw.global_position.x + side.x, jaw.global_position.z + side.z)
	await _until_phase(jaw, Counter.Phase.WARN)
	var start := _drawn_yaw(jaw.reaction_pivot)
	var turned := absf(angle_difference(old, start))
	var _round := _t.check("a jaw begins its spit with its model far from where it bit", jaw.phase == Counter.Phase.WARN and jaw.clenched
		and turned > deg_to_rad(45.0), "%.0f deg from it" % rad_to_deg(turned))
	var strayed := 0.0
	while jaw.phase == Counter.Phase.WARN:
		strayed = maxf(strayed, absf(angle_difference(start, _drawn_yaw(jaw.reaction_pivot))))
		await physics_frame
	var _stays := _t.check("and does not turn back there during the warning", strayed < deg_to_rad(10.0), "%.1f deg at most" % rad_to_deg(strayed))
	jaw.free()
	player.set_physics_process(true)
	player.reset_to(before)
	await _frames(2)


# Puts the ball there and keeps it where it touches the floor.
func _stand_ball(x: float, z: float) -> void:
	var player: PlayerBall = _game.player
	var terrain: Terrain = _game.ctx.terrain
	player.set_physics_process(true)
	player.reset_to(terrain.drop_point(x, z, 1.0))
	for i in 120:
		await physics_frame
		if FloorRule.on_floor(player.state):
			break
	player.set_physics_process(false)


func _until_phase(enemy: Counter, phase: Counter.Phase) -> void:
	var last := Engine.get_physics_frames() + 15 * Engine.physics_ticks_per_second
	while enemy.phase != phase and Engine.get_physics_frames() < last:
		await physics_frame


func _yaw_to_ball(enemy: Node3D) -> float:
	var player: PlayerBall = _game.player
	var way := player.ball_position() - enemy.global_position
	return atan2(way.x, way.z)


func _drawn_yaw(body: Node3D) -> float:
	var ahead := body.global_basis.z
	return atan2(ahead.x, ahead.z)


# W1-85: the crew reads the bus. A crewmate down nearby turns its head and flinches it without
# the hit clip; the ball taking a hit makes it hop.
func _notices(enemy) -> void:
	var bus = enemy._reaction_bus
	enemy._react_row = {}
	bus.enemy_killed.emit("chaser", enemy.global_position + Vector3(4.0, 0.0, 0.0), 0)
	var turned: bool = enemy.phase != enemy.Phase.ROAM or enemy._gait._glance_left > 0.0
	_t.check("a crewmate down nearby turns its head and flinches it", turned and not enemy._react_row.is_empty(),
		"phase %d, glance %.2f s, reaction %s" % [enemy.phase, enemy._gait._glance_left, enemy._react_row])
	# A reaction already playing keeps playing, and a notice never plays the hit clip.
	await physics_frame
	var running: Dictionary = enemy._react_row
	var age: float = enemy._react_time
	bus.enemy_killed.emit("chaser", enemy.global_position + Vector3(-4.0, 0.0, 0.0), 0)
	var clip: String = enemy._clips.clip if is_instance_valid(enemy._clips) else ""
	_t.check("a notice never cuts a running reaction or plays the hit clip", enemy._react_row == running and enemy._react_time == age and clip != "hit",
		"reaction age %.3f -> %.3f, clip %s" % [age, enemy._react_time, clip])
	# The ball slips an attack that just struck: that crew lurches after it.
	var phase: int = enemy.phase
	enemy.phase = enemy.Phase.LIVE
	enemy._react_row = {}
	bus.near_miss.emit("hooker", enemy.global_position + Vector3(3.0, 0.0, 0.0))
	_t.check("a near miss of its own attack makes it lurch", not enemy._react_row.is_empty())
	enemy.phase = phase
	var ball: Vector3 = _game.player.ball_position()
	_game.player.reset_to(_game.ctx.terrain.drop_point(enemy.global_position.x + 8.0, enemy.global_position.z, 0.0))
	await physics_frame
	bus.player_hit.emit(1.0, "test")
	_t.check("the ball taking a hit makes it hop", enemy._gait._hop_age >= 0.0, "hop age %.2f at %.1f m" % [enemy._gait._hop_age, enemy._flat_to_ball().length()])
	_game.player.reset_to(ball)
	await physics_frame


# An old body leaves its casing, a crew machine its own parts.
func _broken(node: Node) -> bool:
	return node.name.begins_with("DeathScatter") or node.name.begins_with("LooseParts")


# W1-86: a grounded crew's death pieces fall to the floor it stood on, bounce, rest, then go.
func _lands(enemy) -> void:
	_t.check("the crew stands on the floor", enemy.is_on_floor())
	var parent: Node = enemy.get_parent()
	var count := parent.get_children().filter(_broken).size()
	var paint: StandardMaterial3D = enemy._material
	var rest: Color = enemy._base_color
	# The ball's killing hit flashes the body the tick it dies.
	enemy.flash()
	enemy._update_flash(1.0 / 60.0)
	enemy.take_damage(enemy.hp + 1.0)
	_t.check("the pieces keep the crew's paint, not the killing hit's white", paint != null and paint.albedo_color.is_equal_approx(rest) and not paint.emission_enabled,
		"%s, rest %s" % [paint.albedo_color if paint != null else null, rest])
	var made: Array = parent.get_children().filter(_broken)
	var scatter = made[made.size() - 1] if made.size() > count else null
	if scatter == null:
		_t.check("a death scatters", false)
		return
	_t.check("its pieces land on the ground and rest there", scatter.ground.is_valid() and is_equal_approx(scatter.life(), scatter.seconds + scatter.rest) and scatter.rest >= EnemyMotion.LAND_REST,
		"life %.2f s" % scatter.life())
	var ref: WeakRef = weakref(scatter)
	var rested := 0
	var under := 0
	var ticks := 0
	var limit := ceili(float(scatter.life()) * Engine.physics_ticks_per_second) + 1
	while ref.get_ref() != null and ticks <= limit:
		await physics_frame
		ticks += 1
		var live = ref.get_ref()
		if live == null or live.is_queued_for_deletion():
			continue
		for piece in live._pieces:
			var mi: Node3D = piece.node
			var floor_y: float = live.floor_at(mi)
			# A piece thrown up from under the ground may rise through it; a falling one never sinks.
			if mi.position.y < floor_y - 0.001 and (piece.velocity as Vector3).y <= 0.0:
				under += 1
			elif is_equal_approx(mi.position.y, floor_y) and (piece.velocity as Vector3).y == 0.0:
				rested += 1
	_t.check("no piece sinks through the floor, and pieces come to rest", under == 0 and rested > 0, "%d under, %d resting samples" % [under, rested])
	_t.check("the rest still ends", ref.get_ref() == null and ticks <= limit, "%d of %d ticks" % [ticks, limit])


# Flight changes the drop height. Both kinds require terrain and visible motion.
func _grounding() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var cases := [["hooker", true, 1.0, true], ["winch_drone", true, 1.0, true], ["hooker", true, 0.0, false], ["hooker", false, 1.0, false]]
	var all_right := true
	var said := []
	for c in cases:
		EnemyMotion.headless_idle = c[1]
		EnemyMotion.motion_scale = c[2]
		var body := Node3D.new()
		holder.add_child(body)
		var made = EnemyMotion.scatter(body, c[0], Vector3.FORWARD, flat)
		var grounded: bool = made != null and made.ground.is_valid() and made.rest > 0.0
		all_right = all_right and made != null and grounded == c[3]
		said.append("%s idle %s scale %.0f: %s" % [c[0], c[1], c[2], grounded])
	EnemyMotion.headless_idle = false
	EnemyMotion.motion_scale = 1.0
	holder.free()
	_t.check("flying and walking wrecks land with motion on", all_right, ", ".join(said))
