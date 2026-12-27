extends "res://src/presentation/equipment_atlas.gd"

# Each illustrated choice carries the same silhouette from its panel to the fitted slot.
const PICTURES := preload("res://assets/ui/kit_pictures.svg")
# The craft turns of the pilots one can play have a sheet of their own. Its frames count on from the shared one.
const TURN_PICTURES := preload("res://assets/ui/kit_turns.svg")
const TURN_MARKS := preload("res://assets/ui/kit_turn_marks.svg")
# Parts a run can start with that have no frame on the shared sheet: tile, palette and lights. Their emblem is the one
# they wear everywhere else.
const START_PICTURES := preload("res://assets/ui/kit_starts.svg")
const START_GRID := Vector2i(2, 2)
const STARTS := {
	"gatling_heart": [0, 7, [Vector2(120, 170), Vector2(212, 128), Vector2(326, 78)]],
	"faultline_cap": [1, 5, [Vector2(62, 116), Vector2(306, 150), Vector2(392, 176)]],
	"spare_cell": [2, 0, [Vector2(180, 64), Vector2(262, 214), Vector2(120, 36)]],
	"second_bell": [3, 6, [Vector2(112, 84), Vector2(274, 76), Vector2(376, 36)]],
}
const TURN_GRID := Vector2i(4, 6)
const SHARED := COLUMNS * ROWS
enum {
	POLES_STAND = SHARED, WALL_PASS, WIRE_FENCE, STORM_HIT,
	WIRE_RIDE, CALL_HOME, YARD_HOOK, STORM_THROUGH,
	HORN_SPRINT, LASER_SPRINT, SHOT_ONWARD, ROW_SHOT,
	RAIL_LAID, ROAD_FIRE, TRAIN_RIDE, GEARS_UP,
	CART_RUN, SIDE_GUNS, SHOT_BACK, KICK_SHOT,
	SHOT_ROW, KICK_AGAIN, SHOT_TWICE, KICK_AHEAD,
}
const PALETTES := [
	[Color("80ffdf"), Color("122a30")],
	[Color("ffbd67"), Color("321e27")],
	[Color("fface6"), Color("321933")],
	[Color("9aeaff"), Color("122440")],
	[Color("d1ff8a"), Color("152e28")],
	[Color("ffab82"), Color("311a25")],
	[Color("ebbeff"), Color("261d3c")],
	[Color("ffdf79"), Color("35242a")],
]
const TONES := [
	0, 7, 3, 0, 3, 1,
	1, 0, 4, 5, 5, 6,
	0, 6, 1, 5, 7, 3,
	4, 7, 5, 0, 3, 7,
	1, 4, 6, 1, 0, 3,
	0, 6, 1, 0, 5, 7,
	6, 1, 3, 4, 1, 5,
	3, 5, 4, 7, 0, 6,
	0, 5, 3, 1,
	7, 6, 4, 2,
	5, 3, 0, 1,
	7, 5, 1, 4,
	2, 3, 0, 1,
	7, 4, 6, 3,
]
const LIGHTS := [
	[Vector2(116, 177), Vector2(297, 72), Vector2(368, 158)],
	[Vector2(79, 95), Vector2(259, 56), Vector2(345, 160)],
	[Vector2(87, 199), Vector2(235, 101), Vector2(334, 97)],
	[Vector2(132, 54), Vector2(192, 95), Vector2(302, 194)],
	[Vector2(133, 168), Vector2(226, 57), Vector2(366, 119)],
	[Vector2(108, 117), Vector2(325, 102), Vector2(193, 212)],
	[Vector2(75, 92), Vector2(312, 188), Vector2(229, 62)],
	[Vector2(145, 109), Vector2(288, 137), Vector2(346, 70)],
	[Vector2(63, 157), Vector2(277, 40), Vector2(378, 168)],
	[Vector2(129, 93), Vector2(325, 46), Vector2(271, 185)],
	[Vector2(118, 121), Vector2(267, 50), Vector2(319, 139)],
	[Vector2(74, 102), Vector2(317, 64), Vector2(293, 213)],
	[Vector2(85, 62), Vector2(323, 91), Vector2(212, 208)],
	[Vector2(147, 98), Vector2(279, 38), Vector2(346, 219)],
	[Vector2(123, 178), Vector2(237, 89), Vector2(329, 73)],
	[Vector2(76, 174), Vector2(210, 76), Vector2(324, 162)],
	[Vector2(119, 142), Vector2(337, 67), Vector2(267, 214)],
	[Vector2(104, 82), Vector2(288, 232), Vector2(315, 72)],
	[Vector2(128, 130), Vector2(213, 55), Vector2(317, 82)],
	[Vector2(154, 67), Vector2(308, 162), Vector2(193, 216)],
	[Vector2(95, 60), Vector2(249, 91), Vector2(297, 202)],
	[Vector2(137, 65), Vector2(331, 140), Vector2(91, 168)],
	[Vector2(145, 62), Vector2(305, 143), Vector2(150, 212)],
	[Vector2(211, 93), Vector2(302, 134), Vector2(373, 208)],
	[Vector2(99, 65), Vector2(219, 131), Vector2(365, 88)],
	[Vector2(107, 141), Vector2(223, 58), Vector2(334, 120)],
	[Vector2(137, 214), Vector2(319, 97), Vector2(189, 57)],
	[Vector2(97, 192), Vector2(252, 110), Vector2(332, 175)],
	[Vector2(119, 209), Vector2(214, 63), Vector2(352, 177)],
	[Vector2(94, 192), Vector2(251, 83), Vector2(363, 77)],
	[Vector2(143, 100), Vector2(257, 73), Vector2(326, 181)],
	[Vector2(97, 162), Vector2(309, 58), Vector2(209, 167)],
	[Vector2(120, 63), Vector2(342, 47), Vector2(335, 227)],
	[Vector2(208, 81), Vector2(324, 116), Vector2(123, 194)],
	[Vector2(133, 67), Vector2(273, 86), Vector2(317, 176)],
	[Vector2(94, 128), Vector2(254, 74), Vector2(314, 182)],
	[Vector2(178, 53), Vector2(280, 127), Vector2(89, 184)],
	[Vector2(133, 177), Vector2(325, 81), Vector2(242, 194)],
	[Vector2(109, 165), Vector2(269, 80), Vector2(368, 55)],
	[Vector2(151, 81), Vector2(294, 122), Vector2(226, 191)],
	[Vector2(97, 78), Vector2(236, 194), Vector2(319, 93)],
	[Vector2(122, 77), Vector2(242, 61), Vector2(321, 222)],
	[Vector2(129, 93), Vector2(284, 127), Vector2(214, 201)],
	[Vector2(150, 94), Vector2(225, 183), Vector2(350, 143)],
	[Vector2(110, 181), Vector2(331, 58), Vector2(271, 151)],
	[Vector2(151, 70), Vector2(304, 127), Vector2(328, 210)],
	[Vector2(97, 150), Vector2(216, 84), Vector2(301, 196)],
	[Vector2(127, 89), Vector2(281, 109), Vector2(185, 199)],
	[Vector2(236, 60), Vector2(108, 148), Vector2(312, 92)],
	[Vector2(142, 146), Vector2(327, 64), Vector2(230, 108)],
	[Vector2(212, 120), Vector2(100, 62), Vector2(362, 62)],
	[Vector2(236, 136), Vector2(154, 144), Vector2(338, 80)],
	[Vector2(238, 130), Vector2(230, 68), Vector2(370, 86)],
	[Vector2(212, 222), Vector2(212, 138), Vector2(382, 108)],
	[Vector2(316, 132), Vector2(212, 40), Vector2(212, 234)],
	[Vector2(196, 108), Vector2(306, 130), Vector2(204, 178)],
	[Vector2(300, 140), Vector2(218, 132), Vector2(110, 60)],
	[Vector2(300, 80), Vector2(138, 158), Vector2(308, 122)],
	[Vector2(372, 94), Vector2(174, 138), Vector2(230, 128)],
	[Vector2(238, 140), Vector2(318, 100), Vector2(60, 232)],
	[Vector2(312, 92), Vector2(200, 146), Vector2(262, 122)],
	[Vector2(342, 84), Vector2(112, 190), Vector2(186, 186)],
	[Vector2(214, 146), Vector2(306, 82), Vector2(306, 210)],
	[Vector2(116, 166), Vector2(282, 150), Vector2(370, 72)],
	[Vector2(66, 158), Vector2(364, 170), Vector2(214, 238)],
	[Vector2(214, 137), Vector2(214, 58), Vector2(214, 216)],
	[Vector2(210, 137), Vector2(352, 137), Vector2(68, 137)],
	[Vector2(132, 148), Vector2(330, 90), Vector2(52, 176)],
	[Vector2(112, 160), Vector2(236, 154), Vector2(394, 146)],
	[Vector2(276, 130), Vector2(122, 152), Vector2(360, 130)],
	[Vector2(270, 137), Vector2(330, 92), Vector2(216, 186)],
	[Vector2(124, 152), Vector2(330, 102), Vector2(40, 180)],
]


static func face(frame: int) -> Dictionary:
	var palette: Array = PALETTES[TONES[frame]]
	var turn := frame - SHARED
	var picture := choice_tile(PICTURES, frame) if turn < 0 else choice_tile(TURN_PICTURES, turn, TURN_GRID)
	var emblem := mark(frame) if turn < 0 else choice_tile(TURN_MARKS, turn, TURN_GRID)
	return {"picture": picture, "mark": emblem, "lights": LIGHTS[frame],
		"ink": palette[0], "shadow": palette[1]}


static func start_face(id: String) -> Dictionary:
	var row: Array = STARTS[id]
	var palette: Array = PALETTES[row[1]]
	return {"picture": choice_tile(START_PICTURES, row[0], START_GRID), "mark": for_id(id), "lights": row[2],
		"ink": palette[0], "shadow": palette[1]}
