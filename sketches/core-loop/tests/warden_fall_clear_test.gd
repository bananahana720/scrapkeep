# smoke: solo fixed-fps=15 timeout=330s
# PLANT --plant-near-landing -> [nothing of him comes near the ball's line]
extends SceneTree

# After a hit nothing of the Crown's Warden may stop or turn the ball. The whole game runs with his real picture and
# solid body on him. Each hit is taken at 14 and at 30 m/s with him turned another way, and the ball then rolls straight
# on. Until he is back on a post, every solid part of him stays a metre clear of the ball's whole line ahead.
# The ball is put on its line each tick, so a part that does lie there is counted and not bounced off.
# After the last hit his finished body is what lies there. The legs of the broken spire stop a ball again, but never one
# that stands in them.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Relay := preload("res://src/world/events/perch_relay.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const T := preload("res://tests/support/t.gd")

const CROWN := 6
const SPEEDS := [14.0, 30.0]
const TURNS := 4
const FREE_M := 1.0
const LOOK_M := 12.0
const LINE_M := 90.0
const STEP_M := 1.5
const RIM_M := 125.0
const NEAR_BESIDE_M := 9.0
# Half the width of the picture is wider than this.
const PICTURE_DEG := 40.0
# Five of eight pictures over three seconds.
const LAST_SEEN_S := 4.0 * 3.0 / 7.0
const CAMERA_BACK_M := 12.0
const SPIRE := Vector3(0, 0, 470)
const LEG_X := 12.0
# A ball before a leg, and one that has come out behind it.
const LEG_FROM_Z := 448.0
const LEG_PAST_Z := 480.0

var _t: T
var _game
var _ball_m := 1.0
var _probe := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _nearest := INF
var _near: Array[String] = []
var _aside: Array[String] = []
var _hits := 0


func _initialize() -> void:
	_t = T.new("warden_fall_clear_test")
	if _t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	_landings()
	_query.shape = _probe
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_ball_m = _game.player.tuning.RADIUS
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	var fights := 0
	for turn in TURNS:
		fights += int(await _fight(SPEEDS[turn % SPEEDS.size()], turn))
	_t.eq("every fight went through its four hits", [fights, _hits], [TURNS, TURNS * 4])
	_t.check("nothing of him comes near the ball's line", _hits > 0 and _near.is_empty(),
		"nearest %.2f m; %s" % [_nearest, "; ".join(_near.slice(0, 12))])
	_t.check("he comes down in the picture", _aside.is_empty(), "; ".join(_aside))
	print("nearest solid part to the skin of a ball on its line: %.2f m" % _nearest)
	EnemyClips.headless = false
	_game.free()
	quit(_t.verdict())


# From every post, every way and speed, the place he comes down lies as far aside as asked, off the spire.
func _landings() -> void:
	var worst := INF
	var spire := INF
	for post: Vector3 in [Vector3(39, 0, -22.5), Vector3(-39, 0, -22.5), Vector3(0, 0, 45), Vector3(0, 0, -5)]:
		for turn in 72:
			var way := Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 72.0)
			for speed: float in [0.0, 14.0, 30.0, 45.0]:
				for off: float in [-13.0, -5.0, 0.0, 5.0, 13.0]:
					var ball: Vector3 = post + way.cross(Vector3.UP) * off - way * 4.0
					var at := Relay.landing(ball, way, speed, post, Vector3.ZERO, Relay.PULL_BESIDE_M)
					worst = minf(worst, absf((at - ball).dot(way.cross(Vector3.UP))))
					spire = minf(spire, at.length())
	var late := 0.0
	for speed: float in [14.0, 24.0, 32.0]:
		var camera := -(Relay.LANE_M - 2.0) + speed * LAST_SEEN_S - CAMERA_BACK_M
		late = maxf(late, rad_to_deg(Vector2(Relay.CRASH_M - camera, Relay.GAP + Relay.PULL_BESIDE_M).angle()))
	_t.check("the last fall stays in a rolling ball's picture", late < PICTURE_DEG, "%.0f degrees off" % late)
	_t.check("he always lands as far aside as asked", worst >= Relay.PULL_BESIDE_M - 0.01, "%.2f m" % worst)
	_t.check("and off the spire", spire >= Relay.PULL_SPIRE_M - 0.02, "%.2f m" % spire)


func _fight(speed: float, turn: int) -> bool:
	_game.flow.enter_stage(CROWN, Vector3.ZERO, false)
	for i in 10:
		await physics_frame
	var warden = _game.flow.warden
	var field = _game.world.strike_field()
	var start := _on_ground(Vector3(0, 0, 415))
	for i in 90 * 8:
		if field.relay != null:
			break
		_game.player.reset_to(start, Vector3.BACK)
		await physics_frame
	if not _t.check("the fight begins, turn %d" % turn, field.relay != null and is_instance_valid(warden)):
		return false
	_t.check("he wears the solid body of his picture", warden.get_shape_owners().size() > 10, str(warden.get_shape_owners().size()))
	if T.plant_active("--plant-near-landing"):
		field.relay.pull_beside_m = NEAR_BESIDE_M
	var body := warden.get_node_or_null("HeroWarden") as Node3D
	var plain: Array = _game.presentation.hero_assets.warden_of(warden).get("hidden", []).map(func(item): return item.mesh)
	var meshes: Array = plain.map(func(part): return part.mesh)
	EnemyClips.headless = true
	for hit in 4:
		var way := Vector3.BACK.rotated(Vector3.UP, (turn * 4 + hit) * 2.399963)
		# He never turns by himself, so his worst side is brought round to the ball.
		warden.rotation.y = (turn * 4 + hit) * TAU / 8.0
		if not await _hit(warden, field, way, speed, "turn %d, hit %d, %d m/s" % [turn, hit + 1, speed]):
			return false
	await _left_over("turn %d" % turn, body, plain, meshes)
	await _legs("turn %d" % turn, -LEG_X if turn % 2 == 0 else LEG_X)
	return true


# A ball stands in one leg while the spire comes to rest. It rolls out as if nothing stood there, and then both legs stop it.
func _legs(label: String, x: float) -> void:
	# No machine may push the ball while the stone is measured.
	_game.ctx.calm = true
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	var inside := _on_ground(SPIRE + Vector3.RIGHT * x)
	for i in 90 * 3:
		_game.player.reset_to(inside)
		await physics_frame
	var out := await _roll(inside, 14.0, 90)
	_t.check("a ball that stood in a leg rolls out of it, " + label, out > LEG_PAST_Z, "reached z %.1f" % out)
	for side: float in [-x, x]:
		var far := await _roll(_on_ground(Vector3(side, 0, LEG_FROM_Z)), 26.0, 90 * 3)
		_t.check("the leg at x %d stops a ball, %s" % [side, label], far < LEG_PAST_Z, "reached z %.1f" % far)
	_game.ctx.calm = false


# How far a ball comes that rolls at the gates from here.
func _roll(from: Vector3, speed: float, ticks: int) -> float:
	_game.player.reset_to(from, Vector3.BACK * speed)
	var far := -INF
	for i in ticks:
		await physics_frame
		far = maxf(far, _game.player.shown_position().z)
	return far


# His finished body is what is left of him. No plain part shows, not on him and not among the pieces.
func _left_over(label: String, body: Node3D, plain: Array, meshes: Array) -> void:
	var bare := {}
	var there := true
	for i in 135:
		await physics_frame
		there = there and is_instance_valid(body) and body.is_visible_in_tree()
		for part in plain:
			if is_instance_valid(part) and part.is_inside_tree() and part.layers != 0 and part.is_visible_in_tree():
				bare[part.name] = true
		if i % 3 != 0:
			continue
		for piece in _game.ctx.root.find_children("*", "MeshInstance3D", true, false):
			# His crown is built from the same horns as the plain one.
			if is_instance_valid(body) and body.is_ancestor_of(piece):
				continue
			if meshes.has(piece.mesh) and piece.layers != 0 and piece.is_visible_in_tree():
				bare["%s layers %d" % [piece.get_path(), piece.layers]] = true
	_t.check("after the last hit his finished body lies there, " + label, there)
	_t.check("and no plain part shows, " + label, not plain.is_empty() and bare.is_empty(), str(bare.keys()))


func _hit(warden, field, way: Vector3, speed: float, label: String) -> bool:
	var relay = field.relay
	var before: int = warden.chunks_left()
	for i in 90 * 25:
		if relay.source.is_finite():
			_game.player.reset_to(_on_ground(relay.source), Vector3.BACK)
			if field.carry.seconds_left() > 0.0:
				break
		await physics_frame
	if not _t.check("the bolt is taken: " + label, field.carry.seconds_left() > 0.0):
		return false
	var last: bool = before == 1
	var at: Vector3 = relay.destination
	if last:
		way = Vector3.BACK.rotated(Vector3.UP, 0.06 if way.x > 0.0 else -0.06)
		at -= way * (Relay.LANE_M - 2.0)
	else:
		at -= way * (Relay.FOOT - 3.0)
	_game.player.reset_to(_on_ground(at), way * speed)
	for i in 6:
		if warden.mount_driver.phase == "knocked":
			break
		await physics_frame
		_game.player.reset_to(_on_ground(at), way * speed)
	if not _t.check("the hit pulls him down: " + label, warden.mount_driver.phase == "knocked"):
		return false
	_hits += 1
	var down := false
	for i in 90 * 6:
		await physics_frame
		if not is_instance_valid(warden) or warden.is_dead():
			break
		var ball := _on_ground(at + way * speed * (i + 1) / 90.0)
		_game.player.reset_to(ball, way * speed)
		if not down and warden.mount_driver.phase == "down":
			down = true
			var look := rad_to_deg(way.angle_to(_flat(warden.global_position - ball)))
			if look > PICTURE_DEG:
				_aside.append("%s: %.0f degrees off" % [label, look])
		if i % 3 == 0:
			_measure(warden, ball, way, label, i / 90.0)
		if warden.mount_driver.phase == "perched":
			break
	return true


# The nearest solid part of him to any place a ball on this line will still reach.
func _measure(warden, ball: Vector3, way: Vector3, label: String, seconds: float) -> void:
	var line: Array[Vector3] = []
	var ahead := 0.0
	while ahead < LINE_M:
		var at := _on_ground(ball + way * ahead)
		if Vector2(at.x, at.z - 470.0).length() > RIM_M:
			break
		line.append(at)
		ahead += STEP_M
	if not _meets(warden, line, LOOK_M):
		return
	var low := 0.0
	var high := LOOK_M
	while high - low > 0.05:
		var mid := (low + high) * 0.5
		if _meets(warden, line, mid):
			high = mid
		else:
			low = mid
	var gap := low - _ball_m
	_nearest = minf(_nearest, gap)
	if gap < FREE_M:
		_near.append("%s, %.2f s after it (%s): %.2f m" % [label, seconds, warden.mount_driver.phase, gap])


func _meets(warden, line: Array[Vector3], radius: float) -> bool:
	_probe.radius = maxf(radius, 0.05)
	_query.collision_mask = warden.collision_layer
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	for at in line:
		_query.transform = Transform3D(Basis.IDENTITY, at)
		for found in space.intersect_shape(_query, 16):
			if found.collider == warden:
				return true
	return false


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, _game.ctx.terrain.height(at.x, at.z) + _ball_m, at.z)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
