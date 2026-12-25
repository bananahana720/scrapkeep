# PLANT --plant-free-lens -> [the lens never hangs outside of the wall below its lip]
extends SceneTree

const Lens := preload("res://src/boss/waking_lens.gd")
const T := preload("res://tests/support/t.gd")

# The lens behind a ball on the bank of the Waking's hall, asked for every bearing and pitch a player
# can hold: it stands in the bowl or looks in over the lip, never close under the ball's own height, and
# over the level deck it is left where the camera put it.
#
# Evidence limit: the rule alone, on a bowl of the hall's measure. The picture is for the film.

const R := 36.0
const IN := 30.0
# The hall's own lip, lower and higher.
const LIPS := [6.0, 7.0]

var t := T.new("waking_lens_test")
var lip := 0.0


func _initialize() -> void:
	for high: float in LIPS:
		lip = high
		_hall()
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


func _settled(lens, eye: Vector3, ball: Vector3) -> Vector3:
	var want: Vector2 = lens.settle(eye, ball)
	return ball.lerp(eye, want.x) + Vector3.UP * want.y


func _bowl(at: Vector3) -> float:
	var s := clampf((Vector2(at.x, at.z).length() - IN) / (R - IN), 0.0, 1.0)
	return lip * (1.0 - sqrt(1.0 - s * s))
