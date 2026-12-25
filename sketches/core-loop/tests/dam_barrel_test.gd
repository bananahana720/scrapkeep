# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# The Warden shows once, without words, how it is hit: its barrel rides the water into the drum. The barrel
# is a picture: it costs no piece, holds no gate, and nothing about it can touch a ball.

const Winch := preload("res://src/presentation/dam_winch.gd")
const Barrel := preload("res://src/presentation/dam_barrel.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("dam_barrel_test")
var game


func _initialize() -> void:
	_run.call_deferred()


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
	await physics_frame
	await physics_frame
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _shows(hz, 80 if hz == 90 else 20)
	Engine.physics_ticks_per_second = 90
	await _stays_away()
	game.free()
	quit(t.verdict())


func _fight() -> Array:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var w = game.flow.warden
	var view = w.get_node_or_null("GateWinch")
	if view == null:
		view = Winch.new()
		w.add_child(view)
		w.mount_driver.bind_winch(view)
		view.build(w)
	return [w, view.get_node("Barrel")]


# The fight begins with a ball in the yard that sees the Warden.
func _begin() -> void:
	_put(-12.0, 520.0)
	for i in 5 * Engine.physics_ticks_per_second:
		if game.flow.engaged():
			return
		await physics_frame
	t.check("the fight begins", false)


func _put(x: float, z: float, look := Vector3.BACK, speed := Vector3.ZERO) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(x, z, 1.05), speed)
	game.camera.snap(look)


# A ball that waits in the yard and looks at the Warden.
func _shows(hz: int, seconds: int) -> void:
	var pair: Array = await _fight()
	var w = pair[0]
	var barrel = pair[1]
	var count = w.mount_driver.count
	var blows := []
	barrel.struck.connect(func(at: Vector3): blows.append([count.dry, count.live(), at.distance_to(w.mount_driver.crest(w))]))
	var calm := []
	var plain = count.get_script().new(true)
	var same := true
	var health: float = game.run.hp
	await _begin()
	for i in seconds * hz:
		if i % hz == 0:
			_put(-12.0, 520.0)
		var before: float = count.dry
		var struck := blows.size()
		await physics_frame
		if blows.size() > struck:
			var drum := Vector3(0.0, 4.0, 0.0)
			for ball: Vector3 in [Vector3(0.0, 0.0, -40.0), Vector3(0.0, 0.0, 7.0), Vector3(7.0, 0.0, 0.0), Vector3(0.0, 0.0, -7.0)]:
				barrel.meets(drum, drum, ball)
				calm.append(not barrel.blinks())
		if i == 0:
			for key in ["time", "dry", "idle", "duration", "lane", "from_x", "turns", "jammed", "given", "_delay"]:
				plain.set(key, count.get(key))
		elif count.dry > before:
			plain.advance(count.dry - before, game.player.shown_position().x - w.home.x)
			same = same and absf(plain.time - count.time) < 0.02 and plain.lane == count.lane
	var label := "%d Hz: " % hz
	t.check(label + "the barrel strikes the drum within 20 s", not blows.is_empty() and blows[0][0] < 20.0, str(blows))
	if seconds > 40:
		t.check(label + "and again only after a while without a dent", blows.size() == 2 and blows[1][0] - blows[0][0] > Barrel.AGAIN and blows[1][0] < Barrel.AGAIN + 25.0, str(blows))
	t.check(label + "it strikes while the water runs, at the height where a ball strikes", blows.all(func(b): return b[1] and b[2] <= Dam.CORE_RADIUS + Barrel.RADIUS), str(blows))
	t.eq(label + "from the blow the eye blinks, but never before a ball close to it, on any side", calm.slice(0, 4), [false, true, true, true])
	t.eq(label + "no piece is lost to it", w.chunks_left(), 3)
	t.check(label + "the gates keep the count they have without it", same, str([plain.time, count.time]))
	t.check(label + "the ball loses nothing", game.run.hp >= health)
	t.check(label + "it has no body", barrel.find_children("*", "CollisionObject3D", true, false).is_empty() and barrel.find_children("*", "CollisionShape3D", true, false).is_empty())


func _stays_away() -> void:
	var pair: Array = await _fight()
	var w = pair[0]
	var barrel = pair[1]
	var d = w.mount_driver
	# Rolling at the open gate: the player shows it to themselves.
	await _begin()
	_put(0.0, 505.0)
	for i in 10 * Engine.physics_ticks_per_second:
		if d.count.time >= 2.4:
			break
		await physics_frame
	_put(0.0, 520.0, Vector3.BACK, Vector3.BACK * 24.0)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if w.chunks_left() < 3:
			break
	t.eq("a ball on its way up the water breaks the first piece", w.chunks_left(), 2)
	t.eq("and no barrel goes before it", barrel.shown, 0)
	for i in 20 * Engine.physics_ticks_per_second:
		if i % 60 == 0:
			_put(-30.0, 516.0)
		await physics_frame
	t.eq("whoever has just broken a piece is not shown again", barrel.shown, 0)
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	var starts := []
	var rolled := false
	for i in 45 * Engine.physics_ticks_per_second:
		if i % 60 == 0:
			_put(-12.0, 505.0)
		await physics_frame
		var rolls: bool = barrel.stage == Barrel.RIDES
		if rolls and not rolled:
			starts.append(d.count.time)
		rolled = rolls
	t.eq("but shown once more when no second one follows", barrel.shown, 1)
	t.check("it sets off after the timber has come down", starts.size() == 1 and starts[0] > 3.0 + Dam.TIMBER_TIME, str(starts))
	t.eq("which breaks no piece either", w.chunks_left(), 2)
	pair = await _fight()
	w = pair[0]
	barrel = pair[1]
	d = w.mount_driver
	await _begin()
	for i in 9 * Engine.physics_ticks_per_second:
		if i % 60 == 0:
			_put(-12.0, 520.0, Vector3.FORWARD)
		await physics_frame
	t.eq("nothing is shown behind the player's back", barrel.shown, 0)
	for i in 13 * Engine.physics_ticks_per_second:
		if i % 60 == 0:
			_put(-12.0, 465.0)
		await physics_frame
	t.eq("nor to a ball too far off to make it out", barrel.shown, 0)
	_put(-12.0, 520.0, Vector3.FORWARD)
	var p = game.player
	p.reset_to(barrel.at() + Vector3(0, 0, -12), Vector3.BACK * 20.0)
	var speed := 0.0
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if p.shown_position().z > barrel.at().z:
			speed = p.planar_velocity().length()
			break
	t.check("a ball that meets the waiting barrel rolls on through it", speed > 18.0, "%.1f m/s" % speed)
	var pieces := []
	for mesh: MeshInstance3D in barrel.find_children("*", "MeshInstance3D", true, false):
		if mesh.is_visible_in_tree():
			pieces.append((mesh.global_transform * mesh.get_aabb()).get_longest_axis_size())
	t.check("and leaves only small pieces before the lens", not pieces.is_empty() and pieces.max() < Dam.Tuning.RADIUS * 2.0, str(pieces))
	for i in int(0.3 * Engine.physics_ticks_per_second) + 1:
		await physics_frame
	t.check("which are gone after 0.3 s", barrel.find_children("*", "MeshInstance3D", true, false).all(func(mesh): return not mesh.is_visible_in_tree()))
