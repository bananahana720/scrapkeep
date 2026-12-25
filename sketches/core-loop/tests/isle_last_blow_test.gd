extends SceneTree

# smoke: solo fixed-fps=90 timeout=600s
# The last blow on the Warden of the Islands, on each of the three ropes that can be the last. He flies off ahead of the
# ball and stays in its pilot's picture and near enough to be seen, touches the ground, and lies there with his lamp out
# and a shadow under him. The mountain he held comes down on him, in the picture, four to five seconds after the blow, and
# only then the fight is over. What he drops lies on the ball's way and not under the mountain. The ball loses nothing by
# any of it, its camera is left alone and none of his chain lies where it rolls. In the whole game, at 60, 90 and 120 Hz.
# PLANT --plant-away -> [he stays near]
# PLANT --plant-late -> [the mountain comes down in time]
# PLANT --plant-lit -> [his lamp is out]
# PLANT --plant-slowed -> [the ball loses nothing]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const STAGE := 5
# The way the ball leaves each rope towards him.
const HEADINGS := [8.1, -104.9, 29.2]
const NEAR_M := 85.0
const LANDS_S := Vector2(4.0, 5.0)
const ON_HIM_M := 14.0
const SEEN := 0.97

var t := T.new("isle_last_blow_test")
var _g
var _source := Intent.Scripted.new()
# Where he was when what he drops fell.
var _drops: Array[Vector3] = []


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null or _g.hud == null:
		await physics_frame
	_g.ctx.calm = true
	_g.flow.force_warden = true
	_g.player.source = _source
	_g.flow.press_start()
	_g.flow.choose_class(0)
	_g.events.enemy_killed.connect(func(kind: String, where: Vector3, _scrap: int) -> void:
		if kind == "warden":
			_drops.append(where))
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for last in 3:
			await _last_blow(last, hz)
	Engine.physics_ticks_per_second = 90
	quit(t.verdict())


func _last_blow(last: int, hz: int) -> void:
	var at := "last rope %d, %d Hz" % [last + 1, hz]
	_g.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_g.run.set_max_hp(99999.0)
	for i in hz:
		await physics_frame
	var hand = _g.flow.warden
	var driver = hand.mount_driver
	for i in 3:
		if i != last:
			driver.gone[i] = true
			driver.hits += 1
	for i in hz * 2:
		await physics_frame
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(HEADINGS[last]))
	_g.player.reset_to(Islands.slice_at(last, 84.0) - way * 30.0, way * 28.0 + Vector3.UP * 14.0)
	_g.camera.snap(way, -0.2)
	for i in hz * 12:
		await physics_frame
		if driver.hits == 3:
			break
	if not t.check("the ram counts, %s" % at, driver.hits == 3):
		return
	_drops.clear()
	await _watch(at, hand, driver, hz)


func _watch(at: String, hand, driver, hz: int) -> void:
	var rig = get_first_node_in_group("island_rig")
	var cam: Camera3D = _g.camera.cam
	var player = _g.player
	var yaw: float = _g.camera.yaw
	if T.plant_active("--plant-away"):
		driver.lies_at += player.state.velocity.slide(Vector3.UP).normalized() * 150.0
	if T.plant_active("--plant-late"):
		rig.set_physics_process(false)
	var seen := 0
	var far := 0.0
	var lay := 0
	var lit := 0
	var dropped := 0.0
	var chain := INF
	var chain_s := 0.0
	var low := 0
	var was: float = player.state.velocity.length()
	var tick := 0
	var last_at := Vector3.ZERO
	var shade := false
	var flat := 1.0
	while tick < hz * 8 and is_instance_valid(hand) and not hand.is_dead() and rig.coming_down():
		await physics_frame
		tick += 1
		if T.plant_active("--plant-late") and tick == hz * 2:
			rig.set_physics_process(true)
		if T.plant_active("--plant-slowed") and tick == hz:
			player.state.velocity *= 0.9
		var ball: Vector3 = player.shown_position()
		var pace: float = player.state.velocity.length()
		dropped = maxf(dropped, was - pace)
		was = pace
		if not is_instance_valid(hand) or hand.is_dead() or not rig.coming_down():
			break
		last_at = hand.global_position
		seen += int(cam.is_position_in_frustum(last_at))
		far = maxf(far, last_at.distance_to(ball))
		low += int(hand.nearest_point(last_at + Vector3.DOWN * 500.0).y < _g.ctx.terrain.height(last_at.x, last_at.z) + 0.4)
		if tick > hz * 0.5:
			for link: Node3D in root.find_children("LooseLink*", "", true, false):
				if link.global_position.distance_to(ball) < chain:
					chain = link.global_position.distance_to(ball)
					chain_s = float(tick) / hz
		if tick > ceili(hz * Islands.FALL) + 1:
			lay += 1
			lit += int(not driver.lamps_out() or T.plant_active("--plant-lit"))
			flat = absf(hand.global_basis.y.y)
			for body: MeshInstance3D in hand.find_children("Body", "MeshInstance3D", true, false):
				shade = shade or body.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var seconds := float(tick) / hz
	t.check("he stays in the picture, %s" % at, seen >= tick * SEEN - 1, "%d of %d" % [seen, tick])
	t.check("he stays near, %s" % at, far <= NEAR_M, "%.0f m" % far)
	t.check("he is on the ground and lies down, %s" % at, low > hz and lay > hz * 0.5 and flat < 0.3, "%d low, %d lying, %.2f upright" % [low, lay, flat])
	t.check("his lamp is out, %s" % at, lay > 0 and lit == 0, "%d of %d lit" % [lit, lay])
	t.check("he has a shadow, %s" % at, shade)
	t.check("the mountain comes down in time, %s" % at, seconds >= LANDS_S.x and seconds <= LANDS_S.y, "%.2f s" % seconds)
	var tip: Vector3 = rig.tip_point()
	t.check("it comes down on him, %s" % at, (tip - last_at).slide(Vector3.UP).length() <= ON_HIM_M, "%.1f m off" % (tip - last_at).slide(Vector3.UP).length())
	t.check("and in the picture, %s" % at, cam.is_position_in_frustum(tip + Vector3.UP * 4.0))
	t.check("the ball loses nothing, %s" % at, dropped < 40.0 / hz, "%.2f m/s in one tick" % dropped)
	t.near("the camera is left alone, %s" % at, wrapf(_g.camera.yaw - yaw, -PI, PI), 0.0, 0.02)
	t.check("none of his chain lies where it rolls, %s" % at, chain > Tuning.RADIUS + 1.6, "%.1f m after %.2f s" % [chain, chain_s])
	for i in 3:
		await physics_frame
	t.check("then the fight is over, %s" % at, not is_instance_valid(hand) or hand.is_dead())
	var ball: Vector3 = player.shown_position()
	var going: Vector3 = player.state.velocity.slide(Vector3.UP).normalized()
	if t.check("he drops something, %s" % at, not _drops.is_empty()):
		var to: Vector3 = (_drops[0] - ball).slide(Vector3.UP)
		t.check("what he drops lies on the ball's way, %s" % at, to.dot(going) > 5.0 and absf(to.dot(going.cross(Vector3.UP))) < 3.0 and (_drops[0] - tip).slide(Vector3.UP).length() > 8.0,
			"%s from the ball, %.0f m from the tip" % [to, (_drops[0] - tip).slide(Vector3.UP).length()])
