extends RefCounted


const RING_R := 48.0
const PLAZA_R := 26.0
const GATE_R := 70.0
const SPOKE_W := 5.0

const STATIONS := {
	"gate": [0.0, GATE_R],
	"pet": [55.0, RING_R],
	"skee": [120.0, RING_R],
	"settings": [160.0, RING_R],
	"achieve": [205.0, RING_R],
	"moss": [250.0, RING_R],
	"lockers": [305.0, RING_R],
}

const TRIAL_AT := Vector3(122.0, 0.0, -20.0)
const SANDBOX_AT := Vector3(-122.0, 0.0, 10.0)
const SHORTCUT_AT := Vector3(0.0, 0.0, -36.0)
const WRECK_FROM_PEN := Vector3(-91.0, 0.0, -44.0)
const PLAY_RIDGE := Vector3(20.65, 0.0, -18.9)
const FERN_BANK := Vector3(36.0, 0, -71.0)
const START_LINE := Vector3(0.0, 0.65, 8.43)
const TRACK := Vector3(-10.0, 3.35, -1.65)
const SPRING := Vector3(9.45, 2.85, -7.05)
const BROOD := Vector3(14.1, 0.09, 6.0)
const TEA_TABLE := Transform3D(Basis(Vector3.UP, 0.71), Vector3(2.86, 0.09, 8.53))
const KETTLE := Vector3(-0.32, 1.05, 0)
const SPOUT := Basis(Vector3.BACK, 0.93)
const NAPS := [[2.7, 5.6, 62, 1.06]]
const POST := Vector3(62, 0, -2.35)
const POST_ROAD := [
	Vector3(44, 0, -17.8), Vector3(57, 0, -17.8), Vector3(51, 0, -5), POST,
	Vector3(73, 0, 0.3), Vector3(80, 0, 3.25), Vector3(82, 0, -5),
	Vector3(83.7, 0, -12), Vector3(85, 0, -12), TRIAL_AT + Vector3(-34.5, 0, 8),
]
const YARD_ROAD := [
	Vector3(-47, 0, 8), Vector3(-62, 0, 10), Vector3(-68, 0, 16), Vector3(-76, 0, 14),
	Vector3(-85, 0, 12), Vector3(-92, 0, 10), SANDBOX_AT + Vector3(21.5, 0, 0),
]
const TERRACES := [
	[Vector3(-48, 0, -70), -28, Vector3(1.15, 1.23, 1.4)],
	[Vector3(-89, 0, -17), 84, Vector3(0.85, 0.83, 1.1)],
	[Vector3(-82, 0, 47), 53, Vector3(0.98, 1.35, 1.45)],
	[Vector3(-27, 0, 75), 7, Vector3(1.28, 0.94, 1.18)],
	[Vector3(31, 0, 73), 157, Vector3(0.84, 1.12, 1.36)],
	[Vector3(93, 0, 55), 57, Vector3(1.12, 1.46, 1.66)],
	[Vector3(166, 0, -31), -84, Vector3(1.62, 1.33, 1.28)],
	[Vector3(102, 0, -92), 15, Vector3(1.34, 1.51, 1.47)],
	[Vector3(-166, 0, 14), 109, Vector3(1.4, 1.84, 1.8)],
	[Vector3(-131, 0, -71), 34, Vector3(1.01, 1.48, 1.58)],
	[Vector3(-104, 0, 128), 30, Vector3(1.36, 2.0, 2.0)],
	[Vector3(57, 0, 137), 144, Vector3(1.58, 1.88, 1.98)],
]
const BATH := Vector3(42.75, 0.08, -21.95)

const DRESSING := [
	["camp_lamp_post", 14.0, RING_R + 4.2, 0.0],
	["camp_lamp_post", 69.0, RING_R + 4.2, 0.0],
	["camp_lamp_post", 134.0, RING_R + 4.2, 0.0],
	["camp_lamp_post", 174.0, RING_R + 4.2, 0.0],
	["camp_lamp_post", 219.0, RING_R + 4.2, 0.0],
	["camp_lamp_post", 264.0, RING_R + 4.2, 0.0],
	["camp_lamp_post", 319.0, RING_R + 4.2, 0.0],
	["camp_signpost", -13.0, PLAZA_R + 0.5, 0.0],
	["camp_fire_pit", 160.0, 15.0, 0.0],
	["camp_bench", 145.0, 19.5, 0.0],
	["camp_bench", 175.0, 19.5, 0.0],
	["camp_shift_board", 194.0, 21.0, 0.0],
	["camp_tarp", 270.0, 20.0, 0.0],
	["camp_tool_rack", 280.0, 56.0, 0.0],
	["camp_crate_stack", 232.0, 57.0, 30.0],
	["camp_barrel", 236.0, 54.0, 0.0],
	["camp_barrel", 330.0, 55.0, 0.0],
	["camp_crate_stack", 90.0, 56.0, -20.0],
	["camp_fence", 240.0, 61.0, 90.0],
	["camp_fence", 244.0, 61.0, 90.0],
	["camp_fence", 248.0, 61.0, 90.0],
	["camp_fence", 252.0, 61.0, 90.0],
	["camp_fence", 256.0, 61.0, 90.0],
	["camp_fence", 260.0, 61.0, 90.0],
]

const BARGE_AT := Vector3(-120.0, 5.0, -125.0)
const BARGE_YAW_DEG := -20.0
const QUAY := BARGE_AT + Vector3(29, -5, 24)
const MARKET := Vector3(-59, 0, 10)
const MAIL_ROADS := [
	[POST, Vector3(68, 0, -51), Vector3(79, 0, -108), Vector3(62, 0, -149),
		Vector3(45, 0, -190), Vector3(-9, 0, -182), Vector3(-47, 0, -152),
		Vector3(-68, 0, -135), Vector3(-87, 0, -118), QUAY],
	[QUAY, Vector3(-95, 0, -84), Vector3(-84, 0, -58), Vector3(-76, 0, -45),
		Vector3(-65, 0, -27), Vector3(-59, 0, -11), MARKET],
	[MARKET, Vector3(-59, 0, 39), Vector3(-61, 0, 91), Vector3(-43, 0, 102),
		Vector3(-17, 0, 118), Vector3(39, 0, 110), Vector3(59, 0, 84),
		Vector3(76, 0, 62), Vector3(58, 0, 29), POST],
]
const TREES := [[-70.0, -40.0], [75.0, 85.0], [-46.0, 62.0], [68.0, -88.0], [-114.0, 55.0], [100.0, -66.0]]

const GARDENS := [
	[14, 6, -55, 0.67], [-2, 6, 45, 0.71], [-11, -8, 38, 0.88], [10, -4, -62, 0.67],
	[2, -13, 5, 0.68], [-19, 15, 145, 1.2], [-23, -13, 65, 1.5], [23, 13, -90, 1.16],
	[4, -26, 24, 0.67], [16, -40, 45, 1.8], [37, -12, -53, 1.2], [37, -16, -15, 0.8],
	[31, -30, -15, 0.67], [35, -36, -17, 0.81], [42, -37, 15, 0.74], [47, -34, -50, 0.6],
	[48, -27, -72, 0.67], [38, -18, 10, 0.68], [50, -21, -120, 1.31], [55, -26, -98, 1.56],
	[49, -41, -55, 1.65], [33, -48, -20, 2.2], [54, 2, -90, 2.4],
	[50, -11, -72, 1.28], [58, -10, 55, 1.15], [63, 3, 29, 1.85], [72, 5, -110, 2.54], [87, -3, 87, 1.41],
	[-7, -34, 15, 1.35], [7, -39, -14, 1.67], [-18, -33, 30, 1.86], [-20, -55, 35, 2.9],
	[14, -64, -25, 2.2], [34, 12, -105, 1.18], [20, 35, -120, 1.9], [4, 28, 171, 1.13],
	[-12, 34, 158, 1.7], [-33, 2, 90, 1.56], [-33, -16, 49, 1.13], [-38, 22, 88, 1.18],
	[-59, 2, 84, 2.5], [-52, -35, 69, 2.8], [45, 39, -135, 2.2], [1, 60, 162, 2.84],
]

const WIND_FLOWERS := [
	[-10, -9, 23, 0.63], [14.4, 6, -43, 0.49],
	[-19, -56, 38, 1.58], [-7, -34, 26, 0.68], [-23, -51, 37, 0.95],
	[-53, -35, 70, 1.27], [-59, 2, 96, 1.03], [-38, 22, 102, 0.68], [-12, 34, 173, 0.52],
]

const TENDERS := [
	[2.8, -10.9, -159, 0.88], [-9, -6, -140, 1.05],
	[-6.6, -31, -157, 0.81], [-19.7, -11, -121, 1.0], [-34.2, -18, 16, 1.02], [-39.2, 20, 37, 0.94],
	[3.4, 24.8, 17, 1.1], [35, 14.1, -33, 0.84],
]

const PEN_CATCH := [[44.4, -31.9, 1, 1.04], [46.45, -27.65, -115, 1.0]]


static func ridge() -> Transform3D:
	var to_pen: Vector3 = station("pet").at - PLAY_RIDGE
	return place(PLAY_RIDGE, atan2(-to_pen.x, -to_pen.z))


static func at(bearing: float, r: float) -> Vector3:
	var b := deg_to_rad(bearing)
	return Vector3(r * sin(b), 0.0, -r * cos(b))


static func yaw_to_centre(x: float, z: float) -> float:
	return atan2(-x, -z)


static func station(sid: String) -> Dictionary:
	var row: Array = STATIONS[sid]
	var p := at(row[0], row[1])
	return {"at": p, "yaw": yaw_to_centre(p.x, p.z)}


static func station_pose(sid: String) -> Transform3D:
	var row := station(sid)
	return place(row.at, row.yaw)


static func place(origin: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), origin)
