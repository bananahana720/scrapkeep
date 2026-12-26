# smoke: solo fixed-fps=60 timeout=240s
extends SceneTree

# The Sinkhole's Warden lies beaten and the ball rolls past and through him. The lens may be anywhere in him, but nothing of
# him is drawn right before it: every part this near wears paint that is gone there.
# PLANT --plant-solid -> [90 Hz, 14 m/s, way 0: nothing of him is drawn at the lens]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# Nothing of him nearer than this.
const CLEAR_M := 6.0
const LIES_S := 1.5

var t := T.new("lamp_warden_lens_test")
var game
var body: Node3D
var eye := Eye.new()


class Eye extends Node:
	var look := Callable()

	func _init() -> void:
		process_priority = 4096

	func _process(_delta: float) -> void:
		if look.is_valid():
			look.call()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(eye)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for way: float in [0.0, 90.0]:
			await _end(hz, way)
	eye.free()
	quit(t.verdict())


func _end(hz: int, way: float) -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 9:
		await physics_frame
	game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 9:
		await physics_frame
	game.run.set_max_hp(99999.0)
	game.flow.wake_warden()
	for i in 30:
		await physics_frame
	var w = game.flow.warden
	body = w.get_node_or_null("HeroWarden") as Node3D
	var label := "%d Hz, 14 m/s, way %.0f" % [hz, way]
	if not t.check(label + ": he wears his body", body != null):
		game.free()
		await physics_frame
		return
	w.hp = 0.0
	w.take_damage(0.0)
	var seen := {"pictures": 0, "near": 0, "drawn": 0, "by": "", "out": 0}
	for tick in roundi(LIES_S * hz):
		await physics_frame
	var box := _box()
	var ahead := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(way))
	var from := box.get_center() - ahead * 9.0
	from.y = maxf(game.ctx.terrain.floor_height(from.x, from.z), box.position.y) + 1.05
	# Set down behind him the ball must not pass for one that rode through a reward gate and is thrown out of the yard.
	game.build.gates.close()
	game.player.reset_to(from, ahead * 14.0)
	game.camera.snap(ahead, 0.0)
	eye.look = _look.bind(seen)
	for tick in roundi(1.3 * hz):
		if not is_instance_valid(body):
			break
		await physics_frame
	eye.look = Callable()
	print("LENS %s: %s" % [label, seen])
	t.check(label + ": the lens does come up to him", seen.near >= 10, "%d of %d pictures" % [seen.near, seen.pictures])
	t.check(label + ": nothing of him is drawn at the lens", seen.drawn == 0, "%d pictures, %s" % [seen.drawn, seen.by])
	t.eq(label + ": the ball is in the picture", seen.out, 0)
	game.free()
	await physics_frame


func _box() -> AABB:
	var box := AABB(body.global_position, Vector3.ZERO)
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree():
			box = box.merge(part.global_transform * part.get_aabb())
	return box


func _look(seen: Dictionary) -> void:
	if not is_instance_valid(body):
		return
	var cam: Camera3D = game.camera.cam
	seen.pictures += 1
	seen.out += int(not cam.is_position_in_frustum(game.player.shown_position()))
	var near := false
	var drawn := false
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or part.mesh == null:
			continue
		if T.plant_active("--plant-solid"):
			part.material_override = StandardMaterial3D.new()
		var box: AABB = part.global_transform * part.get_aabb()
		if cam.global_position.clamp(box.position, box.end).distance_to(cam.global_position) > CLEAR_M:
			continue
		near = true
		for i in part.mesh.get_surface_count():
			var paint := part.get_active_material(i) as BaseMaterial3D
			var gone := paint != null and paint.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED and paint.distance_fade_min_distance >= CLEAR_M
			if not gone:
				drawn = true
				seen.by = part.name
	seen.near += int(near)
	seen.drawn += int(drawn)
