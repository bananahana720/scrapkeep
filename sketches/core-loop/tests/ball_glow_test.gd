extends SceneTree

# PLANT --plant-slow-steam -> [steam never costs speed along the way]

const T := preload("res://tests/support/t.gd")
const Glow := preload("res://src/movement/ball_glow.gd")
const Works := preload("res://src/world/heat_works.gd")

# How hot the ball is (movement/ball_glow.gd), at 60, 90 and 120 physics ticks a second: fire fills it in 0.55 s, a white
# ball burns after 1.6 s more in fire and then every 1.2 s, and water turns the heat into a throw that never costs speed.

const RATES := [60, 90, 120]


func _initialize() -> void:
	var t := T.new("ball_glow_test")
	for rate: int in RATES:
		var tick: float = 1.0 / rate
		var glow := Glow.new()
		var burns: Array = []
		for i in 4 * rate:
			if glow.step(tick, true):
				burns.append(float(i + 1) / rate)
		var want := [2.15, 3.35]
		var on_time := burns.size() == want.size()
		for i in mini(burns.size(), want.size()):
			on_time = on_time and absf(burns[i] - want[i]) <= tick + 0.001
		t.check("%d Hz: a ball that stays in fire burns at 2.15 s and every 1.2 s" % rate, on_time, str(burns))
		var quick := Glow.new()
		for i in ceili(0.55 * rate):
			quick.step(tick, true)
		t.check("%d Hz: white after 0.55 s in fire" % rate, quick.value > 0.99, str(quick.value))
		for i in 8 * rate:
			quick.step(tick, false)
		t.check("%d Hz: still hot after 8 s in air" % rate, quick.hot() and absf(quick.value - 0.5) < 0.02, str(quick.value))
	var way := Vector3(0, -3, 20)
	var hot := Glow.new()
	hot.value = 1.0
	var thrown := hot.quench(way)
	if T.plant_active("--plant-slow-steam"):
		thrown.z = 10.0
	t.check("steam never costs speed along the way", thrown.z >= way.z and thrown.y > 25.0, str(thrown))
	t.check("water takes all the heat", hot.value == 0.0 and hot.quench(way) == way)
	var half := Glow.new()
	half.value = 0.5
	t.check("half the heat throws less", half.quench(way).y < thrown.y)
	var plunge := Glow.new()
	plunge.value = 1.0
	var blue := Glow.new()
	for i in 90:
		blue.step(1.0 / 90.0, true, 1.4)
	t.check("blue fire goes past white, and throws higher", blue.value > 1.39 and blue.quench(way).y > thrown.y + 4.0)
	blue.value = 1.4
	blue.step(1.0 / 90.0, true)
	t.check("a white fire does not cool a blue ball at once", blue.value > 1.39, str(blue.value))
	t.check("a plunge goes higher", plunge.quench(Vector3(0, -40, 5), true).y > 29.0)
	var still := Glow.new()
	still.value = 1.0
	t.check("a ball that stands goes straight up", still.quench(Vector3.ZERO).x == 0.0)
	# A tipped draught stands on its foot, blows up its own length, and leans the way its yaw points.
	var works := Works.new()
	works.setup(null, [Works.on_ground({"kind": "draught", "at": [100, -50], "y": 9, "size": [18, 18, 26], "yaw_deg": 134, "pitch_deg": 80, "push": 40}, func(_x, _z): return 0.0)])
	var flue: Dictionary = works.rows[0]
	var blow: Vector3 = flue.frame.basis.z
	var foot: Vector3 = flue.frame * Vector3(0, 0, -13)
	works.free()
	t.check("a flue stands on its foot", foot.distance_to(Vector3(100, 9, -50)) < 0.01, str(foot))
	t.check("and blows up, leaning its own way", absf(blow.y - sin(deg_to_rad(80))) < 0.001 and Vector2(blow.x, blow.z).normalized().dot(Vector2(sin(deg_to_rad(134)), cos(deg_to_rad(134)))) > 0.999, str(blow))
	quit(t.verdict())
