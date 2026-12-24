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


## The roof way with a boost pressed in the bend.
static func boost(offset: float, speed: float) -> Dictionary:
	var out := over(offset, speed)
	out["via"][5] = [128.0, 530.0, {"follow": true, "boost": true}]
	return out


## A jump off the ramp's top and a slam down through the roof grate, then out along the slide.
static func grate(offset: float, speed: float) -> Dictionary:
	return _from_lip(offset, speed, [[126.0, 460.0], [125.0, 498.0, {"jump": true, "within": 10.0}],
		[125.0, 514.0, {"slam": true, "within": 9.0}], [121.0, 521.0], [114.0, 534.0], [105.0, 543.0], [84.0, 554.0],
		[0.0, 590.0]])


## A boost into the kicker on the crest, then along the high road.
static func high(offset: float, speed: float) -> Dictionary:
	var out := short(offset, speed)
	for i in out["via"].size():
		if out["via"][i][1] == 496.0:
			out["via"][i] = [121.0, 496.0, {"boost": true, "within": 18.0}]
	return out


## The high road's keys without the boost: the kicker is not reached and the ball rides on below.
## The ball leaves the lane early and lines up with the kicker, except from the rightmost place,
## which holds the lane to its end and turns across late, onto the last metres before the kicker.
static func short(offset: float, speed: float) -> Dictionary:
	var late := offset == OFFSETS[-1]
	var turn := [121.0, 420.0] if late else [123.0, 436.0]
	var out := _from_lip(offset, speed, [turn, [121.0, 478.0 if late else 468.0], [121.0, 496.0],
		[121.0, 538.0, {"follow": true}], [110.0, 562.0], [85.0, 576.0], [0.0, 590.0]])
	if not late:
		out["via"].remove_at(3)
	return out


## Every way from every lane, and the one line of each skill that a test can name.
static func all() -> Dictionary:
	var ways := {"over": over, "through": through, "boost": boost, "grate": grate, "high": high, "short": short}
	var out := {}
	for way: String in ways:
		for x in OFFSETS:
			for v in SPEEDS:
				out["%s %+.0f v%.0f" % [way, x, v]] = (ways[way] as Callable).call(x, v)
	out["skill boost"] = boost(-3.0, 19.0)
	out["skill grate"] = grate(-7.0, 19.0)
	out["skill high"] = high(-7.0, 19.0)
	return out
