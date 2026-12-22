extends RefCounted
## The lines a driver can take through the Dam's powerhouse, for powerhouse_drive.gd. Every approach
## starts on the canal's lip and follows the lane down (park_dam.json lip_powerhouse_lane).

const LANE: Array[Vector2] = [Vector2(128, 215), Vector2(130, 262), Vector2(132, 320), Vector2(133, 378), Vector2(133, 450)]
## Three speeds off the lip and four places across the lane.
const SPEEDS: Array[float] = [14.0, 19.0, 24.0]
const OFFSETS: Array[float] = [-7.0, -3.0, 1.0, 4.0]


static func _lane(offset: float, keys := {}) -> Array:
	var via := []
	for i in range(1, LANE.size()):
		via.append([LANE[i].x + offset, LANE[i].y, keys])
	return via


static func _from_lip(offset: float, speed: float, rest: Array, lane_keys := {}) -> Dictionary:
	return {"from": Vector2(LANE[0].x + offset, LANE[0].y), "speed": speed, "seconds": 26.0,
		"via": _lane(offset, lane_keys) + rest}


## Steered down the canal's lane, then forward held and the view left on the travel until the ball is
## out, then turned on the Warden.
static func over(offset: float, speed: float) -> Dictionary:
	return _from_lip(offset, speed, [[133.0, 505.0, {"follow": true}], [128.0, 530.0, {"follow": true}],
		[112.0, 548.0, {"follow": true}], [80.0, 560.0, {"follow": true}], [0.0, 590.0]])

## Steered off the ramp into the doors and along the hall.
static func through(offset: float, speed: float) -> Dictionary:
	var via := _lane(offset)
	via.resize(2)
	return {"from": Vector2(LANE[0].x + offset, LANE[0].y), "speed": speed, "seconds": 26.0,
		"via": via + [[113.5, 400.0], [113.5, 488.0], [112.0, 505.0], [106.0, 522.0], [97.0, 532.0], [70.0, 552.0],
			[35.0, 563.0], [0.0, 590.0]]}


static func all() -> Dictionary:
	var out := {}
	for x in OFFSETS:
		for v in SPEEDS:
			out["over %+.0f v%.0f" % [x, v]] = over(x, v)
	for x in OFFSETS:
		for v in SPEEDS:
			out["through %+.0f v%.0f" % [x, v]] = through(x, v)
	var boost := over(-3.0, 19.0)
	boost["via"][6] = [112.0, 548.0, {"follow": true, "boost": true}]
	out["skill boost"] = boost
	var grate := _from_lip(-7.0, 19.0, [[126.0, 460.0], [125.0, 484.0, {"jump": true, "within": 10.0}],
		[125.0, 513.0], [115.0, 519.0], [105.0, 527.0], [70.0, 551.0], [0.0, 590.0]])
	out["skill grate"] = grate
	out["skill high"] = _from_lip(-7.0, 19.0, [[121.0, 420.0], [121.0, 466.0], [121.0, 496.0],
		[121.0, 538.0, {"follow": true}], [110.0, 562.0], [85.0, 576.0], [0.0, 590.0]])
	return out
