extends SceneTree

# Moments of the Waking, drawn without a hand on the controls: ramp, field, machine, arrival,
# ending, marks, open, win, rim, foot, carriage and leave. scripts/waking-moments.mjs starts it. Every picture is named on one line, with the
# numbers that belong to it.
# Evidence limit: ball and view are placed, and the player cannot be hurt. It shows what a moment
# looks like, not how often a player meets it.

const Game := preload("res://src/game.gd")
const Waking := preload("res://src/boss/waking.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const Intent := preload("res://src/movement/intent.gd")

var game
var boss: Waking
var out := ""
var moment := ""
var hands: Intent.Scripted


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--moment="):
			moment = arg.trim_prefix("--moment=")
	_run.call_deferred()


func _run() -> void:
	var play := {"ramp": _ramp, "field": _field, "machine": _machine, "arrival": _arrival, "ending": _ending, "marks": _marks, "open": _open, "cracked": _cracked, "rings": _rings, "cost": _cost, "rim": _rim, "bank": _bank, "win": _win, "leave": _leave, "foot": _foot, "carriage": _carriage, "push": _push}
	if DisplayServer.get_name() == "headless" or out.is_empty() or not play.has(moment):
		printerr("waking_moments: needs a drawn run, --out= and --moment=")
		quit(2)
		return
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	hands = Intent.Scripted.new()
	game.player.source = hands
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(game.ctx.stages.last_of(2), Vector3.ZERO, false)
	game.flow.enter_boss(Vector3.ZERO)
	for node in root.find_children("*", "Node", true, false):
		if node is Waking:
			boss = node
	await play[moment].call()
	print("waking_moments: %s done" % moment)
	game.free()
	quit(0)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _again(floor_number: int) -> void:
	hands.hold = {}
	boss.exit_arena()
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	game.flow.in_arena = true
	boss.enter_arena(Vector3.ZERO)
	boss.jump_to_phase(floor_number)


func _picture() -> Image:
	RenderingServer.force_draw(false)
	return root.get_texture().get_image()


func _keep(shot: Image, title: String, note := "") -> void:
	shot.save_png("%s/%s.png" % [out, title])
	print("waking_moments: %s.png %s" % [title, note])


func _shoot(title: String, note := "") -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	_keep(root.get_texture().get_image(), title, note)


func _on_deck(at: Vector3) -> Vector3:
	return boss.arena_center() + Vector3.UP * (boss.floors.floor_height(boss.top_floor()) + 1.0) + at


# How much of the ball's round outline shows the ball: drawn with it and without it.
func _ball_share(shot: Image) -> float:
	var camera := root.get_camera_3d()
	var at: Vector3 = game.player.shown_position()
	if camera.is_position_behind(at):
		return 0.0
	var middle := camera.unproject_position(at)
	var reach := middle.distance_to(camera.unproject_position(at + camera.global_basis.x)) * 0.8
	game.player.visible = false
	var bare := _picture()
	game.player.visible = true
	var seen := 0
	var all := 0
	for y in range(floori(middle.y - reach), ceili(middle.y + reach), 2):
		for x in range(floori(middle.x - reach), ceili(middle.x + reach), 2):
			if Vector2(x, y).distance_to(middle) > reach:
				continue
			all += 1
			if x < 0 or y < 0 or x >= shot.get_width() or y >= shot.get_height():
				continue
			var a := shot.get_pixel(x, y)
			var b := bare.get_pixel(x, y)
			seen += int(absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06)
	return float(seen) / maxi(all, 1)


# High in the outer wall of the climb, looking along it, 35 degrees and 90 degrees inwards.
func _ramp() -> void:
	for turn: float in [0.0, 35.0, 90.0]:
		_again(4)
		await _ticks(3)
		var f := boss.floors
		var from := 0.5
		f.built_angle = from + 0.1
		var ahead := (f.ramp_at(from + 0.02) - f.ramp_at(from)).normalized()
		var outward := f.ramp_line.rotated(Vector3.UP, from)
		game.player.reset_to(boss.arena_center() + f.ramp_at(from) + outward * 3.5 + Vector3.UP * 1.6, ahead * 24.0 + outward * 6.0)
		# Without this the lens is still forty metres away and flies in through the rock.
		game.ctx.camera.snap(ahead)
		var least := INF
		var in_slab := INF
		var worst: Image
		for i in 600:
			var angle := minf(f.ramp_angle(game.player.shown_position() - boss.arena_center()), Floors.RAMP_ARC - 0.05)
			var on := f.ramp_at(angle + 0.05) - f.ramp_at(angle)
			game.ctx.camera.yaw = atan2(-on.x, -on.z) + deg_to_rad(turn)
			hands.hold = {"move": Vector2(0, 1).rotated(deg_to_rad(turn))}
			await physics_frame
			if boss.seating() > 0.0 or i > 30 and not f.riding:
				break
			if i % 15 != 14:
				continue
			var shot := _picture()
			var share := _ball_share(shot)
			if f.debris_left > 0.0:
				in_slab = minf(in_slab, share)
			if share < least:
				least = share
				worst = shot
		_keep(worst, "ramp-view-%02d" % turn, "the picture that shows least of the ball: %.0f %%, least while a slab falls: %s, climbed %.1f of %.1f" % [
			least * 100.0, "none fell" if is_inf(in_slab) else "%.0f %%" % (in_slab * 100.0), f.ride_angle, Floors.RAMP_ARC])


# The broom's field from both of its sides, in colour and in grey.
func _field() -> void:
	_again(3)
	await _ticks(150)
	for i in 4:
		var f := boss.floors
		var arm := f.broom + f.direction * 0.9
		var at := Vector3(sin(arm), 0, cos(arm)) * 19.0
		game.player.reset_to(_on_deck(at), Vector3.ZERO)
		game.ctx.camera.snap(-at.normalized() if i % 2 == 0 else Vector3(sin(arm - 1.6), 0, cos(arm - 1.6)))
		await _ticks(20)
		await _shoot("field-%d" % i, "%.1f s into the floor" % f.age)
		var grey := root.get_texture().get_image()
		grey.convert(Image.FORMAT_L8)
		_keep(grey, "field-%d-grey" % i)
		await _ticks(25)


# Straight through the middle of the third floor, below the machine, at three speeds.
func _machine() -> void:
	for speed: float in [14.0, 30.0, 38.0]:
		_again(3)
		await _ticks(150)
		game.player.reset_to(_on_deck(Vector3.LEFT * 24.0), Vector3.RIGHT * speed)
		game.ctx.camera.snap(Vector3.RIGHT)
		var under := false
		var before := 0.0
		for i in 400:
			await physics_frame
			var x: float = game.player.shown_position().x - boss.arena_center().x
			if before == 0.0 and x > -8.0:
				before = game.player.planar_velocity().length()
			if not under and x > 0.0:
				under = true
				await _shoot("machine-%d-below" % speed)
			if x > 8.0:
				await _shoot("machine-%d-past" % speed, "%.1f m/s before the machine, %.1f m/s after it" % [before, game.player.planar_velocity().length()])
				break


# The ball flies one way and the view looks 78 degrees aside, as after "Continue". Then the same,
# with the view turned right round as soon as the machine has chosen its place.
func _arrival() -> void:
	for turned: bool in [false, true]:
		boss.exit_arena()
		game.ctx.camera.snap(Vector3.FORWARD.rotated(Vector3.UP, 1.36))
		boss.enter_arena(Vector3.FORWARD * 14.0)
		if turned:
			game.ctx.camera.snap(Vector3.FORWARD.rotated(Vector3.UP, 1.36 + PI))
		var due := [0.1, 0.5, 0.8, 1.2, 2.0, 3.0, 5.0, 6.8, 7.4, 8.5]
		var clock := 0.0
		var seen := -1.0
		while not due.is_empty():
			await physics_frame
			clock += 1.0 / Engine.physics_ticks_per_second
			if seen < 0.0 and boss.in_picture():
				seen = clock
			if clock >= due[0]:
				await _shoot("arrival-%s-%03.1f" % ["turned" if turned else "aside", due.pop_front()],
					"not in the picture yet" if seen < 0.0 else "in the picture since %.2f s" % seen)


# The mark of every blow on the first two floors and on the climb, the ball at rest in the middle of it.
func _marks() -> void:
	for floor_number: int in [1, 2]:
		_again(floor_number)
		await _ticks(200)
		var f := boss.floors
		game.player.reset_to(_on_deck(Vector3.RIGHT * 14.0), Vector3.ZERO)
		game.ctx.camera.snap(Vector3.LEFT)
		var shots := 0
		var last: Node3D = null
		for i in 1800:
			await physics_frame
			var blow := boss.blow()
			if blow == null or blow == last or blow.seconds_until_live() > 0.35:
				continue
			last = blow
			shots += 1
			await _shoot("marks-floor%d-%d" % [floor_number, shots], blow.attack_id)
			if shots == 3:
				break
			if floor_number == 2:
				f.slab_due = true


# A cracked plate of the first floor beside an uncracked one, from 10 and from 30 metres.
func _cracked() -> void:
	_again(1)
	await _ticks(200)
	var f := boss.floors
	f.next_attack = 1000.0
	f.leaves[1] = Floors.CRACK
	f.strikes[1] = Floors.spoke(1) * Floors.RING
	for metres: float in [10.0, 30.0]:
		var middle := (Floors.spoke(1) + Floors.spoke(2)).normalized() * Floors.RING
		var at := middle - middle.normalized() * metres
		game.player.reset_to(_on_deck(at), Vector3.ZERO)
		game.ctx.camera.snap(middle.normalized())
		f.hump = -middle
		for beat in 3:
			await _ticks(40)
			f.hump = -middle
			await _in_both("cracked-%dm-%d" % [metres, beat])


# What five cracked plates cost to draw, against the same floor whole. Batches in turn, so that a
# busy machine weighs on both alike. Reading the picture back waits for the graphics card.
func _cost() -> void:
	_again(1)
	await _ticks(200)
	var f := boss.floors
	f.next_attack = 1000.0
	game.player.reset_to(_on_deck(Vector3.BACK * 4.0), Vector3.ZERO)
	game.ctx.camera.snap(Vector3.FORWARD)
	var spent := {Floors.WHOLE: [], Floors.CRACK: []}
	for batch in 16:
		var state: int = Floors.CRACK if batch % 2 == 0 else Floors.WHOLE
		for i in 5:
			f.leaves[i] = state
		await _ticks(60)
		_picture()
		var from := Time.get_ticks_usec()
		for i in 30:
			RenderingServer.force_draw(false)
		root.get_texture().get_image()
		spent[state].append((Time.get_ticks_usec() - from) / 30000.0)
	for state: int in spent:
		spent[state].sort()
	print("waking_moments: cost whole %.2f ms, five cracked %.2f ms a picture (middle of 8 batches of 30)" % [spent[Floors.WHOLE][4], spent[Floors.CRACK][4]])


# A fast ball in the rim: on its way up, at the lip and on its way back, looked at from behind it.
func _rim() -> void:
	for floor_number: int in [1, 2]:
		_again(floor_number)
		await _ticks(200)
		boss.floors.next_attack = 1000.0
		var out := Vector3(1, 0, 0.35).normalized()
		game.player.reset_to(_on_deck(out * 14.0), out * 30.0)
		game.ctx.camera.snap(out)
		for i in 8:
			await _ticks(12)
			await _shoot("rim-floor%d-%d" % [floor_number, i], "%.1f m from the middle, %.1f m/s" % [
				((game.player.shown_position() - boss.arena_center()) * Vector3(1, 0, 1)).length(), game.player.planar_velocity().length()])


# The closed foot of the climb at the height of the ball: from inside, from outside and from the front. Each once more with
# its walls wound the other way.
func _foot() -> void:
	_again(4)
	await _ticks(120)
	var f := boss.floors
	f.next_attack = INF
	var walls: MeshInstance3D = root.find_children("FootWalls", "MeshInstance3D", true, false)[0]
	var plain := walls.mesh
	var sides := []
	sides.resize(Mesh.ARRAY_MAX)
	sides[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	sides[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	var faces := plain.get_faces()
	for i in range(0, faces.size(), 3):
		var normal := Plane(faces[i], faces[i + 2], faces[i + 1]).normal
		sides[Mesh.ARRAY_VERTEX].append_array([faces[i], faces[i + 2], faces[i + 1]])
		sides[Mesh.ARRAY_NORMAL].append_array([normal, normal, normal])
	var turned := ArrayMesh.new()
	turned.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sides)
	for view: Array in [["inside", 0.95, 6.0], ["outside", 0.95, 30.0], ["front", -0.3, Floors.ENTRY]]:
		var at: Vector3 = f.ramp_line.rotated(Vector3.UP, view[1]) * view[2]
		var to: Vector3 = f.ramp_line.rotated(Vector3.UP, 0.8) * Floors.ENTRY - at
		hands.hold = {}
		# On the ground of the pit: the deck above it is gone by now.
		game.player.reset_to(boss.arena_center() + at + Vector3.UP * 1.02, Vector3.ZERO)
		game.ctx.camera.snap(to.normalized())
		await _ticks(30)
		await _shoot("foot-%s" % view[0])
		walls.mesh = turned
		await _shoot("foot-%s-other-way" % view[0])
		walls.mesh = plain


# The rides of the rim's test on the first floor: every tick in which a carriage in the wall stands between the ball and the
# lens is measured, and the worst of each ride is kept. A ride is watched on past the point where the test ends it.
func _carriage() -> void:
	_again(1)
	await _ticks(200)
	var f := boss.floors
	var bodies := root.find_children("CarriageBody", "MeshInstance3D", true, false)
	for ride in 36:
		var speed: float = [10.0, 20.0, 30.0][ride / 12]
		var angle := (ride % 12) * TAU / 12.0
		var out_way := Vector3(sin(angle), 0.0, cos(angle))
		f.next_attack = f.age + 1000.0
		f.age = minf(f.age, 1.0)
		game.player.reset_to(_on_deck(out_way * 25.0), out_way * speed)
		var least := INF
		var worst: Image
		var ticks := PackedInt32Array()
		for i in 270:
			await physics_frame
			var at: Vector3 = game.player.shown_position()
			var eye: Vector3 = game.ctx.camera.cam.global_position
			if i <= 18 or not bodies.any(func(b): return (b.global_transform * b.get_aabb()).grow(1.0).intersects_segment(eye, at) != null):
				continue
			var shot := _picture()
			var share := _ball_share(shot)
			ticks.append(i)
			if share < least:
				least = share
				worst = shot
		if worst != null:
			_keep(worst, "carriage-%d-%d" % [speed, roundi(rad_to_deg(angle))], "least %.0f %% of the ball seen, ticks %s" % [least * 100.0, ticks])


# The painted rings from the ball's own camera: whole and cracked, still and while it rolls past.
func _rings() -> void:
	for floor_number: int in [1, 2]:
		_again(floor_number)
		await _ticks(200)
		var f := boss.floors
		f.next_attack = 1000.0
		f.leaves[1] = Floors.CRACK
		f.strikes[1] = Floors.spoke(1) * Floors.RING
		for leaf: int in [1, 2]:
			var at := Floors.spoke(leaf) * Floors.RING
			var name := "rings-floor%d-%s" % [floor_number, "cracked" if leaf == 1 else "whole"]
			game.player.reset_to(_on_deck(at - at.normalized() * 6.0), Vector3.ZERO)
			game.ctx.camera.snap(at.normalized())
			await _ticks(40)
			await _in_both(name)
			var across := at.normalized().cross(Vector3.UP)
			game.player.reset_to(_on_deck(at - across * 9.0), across * 12.0)
			game.ctx.camera.snap(across)
			await _ticks(20)
			await _in_both(name + "-rolling")


# Each floor just before it can go, in the beat it says so, a second later, and with a mark lit on it.
func _open() -> void:
	for floor_number: int in [1, 2, 3]:
		_again(floor_number)
		await _ticks(260)
		var f := boss.floors
		game.player.reset_to(_on_deck(Vector3.RIGHT * 16.0), Vector3.ZERO)
		game.ctx.camera.snap(Vector3.LEFT)
		await _ticks(20)
		if floor_number == 1:
			f.leaves[5] = Floors.TORN
			f.strike(Floors.spoke(3) * Floors.RING, true, 0.0)
		elif floor_number == 2:
			for i in 9:
				f.strike(Floors.spoke(i / 2) * Floors.RING, true, 0.0)
		else:
			for i in 4:
				f.leaves[i] = Floors.TORN
			f.swept = 4
		await _ticks(30)
		await _in_both("open-floor%d-0-before" % floor_number)
		if floor_number == 1:
			f.landed = f.age
			f.hump = f.target(3)
			game.ctx.camera.snap(f.target(3) - Vector3.RIGHT * 16.0)
		elif floor_number == 2:
			f.strike(Floors.spoke(4) * Floors.RING, true, 0.0)
		else:
			f.leaves[4] = Floors.TORN
			f.swept = 5
		await _ticks(12)
		await _in_both("open-floor%d-1-beat" % floor_number)
		await _ticks(90)
		await _in_both("open-floor%d-2-after" % floor_number)
		for i in 900:
			await physics_frame
			if boss.blow() != null and boss.blow().seconds_until_live() < 0.4:
				break
		await _in_both("open-floor%d-3-marked" % floor_number)


func _in_both(name: String) -> void:
	await _shoot(name, "%.1f s into the floor" % boss.floors.age)
	var grey := root.get_texture().get_image()
	grey.convert(Image.FORMAT_L8)
	_keep(grey, name + "-grey")


# From just below the last bolt to the end, the view turning slowly as a player's does.
func _ending() -> void:
	_again(4)
	await _ticks(200)
	var f := boss.floors
	var ahead := (f.ramp_at(5.1) - f.ramp_at(5.0)).normalized()
	game.player.reset_to(boss.arena_center() + f.ramp_at(5.0) + Vector3.UP, ahead * 15.0)
	f.riding = true
	f.built_angle = 5.0
	f.ride_angle = 5.0
	game.ctx.camera.snap((ahead * Vector3(1, 0, 1)).normalized())
	boss.seat_bolt()
	var due := [0.1, 0.5, 1.0, 1.8, 2.9, 3.4, 4.6, 6.9, 7.1, 7.25, 7.4, 7.6, 7.8, 8.1, 10.0]
	for i in 1400:
		await physics_frame
		if due.is_empty():
			break
		game.ctx.camera.yaw += 0.35 / Engine.physics_ticks_per_second
		if boss.seating() >= due[0]:
			await _shoot("ending-%05.2f" % due.pop_front())


# The climb as a player rides it: the last bolt from the lower half of the ramp, the ball before it, the blow
# and what follows, by the seconds since the blow. The ball rolls on by itself and the view follows its way.
func _win() -> void:
	game.presentation.ceremony.crest_armed = true
	_again(4)
	await _ticks(200)
	var f := boss.floors
	for from: float in [0.9, 1.7, 2.6]:
		_put_on_ramp(from, 6.0)
		await _ticks(25)
		await _in_both("win-goal-%.1f" % from)
	_put_on_ramp(4.0, 22.0)
	var since := -1.0
	var due := [0.0, 0.25, 0.5, 1.0, 2.0, 3.0, 4.0, 5.5, 7.0, 7.3, 7.8, 9.0, 10.5, 12.0]
	var near := [4.4, 4.7, 4.9, 5.0, 5.08, 5.15]
	for i in 3000:
		if due.is_empty():
			break
		if since < 0.0:
			var on: Vector3 = (f.ramp_at(minf(f.ride_angle + 0.05, Floors.RAMP_ARC)) - f.ramp_at(minf(f.ride_angle, Floors.RAMP_ARC - 0.05))) * Vector3(1, 0, 1)
			game.ctx.camera.yaw = atan2(-on.x, -on.z)
			hands.hold = {"move": Vector2(0, 1)}
		await physics_frame
		if since < 0.0 and boss.seating() > 0.0:
			since = 0.0
			hands.hold = {}
		elif since >= 0.0:
			since += 1.0 / Engine.physics_ticks_per_second
		if since < 0.0 and not near.is_empty() and f.ride_angle >= near[0]:
			var shot := _picture()
			_keep(shot, "win-near-%.2f" % near.pop_front(), "%.0f %% of the ball is seen" % (_ball_share(shot) * 100.0))
		if since >= 0.0 and since < 0.3 and since >= due[0]:
			var hit := _picture()
			_keep(hit, "win-%05.2f" % due.pop_front(), "%.0f %% of the ball is seen" % (_ball_share(hit) * 100.0))
		elif since >= due[0]:
			await _shoot("win-%05.2f" % due.pop_front(), "state %s, fight %s, ball %s" % [game.flow.state_name(), boss.active(), game.player.shown_position() - boss.arena_center()])


func _put_on_ramp(angle: float, speed: float) -> void:
	var f := boss.floors
	var ahead := (f.ramp_at(angle + 0.05) - f.ramp_at(angle)).normalized()
	game.player.reset_to(boss.arena_center() + f.ramp_at(angle) + Vector3.UP, ahead * speed)
	f.riding = true
	f.built_angle = angle
	f.ride_angle = angle
	game.ctx.camera.snap((ahead * Vector3(1, 0, 1)).normalized())


# The last blow, and half a second later the ball goes out through the way out. Told: which stage is on, how
# far the trophy is, and whether the medal is earned.
func _leave() -> void:
	game.presentation.ceremony.crest_armed = true
	_again(4)
	await _ticks(200)
	_put_on_ramp(5.0, 22.0)
	boss.seat_bolt()
	var rate := Engine.physics_ticks_per_second
	var due := [0.5, 0.75, 1.0, 1.5, 2.0, 2.9, 3.2, 3.6, 4.2, 5.0, 6.0, 7.0]
	for tick in rate * 9:
		if due.is_empty():
			break
		if tick == rate / 2:
			var way := ((boss.way_out_at() - boss.arena_center()) * Vector3(1, 0, 1)).normalized()
			game.ctx.camera.snap(way)
			game.player.reset_to(boss.arena_center() + way * 22.0 + Vector3.UP * 1.2, way * 28.0)
		await physics_frame
		if float(tick) / rate >= due[0]:
			var shot := _picture()
			_keep(shot, "leave-%05.2f" % due.pop_front(), "state %s, stage %d, trophy %s, medal %s, %.0f %% of the ball is seen" % [game.flow.state_name(), game.run.stage,
				game.presentation.ceremony.phase(), game.ctx.profile.earned("waking_stilled"), _ball_share(shot) * 100.0])


# The ball rolls round high on the bank of the first floor. The view goes along, half inwards, square inwards
# and outwards. Told: how far out and how high over the deck the lens stands.
func _bank() -> void:
	for turn: float in [0.0, 45.0, 90.0, 150.0, -90.0]:
		_again(1)
		await _ticks(30)
		boss.floors.next_attack = INF
		game.player.reset_to(_on_deck(Vector3.RIGHT * 34.4 + Vector3.UP * 3.0), Vector3.FORWARD * 26.0)
		game.ctx.camera.snap(Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(turn)))
		var far := 0.0
		var worst: Image
		var told := ""
		for i in 70:
			var at: Vector3 = game.player.shown_position() - _on_deck(Vector3.ZERO)
			var on := Vector3(at.z, 0.0, -at.x)
			if on.dot(game.player.state.velocity) < 0.0:
				on = -on
			game.ctx.camera.yaw = atan2(-on.x, -on.z) + deg_to_rad(turn)
			hands.hold = {"move": Vector2(0, 1).rotated(deg_to_rad(turn))}
			await physics_frame
			if i % 6 != 5:
				continue
			var eye := root.get_camera_3d().global_position - _on_deck(Vector3.ZERO) + Vector3.UP
			var out := Vector2(eye.x, eye.z).length()
			if out > far:
				far = out
				worst = _picture()
				told = "lens %.1f m out, %.1f m over the deck, ball %.1f m out, %.1f m over it, %.0f %% of it seen" % [out, eye.y,
					Vector2(at.x, at.z).length(), at.y + 1.0, _ball_share(worst) * 100.0]
		_keep(worst, "bank-%d" % turn, told)


# A slow ball that the rim pushes back in, from behind it and from the side, and one that was thrown out over the lip.
func _push() -> void:
	_again(1)
	await _ticks(200)
	for row: Array in [["slow", 25.0, 1.02, 13.0, 0.0, 0.0], ["slow-side", 25.0, 1.02, 13.0, 0.0, 70.0], ["thrown", 28.0, 7.0, 20.0, 8.0, 0.0]]:
		boss.floors.next_attack = boss.floors.age + 1000.0
		var out := Vector3(sin(0.6), 0.0, cos(0.6))
		game.player.reset_to(_on_deck(out * row[1]) + Vector3.UP * row[2], out * row[3] + Vector3.UP * row[4])
		game.ctx.camera.snap(out.rotated(Vector3.UP, deg_to_rad(row[5])))
		var kept := 0
		var since := 0
		for i in 360:
			await physics_frame
			since = since + 1 if boss.air_blows() else 0
			if since % 8 == 5 and kept < 5:
				kept += 1
				await _shoot("push-%s-%d" % [row[0], kept], "tick %d, push %.0f" % [i, boss.gave])
