extends SceneTree
# smoke: solo fixed-fps=90

# The ride asks for the hit. The real game and the real Warden: a ball is put in a lit mouth, a
# player's keys and view are held on it, and it has to take a square off the Warden. The keys
# keep their meaning round the bore, so holding on, dashing after the way out, letting go and
# looking aside all hit. What D or S held does is printed, not judged.
# Plant: with the keys read straight off the camera, holding W misses.
# Turned keys give the camera's frame back: at once when let go, over a moment on landing or on a
# view turned after the throw. With no Warden, and with one that does not read keys, the frame is
# the camera's exactly.
# And the way in is kept clear: a guard standing in a lit mouth walks off, and stays off.
# Plant: left where it stands, it does not.
# No bar is up before the first lamps; then it is the Lamp Warden's, whose death has its own tip.
const T := preload("res://tests/support/t.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const DeathTips := preload("res://src/core/death_tips.gd")

const ENTRIES := [14.0, 20.0, 28.0]
# Name, held keys (x right, y onwards), view off the mouth's line, a dash after the way out, judged.
const STYLES := [
	["W held", Vector2(0, 1), 0.0, false, true],
	["W held and a dash", Vector2(0, 1), 0.0, true, true],
	["keys released", Vector2.ZERO, 0.0, false, true],
	["view turned 90", Vector2(0, 1), PI / 2.0, false, true],
	["D held", Vector2(1, 0), 0.0, false, false],
	["S held", Vector2(0, -1), 0.0, false, false],
]
# Longer than any way round; a ball not out by now is stuck.
const RIDE_S := 24.0
const DASH_S := 0.4

var t := T.new("caisson_hit_test")
var game
var player
var warden
var fight
var _ringed := []
var _missed := 0
# Ticks with the keys turned from the view, and ticks the player's view was not the camera's.
var _turned := 0
var _view_off := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 600:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(1):
			break
	var first := "no Warden" if not is_instance_valid(game.flow.warden) else "the first stage's Warden"
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _camera_frame("%d Hz, %s" % [hz, first])
	Engine.physics_ticks_per_second = rate
	_other_wardens()
	game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(4):
			break
	warden = game.flow.warden
	for i in 900:
		if warden.mount_driver.caisson != null:
			break
		await physics_frame
	fight = warden.mount_driver.caisson
	if t.check("the park uses the caisson", fight != null):
		await _bar()
		_roofs()
		_seen_through()
		for hz in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			_give_back(hz)
		Engine.physics_ticks_per_second = rate
		await _stick()
		var clear := await _mouth_guards(0)
		t.check("guards in a lit mouth walk off and stay off", clear >= Fight.CLEAR_MOUTH - 0.5, "nearest %.1f m" % clear)
		fight.clears_mouths = false
		var planted_near := await _mouth_guards(0)
		t.check("plant: left to themselves they do not", planted_near < Fight.CLEAR_MOUTH - 0.5, "nearest %.1f m" % planted_near)
		fight.clears_mouths = true
		for mouth in fight.ways.size():
			for style: Array in STYLES:
				var hits := 0
				for entry: float in ENTRIES:
					hits += int(await _ride(mouth, style, entry))
				if style[4]:
					t.eq("mouth %d, %s: every entry hits" % [mouth, style[0]], hits, ENTRIES.size())
		for hz in [60, 120]:
			Engine.physics_ticks_per_second = hz
			for mouth in fight.ways.size():
				t.check("mouth %d, %d Hz, W held: hits" % [mouth, hz], await _ride(mouth, STYLES[0], 20.0))
		Engine.physics_ticks_per_second = rate
		for mouth in fight.ways.size():
			await _ride(mouth, ["view turned after the throw", Vector2(0, 1), 0.0, false, false], 20.0, 1.2)
		fight.turns_keys = false
		var planted := 0
		for mouth in fight.ways.size():
			for entry: float in ENTRIES:
				planted += int(await _ride(mouth, STYLES[0], entry))
		t.check("plant: today's keys turn it red", planted < fight.ways.size() * ENTRIES.size(),
			"%d of %d still hit" % [planted, fight.ways.size() * ENTRIES.size()])
		fight.turns_keys = true
		t.check("a missed throw was seen, with its ring", _missed > 0, str(_missed))
		t.check("round the bores the keys turn and the view stays the camera's", _turned > 0 and _view_off == 0,
			"%d ticks turned, %d with another view" % [_turned, _view_off])
	StageLocks.active = locks
	quit(t.verdict())


# Two seconds of every way of holding the keys, the view turning, and every frame the keys are
# read straight off the camera.
func _camera_frame(where: String) -> void:
	var hold = player.source.hold
	var frames := 0
	var off := 0
	for tick in 2 * Engine.physics_ticks_per_second:
		var quarter := tick * 8 / Engine.physics_ticks_per_second
		hold.move = [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0), Vector2.ZERO][quarter % 5]
		game.camera.yaw = wrapf(game.camera.yaw + 0.02, -PI, PI)
		await physics_frame
		await physics_frame
		frames += 1
		off += int(player.drive_basis != game.camera.yaw_basis())
	hold.move = Vector2.ZERO
	t.check("%s, the keys' frame is the camera's every frame" % where, off == 0, "%d of %d frames off" % [off, frames])


# A Warden with no rule of its own leaves the camera's frame alone. The plant is one that turns
# it: what it says is what the game takes, so the check can see it.
func _other_wardens() -> void:
	var view: Basis = game.camera.yaw_basis()
	var plain := Node3D.new()
	var odd := _Turning.new()
	for hz in [60, 90, 120]:
		t.check("%d Hz: no Warden, the camera's frame" % hz, game.keys_frame(null, 1.0 / hz) == view)
		t.check("%d Hz: a Warden that reads no keys, the camera's frame" % hz, game.keys_frame(plain, 1.0 / hz) == view)
		t.check("%d Hz: plant: one that turns them is seen" % hz, game.keys_frame(odd, 1.0 / hz) != view)
	plain.free()
	odd.free()


class _Turning extends Node3D:
	func keys_basis(view: Basis, _ball: Vector3, _held: bool, _grounded: bool, _delta: float) -> Basis:
		return Basis(Vector3.UP, 0.5) * view


# The angle the keys are turned from the camera, asked of the fight itself along one bore.
func _off(at: Vector3, held: bool, grounded: bool, delta: float, look := 0.0) -> float:
	var view := Basis(Vector3.UP, look)
	return absf(wrapf(fight.keys_basis(view, at, held, grounded, delta).get_euler().y - look, -PI, PI))


# Ride a ball's place up the first bore by hand, out into the air, so the keys are turned right round.
func _thrown(delta: float) -> Vector3:
	var way = fight.ways[0]
	var air: Vector3 = fight.centre + Vector3.UP * 12.0
	_off(air, false, false, delta)
	var mouth: Vector3 = way.frame(-way.mouth_m + 1.0).origin
	var home: Vector3 = way.frame(way.total - 4.0).origin
	_off(mouth, true, true, delta)
	_off(home, true, true, delta)
	return air


func _give_back(hz: int) -> void:
	var delta := 1.0 / hz
	var air := _thrown(delta)
	t.near("%d Hz: in the air after the way out the keys stay turned right round" % hz, _off(air, true, false, delta), PI, 0.01)
	t.near("%d Hz: let go, the camera's frame at once" % hz, _off(air, false, false, delta), 0.0, 0.001)
	for why: String in ["landing with the key held", "the view turned 50 degrees"]:
		air = _thrown(delta)
		_off(air, true, false, delta)
		var landing := why.begins_with("landing")
		var look := 0.0 if landing else deg_to_rad(50.0)
		var before := PI
		var most := 0.0
		var ticks := 0
		while before > 0.001 and ticks < hz:
			var now := _off(air, true, landing, delta, look)
			most = maxf(most, before - now)
			before = now
			ticks += 1
		t.check("%d Hz: %s gives the frame back in a blend" % [hz, why],
			most <= PI * delta / Fight.KEYS_BLEND_S + 0.01 and ticks * delta <= Fight.KEYS_BLEND_S + delta * 1.5,
			"largest step %.0f degrees, %.2f s" % [rad_to_deg(most), ticks * delta])
	t.check("plant: a frame given back in one step is over that step", PI > PI * delta / Fight.KEYS_BLEND_S + 0.01)
	air = _thrown(delta)
	_off(air, true, false, delta)
	t.near("%d Hz: a view turned 40 degrees is not aiming" % hz, _off(air, true, false, delta, deg_to_rad(40.0)), PI, 0.01)
	_off(air, false, false, delta)


# A pad: a stick resting inside its dead zone is let go, one pushed over is held.
func _stick() -> void:
	var scripted = player.source
	var pad = Intent.Keyboard.new()
	pad.tuning = game.tuning
	player.source = pad
	var air := _thrown(1.0 / Engine.physics_ticks_per_second)
	var move := {}
	for push: float in [-1.0, -0.12]:
		var event := InputEventJoypadMotion.new()
		event.axis = JOY_AXIS_LEFT_Y
		event.axis_value = push
		Input.parse_input_event(event)
		for i in 4:
			await process_frame
			await physics_frame
		move[push] = player.intent.move
	var rest := InputEventJoypadMotion.new()
	rest.axis = JOY_AXIS_LEFT_Y
	rest.axis_value = 0.0
	Input.parse_input_event(rest)
	t.check("a pushed stick is held", (move[-1.0] as Vector2).length_squared() >= 0.02, str(move[-1.0]))
	t.check("a stick at rest inside its dead zone is let go", move[-0.12] == Vector2.ZERO, str(move[-0.12]))
	_off(air, false, false, 0.01)
	player.source = scripted


func _bar() -> void:
	player.reset_to(fight.centre + Vector3(0, 2, -14), Vector3.ZERO)
	for i in 30:
		await physics_frame
	var plate = game.hud.boss_plate
	t.check("no bar before the first lamps", plate == null or not plate.active(),
		"" if plate == null else plate.plate_name())
	fight.lit = 0
	for i in 30:
		await physics_frame
	plate = game.hud.boss_plate
	t.eq("with the lamps the bar is the Lamp Warden's", "" if plate == null else plate.plate_name(), "Lamp Warden")
	var marks: Array = fight.targets(warden)
	t.check("the marks on the tubes read the same", not marks.is_empty() and marks.all(func(m): return m["what"] == "tube"),
		str(marks))
	t.check("and it has no second bar", plate != null and not plate.shows_guard())
	t.eq("a death in this fight says how he opens", DeathTips.line("swarm_remnant", "", {}, warden.tip_row()),
		"He only opens when you come flying out of the lit tube.")
	fight.lit = -1


# A lamp guard and a rack set down in a lit mouth, the ball waiting in front of it. After four
# seconds to walk, how near the mouth the nearest of them comes in two more.
func _mouth_guards(i: int) -> float:
	var hz := Engine.physics_ticks_per_second
	player.source.hold.move = Vector2.ZERO
	fight.lose(4)
	var lip: Vector3 = fight.mouth(i)
	var ball: Vector3 = lip - fight.ways[i].first.z * 9.0
	ball.y = game.ctx.terrain.drop_point(ball.x, ball.z, Tuning.RADIUS + 0.1).y
	player.reset_to(ball, Vector3.ZERO)
	var at: Vector3 = lip + fight.ways[i].first.x * 2.0
	var lamp = warden.fleet.spawn_guard(at, at + Vector3.UP, "lamp_swarm")
	var rack = warden.fleet.spawn_guard(at, at + Vector3.UP)
	var nearest := INF
	for tick in 6 * hz:
		fight.lit = i
		game.run.hp = 100000.0
		# The ball they are after stays in front of the mouth.
		player.reset_to(ball, Vector3.ZERO)
		await physics_frame
		if tick % hz == 0:
			for foe: Node3D in lamp.alive() + rack.alive():
				print("GUARD %d s: %s %.1f m from the mouth, %.1f m above its floor" % [tick / hz, foe.kind,
					Vector2(foe.global_position.x - lip.x, foe.global_position.z - lip.z).length(),
					foe.global_position.y - fight.ways[i].bed(lip)])
		if tick < 4 * hz:
			continue
		for foe: Node3D in lamp.alive() + rack.alive():
			nearest = minf(nearest, Vector2(foe.global_position.x - lip.x, foe.global_position.z - lip.z).length())
	t.check("there were guards to move", not lamp.alive().is_empty() and not rack.alive().is_empty())
	for foe in lamp.alive() + rack.alive():
		foe.withdraw()
	fight.lit = -1
	return nearest


# Nothing over a mouth's closed hood is flat enough to hold a ball: rays straight down, a metre
# apart, find no surface under 30 degrees from level. Plant: without the roofs they do.
func _roofs() -> void:
	t.eq("a roof over every mouth", fight.rig.roofs.size(), fight.ways.size())
	for i in fight.ways.size():
		t.eq("mouth %d: nothing flat over its hood" % i, _flat_over(i), 0)
		var roof: StaticBody3D = fight.rig.roofs[i]
		var layer := roof.collision_layer
		roof.collision_layer = 0
		var bare := _flat_over(i)
		roof.collision_layer = layer
		t.check("plant: mouth %d without its roof is flat there" % i, bare > 0, str(bare))


func _flat_over(i: int) -> int:
	var way = fight.ways[i]
	var space: PhysicsDirectSpaceState3D = player.body().get_world_3d().direct_space_state
	var flat := 0
	var s: float = way.throat() + 0.5
	while s < way.lead:
		var f: Transform3D = way.frame(s)
		var size: Vector2 = way.half(s)
		var half := size.x
		var lean := tan(deg_to_rad(Rig.ROOF_DEG))
		var ridge: float = size.y / cos(atan(lean * size.x / size.y)) + way.lift(s) + 0.3
		var x := -half + 0.5
		while x < half:
			var over := f.origin + f.basis.x * x
			# From just over the roof's ridge: higher up the collar of the tube's own way out hangs
			# over the mouth.
			var q := PhysicsRayQueryParameters3D.create(over + Vector3.UP * ridge, over + Vector3.UP * 3.0,
				Augments.WORLD_MASK, [player.body().get_rid()])
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and (hit.normal as Vector3).angle_to(Vector3.UP) < deg_to_rad(30.0):
				flat += 1
			x += 1.0
		s += 1.0
	return flat


# His whole body is on the list of what opens round a ball it hides, and it does open.
func _seen_through() -> void:
	var body: Array = warden.find_children("*", "MeshInstance3D", true, false).filter(func(m):
		return m.mesh != null and m.layers != 0 and m.is_visible_in_tree())
	var listed: Array = body.filter(func(m): return m.is_in_group(HordeCover.HULL_GROUP))
	t.check("the Warden's body is on the shared see-through list", not body.is_empty() and listed.size() == body.size(),
		"%d of %d" % [listed.size(), body.size()])
	var middle := Vector3.ZERO
	for m: MeshInstance3D in body:
		middle += (m.global_transform * m.get_aabb()).get_center() / body.size()
	var cover := HordeCover.new()
	cover.present([], middle + Vector3(0, 0, 14), middle - Vector3(0, 0, 14), Tuning.RADIUS, listed)
	var opened: Array = listed.filter(cover.covers)
	t.check("it opens where it stands between the lens and the ball", not opened.is_empty(), str(opened.size()))
	cover.clear()


func _from_middle(at: Vector3) -> String:
	var out: Vector3 = at - fight.centre
	return "%.1f m out, %.1f m up" % [Vector2(out.x, out.z).length(), out.y]


# The Warden whole again, the ball at rest on the floor with no key held, then in the mouth.
func _ride(mouth: int, style: Array, entry: float, aim := 0.0) -> bool:
	var hz := Engine.physics_ticks_per_second
	var hold = player.source.hold
	hold.move = Vector2.ZERO
	hold.shift_held = false
	player.reset_to(fight.centre + Vector3(0, 2, -14), Vector3.ZERO)
	for i in 6 * hz:
		await physics_frame
		if i > hz and fight.flying < 0 and not warden.staggered():
			break
	game.run.hp = 100000.0
	warden.posture_model().chunks = 4
	fight.lose(4)
	fight.lit = mouth
	var way = fight.ways[mouth]
	var at: Vector3 = way.frame(-way.mouth_m + 1.0).origin
	at.y = way.bed(at) + Tuning.RADIUS + 0.16
	var onwards: Vector3 = way.first.z
	game.camera.yaw = atan2(-onwards.x, -onwards.z) + float(style[2])
	player.reset_to(at, onwards * entry)
	hold.move = style[1]
	var out := -1.0
	var speed := 0.0
	var near := INF
	var closest := ""
	var hit := false
	var aimed := false
	_ringed.clear()
	for tick in int(RIDE_S * hz):
		await physics_frame
		game.run.hp = 100000.0
		var seconds := float(tick + 1) / hz
		var ball: Vector3 = player.shown_position()
		var looking: Basis = game.camera.yaw_basis()
		_turned += int(player.drive_basis != looking)
		_view_off += int(player.view_basis() != looking)
		if out < 0.0 and fight.flying >= 0:
			out = seconds
			speed = player.body().linear_velocity.length()
		if out >= 0.0:
			hold.shift_held = style[3] and seconds - out < DASH_S
			if aim != 0.0 and seconds - out >= 0.1 and seconds - out < 0.1 + 1.0 / hz:
				game.camera.yaw += aim
			if aim != 0.0 and seconds - out > 0.1 + Fight.KEYS_BLEND_S + 0.1 and not aimed:
				aimed = true
				t.check("mouth %d: a view turned after the throw has its own keys" % mouth,
					player.drive_basis == game.camera.yaw_basis())
			if ball.distance_to(warden.global_position) < near:
				near = ball.distance_to(warden.global_position)
				closest = _from_middle(ball) + ", Warden " + _from_middle(warden.global_position)
		var plate = game.hud.boss_plate
		if fight.flying >= 0 and plate != null and plate.open_left() > 0.0:
			_ringed.append(plate.open_left())
		if warden.chunks_left() < 4:
			hit = true
			break
		if out >= 0.0 and fight.flying < 0:
			break
	print("HIT mouth %d, %s, %d m/s in at %d Hz: %s, %s" % [mouth, style[0], int(entry), hz,
		"never out" if out < 0.0 and not hit else "out after %.1f s at %.1f m/s, closest %.1f m" % [out, speed, near],
		"hit" if hit else "missed"])
	if not hit and closest != "":
		print("CLOSEST ball %s" % closest)
	hold.move = Vector2.ZERO
	hold.shift_held = false
	# A miss runs the time out: the shared ring's line on the Warden runs out with it.
	if out >= 0.0 and not hit:
		_missed += 1
		t.check("mouth %d, %s: the time left runs out on the Warden" % [mouth, style[0]],
			_ringed.size() > hz and _ringed[-1] < _ringed[0] - 0.5, "%d frames" % _ringed.size())
	return hit
