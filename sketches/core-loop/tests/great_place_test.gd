extends SceneTree

# PLANT --plant-no-bricks -> [every mouth that is shut has its bricks, every open one has none]
# PLANT --plant-bright-salt -> [no ground is brighter than the ring that is the goal]
# PLANT --plant-high-rim -> [what stands round the bowl has its foot in the ground, and no ball gets up to it]

const GreatBout := preload("res://src/world/great_bout.gd")
const GreatGround := preload("res://src/world/great_ground.gd")
const GreatPlace := preload("res://src/presentation/great_place.gd")
const T := preload("res://tests/support/t.gd")
# A ball at 45 m a second comes up the wall to here.
const REACH_Y := 60.0
const LIGHT := Vector3(0.2126, 0.7152, 0.0722)
var t := T.new("great_place_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ground := GreatGround.new()
	ground.land = GreatGround.read("res://assets/grounds/climb.heights")
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/grounds/climb.json"))
	var place := GreatPlace.new()
	root.add_child(ground)
	root.add_child(place)
	place.setup(ground, plan)
	_mouths(place)
	_colours()
	_feet(ground)
	quit(t.verdict())


func _mouths(place: GreatPlace) -> void:
	place.begin(GreatBout.FREE, [true, true, true], 0.0)
	if T.plant_active("--plant-no-bricks"):
		place.doors[2].visible = false
	var seen := [_drawn(place)]
	place.open(1)
	seen.append(_drawn(place))
	place.begin(GreatBout.THROWN, [true, false, true], 0.0)
	seen.append(_drawn(place))
	var _ok := t.eq("every mouth that is shut has its bricks, every open one has none", seen, [[true, true, true], [true, false, true], [false, false, false]])


static func _drawn(place: GreatPlace) -> Array:
	return place.doors.map(func(door: MeshInstance3D) -> bool: return door.visible and door.mesh.get_surface_count() > 0)


func _colours() -> void:
	var most := 0.0
	var goal := 0.0
	var each := RegEx.create_from_string("const vec3 (\\w+) = vec3\\(([\\d.]+), ([\\d.]+), ([\\d.]+)\\)")
	for found in each.search_all(GreatPlace.BOWL.code):
		var bright := Vector3(float(found.get_string(2)), float(found.get_string(3)), float(found.get_string(4))).dot(LIGHT)
		match found.get_string(1):
			"LIT":
				goal = bright
			"MORNING", "MORNING_FROM":
				pass
			"SALT" when T.plant_active("--plant-bright-salt"):
				most = maxf(most, bright * 2.0)
			_:
				most = maxf(most, bright)
	var _ok := t.check("no ground is brighter than the ring that is the goal", most > 0.0 and most < goal, "%.2f beside %.2f" % [most, goal])


func _feet(ground: GreatGround) -> void:
	var wrong: Array[String] = []
	for kind: String in GreatPlace.KINDS:
		var box := GreatPlace.mesh_of(GreatPlace.RIM, GreatPlace.KINDS[kind]).get_aabb()
		for at in GreatPlace.bays_of(kind):
			var foot := at.origin.y + box.position.y + (16.0 if T.plant_active("--plant-high-rim") else 0.0)
			# The front of the pier, where the ground is lowest.
			var front := at * Vector3(0.0, 0.0, 5.0)
			if foot > ground.height(front.x, front.z) or foot < REACH_Y:
				wrong.append("%s: %.1f over %.1f" % [kind, foot, ground.height(front.x, front.z)])
	var _ok := t.check("what stands round the bowl has its foot in the ground, and no ball gets up to it", wrong.is_empty(), ", ".join(wrong))
