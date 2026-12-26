extends SceneTree

# smoke: solo fixed-fps=90 timeout=600s
# The last blow on the Warden of the Islands, on each of the three ropes that can be the last. He flies off ahead of the
# ball and stays in its pilot's picture and near enough to be seen, touches the ground, and lies there with his lamp out
# and a shadow under him. The mountain he held comes down on him, in the picture, four to five seconds after the blow, and
# only then the fight is over. What he drops lies on the ball's way and not under the mountain. The ball loses nothing by
# any of it, its camera is left alone and none of his chain lies where it rolls. In the whole game, at 60, 90 and 120 Hz.
# And wherever in the bowl the ball is and whichever way it rolls or turns, the mountain lands in its pilot's picture, large
# enough to be seen, and off the ball. Its tip strikes the ground in that moment and bores in after it. The rock is made while
# it falls, and no single step until then makes much at once. Only a ball that leaves the bowl before the mountain can be down has its back to it.
# PLANT --plant-away -> [he stays near]
# PLANT --plant-late -> [the mountain comes down in time]
# PLANT --plant-lit -> [his lamp is out]
# PLANT --plant-slowed -> [the ball loses nothing]
# PLANT --plant-behind -> [every landing is in the picture]
# PLANT --plant-stays -> [it lands in the picture]
# PLANT --plant-heavy -> [no step makes much at once]
# PLANT --plant-sunk -> [it strikes the ground at the win]
# PLANT --plant-unready -> [the rock is made before it lands]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Landing := preload("res://src/world/park/isle_landing.gd")
const IsleRig := preload("res://src/world/park/isle_rig.gd")
const STAGE := 5
# The way the ball leaves each rope towards him.
const HEADINGS := [8.1, -104.9, 29.2]
const NEAR_M := 85.0
# Earlier only for a ball that would be out of the bowl by then.
const LANDS_S := Vector2(3.4, 5.0)
const ON_HIM_M := 14.0
# As far as the mountain falls in one step.
const STRIKES_M := 1.0
const SEEN := 0.97
# So many objects one step makes at the most, between the blow and the win. It does not depend on how busy the machine is.
const MAKES_MOST := 120
const MIDDLE := Vector3(0, 0, 520)
# So early it can be down at the earliest.
const SOONEST_S := 3.5
const FROM: Array[Vector3] = [Vector3(0, 0, 520), Vector3(-60, 0, 470), Vector3(60, 0, 570), Vector3(-90, 0, 560),
		Vector3(80, 0, 450), Vector3(0, 0, 610), Vector3(124, 0, 480), Vector3(-150, 0, 560)]
const PACES := [0.0, 14.0, 26.0, 40.0, true]
# Rolled for real: from where, which way (degrees from the gates), how fast, how many degrees a second its pilot turns,
# and whether the pilot holds the key.
const RIDES := [[Vector3(124, 0, 480), 180.0, 22.6, 0.0, false], [Vector3(-150, 0, 560), 90.0, 26.0, 0.0, true], [Vector3(0, 0, 610), 180.0, 40.0, 0.0, true],
		[Vector3(80, 0, 450), 270.0, 26.0, 0.0, false], [Vector3(0, 0, 520), 0.0, 26.0, 40.0, true], [Vector3(-60, 0, 470), 90.0, 26.0, -40.0, true],
		[Vector3(60, 0, 570), 210.0, 0.0, 0.0, false], [Vector3(-90, 0, 560), 150.0, 14.0, 0.0, true]]

var t := T.new("isle_last_blow_test")
var _g
var _source := Intent.Scripted.new()
# Where he was when what he drops fell.
var _drops: Array[Vector3] = []
var _ballast := []


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_every_place()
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
		for ride: Array in RIDES:
			await _ride(ride, hz)
	Engine.physics_ticks_per_second = 90
	quit(t.verdict())


# Every place, way and pace: reckoned, with the pilot looking where the ball rolls.
func _every_place() -> void:
	var asked := 0
	var bad := []
	var leaves := []
	for from in FROM:
		for pace: float in PACES:
			for k in 12:
				var way := Vector3.BACK.rotated(Vector3.UP, TAU * k / 12)
				var named := "%.0v at %.0f m/s, %d degrees" % [from, pace, k * 30]
				var left: float = SOONEST_S + 0.9
				var found: Dictionary = Landing.choose(from, way * pace, way, left, MIDDLE)
				if not found.good:
					left = SOONEST_S
					found = Landing.choose(from, way * pace, way, left, MIDDLE)
				var there: Vector3 = Landing.ball_then(from, way * pace, left)
				if (there - MIDDLE).length() > Landing.BOWL_M - Landing.LEAST_AT_RIM_M and not found.good:
					leaves.append(named)
					continue
				asked += 1
				var at: Vector3 = found.at
				if T.plant_active("--plant-behind") and k == 5:
					at = there - way * 48.0
				var far := (at - there).length()
				if Landing.sees(at, there, way) > Landing.SEES_DEG + 0.1 or far < Landing.LEAST_AT_RIM_M - 0.1 or far > Landing.FARTHEST_M:
					bad.append("%s: %.0f m off, %.0f degrees aside" % [named, far, Landing.sees(at, there, way)])
	print("  %d reckoned, %d leave the bowl first: %s" % [asked, leaves.size(), leaves])
	t.check("every landing is in the picture", asked > 300 and bad.is_empty(), "%d of %d are not: %s" % [bad.size(), asked, bad.slice(0, 8)])


# The mountain comes down for a ball that really rolls, and turns.
func _ride(ride: Array, hz: int) -> void:
	var at := "%.0v, %d degrees, %.0f m/s, turns %d, %d Hz" % [ride[0], ride[1], ride[2], ride[3], hz]
	_g.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_g.run.set_max_hp(99999.0)
	for i in hz:
		await physics_frame
	var rig = get_first_node_in_group("island_rig")
	_g.flow.warden.process_mode = Node.PROCESS_MODE_DISABLED
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(ride[1]))
	var from: Vector3 = ride[0]
	_g.player.reset_to(Vector3(from.x, _g.ctx.terrain.height(from.x, from.z) + 1.0, from.z), way * float(ride[2]))
	_g.camera.snap(way, -0.2)
	await physics_frame
	rig.bring_to(rig.FALLING, _g.ctx.terrain, _g.player)
	_source.hold = {"move": Vector2(0, 1)} if ride[4] else {}
	if T.plant_active("--plant-stays"):
		rig.set_physics_process(false)
	var tick := 0
	while rig.coming_down() and tick < hz * 6:
		if tick > hz and ride[3] != 0.0:
			_g.camera.look(Vector2(deg_to_rad(-ride[3]) / hz / _g.camera.mouse_sensitivity, 0.0))
		await physics_frame
		tick += 1
	_source.hold = {}
	if T.plant_active("--plant-sunk"):
		await _bores(hz)
	var tip: Vector3 = rig.tip_point()
	var ball: Vector3 = _g.player.shown_position()
	var ground: float = _g.ctx.terrain.height(tip.x, tip.z)
	t.near("it strikes the ground at the win, %s" % at, tip.y, ground, STRIKES_M)
	var far := (tip - ball).slide(Vector3.UP).length()
	t.check("it lands in the picture, %s" % at, not rig.coming_down() and _g.camera.cam.is_position_in_frustum(tip + Vector3.UP * 6.0), "%.0f m off after %.2f s" % [far, float(tick) / hz])
	t.check("near enough and off the ball, %s" % at, far > 18.0 and far < Landing.FARTHEST_M + 6.0, "%.0f m" % far)
	await _bores(hz)
	t.near("it stands as deep as it should, %s" % at, rig.tip_point().y, ground - IsleRig.STUCK_M, 0.05)


func _bores(hz: int) -> void:
	for i in ceili(hz * IsleRig.SINKS_S) + 2:
		await physics_frame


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
		# He is put back each step, so that this is how far off he flies.
		physics_frame.connect(func() -> void: if is_instance_valid(hand): hand.global_position += Vector3.RIGHT * 150.0)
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
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	var most := 0
	var most_s := 0.0
	var ready := false
	while tick < hz * 8 and is_instance_valid(hand) and not hand.is_dead() and rig.coming_down():
		await physics_frame
		tick += 1
		if T.plant_active("--plant-late") and tick == hz * 2:
			rig.set_physics_process(true)
		if T.plant_active("--plant-slowed") and tick == hz:
			player.state.velocity *= 0.9
		if T.plant_active("--plant-heavy") and tick == hz * 2:
			for k in 600:
				_ballast.append(RefCounted.new())
		var there := Performance.get_monitor(Performance.OBJECT_COUNT)
		# The blow itself breaks him: that is before this.
		if tick > 3 and rig.coming_down() and int(there - objects) > most:
			most = int(there - objects)
			most_s = float(tick) / hz
		objects = there
		if rig.coming_down():
			ready = rig.rock_ready() and not T.plant_active("--plant-unready")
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
	t.check("the rock is made before it lands, %s" % at, ready)
	t.check("no step makes much at once, %s" % at, most <= MAKES_MOST, "%d objects after %.2f s" % [most, most_s])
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
