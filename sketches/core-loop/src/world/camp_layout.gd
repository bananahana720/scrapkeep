extends RefCounted

# Where everything in Camp stands, in metres from its middle: x east, z south, the gate north.
# A place's front looks along its yaw (0 looks south, 90 east). tools/camp_land.py keeps the ground level there.

# A little beside the road, so that it runs from the start past the ball and off to the gate.
const START := Vector2(5.5, 35.0)
const PLACES := {
	"gate": {"at": Vector2(0.0, -71.0), "yaw": 0.0},
	"table": {"at": Vector2(-13.0, -4.0), "yaw": 16.0},
	"cradle": {"at": Vector2(-4.4, 0.6), "yaw": 94.0},
	"fire": {"at": Vector2(-19.5, -13.5), "yaw": 24.0},
	"wagon": {"at": Vector2(-28.0, -23.5), "yaw": 47.0},
	"lockers": {"at": Vector2(-41.5, -30.5), "yaw": 52.0},
	"moss": {"at": Vector2(-42.0, 1.0), "yaw": 84.0},
	"music": {"at": Vector2(-38.6, -5.6), "yaw": 62.0},
	"book": {"at": Vector2(-36.9, 8.4), "yaw": 100.0},
	"trophies": {"at": Vector2(-39.6, 15.6), "yaw": 112.0},
	"radio": {"at": Vector2(-42.6, -12.4), "yaw": 66.0},
	"board": {"at": Vector2(-34.5, 30.5), "yaw": 118.0},
	"pen": {"at": Vector2(39.0, -28.0), "yaw": -52.0},
	"lane": {"at": Vector2(39.0, 26.0), "yaw": -58.0},
	"fence": {"at": Vector2(-58.0, 21.0), "yaw": 80.0},
	"wreck": {"at": Vector2(-60.0, -50.0), "yaw": 38.0},
	"slab": {"at": Vector2(11.0, 73.0), "yaw": 171.0},
	"flatcar": {"at": Vector2(71.5, -36.0), "yaw": 8.0},
	# Beside the road, its front to the start: the first thing in Camp anybody comes by.
	"stove": {"at": Vector2(10.5, 18.5), "yaw": -17.0},
	"generator": {"at": Vector2(-47.0, 9.5), "yaw": 118.0},
}
# The old cottonwood by the table: like TREES below, then, in its own metres, where its trunks stand with
# their radius and height, and where on its low branch the string of bulbs is tied.
const OLD_TREE := ["cottonwood", -24.5, 3.2, 322.0, 0.9]
const TRUNKS := [[Vector3(-0.55, 0.0, 0.06), 0.56, 5.0], [Vector3(0.69, 0.0, -0.18), 0.68, 5.0]]
const BRANCH := Vector3(2.15, 5.7, -6.0)
# The bulbs run round from the branch over two poles, given with the height the cable hangs at. The second
# also holds the lamp over the cradle.
const POLES := [[-12.0, -9.0, 5.4], [-3.75, -1.2, 4.7]]
const BULB_RUNS := [[0, 1], [1, 2], [2, 0]]
const BULB_GAP_M := 1.25
# Who sits where at the table: across from its middle and to which side, in the metres it was drawn in.
const SEATS := [[-4.4, -1], [-1.6, -1], [1.9, -1], [4.6, -1], [-3.1, 1], [3.3, 1], [0.4, 1]]
# Who would sooner be busy elsewhere: the place, where in it they sit, and which way they look.
const AWAY := {
	"demolitions_caster": {"place": "fire", "at": Vector3(2.7, 0.0, 2.3), "yaw": 226.0},
	"line_splicer": {"place": "wagon", "at": Vector3(1.7, 0.0, 3.55), "yaw": 180.0},
}
const STOOL_M := 0.76
# Junipers, by hand: species, x, z, turn in degrees, size. tools/camp_cliff_bake.gd sows the brush.
const TREES := [
	OLD_TREE,
	["juniper_broken", -51.0, -14.0, 20.0, 1.25], ["juniper", 24.5, -50.0, 140.0, 0.62], ["juniper_leaning", 57.0, -8.0, 325.0, 1.6],
	["juniper_leaning", -26.0, 49.0, 300.0, 1.2], ["juniper_broken", 31.0, 52.0, 200.0, 1.5], ["juniper", -74.0, 0.0, 310.0, 1.75],
	["juniper_leaning", 15.6, 4.6, 330.0, 1.3], ["juniper_broken", 18.9, 7.6, 170.0, 0.6], ["juniper_broken", -28.0, -58.0, 95.0, 1.7], ["juniper_leaning", 52.0, -58.0, 340.0, 1.0],
	["juniper", 74.0, 38.0, 220.0, 1.5], ["juniper_leaning", -9.0, 62.0, 310.0, 0.85],
]


static func place(origin: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), origin)


static func spot(id: String) -> Vector2:
	return PLACES[id].at


static func yaw(id: String) -> float:
	return deg_to_rad(PLACES[id].yaw)


# The place's frame on ground of the given height.
static func pose(id: String, y := 0.0) -> Transform3D:
	var at := spot(id)
	return place(Vector3(at.x, y, at.y), yaw(id))
