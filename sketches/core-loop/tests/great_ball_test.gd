extends SceneTree

# PLANT --plant-clock-drift -> [60, 90 and 120 Hz end at the same place]

const T := preload("res://tests/support/t.gd")
const GreatPath := preload("res://src/world/great_path.gd")
const GreatBall := preload("res://src/world/great_ball.gd")

# The heavy ball on its round (world/great_path.gd, world/great_ball.gd): the clock alone says where it is, at every tick
# rate, a lap closes, its speed is the table's, and its flat side dips it by a metre.

const ROUND := [[0, 40, 0, 5], [200, 10, 0, 40], [200, 0, 200, 40], [0, 20, 200, 20], [0, 40, 0, 5]]


func _initialize() -> void:
	var t := T.new("great_ball_test")
	var path := GreatPath.new()
	path.setup(ROUND)
	var ends: Array[Vector3] = []
	for rate: int in [60, 90, 120]:
		var clock := 0.0
		for i in 7 * rate:
			clock += 1.0 / rate
		if T.plant_active("--plant-clock-drift"):
			clock += 0.01 * rate / 60.0
		ends.append(path.where(clock).at)
	t.check("60, 90 and 120 Hz end at the same place", ends[0].distance_to(ends[1]) < 0.01 and ends[1].distance_to(ends[2]) < 0.01, str(ends))
	var lap := path.lap_s()
	t.check("a lap closes", path.where(lap + 1.0).at.distance_to(path.where(1.0).at) < 0.01)
	t.check("metres count on over the laps", absf(path.where(lap + 1.0).gone - path.where(1.0).gone - path.lap_m()) < 0.01)
	t.check("it passes each point at the table's speed", absf(path.where(path.times[1]).speed - 40.0) < 0.01 and absf(path.where(0.0).speed - 5.0) < 0.01)
	var worst := 0.0
	for i in range(1, 900):
		var a := path.where(lap * (i - 1) / 900.0)
		var b := path.where(lap * i / 900.0)
		worst = maxf(worst, absf((b.gone - a.gone) / (lap / 900.0) - (a.speed + b.speed) * 0.5))
	t.check("it goes as fast as it says", worst < 0.5, str(worst))
	t.check("wait_for says when it is there", path.where(3.0 + path.wait_for(Vector3(200, 0, 200), 3.0)).at.distance_to(Vector3(200, 0, 200)) < 0.05)
	var edge := acos(1.0 - GreatBall.FLAT_M / GreatBall.RADIUS)
	t.check("the flat side's width fits its depth", absf(edge - GreatBall.FLAT_HALF) < 0.0001)
	t.check("the flat side dips it by a metre", absf(GreatBall.height(0.0) - (GreatBall.RADIUS - GreatBall.FLAT_M)) < 0.001 and GreatBall.height(1.0) == GreatBall.RADIUS)
	quit(t.verdict())
