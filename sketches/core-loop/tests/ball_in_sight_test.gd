# smoke: solo fixed-fps=60 timeout=300s
extends SceneTree

# In the running game nothing solid stands before the ball that by its own rule should be thin. The camera moves in the
# arm's step and gets its last place in Presentation; whoever looks before that thins for a place the lens has left.
#   - whatever watches the lens looks after Presentation has set it down
#   - rides at a hoop: seen from the lens that is drawn, no hoop, mast or lamp stays solid longer than a blink
#   - a thrower's basket thins round the ball that lies in it, without grain, also when its lamp changes, and comes back whole
# PLANT --plant-early -> [whatever watches the lens looks after it has its place], [nothing right before the lens or the ball stays solid]
# PLANT --plant-unasked -> [the rides bring something before the lens or the ball]
# PLANT --plant-empty -> [the basket thins round the ball]
# PLANT --plant-grain -> [the thin basket has no grain]
# PLANT --plant-bare-lamp -> [the basket's lamp stays thin when it lights]
# PLANT --plant-stays -> [the basket is whole when the ball has gone]

const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const Intent := preload("res://src/movement/intent.gd")
const LampFade := preload("res://src/world/lamp_fade.gd")
const LensWatch := preload("res://src/world/lens_watch.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const StrikeRig := preload("res://src/world/strike_rig.gd")
const T := preload("res://tests/support/t.gd")
# The ball rolls at a cable's hoop from this far off, at this speed, for so many pictures.
const RIDES := [["rim_zip", 14.0, 32.0], ["ledge_cable", 14.0, 32.0], ["bend_cable", 14.0, 32.0]]
const RIDE_PICTURES := 80
# By its own rule nearly gone, and drawn so much more solid than that.
const THIN := HoopFade.OCC_MIN_ALPHA + 0.001
const TOO_MUCH := 0.25
# A turn that no fade can see ahead may cost this many pictures in a row. A fade that looks too early takes twice as many.
const BLINK := 3
const THROWER := "thrower_yard"
const THROWER_STAGE := 6
const SETTLE := 12

var t := T.new("ball_in_sight_test")
var game: Game
var flow: Flow
var player: PlayerBall
var camera: ChaseCamera
var riding := ""
var asked := 0
var wrong := 0
var longest := 0
var worst := ""
var _in_a_row := {}
var _said := true


# The last node to run in a picture, so it reads the lens as it is drawn.
class Eye extends Node:
	var look := Callable()

	func _init() -> void:
		process_priority = 4096

	func _process(_delta: float) -> void:
		look.call()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	flow = game.flow
	player = game.player
	camera = game.camera
	game.ctx.calm = true
	player.source = Intent.Scripted.new()
	flow.press_start()
	flow.choose_class(0)
	await _pictures(SETTLE)
	var eye := Eye.new()
	eye.look = _look
	root.add_child(eye)
	_order()
	await _rides()
	eye.free()
	await _thrower()
	game.free()
	await process_frame
	quit(t.verdict())


func _pictures(count: int) -> void:
	for k in count:
		game.run.hp = game.run.max_hp
		await process_frame


func _watch() -> Node:
	var watch: GDScript = LensWatch
	return watch.get(&"_the_one")


func _members() -> Array:
	var rows: Array[Dictionary] = _watch().get(&"_rows")
	return rows.map(func(row: Dictionary) -> Node: return row.member)


func _order() -> void:
	var lookers := _members().filter(func(member: Node) -> bool: return member.has_method(&"_process"))
	if T.plant_active("--plant-early"):
		_watch().process_priority = 50
		for member: Node in lookers:
			member.process_priority = 0
	var lens_at: int = game.presentation.process_priority
	var early := (lookers + [_watch()]).filter(func(node: Node) -> bool: return node.process_priority <= lens_at)
	_said = t.check("whatever watches the lens looks after it has its place", not lookers.is_empty() and early.is_empty(), "%d of %d look at or before priority %d" % [early.size(), lookers.size() + 1, lens_at])


func _machines() -> Array:
	var by_stage: Dictionary = game.world.contraptions
	return by_stage.values()


func _rides() -> void:
	var cables := {}
	for machines: Contraptions in _machines():
		for cable: Dictionary in machines.cables:
			cables[String(cable.spec.id)] = cable
	for ride: Array in RIDES:
		if not t.check("%s stands in the first park" % ride[0], cables.has(ride[0])):
			continue
		var cable: Dictionary = cables[ride[0]]
		var from: Vector3 = cable.from
		var to: Vector3 = cable.to
		var way := (to - from).normalized()
		camera.snap(way)
		player.reset_to(from - way * float(ride[1]), way * float(ride[2]))
		_in_a_row.clear()
		riding = "%s from %.0f m at %.0f m/s" % ride
		await _pictures(RIDE_PICTURES)
	riding = ""
	if T.plant_active("--plant-unasked"):
		asked = 0
	print("SIGHT %d times something had to be thin, %d of them solid, %d in a row at most %s" % [asked, wrong, longest, worst])
	_said = t.check("the rides bring something before the lens or the ball", asked >= 10, "%d times" % asked)
	_said = t.check("nothing right before the lens or the ball stays solid", longest <= BLINK, "%d pictures in a row, %s" % [longest, worst])


func _look() -> void:
	if riding.is_empty():
		return
	var lens := root.get_camera_3d().global_position
	var ball: Vector3 = player.shown_position()
	for member: Node in _members():
		if not member is HoopFade:
			continue
		var thing: Node3D = member.get(&"_ring")
		if not member is LampFade:
			_judge(String(thing.name), member.call(&"_seen_from", lens, ball), member.get(&"_alpha"))
			continue
		var lamps: LampFade = member
		var shown := lamps.shown()
		var places: Array[Transform3D] = member.get(&"_places")
		for i in shown.size():
			var at := thing.global_transform * places[i]
			var foot := at * Vector3(0.0, LampFade.LAMP_FOOT_M, 0.0)
			var top := at * Vector3(0.0, LampFade.LAMP_TOP_M, 0.0)
			_judge("%s lamp %d" % [thing.get_parent().name, i], member.call(&"_post_seen", lens, ball, foot, top, LampFade.LAMP_R_M), shown[i])


func _judge(what: String, wanted: float, drawn: float) -> void:
	var solid := wanted <= THIN and drawn > wanted + TOO_MUCH
	asked += int(wanted <= THIN)
	wrong += int(solid)
	_in_a_row[what] = _in_a_row.get(what, 0) + 1 if solid else 0
	if _in_a_row[what] > longest:
		longest = _in_a_row[what]
		worst = "%s, %s" % [riding, what]


func _thrower() -> void:
	flow.enter_stage(THROWER_STAGE, Vector3.ZERO, false)
	await _pictures(SETTLE)
	var throwers := []
	for machines: Contraptions in _machines():
		throwers.append_array(machines.launchers.filter(func(row: Dictionary) -> bool: return row.spec.id == THROWER))
	if not t.check("the thrower stands in its park", throwers.size() == 1):
		return
	var basket: StrikeRig = throwers[0].cradle
	var lamp := basket.find_child("Lamp", true, false) as MeshInstance3D
	var parts := basket.find_children("*", "MeshInstance3D", true, false)
	await _lay(basket, 60.0)
	var own := _paints(parts)
	await _lay(basket, 60.0 if T.plant_active("--plant-empty") else 0.0)
	if T.plant_active("--plant-grain"):
		var paint: BaseMaterial3D = _paints(parts)[0]
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	var seen := _seen(parts)
	_said = t.check("the basket thins round the ball", seen <= THIN, "%.2f seen" % seen)
	_said = t.check("the thin basket has no grain", _paints(parts).all(_smooth), str(_paints(parts).filter(func(paint: Material) -> bool: return not _smooth(paint))))
	# Its lamp lights while the ball lies in it.
	for on: bool in [true, false]:
		var before := lamp.get_active_material(0)
		basket.light(on)
		if T.plant_active("--plant-bare-lamp"):
			lamp.material_override = StandardMaterial3D.new()
		var after := lamp.get_active_material(0)
		_said = t.check("the basket's lamp stays thin when it %s" % ("lights" if on else "goes out"), after != before and _smooth(after) and _seen([lamp]) <= THIN, "%.2f seen" % _seen([lamp]))
	await _lay(basket, 0.0 if T.plant_active("--plant-stays") else 60.0)
	_said = t.check("the basket is whole when the ball has gone", _seen(parts) >= HoopFade.EXIT_FADE and _paints(parts) == own and _paints(parts).all(_smooth)
			and basket.find_children("*", "MeshInstance3D", true, false).size() == parts.size(), "%.2f seen" % _seen(parts))


# The ball lies so far behind the middle of the basket.
func _lay(basket: Node3D, behind: float) -> void:
	player.reset_to(basket.to_global(Vector3(0.0, 2.0, behind)))
	await _pictures(SETTLE)


static func _paints(parts: Array) -> Array:
	var out := []
	for part: MeshInstance3D in parts:
		for i in part.mesh.get_surface_count():
			out.append(part.get_active_material(i))
	return out


# How much is drawn of the part that is seen most.
static func _seen(parts: Array) -> float:
	var most := 0.0
	for part: MeshInstance3D in parts:
		for paint: Material in _paints([part]):
			var share := 1.0
			var plain := paint as BaseMaterial3D
			var own := paint as ShaderMaterial
			if plain != null and plain.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				share = plain.albedo_color.a
			elif own != null and "hoop_alpha" in own.shader.code:
				share = part.get_instance_shader_parameter("hoop_alpha")
			most = maxf(most, share)
	return most


static func _smooth(paint: Material) -> bool:
	var plain := paint as BaseMaterial3D
	if plain != null:
		return plain.transparency in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS] \
				and plain.distance_fade_mode in [BaseMaterial3D.DISTANCE_FADE_DISABLED, BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA]
	var code := (paint as ShaderMaterial).shader.code
	return not "discard" in code and not "ALPHA_HASH_SCALE" in code
