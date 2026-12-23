# smoke: solo timeout=240s fixed-fps=90 (hooks, circles and rams the pump and listens for its answers)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const Pump := preload("res://src/combat/warden_flume.gd")
const T := preload("res://tests/support/t.gd")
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
	await _small_machine()
	await _skirt()
	await _shortest_line()
	await _head_on()
	await _steered()
	await _steered_back()
	await _wrong_way()
	await _marks()
	await _alone()
	await _glass()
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
			for i in 8:
				var to: Vector3 = game.camera.aim_origin().direction_to(driver.grip_point())
				game.camera.pitch += asin(to.y) - asin(game.camera.aim_forward().y)
				await _frames(1)
			var off: float = game.camera.aim_forward().angle_to(driver.grip_point() - game.camera.aim_origin())
			t.check(case + ": the dot is on it", rad_to_deg(off) < 1.0, "%.1f degrees" % rad_to_deg(off))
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


# On the shortest line the ball goes round the skirt and keeps its speed.
func _shortest_line() -> void:
	var p = game.player
	for spin: float in [-1.0, 1.0]:
		await _shut()
		p.reset_to(_at(2.0, 14.0), Vector3.RIGHT.rotated(Vector3.UP, 2.0 - spin * PI * 0.5) * 20.0)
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
		t.check("way %+.0f: the line gets as short as it can" % spin, short < 7.0, "%.2f m" % short)
		t.eq("way %+.0f: no blow against the skirt" % spin, view.heard.count("thud"), 0)
		t.check("way %+.0f: the ball keeps going round" % spin, least > 12.0, "least %.1f m/s, nearest %.2f m" % [least, near])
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


# Nobody has to steer: thrown straight at the pump, the line takes the ball round and winds the cap open. Half a turn takes
# a slow ball from far out a good four seconds.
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
			t.check(case + ": the cap opens", ready > 0.0 and ready < 5.0, "%.2f s" % ready)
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
	driver.swing.phase = 2
	driver.swing.return_left = 2.0
	w.set_harpoon_anchor(false)
	t.eq("no mark while there is nothing to do", driver.plate_targets(w), [])
	w.set_harpoon_anchor(true)
	driver.swing.return_left = 0.0
	w.apply_posture_hit({"gain": 100.0, "lift": true})
	t.eq("on the open mouth", driver.plate_targets(w), [{"at": driver.core_point(), "what": "core"}])
	await _shut()


# Nothing of the pump vanishes. What hides the ball turns to glass, and back.
func _glass() -> void:
	var bell := view.find_child("Bell", true, false) as MeshInstance3D
	var whole := view.find_children("*", "MeshInstance3D", true, false).filter(func(part: Node3D) -> bool: return part.is_visible_in_tree())
	var seen := {}
	for behind: bool in [false, true, false]:
		var here := _at(2.0, -12.0 if behind else 12.0)
		game.player.reset_to(here)
		await _frames(2)
		var cam: Camera3D = game.camera.cam
		cam.global_position = _at(2.0, 17.0) + Vector3.UP * 3.0
		cam.look_at(here)
		driver.clock += 1.0
		view.pose(w, driver)
		if behind:
			t.check("the skirt before the ball is glass", view.glass(bell) > 0.5, "%.2f" % view.glass(bell))
		else:
			t.eq("the skirt behind the ball is solid", view.glass(bell), 0.0)
		seen[behind] = whole.all(func(part: Node3D) -> bool: return part.is_visible_in_tree())
		t.check("no part is gone", seen[behind])
	# A horn the lens has got into does not darken the picture.
	var horn: Node3D = view.find_child("Horn", true, false)
	var middle: Vector3 = driver.pressure.origin + driver.booms.horn_point(0)
	game.player.reset_to(Vector3(middle.x, driver.pressure.origin.y + 1.05, middle.z) + driver.pressure.origin.direction_to(middle) * Vector3(10, 0, 10))
	await _frames(2)
	game.camera.cam.global_position = middle
	driver.clock += 1.0
	view.pose(w, driver)
	t.check("a horn round the lens is almost gone", view.glass(horn) > 0.9, "%.2f" % view.glass(horn))
	# On the edge of the skirt the picture stays calm: the ball in and out of sight ten times a second changes nothing.
	var turns := 0
	var was := view.glass(bell)
	var rising := true
	for look in 40:
		var here := _at(2.0, -12.0 if look % 2 == 0 else 12.0)
		game.player.reset_to(here)
		await _frames(2)
		driver.clock += 0.05
		view.pose(w, driver)
		var now := view.glass(bell)
		if now != was and (now > was) != rising:
			turns += 1
			rising = not rising
		was = now
	t.eq("glass does not flicker", turns, 0)
