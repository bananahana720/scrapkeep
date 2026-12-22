extends RefCounted
## The lines a driver can take through the Dam's powerhouse, for powerhouse_drive.gd.

const FOOT_Z := 399.0
const SPEEDS: Array[float] = [28.0, 36.0, 44.0]
const OVER_X: Array[float] = [112.0, 120.0, 128.0, 135.0]
const DOOR_X: Array[float] = [134.0, 141.0, 147.0, 152.0]


## Forward held and the view left on the travel until the ball is out, then turned on the Warden.
static func over(x: float, speed: float) -> Dictionary:
	return {"from": Vector2(x, FOOT_Z), "speed": speed, "via": [[x, 470.0, {"follow": true}],
		[120.0, 500.0, {"follow": true}], [115.0, 522.0, {"follow": true}], [100.0, 538.0, {"follow": true}],
		[60.0, 556.0, {"follow": true}], [0.0, 590.0]]}


## Steered off the ramp into the doors and along the hall.
static func through(x: float, speed: float) -> Dictionary:
	return {"from": Vector2(x, FOOT_Z), "speed": speed, "via": [[147.0, 462.0], [147.0, 492.0], [142.0, 512.0],
		[131.0, 527.0], [115.0, 537.0], [99.0, 542.0], [55.0, 556.0], [0.0, 590.0]]}


static func all() -> Dictionary:
	var out := {}
	for x in OVER_X:
		for v in SPEEDS:
			out["over x%.0f v%.0f" % [x, v]] = over(x, v)
	for x in DOOR_X:
		for v in SPEEDS:
			out["through x%.0f v%.0f" % [x, v]] = through(x, v)
	var lip := over(135.0, 14.0)
	lip["from"] = Vector2(135.0, 215.0)
	lip["seconds"] = 26.0
	out["lip forward"] = lip
	var boost := over(128.0, 36.0)
	boost["via"][2] = [115.0, 522.0, {"follow": true, "boost": true}]
	out["skill boost"] = boost
	out["skill grate"] = {"from": Vector2(124.0, FOOT_Z), "speed": 36.0, "via": [[124.0, 484.0], [124.0, 512.0],
		[124.0, 522.0], [121.0, 533.0], [110.0, 538.0], [99.0, 542.0], [55.0, 556.0], [0.0, 590.0]]}
	out["skill high"] = {"from": Vector2(116.0, FOOT_Z), "speed": 36.0, "via": [[109.0, 466.0], [109.0, 494.0],
		[109.0, 540.0, {"follow": true}], [95.0, 565.0], [72.0, 573.0], [0.0, 590.0]]}
	return out
