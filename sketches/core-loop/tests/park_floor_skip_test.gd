extends SceneTree

# The floors of the Kilns and the Track work out only ground where it is level and only rock where it is steep. That is
# right only while the one left out has no share at all: its stand-in, and any darkness of the other one's cracks, must
# leave the smoothstep of `rock` on the same side of both its edges.
# It does not see a new way out of world_ground that darkens more than the cracks do, nor a later line that reads the one left out.
# guards: src/world/park/park_terrain.gd _banks_of
# PLANT --plant-moved-edge -> [kilns_floor: what is left out has no share], [track_floor: what is left out has no share]

const T := preload("res://tests/support/t.gd")
const SURFACE := "res://assets/shaders/world_surface.gdshaderinc"
const FLOORS := ["kilns_floor", "track_floor"]
const NUMBER := "([0-9]+\\.[0-9]+)"

var t := T.new("park_floor_skip_test")


func _initialize() -> void:
	var depth := _numbers(FileAccess.get_file_as_string(SURFACE), "float cavity = 1\\.0 - %s \\* \\(1\\.0 - smoothstep\\(")
	if not t.check("the depth of the cracks is read", depth.size() == 1, str(depth)):
		quit(t.verdict())
		return
	for name: String in FLOORS:
		var text := FileAccess.get_file_as_string("res://assets/park/%s.gdshaderinc" % name)
		var moved := _moved(text, 0.01)
		if T.plant_active("--plant-moved-edge"):
			text = moved
		var faults := _faults(text, depth[0])
		var _c1 := t.check("%s: what is left out has no share" % name, faults.is_empty(), str(faults))
		var _c2 := t.check("%s: edges moved without the thresholds are caught" % name, _faults(moved, depth[0]).size() == 2, str(_faults(moved, depth[0])))
	quit(t.verdict())


# The numbers where the pattern's %s stand, in its one match. Empty unless it matches exactly once.
func _numbers(text: String, pattern: String) -> Array[float]:
	var slots: Array[String] = []
	var _error := slots.resize(pattern.count("%s"))
	slots.fill(NUMBER)
	var found := RegEx.create_from_string(pattern % slots).search_all(text)
	var out: Array[float] = []
	if found.size() == 1:
		for k in slots.size():
			out.append(float(found[0].get_string(k + 1)))
	return out


# Both edges of `rock` moved apart by `by`, the thresholds left as they are.
func _moved(text: String, by: float) -> String:
	var edges := _numbers(text, "float rock = 1\\.0 - smoothstep\\(%s, %s,")
	if edges.size() != 2:
		return ""
	var from := RegEx.create_from_string("float rock = 1\\.0 - smoothstep\\([0-9.]+, [0-9.]+,")
	return from.sub(text, "float rock = 1.0 - smoothstep(%.3f, %.3f," % [edges[0] - by, edges[1] + by])


func _faults(text: String, depth: float) -> Array[String]:
	var rock := _numbers(text, "float rock = 1\\.0 - smoothstep\\(%s, %s, facet\\.y \\+ %s \\* \\(floor_scan\\.occlusion - wall_scan\\.occlusion\\)\\);")
	var ground := _numbers(text, "if \\(facet\\.y > %s\\) \\{\\s*floor_scan = world_ground\\(")
	var wall := _numbers(text, "facet\\.y < %s")
	var blank_floor := _numbers(text, "Surface floor_scan = Surface\\(vec3\\(0\\.2\\), face, 0\\.95, %s\\);")
	var blank_wall := _numbers(text, "Surface wall_scan = Surface\\(vec3\\(0\\.2\\), face, 0\\.95, %s\\);")
	var out: Array[String] = []
	if rock.size() != 3 or ground.size() != 1 or wall.size() != 1 or blank_floor.size() != 1 or blank_wall.size() != 1:
		out.append("not read: rock %s, ground %s, wall %s, stand-ins %s %s" % [rock, ground, wall, blank_floor, blank_wall])
		return out
	# An occlusion that was worked out lies between 1 - depth and 1. The share of the rock is 1 - smoothstep.
	# Ground left out: the step must still be at its foot where the wall's cracks are darkest.
	var most := ground[0] + rock[2] * (blank_floor[0] - (1.0 - depth))
	if most > rock[0]:
		out.append("ground left out at %.3f still shows: %.4f is past %.3f" % [ground[0], most, rock[0]])
	# Rock left out: the step must have reached its top where the ground's cracks are darkest.
	var least := wall[0] + rock[2] * (1.0 - depth - blank_wall[0])
	if least < rock[1]:
		out.append("rock left out at %.3f still shows: %.4f is short of %.3f" % [wall[0], least, rock[1]])
	return out
