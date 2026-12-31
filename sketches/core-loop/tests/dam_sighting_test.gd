# smoke: solo timeout=300s
extends SceneTree
# guards: src/core/flow.gd _warden_before_the_eyes _warden_in_view

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const T := preload("res://tests/support/t.gd")

# The Dam's Warden is announced early enough for its name card and the line after it: from 150 m,
# to a faster ball from where 4.5 s are left before the fight, never from beyond 200 m. The camera
# must have it in its picture with nothing solid before it.
# It comes once for a stage, and a fight that begins unseen begins without it. A line with
# less than two seconds left before the fight is not begun at all. The Dam's own line waits until the
# ball is near, however much time is left.
#
# PLANT --plant-stops-stay -> [half a second later it shows the Warden], [also when the ball rolls back]
# PLANT --plant-stops-gone -> [on the powerhouse road the lamp shows the first stop], [through the arch too, until the Warden is announced], [and a moment after that], [a retry begins with the stops again], [a fast ball is told from farther off, and the lamp waits for the last 150 m]
# PLANT --plant-lamp-near -> [a fast ball is told from farther off, and the lamp waits for the last 150 m]
# PLANT --plant-slow -> [a ball at 22 m/s is told at 180 m], [a ball at 30 m/s is told at 198 m]
# PLANT --plant-eager -> [a ball at 22 m/s is not told at 184 m], [a ball at 30 m/s is not told at 203 m]
# PLANT --plant-look -> [a camera turned away is told nothing], [nor one that looks under it], [nor one that looks over it]
# PLANT --plant-no-wall -> [a wall before it hides it]
# PLANT --plant-new-stage -> [circling at the edge does not announce it again]
# PLANT --plant-seen -> [and was not announced]
# PLANT --plant-time -> [with too little time left the line is not begun], [nor while the ball rests where the fight can begin at any moment]
# PLANT --plant-far-line -> [the Dam's own line waits for the ball to come near]
# PLANT --plant-no-time -> [with time enough it is], [and a ball that slows down gets it after all]

# The camera's own tilt behind a rolling ball.
const LEVEL := -0.3

var t := T.new("dam_sighting_test")
var game
var told := 0


func _initialize() -> void:
	_run.call_deferred()


func _again() -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	told = 0


# A ball this far before the Warden, held there at this speed toward it for a few frames.
func _hold(metres: float, speed: float, look := Vector3.BACK, pitch := LEVEL, frames := 6) -> void:
	var w: Vector3 = game.flow.warden.home
	# The eye stands clear of the ground, so that only what a case puts there is in the way.
	var at := Vector3(w.x, game.flow.warden.family_point_at().y + 6.0, w.z - metres)
	for i in frames:
		game.player.reset_to(at, Vector3.BACK * speed)
		game.camera.snap(look, pitch)
		await physics_frame


func _case(says: String, metres: float, speed: float, wanted: int, look := Vector3.BACK, pitch := LEVEL) -> void:
	await _again()
	await _hold(metres, speed, look, pitch)
	t.eq(says, told, wanted)


func _wall(metres: float) -> StaticBody3D:
	var w: Vector3 = game.flow.warden.home
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(80.0, 160.0, 2.0)
	body.add_child(shape)
	root.add_child(body)
	body.global_position = Vector3(w.x, w.y, w.z - metres)
	return body


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.events.warden_sighted.connect(func(_stage: int): told += 1)
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	await physics_frame
	var fast := 14.0 if T.plant_active("--plant-slow") else 22.0
	var faster := 14.0 if T.plant_active("--plant-slow") else 30.0
	var early := 5.0 if T.plant_active("--plant-eager") else 0.0
	await _case("a resting ball is not told at 153 m", 153.0, 0.0, 0)
	await _case("and is at 147 m", 147.0, 0.0, 1)
	await _case("a ball at 14 m/s is not told at 153 m", 153.0, 14.0, 0)
	await _case("and is at 147 m, once", 147.0, 14.0, 1)
	await _case("a ball rolling away is not told at 153 m", 153.0, -30.0, 0)
	await _case("a ball at 22 m/s is not told at 184 m", 184.0 - early, 22.0, 0)
	await _case("a ball at 22 m/s is told at 180 m", 180.0, fast, 1)
	await _case("a ball at 30 m/s is not told at 203 m", 203.0 - early, 30.0, 0)
	await _case("a ball at 30 m/s is told at 198 m", 198.0, faster, 1)
	await _case("a camera turned away is told nothing", 120.0, 14.0, 0, Vector3.BACK if T.plant_active("--plant-look") else Vector3.FORWARD)
	for pitch: float in [-1.0, 1.0]:
		await _case("nor one that looks %s it" % ("under" if pitch < 0.0 else "over"), 120.0, 14.0, 0, Vector3.BACK, LEVEL if T.plant_active("--plant-look") else pitch)
	await _hidden()
	await _lamp()
	await _once()
	await _unseen()
	await _line()
	await _near_line()
	game.free()
	quit(t.verdict())


func _hidden() -> void:
	await _again()
	var wall := _wall(60.0)
	if T.plant_active("--plant-no-wall"):
		wall.free()
	# A new body stands in the physics world from the next tick on.
	await physics_frame
	await physics_frame
	t.eq("nobody was told before the ball came", told, 0)
	await _hold(120.0, 0.0)
	t.eq("a wall before it hides it", told, 0)
	if is_instance_valid(wall):
		wall.free()
	await _hold(120.0, 0.0)
	t.eq("and it is told when the wall is gone", told, 1)


func _once() -> void:
	await _again()
	for metres: float in [140.0, 170.0, 140.0, 90.0, 160.0, 130.0]:
		if metres == 160.0 and T.plant_active("--plant-new-stage"):
			game.flow.enter_stage(1, Vector3.ZERO, true)
			await physics_frame
			await physics_frame
		await _hold(metres, 0.0)
	t.eq("circling at the edge does not announce it again", told, 1)


# Where the goal marks point, over the ground.
func _goal() -> Vector2:
	var goals: Array = game.hud.edge_markers.targets().filter(func(target): return target.kind == "warden_engaged")
	return Vector2(goals[0].at.x, goals[0].at.z) if goals.size() == 1 else Vector2.INF


# Where the goal mark leads without a stop: to the place the Warden names, or to the Warden.
func _lead() -> Vector2:
	var place = game.flow.warden.where_now()
	var at: Vector3 = place if place != null else game.flow.warden.global_position
	return Vector2(at.x, at.z)


# Half a second after the announcement the lamp leaves the stops on the way and shows the Warden, no sooner.
func _lamp() -> void:
	var stops: Array = game.ctx.terrain.map_for(1).goal_stops
	var first := Vector2(stops[0].at[0], stops[0].at[1])
	if T.plant_active("--plant-stops-gone"):
		game.ctx.terrain.map_for(1).goal_stops = []
	await _again()
	game.player.reset_to(game.ctx.terrain.drop_point(first.x, first.y - 60.0, 1.05))
	game.camera.snap(Vector3.BACK)
	await physics_frame
	await physics_frame
	t.eq("on the powerhouse road the lamp shows the first stop", [told, _goal()], [0, first])
	var half := ceili(game.flow.SEEN_S * Engine.physics_ticks_per_second)
	await _hold(160.0, 0.0, Vector3.BACK, LEVEL, half * 2)
	t.eq("through the arch too, until the Warden is announced", [told, _goal()], [0, first])
	await _hold(145.0, 0.0, Vector3.BACK, LEVEL, half - 6)
	t.eq("and a moment after that", [told, _goal()], [1, first])
	await _hold(145.0, 0.0, Vector3.FORWARD if T.plant_active("--plant-stops-stay") else Vector3.BACK, LEVEL, 12)
	t.check("half a second later it shows the Warden", _goal().is_equal_approx(_lead()), str(_goal()))
	await _hold(160.0, 0.0, Vector3.FORWARD)
	t.check("also when the ball rolls back", _goal().is_equal_approx(_lead()), str(_goal()))
	game.flow.enter_stage(1, Vector3.ZERO, true)
	await _hold(160.0, 0.0)
	t.eq("a retry begins with the stops again", _goal(), first)
	await _again()
	await _hold(145.0 if T.plant_active("--plant-lamp-near") else 170.0, 22.0, Vector3.BACK, LEVEL, half * 2)
	t.eq("a fast ball is told from farther off, and the lamp waits for the last 150 m", [told, _goal()], [1, first])
	game.ctx.terrain.map_for(1).goal_stops = stops


func _unseen() -> void:
	await _again()
	if T.plant_active("--plant-seen"):
		await _hold(120.0, 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(0, 530, 1.05))
	game.camera.snap(Vector3.FORWARD)
	await physics_frame
	t.check("it sleeps before the blow", not game.flow.engaged())
	game.ctx.spawner.strike(game.flow.warden, "bolt", 5.0)
	await physics_frame
	t.check("a blow from a ball that never saw it starts the fight", game.flow.engaged())
	t.eq("and was not announced", told, 0)


# The ball lies this far before the Warden on the ground, rolls toward it at this speed, and the card has gone.
func _roll(metres: float, speed: float) -> bool:
	var w: Vector3 = game.flow.warden.home
	var bubble = game.get_node("Workshop").bubble
	var at: Vector3 = game.ctx.terrain.drop_point(w.x, w.z - metres, 1.05)
	for i in 4:
		game.player.reset_to(at, Vector3.BACK * speed)
		game.player.state.grounded = true
		ClearScreen.cards(game)
		await process_frame
	return bubble.showing() and bubble.text == _words()


func _yard() -> bool:
	game.camera.snap(Vector3.FORWARD)
	return await _roll(60.0, 0.0)


func _words() -> String:
	for row in LoreRows.ROWS:
		if row["kind"] == "intro" and row["zone"] == "1-1" and row["subject"] == "warden":
			return row["text"]
	return ""


# The fight begins at 82 m. At 30 m/s a ball 127 m away has 1.5 s until then, one at 172 m has three.
func _line() -> void:
	var bubble = game.get_node("Workshop").bubble
	var plenty := T.plant_active("--plant-time")
	var never := T.plant_active("--plant-no-time")
	for soon: bool in [true, false]:
		await _again()
		# The rule for a Warden that does not say from how near its line is heard.
		game.flow.warden.remove_meta("intro_within_m")
		# The game announces it here, so that no second card comes up over the line below.
		await _hold(120.0, 0.0)
		ClearScreen.now(game)
		# Announced to a ball at rest the line would begin at once, with all the time there is.
		var metres := 172.0 if plenty or not soon and not never else 127.0
		await _hold(metres, 30.0)
		game.events.warden_sighted.emit(game.run.stage)
		var shown := await _roll(metres, 30.0)
		if soon:
			t.check("with too little time left the line is not begun", not shown, bubble.text)
			t.check("nor while the ball rests where the fight can begin at any moment", not await _yard(), bubble.text)
			shown = await _roll(127.0, 30.0 if never else 14.0)
			t.check("and a ball that slows down gets it after all", shown, bubble.text)
		else:
			t.check("with time enough it is", shown, bubble.text)


# From 96 m on, a little before its fight.
func _near_line() -> void:
	var bubble = game.get_node("Workshop").bubble
	await _again()
	await _hold(120.0, 0.0)
	ClearScreen.now(game)
	if T.plant_active("--plant-far-line"):
		game.flow.warden.remove_meta("intro_within_m")
	game.events.warden_sighted.emit(game.run.stage)
	t.check("the Dam's own line waits for the ball to come near", not await _roll(100.0, 0.0), bubble.text)
	t.check("and is said there", await _roll(92.0, 0.0), bubble.text)
