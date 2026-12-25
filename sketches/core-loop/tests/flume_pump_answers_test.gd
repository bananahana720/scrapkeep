# smoke: solo timeout=300s fixed-fps=90 (hooks, circles and rams the pump and listens for its answers)
# `-- --only-lens` runs the part about the lens alone, `-- --only-glass` the one about parts that turn to glass.
# PLANT --plant=marks -> [... right before the lens ...: not hidden as well]
# PLANT --plant=lost-part -> [no part is gone]
# PLANT --plant=lost-horn -> [no part is gone]
# PLANT --plant=thick-lines -> [... a horn hides the ball for a blink at most]
# PLANT --plant=solid-horn -> [... a horn hides the ball for a blink at most]
# PLANT --plant=nervous-glass -> [glass does not flicker]
# PLANT --plant=paint -> [dark wheel right before the lens ...: does not stay solid]
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Pump := preload("res://src/combat/warden_flume.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const T := preload("res://tests/support/t.gd")
# The thin lines of a horn hide the ball once they cover this share of it.
const LINES_HIDE := 0.35
# So long a part that swings between lens and ball may stay solid.
const BLINK := 0.2
# And after this no more than a trace of a horn may be left before the ball.
const TRACE := 0.1
const THINS := 0.3
# Slower than this a ball crawls.
const ROLLS := 5.0
var t := T.new("flume_pump_answers_test")
var game
var w
var driver
var view: Listening


class Listening extends View:
	var heard: Array[String] = []

	func cue(event: String, from) -> void:
		heard.append(event)
		super(event, from)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame
		game.run.hp = game.run.max_hp


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(8)
	w = game.flow.warden
	driver = w.mount_driver
	view = Listening.new()
	w.add_child(view)
	view.build(w)
	driver.bind_pump(view)
	var args := OS.get_cmdline_user_args()
	if args.has("--only-lens") or args.has("--only-glass"):
		if args.has("--only-glass"):
			await _glass()
		else:
			await _one_rule_at_the_lens()
		game.free()
		await physics_frame
		quit(t.verdict())
		return
	await _small_machine()
	await _skirt()
	await _shortest_line()
	await _head_on()
	await _steered()
	await _steered_back()
	await _wrong_way()
	await _wheel_in_sight()
	await _marks()
	await _alone()
	await _glass()
	await _one_rule_at_the_lens()
	await _under_the_horns()
	game.free()
	await physics_frame
	quit(t.verdict())


func _at(angle: float, far: float) -> Vector3:
	return driver.pressure.origin + Vector3.RIGHT.rotated(Vector3.UP, angle) * far + Vector3.UP * 1.05


# An open mouth falls shut, and its tooth with it.
func _shut() -> void:
	w.posture_model().step(9.0)
	await _frames(2)
	driver.swing.lift = 0.0


func _dot_on_wheel(case: String) -> void:
	for i in 8:
		var to: Vector3 = game.camera.aim_origin().direction_to(driver.grip_point())
		game.camera.pitch += asin(to.y) - asin(game.camera.aim_forward().y)
		await _frames(1)
	var off: float = game.camera.aim_forward().angle_to(driver.grip_point() - game.camera.aim_origin())
	t.check(case + ": the dot is on it", rad_to_deg(off) < 1.0, "%.1f degrees" % rad_to_deg(off))


# Whoever looks at the wheel hooks the wheel, also past a small machine on the floor in front of it: with the view as it
# rides along, the dot on the floor between the two, and with the dot on the wheel itself.
func _small_machine() -> void:
	var p = game.player
	p.reset_to(_at(2.0, 24.0))
	await _frames(Engine.physics_ticks_per_second)
	var look: Vector3 = (driver.pressure.origin - _at(2.0, 24.0)) * Vector3(1, 0, 1)
	for on_wheel in [false, true]:
		var case := "dot on the wheel" if on_wheel else "riding view"
		p.reset_to(_at(2.0, 24.0))
		game.camera.snap(look.normalized())
		var small = game.ctx.spawner.spawn_enemy("chaser", _at(2.0, 17.0))
		await _frames(12)
		if on_wheel:
			await _dot_on_wheel(case)
		t.check(case + ": a small machine stands before the wheel", is_instance_valid(small) and small.is_in_group("enemy"))
		t.eq(case + ": the aim is the wheel", p.kit.aim.get("body"), w)
		p.source.hold = {"harpoon_held": true}
		p.source.press = {"harpoon_pressed": true}
		await _frames(20)
		t.eq(case + ": the line holds the wheel", p.kit.anchor_body, w)
		p.source.hold = {}
		p.release_grapple()
		if is_instance_valid(small):
			small.queue_free()
		await _frames(2)


# The skirt stops nobody who does not hit it head on, and a blow against it is answered.
func _skirt() -> void:
	var p = game.player
	for aside: float in [0.0, 5.0, 7.5]:
		var way := Vector3.RIGHT.rotated(Vector3.UP, 2.0)
		var from: Vector3 = _at(2.0, 19.0) + way.cross(Vector3.UP) * aside
		p.reset_to(from, -way * 19.0)
		view.heard.clear()
		var least := INF
		var near := INF
		var wound := 0.0
		for tick in roundi(Engine.physics_ticks_per_second * 1.3):
			var before: float = driver.swing.lift
			var blows := view.heard.count("thud")
			await physics_frame
			if view.heard.count("thud") > blows:
				wound += driver.swing.lift - before
			var off: Vector3 = p.shown_position() - driver.pressure.origin
			near = minf(near, Vector2(off.x, off.z).length())
			least = minf(least, p.planar_velocity().length())
		t.check("%.1f m aside the skirt is solid" % aside, near > Pump.SKIRT + 0.7, "%.2f m" % near)
		if aside == 0.0:
			t.eq("a blow is answered once", view.heard.count("thud"), 1)
			t.eq("it winds nothing", wound, 0.0)
		else:
			t.check("%.1f m aside the ball slides on" % aside, least > 19.0 * aside / 9.15 * 0.85, "%.1f m/s" % least)


# On the shortest line the ball goes round the skirt and keeps its speed. Where the wheel hangs far off when the hook takes
# it, the line first has to come round, and the ball still never crawls.
func _shortest_line() -> void:
	for spin: float in [-1.0, 1.0]:
		for apart: float in [0.0, 90.0, 180.0, -90.0]:
			await _round_the_skirt(spin, apart)


func _round_the_skirt(spin: float, apart: float) -> void:
	var p = game.player
	var case := "way %+.0f, wheel %.0f degrees off" % [spin, apart]
	await _shut()
	p.reset_to(_at(2.0, 14.0), Vector3.RIGHT.rotated(Vector3.UP, 2.0 - spin * PI * 0.5) * 20.0)
	driver.arm_yaw = 2.0 + deg_to_rad(apart)
	await _frames(2)
	p.grapple_to(driver.grip_point(), Vector3.UP, w)
	p.source.hold = {"harpoon_held": true}
	view.heard.clear()
	var near := INF
	var short := INF
	var least := INF
	for tick in Engine.physics_ticks_per_second * 4:
		driver.swing.lift = 0.0
		await _frames(1)
		var off: Vector3 = p.shown_position() - driver.pressure.origin
		near = minf(near, Vector2(off.x, off.z).length())
		short = minf(short, p.shown_position().distance_to(driver.grip_point()))
		least = minf(least, p.planar_velocity().length())
	t.check(case + ": the line gets as short as it can", short < 7.0, "%.2f m" % short)
	t.eq(case + ": no blow against the skirt", view.heard.count("thud"), 0)
	t.check(case + ": the ball keeps going round", least > (12.0 if apart == 0.0 else ROLLS), "least %.1f m/s, nearest %.2f m" % [least, near])
	p.source.hold = {}
	p.release_grapple()
	await _frames(3)


# A slow ball goes round the way its player steers, also where the wheel alone would run the other way.
func _steered() -> void:
	var p = game.player
	for side: float in [-1.0, 1.0]:
		await _shut()
		driver.swing.lift = 0.0
		var out := Vector3.RIGHT.rotated(Vector3.UP, 2.0)
		var way := Vector3.UP.cross(out) * side
		p.reset_to(_at(2.0, 18.0))
		await _frames(Engine.physics_ticks_per_second)
		# It drifts a little against the steering.
		p.reset_to(_at(2.0, 18.0), -out * 8.0 - way * 2.0)
		game.camera.snap(-out)
		await _frames(2)
		p.grapple_to(driver.grip_point(), Vector3.UP, w)
		p.source.hold = {"harpoon_held": true, "move": Vector2(-out.cross(Vector3.UP).dot(way), 0.0)}
		var against := 0
		var pulled := 0.0
		for tick in Engine.physics_ticks_per_second:
			await _frames(1)
			var to: Vector3 = p.shown_position() - driver.pressure.origin
			var steer: float = to.normalized().cross(p.held_heading()).y
			var ahead := angle_difference(atan2(-to.z, to.x), driver.arm_yaw)
			pulled = maxf(pulled, ahead * signf(steer))
			against += int(absf(steer) > 0.5 and ahead * signf(steer) < -0.05)
		t.check("steered %+.0f: the wheel runs that way" % side, pulled > 0.2, "%.2f rad" % pulled)
		t.check("steered %+.0f: and never the other way" % side, against <= 2, "%d ticks" % against)
		p.source.hold = {}
		p.release_grapple()
		await _frames(3)


# Round two on a short tight line, going the wrong way. The wheel never snatches the ball, whatever is held: toward the
# pump, or back to turn round. Whoever holds back is helped round the right way. The view looks along the way the ball goes.
func _steered_back() -> void:
	var p = game.player
	var hz := Engine.physics_ticks_per_second
	await _shut()
	driver.swing.phase = 2
	for turn: float in [-1.0, 1.0]:
		for back: bool in [false, true]:
			driver.swing.turn = turn
			driver.swing.lift = 0.0
			var out := Vector3.RIGHT.rotated(Vector3.UP, 2.0)
			var way := Vector3.UP.cross(out) * turn
			p.reset_to(_at(2.0, 17.0))
			await _frames(hz)
			p.reset_to(_at(2.0, 17.0), way * 13.0)
			game.camera.snap(way)
			await _frames(1)
			p.grapple_to(driver.grip_point(), Vector3.UP, w)
			p.source.hold = {"harpoon_held": true, "move": Vector2(0.0, -1.0) if back else Vector2(signf(way.cross(Vector3.UP).dot(-out)), 0.0)}
			var speeds := PackedFloat32Array()
			var gain := 0.0
			var turned := -1.0
			for tick in hz * 5:
				await _frames(1)
				game.run.hp = game.run.max_hp
				var v: Vector3 = p.planar_velocity()
				speeds.append(v.length())
				gain = maxf(gain, v.length() - speeds[maxi(0, tick - hz / 5)])
				if v.length() > 3.0 and not back:
					game.camera.yaw = rotate_toward(game.camera.yaw, atan2(-v.x, -v.z), deg_to_rad(200.0) / hz)
				var to: Vector3 = p.shown_position() - driver.pressure.origin
				if v.length() > 6.0 and driver.swing.winds(Vector2(to.x, to.z).normalized().cross(Vector2(v.x, v.z))):
					turned = float(tick) / hz
					break
				if not p.kit.hooked:
					break
			var case := "turn %+.0f, holding %s" % [turn, "back" if back else "toward the pump"]
			t.check(case + ": the wheel never snatches the ball", gain < 9.0, "%.1f m/s more within a fifth of a second" % gain)
			if back:
				t.check(case + ": the ball comes round the right way", turned >= 0.0, "%.2f s" % turned)
			p.source.hold = {}
			p.release_grapple()
			await _frames(3)
	driver.swing.phase = 1
	driver.swing.turn = 0.0
	driver.swing.rise = 0.0
	driver.swing.return_left = 0.0


# Nobody has to steer: thrown straight at the pump, the line takes the ball round and winds the cap open. Three quarters of a
# turn take a slow ball from far out a good six seconds.
func _head_on() -> void:
	var p = game.player
	for far: float in [16.0, 28.0]:
		for speed: float in [8.0, 18.0]:
			await _shut()
			driver.swing.lift = 0.0
			p.reset_to(_at(2.0, far), -Vector3.RIGHT.rotated(Vector3.UP, 2.0) * speed)
			await _frames(roundi(Engine.physics_ticks_per_second * 0.1))
			p.grapple_to(driver.grip_point(), Vector3.UP, w)
			p.source.hold = {"harpoon_held": true}
			var slow := 0
			var most := 0.0
			var ready := -1.0
			for tick in Engine.physics_ticks_per_second * 8:
				await _frames(1)
				var v: float = p.planar_velocity().length()
				slow += int(v < 5.0)
				most = maxf(most, v)
				if driver.swing.ready():
					ready = float(tick) / Engine.physics_ticks_per_second
					break
			var case := "%.0f m out at %.0f m/s" % [far, speed]
			t.check(case + ": the cap opens", ready > 0.0 and ready < 7.5, "%.2f s" % ready)
			t.check(case + ": the ball never hangs still", slow <= roundi(Engine.physics_ticks_per_second * 0.3), "%d ticks" % slow)
			t.check(case + ": nor does the wheel whirl it", most < 45.0, "%.1f m/s" % most)
			p.source.hold = {}
			p.release_grapple()
			await _frames(3)
	driver.swing.lift = 0.0


# In the second round the pump turns only one way. The other way it jams, knocks, and jerks the right way.
func _wrong_way() -> void:
	var p = game.player
	driver.swing.phase = 2
	driver.swing.return_left = 0.0
	for right: bool in [false, true]:
		await _shut()
		driver.swing.turn = -1.0
		driver.swing.lift = 0.0
		view.heard.clear()
		var spin: float = driver.swing.turn if right else -driver.swing.turn
		# A rising angle in the X-Z plane is a falling yaw.
		p.reset_to(_at(2.0, 16.0), Vector3.RIGHT.rotated(Vector3.UP, 2.0 - spin * PI * 0.5) * 18.0)
		await _frames(2)
		p.grapple_to(driver.grip_point(), Vector3.UP, w)
		p.source.hold = {"harpoon_held": true}
		var jerked := 0.0
		var mark := INF
		driver.pressure.warning = 0.0
		for tick in Engine.physics_ticks_per_second * 2:
			await physics_frame
			game.run.hp = game.run.max_hp
			jerked = driver.jerk() if absf(driver.jerk()) > absf(jerked) else jerked
			if mark == INF and driver.pressure.warning > 0.0 and driver.swing.jammed:
				mark = Vector2(driver.pressure.strike.x, driver.pressure.strike.z).distance_to(Vector2(p.shown_position().x, p.shown_position().z))
			if driver.swing.lift > 0.5:
				break
		if right:
			t.check("the right way winds", driver.swing.lift > 0.5, "%.2f" % driver.swing.lift)
			t.eq("and does not knock", view.heard.count("jam"), 0)
		else:
			t.eq("the wrong way winds nothing", driver.swing.lift, 0.0)
			t.check("it knocks again and again", view.heard.count("jam") >= 2, str(view.heard))
			t.check("the wheel jerks the right way", jerked > 0.08, "%.3f" % jerked)
			t.check("while it knocks, the next mark lies where the ball is", mark < 2.0, "%.1f m" % mark)
		p.source.hold = {}
		p.release_grapple()
		await _frames(3)


# Nobody joins in before the first catch, while the line holds or while a mouth stands open. The keys for a smash show only where it takes one.
func _alone() -> void:
	var director = game.world.director
	var p = game.player
	for round_no: int in [1, 2]:
		driver.swing.phase = round_no - 1
		driver.swing.advance()
		driver.swing.turn = 0.0
		driver.swing.return_left = 0.0
		await _frames(3)
		t.check("before the first catch of round %d nobody joins in" % round_no, director.paused)
	p.reset_to(_at(2.0, 20.0), Vector3.RIGHT.rotated(Vector3.UP, 2.0 + PI * 0.5) * 16.0)
	await _frames(2)
	p.grapple_to(driver.grip_point(), Vector3.UP, w)
	p.source.hold = {"harpoon_held": true}
	await _frames(10)
	t.check("on the line nobody joins in", director.paused)
	p.source.hold = {}
	p.release_grapple()
	await _frames(3)
	t.check("between two throws helpers may come", not director.paused)
	var here := Vector2(p.shown_position().x, p.shown_position().z)
	t.eq("but no ramp flipper", director.request_arrivals("ramp_flipper", 1, here, Vector2.UP), 0)
	t.check("a chaser does", director.request_arrivals("chaser", 1, here, Vector2.UP) > 0)
	for round_no: int in [1, 2]:
		driver.swing.phase = round_no
		w.apply_posture_hit({"gain": 100.0, "lift": true})
		await _frames(2)
		t.check("nor while the mouth is open", director.paused)
		t.eq("keys for a smash in round %d" % round_no, game.hud.first_steps.core_open(), round_no == 2)
		await _shut()


# The white mark stands on the wheel or on the open mouth, and otherwise nowhere.
func _marks() -> void:
	for case: String in ["the wheel swings away", "the wheel is back", "last round, too close", "last round, on the bank"]:
		var holds: bool = case in ["the wheel is back", "last round, on the bank"]
		driver.swing.phase = 3 if case.begins_with("last") else 2
		for on_wheel: bool in [false, true]:
			driver.swing.return_left = 2.0 if case == "the wheel swings away" else 0.0
			await _throw_at_wheel(case + (", dot on it" if on_wheel else ""), 18.0 if case.ends_with("close") else 27.0, holds, on_wheel)
	driver.swing.phase = 2
	w.apply_posture_hit({"gain": 100.0, "lift": true})
	t.eq("on the open mouth", driver.plate_targets(w), [{"at": driver.core_point(), "what": "core"}])
	await _shut()


# While the ball hangs on the wheel and the player looks along the ride, the wheel stays in the picture. It is dark while a
# mouth stands open and yellow again as soon as that has shut.
func _wheel_in_sight() -> void:
	var p = game.player
	var ring := view.find_child("Handle", true, false) as MeshInstance3D
	driver.swing.phase = 1
	driver.swing.turn = 0.0
	driver.swing.return_left = 0.0
	for speed: float in [12.0, 20.0, 30.0]:
		await _shut()
		var way := Vector3.RIGHT.rotated(Vector3.UP, 2.0 + PI * 0.5)
		p.reset_to(_at(2.0, 20.0), way * speed)
		game.camera.snap(way)
		await _frames(2)
		p.grapple_to(driver.grip_point(), Vector3.UP, w)
		p.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}
		var most := 0.0
		var solid := 0
		var ticks := 0
		for tick in Engine.physics_ticks_per_second * 4:
			await _frames(1)
			var v: Vector3 = p.planar_velocity()
			var pump: Vector3 = (driver.pressure.origin - p.shown_position()).slide(Vector3.UP).normalized()
			game.camera.snap(v.normalized().slerp(pump, 0.2) if v.length() > 3.0 else pump)
			if driver.swing.ready() or not p.kit.hooked:
				break
			ticks += 1
			most = maxf(most, view.glass(ring))
			solid += int(view.glass(ring) == 0.0)
		t.check("on the line at %.0f m/s the wheel stays to be seen" % speed, ticks > 60 and most <= View.GLASS and solid > ticks * 0.8,
				"solid %d of %d ticks, at most %.2f glass" % [solid, ticks, most])
		p.source.hold = {}
		p.release_grapple()
		await _frames(3)
	await _shut()
	w.apply_posture_hit({"gain": 100.0, "lift": true})
	await _frames(3)
	t.check("the wheel is dark while a mouth is open", ring.material_override != null)
	await _shut()
	await _frames(2)
	t.eq("and yellow once it is shut", ring.material_override, null)


# Where a line would not hold, nothing invites one: no mark, no aim, a dark wheel. Where the mark is, the line stays on.
func _throw_at_wheel(case: String, far: float, holds: bool, on_wheel: bool) -> void:
	var p = game.player
	await _shut()
	p.reset_to(_at(2.0, far))
	game.camera.snap(((driver.pressure.origin - _at(2.0, far)) * Vector3(1, 0, 1)).normalized())
	# The mark rests after a hook that came off, and the wheel still takes one just after its light went out.
	await _frames(ceili(Engine.physics_ticks_per_second * (maxf(Pump.RING_WAITS, Pump.KEEPS_S) + 0.1)))
	if on_wheel:
		await _dot_on_wheel(case)
	var ring := view.find_child("Handle", true, false) as MeshInstance3D
	t.eq(case + ": a mark", driver.plate_targets(w).size(), int(holds))
	t.eq(case + ": the aim is the wheel", p.kit.aim.get("body") == w, holds)
	t.eq(case + ": the wheel is dark", ring.material_override != null, not holds)
	p.source.hold = {"harpoon_held": true}
	p.source.press = {"harpoon_pressed": true}
	await _frames(20)
	t.eq(case + ": the line holds", p.kit.hooked and p.kit.anchor_body == w, holds)
	p.source.hold = {}
	p.release_grapple()
	await _frames(3)


# Nothing of the pump vanishes. What hides the ball turns to glass, and back.
func _glass() -> void:
	var bell := view.find_child("Bell", true, false) as MeshInstance3D
	# Out in the open first: the thin lines of a horn round the ball come and go with the glass and are no part of it.
	var clear := _at(2.0, 12.0)
	game.player.reset_to(clear)
	await _frames(2)
	game.camera.cam.global_position = _at(2.0, 13.5) + Vector3.UP * 3.0
	game.camera.cam.look_at(clear)
	for n in 3:
		driver.clock += 1.0
		view.pose(w, driver)
	var whole := view.find_children("*", "MeshInstance3D", true, false).filter(func(part: Node3D) -> bool: return part.is_visible_in_tree())
	for behind: bool in [false, true, false]:
		var here := _at(2.0, -12.0 if behind else 12.0)
		game.player.reset_to(here)
		await _frames(2)
		var cam: Camera3D = game.camera.cam
		# Near enough for the glass of the housing: further off, the hole opens in it.
		cam.global_position = _at(2.0, 13.5) + Vector3.UP * 3.0
		cam.look_at(here)
		driver.clock += 1.0
		view.pose(w, driver)
		if behind:
			t.check("the skirt before the ball is glass", view.glass(bell) > 0.5, "%.2f" % view.glass(bell))
		else:
			t.eq("the skirt behind the ball is solid", view.glass(bell), 0.0)
		if T.plant_active("--plant=lost-part"):
			bell.hide()
		if T.plant_active("--plant=lost-horn"):
			for horn: Node3D in view.find_children("Horn", "MeshInstance3D", true, false):
				horn.hide()
		var lost := whole.filter(func(part: Node3D) -> bool: return not part.is_visible_in_tree() and not _back_to_solid(part)).map(func(part: Node3D) -> String: return str(view.get_path_to(part)))
		t.check("no part is gone", lost.is_empty(), ", ".join(lost))
	# A horn the lens has got into does not darken the picture.
	var horn: Node3D = view.find_child("Horn", true, false)
	var middle: Vector3 = driver.pressure.origin + driver.booms.horn_point(0)
	game.player.reset_to(Vector3(middle.x, driver.pressure.origin.y + 1.05, middle.z) + driver.pressure.origin.direction_to(middle) * Vector3(10, 0, 10))
	await _frames(2)
	game.camera.cam.global_position = middle
	driver.clock += 1.0
	view.pose(w, driver)
	t.check("a horn round the lens is almost gone", view.glass(horn) > 0.9, "%.2f" % view.glass(horn))
	# With the ball and the lens both right at the skirt, the skirt does not fill the picture.
	var here := _at(2.0, 9.4)
	game.player.reset_to(here)
	await _frames(2)
	game.camera.cam.global_position = _at(4.1, 9.4) + Vector3.UP
	driver.clock += 1.0
	view.pose(w, driver)
	t.check("the skirt right before the lens is almost gone", view.glass(bell) > 0.9, "%.2f" % view.glass(bell))
	# On the edge of the skirt the picture stays calm: the ball in and out of sight ten times a second changes nothing. The
	# lens stands where the housing opens by its own glass, and it stays there: the game looks through it in between too.
	game.camera.process_mode = Node.PROCESS_MODE_DISABLED
	game.player.reset_to(_at(2.0, 12.0))
	await _frames(2)
	game.camera.cam.global_position = _at(2.0, 13.5) + Vector3.UP * 3.0
	for i in 2:
		driver.clock += 1.0
		view.pose(w, driver)
	t.eq("the skirt is solid again", view.glass(bell), 0.0)
	var turns := 0
	var was := view.glass(bell)
	var rising := true
	var most := 0.0
	for look in 40:
		game.player.reset_to(_at(2.0, -12.0 if look % 2 == 0 else 12.0))
		await _frames(2)
		game.camera.cam.global_position = _at(2.0, 13.5) + Vector3.UP * 3.0
		driver.clock += 1.0 if T.plant_active("--plant=nervous-glass") else 0.05
		view.pose(w, driver)
		var now := view.glass(bell)
		if now != was and (now > was) != rising:
			turns += 1
			rising = not rising
		was = now
		most = maxf(most, now)
	t.check("the skirt does turn to glass on the way", most > 0.5, "%.2f" % most)
	t.eq("glass does not flicker", turns, 0)
	game.camera.process_mode = Node.PROCESS_MODE_INHERIT


# Near the lens each part follows one rule: what turns to glass by itself is never hidden as well, and right before the
# lens it does not stay solid, wherever the ball is.
func _one_rule_at_the_lens() -> void:
	await _shut()
	if T.plant_active("--plant=marks"):
		for part: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
			part.remove_meta(NearLens.OWN_RULE)
	var cam: Camera3D = game.camera.cam
	for spot: Array in [["skirt", "Bell"], ["boom", "Boom"], ["wheel", "Handle"], ["dark wheel", "Handle"], ["horn", "Horn"]]:
		var part := view.find_child(spot[1], true, false) as MeshInstance3D
		# The ball beyond the part, then the ball behind the lens.
		for beyond: bool in [true, false]:
			var case := "%s right before the lens, ball %s" % [spot[0], "beyond it" if beyond else "behind the lens"]
			var face := _face(part)
			game.player.reset_to(face[0] + face[1] * (-12.0 if beyond else 12.0))
			await _frames(1)
			# The wheel goes round with the ball, so the lens goes to where the part hangs now.
			w.set_harpoon_anchor(spot[0] != "dark wheel")
			view.pose(w, driver)
			face = _face(part)
			cam.global_position = face[0] + face[1] * 0.6
			cam.look_at(face[0])
			for i in 2:
				driver.clock += 1.0
				view.pose(w, driver)
			var apart: float = cam.global_position.distance_to(_face(part)[0])
			t.check(case + ": it hangs there", apart < 0.7, "%.2f m" % apart)
			var rule := NearLens.new()
			for i in 3:
				rule.step([w], cam, game.player.shown_position(), 0.1)
			t.check(case + ": not hidden as well", not rule.hides(part))
			if T.plant_active("--plant=paint") and part.material_override != null:
				part.material_override = StandardMaterial3D.new()
			t.check(case + ": does not stay solid", _drawn_glass(part) > 0.9, "%.2f" % _drawn_glass(part))
			rule.clear()
		if spot[0] == "dark wheel":
			t.check("the dark wheel wears a paint over all of it", part.material_override != null)
	w.set_harpoon_anchor(true)


# The thin lines stand in for a horn while it is glass. They may go once the horn itself is there again and solid.
func _back_to_solid(part: Node3D) -> bool:
	var horn := part.get_parent().find_child("Horn", true, false) as MeshInstance3D if part.name == "Outline" else null
	return horn != null and horn.is_visible_in_tree() and view.glass(horn) == 0.0


# How much of a part is see-through in the paint that is drawn.
func _drawn_glass(part: MeshInstance3D) -> float:
	var least := 1.0
	for i in part.mesh.get_surface_count():
		var paint := (part.material_override if part.material_override != null else part.get_active_material(i)) as BaseMaterial3D
		var on := paint.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		least = minf(least, paint.distance_fade_max_distance / View.DITHER_SPAN if on else 0.0)
	return least


# A spot on the part's side, and the level way that leads off it there: the outermost point along that way.
func _face(part: MeshInstance3D) -> Array[Vector3]:
	var middle: Vector3 = part.global_transform * part.get_aabb().get_center() - driver.pressure.origin
	var side := middle.slide(Vector3.UP).normalized().cross(Vector3.UP) if part.name != "Bell" else Vector3.RIGHT
	var faces := part.mesh.get_faces()
	var best := Vector3.ZERO
	var most := -INF
	for i in range(0, faces.size(), 3):
		var at: Vector3 = part.global_transform * ((faces[i] + faces[i + 1] + faces[i + 2]) / 3.0)
		if at.dot(side) > most:
			most = at.dot(side)
			best = at
	return [best, side]


# The share of the ball's round picture that lies behind a part.
func _ball_behind(part: MeshInstance3D, shape: TriangleMesh, lens: Vector3, ball: Vector3) -> float:
	var into := part.global_transform.affine_inverse()
	var seen := Basis.looking_at(ball - lens)
	var behind := 0
	var all := 0
	for x in range(-4, 5):
		for y in range(-4, 5):
			var spot := Vector2(x, y) / 4.0
			if spot.length() > 1.0:
				continue
			all += 1
			behind += int(not shape.intersect_segment(into * lens, into * (ball + (seen.x * spot.x + seen.y * spot.y) * Tuning.RADIUS)).is_empty())
	return behind / float(all)


# The horns hang in the way of a ball that goes round where they stand. They may cross it, but only for a blink does more
# than half of what lies between lens and ball stay solid. Everything of one horn thins out together.
func _under_the_horns() -> void:
	var p = game.player
	var hz := Engine.physics_ticks_per_second
	# Only the machine: the floor marks beside it come and go.
	var parts: Array = view.get_node("Machine").find_children("*", "MeshInstance3D", true, false).filter(func(part: MeshInstance3D) -> bool: return part.mesh != null)
	if T.plant_active("--plant=thick-lines"):
		for part: MeshInstance3D in parts:
			if part.name == "Outline":
				part.mesh = BoxMesh.new()
				part.mesh.size = Vector3(4, 4, 4)
	var shapes := {}
	var lined := 0.0
	for speed: float in [15.0, 22.0]:
		for spin: float in [1.0, -1.0]:
			for share: float in [0.0, 0.35]:
				await _shut()
				p.reset_to(_at(0.4, 24.0), Vector3.UP.cross(Vector3.RIGHT.rotated(Vector3.UP, 0.4)) * spin * speed)
				p.source.hold = {"move": Vector2(0, 1)}
				var covered := 0
				var longest := 0
				var crossed := 0
				var thick := 0
				var thickest := 0
				var worst := ""
				for tick in hz * 5:
					var ball: Vector3 = p.shown_position()
					var out: Vector3 = (ball - driver.pressure.origin).slide(Vector3.UP).normalized()
					var way: Vector3 = (Vector3.UP.cross(out) * spin + out * clampf(24.0 - (ball - driver.pressure.origin).slide(Vector3.UP).length(), -4.0, 4.0) * 0.1).normalized()
					game.camera.snap(way.slerp(-out, share))
					await _frames(1)
					driver.pressure.warning = 0.0
					ball = p.shown_position()
					var lens: Vector3 = game.camera.cam.global_position
					var solid := 0.0
					var by := ""
					var horn := 0.0
					for part: MeshInstance3D in parts:
						if not part.is_visible_in_tree():
							continue
						var into := part.global_transform.affine_inverse()
						if not part.get_aabb().intersects_segment(into * lens, into * ball):
							continue
						if not shapes.has(part):
							shapes[part] = part.mesh.generate_triangle_mesh()
						if shapes[part] != null and not shapes[part].intersect_segment(into * lens, into * ball).is_empty():
							var of_horn := String(view.get_path_to(part)).contains("Horn")
							var opaque: float = 1.0 if of_horn and T.plant_active("--plant=solid-horn") else 1.0 - view.glass(part)
							if of_horn:
								horn = maxf(horn, opaque)
							# Thin lines are no wall: they count once they take this much of the ball.
							if part.name == "Outline":
								var share_hidden := _ball_behind(part, shapes[part], lens, ball)
								lined = maxf(lined, share_hidden)
								if share_hidden < LINES_HIDE:
									continue
							if opaque > solid:
								solid = opaque
								by = part.name
					crossed += int(solid > 0.0)
					thick = thick + 1 if horn > TRACE else 0
					thickest = maxi(thickest, thick)
					covered = covered + 1 if solid > 0.5 else 0
					if covered > longest:
						longest = covered
						worst = by
				var case := "%.0f m/s round %+.0f, looking %.0f %% at the pump" % [speed, spin, share * 100.0]
				t.check(case + ": a horn hides the ball for a blink at most", longest <= roundi(BLINK * hz), "%.2f s, last %s, something before it for %.2f s" % [float(longest) / hz, worst, float(crossed) / hz])
				t.check(case + ": then only a trace of the horn is left", thickest <= roundi(THINS * hz), "%.2f s" % (float(thickest) / hz))
				p.source.hold = {}
	print("thin lines: at most %.0f %% of the ball at one moment" % (lined * 100.0))
