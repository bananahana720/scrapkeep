# PLANT --plant-free-lens -> [the lens never hangs outside of the wall below its lip]
# PLANT --plant-instant -> [the lens slides from picture to picture]
extends SceneTree

const Lens := preload("res://src/boss/waking_lens.gd")
const Waking := preload("res://src/boss/waking.gd")
const T := preload("res://tests/support/t.gd")

# The lens behind a ball on the bank of the Waking's hall, asked for every bearing and pitch a player
# can hold: it stands in the bowl or looks in over the lip, never close under the ball's own height, and
# over the level deck it is left where the camera put it. Behind a ball that rolls about the hall while the
# player turns the view it slides: no picture shows the hall from a place far from the last one's.
#
# Evidence limit: the rule alone, on a bowl of the hall's measure. The picture is for the film.

const R := 36.0
const IN := 30.0
# The hall's own lip, lower and higher.
const LIPS := [6.0, 7.0]
const ROLLS_TO := 33.0
const RIDES := 200
const RIDE_S := 2.0
# The farthest two pictures of a sixtieth of a second may lie apart, beside what the turn of the view does.
const STEP_M := 0.8

var t := T.new("waking_lens_test")
var lip := 0.0
# The rim as it is built, for the rides. Empty: the plain bowl.
var rim := PackedVector2Array()


func _initialize() -> void:
	for high: float in LIPS:
		lip = high
		_hall()
		for hz: int in [60, 90, 120]:
			_rides(hz)
	rim = Waking.bank_profile()
	for hz: int in [60, 90, 120]:
		_rides(hz)
	quit(t.verdict())


func _hall() -> void:
	var lens := Lens.new()
	lens.hold(null, Vector3.ZERO, _bowl)
	var out := 0
	var close := 0
	var steep := 0
	var touched := 0.0
	for r: float in [0.0, 12.0, 20.0, 30.0, 32.0, 34.0, 35.0]:
		var ball := Vector3(r, _bowl(Vector3(r, 0, 0)) + 1.0, 0.0)
		for turn in 24:
			for pitch: float in [0.05, 0.25, 0.5, 0.9]:
				var back := Vector3(cos(pitch), 0, 0).rotated(Vector3.UP, TAU * turn / 24.0) + Vector3.UP * sin(pitch)
				var asked := ball + back * 10.0
				var got := asked if T.plant_active("--plant-free-lens") else _settled(lens, asked, ball)
				var far := Vector2(got.x, got.z).length()
				out += int(got.y < _bowl(got) + 0.9 and far > 28.5)
				close += int(got.distance_to(ball) < 3.3)
				steep += int(Vector2(got.x - ball.x, got.z - ball.z).length() < 0.8 * (got.y - ball.y) and pitch < 0.6)
				if Vector2(asked.x, asked.z).length() < 27.0:
					touched = maxf(touched, got.distance_to(asked))
	t.check("the lens never hangs outside of the wall below its lip", out == 0, "%d of 672" % out)
	t.check("it does not run into the ball", close == 0, "%d of 672" % close)
	t.check("it does not look straight down on the ball", steep <= 20, "%d of 672" % steep)
	t.check("over the level deck it stays where the camera put it", touched < 0.001, "%.3f m" % touched)


func _rides(hz: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var steps := 0
	var most := 0.0
	var low := 0
	for ride in RIDES:
		var lens := Lens.new()
		lens.hold(null, Vector3.ZERO, _bowl, R if rim.is_empty() else Waking.bank_lip().x)
		var at := Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(10.0, ROLLS_TO)
		var rolls := Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(0.0, 22.0)
		var yaw := dice.randf() * TAU
		var turn := dice.randf_range(-3.0, 3.0)
		var pitch := dice.randf_range(0.05, 0.8)
		var arm := dice.randf_range(6.0, 10.5)
		var last := Vector3.INF
		for k in int(hz * RIDE_S):
			at += rolls / hz
			if at.length() > ROLLS_TO:
				rolls = rolls.bounce(at.normalized())
				at = at.limit_length(ROLLS_TO)
			yaw += turn / hz
			var ball := Vector3(at.x, _rolled(at.length()) + 1.0, at.y)
			var looks := Vector3(0.0, -sin(pitch), -cos(pitch)).rotated(Vector3.UP, yaw)
			var eye := ball - looks * arm
			var got: Vector3 = _settled(lens, eye, ball) if T.plant_active("--plant-instant") else lens.slide(eye, ball, looks, 1.0 / hz)
			var off := got - ball
			if last.is_finite():
				var step := off.distance_to(last.rotated(Vector3.UP, turn / hz))
				most = maxf(most, step)
				steps += int(step > STEP_M)
			last = off
			low += int(got.y < _bowl(got) + 0.5)
	t.check("the lens slides from picture to picture", steps == 0, "%d steps over %.1f m at %d pictures a second, the longest %.2f m" % [steps, STEP_M, hz, most])
	t.check("on its way it never goes through the bank", low == 0, "%d pictures" % low)


func _settled(lens, eye: Vector3, ball: Vector3) -> Vector3:
	var want: Vector2 = lens.settle(eye, ball)
	return ball.lerp(eye, want.x) + Vector3.UP * want.y


# What the lens has to keep over: the deck, the bank and what stands over a lip that bends inwards.
func _bowl(at: Vector3) -> float:
	var far := Vector2(at.x, at.z).length()
	if rim.is_empty() or far <= Waking.bank_lip().x:
		return _rolled(far)
	var edge := Waking.bank_lip()
	return lerpf(edge.y, rim[-1].y, minf((far - edge.x) / (rim[-1].x - edge.x), 1.0))


# What the ball rolls on.
func _rolled(far: float) -> float:
	for j in rim.size() - 1:
		if rim[j + 1].x >= far:
			return maxf(0.0, lerpf(rim[j].y, rim[j + 1].y, (far - rim[j].x) / (rim[j + 1].x - rim[j].x)))
	var s := clampf((far - IN) / (R - IN), 0.0, 1.0)
	return lip * (1.0 - sqrt(1.0 - s * s))
