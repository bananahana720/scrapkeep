# After a win a gift's card waits for the fall (ScreenBusy.WIN_S) and for the names at the arches
# (ScreenBusy.CHOICE_REST_S). The two waits run side by side: the longer one decides, never their sum, so no dead
# pause stands behind a win. The screen queue by itself, stepped as a 60, 90 and 120 Hz game steps it.
# smoke: fixed-fps=60
# PLANT --plant-one-after-the-other -> [the longer wait decides]
extends SceneTree

const BallCarry := preload("res://src/core/ball_carry.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const T := preload("res://tests/support/t.gd")

# When the names come up and go again, in seconds after the blow.
const CHOICES := [Vector2(-1.0, -1.0), Vector2(0.5, 2.0), Vector2(0.0, 3.5), Vector2(1.0, 9.0), Vector2(6.0, 8.0)]
const AT_MOST_S := 30.0


class Arches:
	var up := false

	func card_up() -> bool:
		return up


class Built:
	var gates := Arches.new()


func _initialize() -> void:
	var t := T.new("win_and_choice_wait_test")
	if t.refused:
		return
	for hz: int in [60, 90, 120]:
		for names: Vector2 in CHOICES:
			var came := _comes_after(hz, names)
			var due := ScreenBusy.WIN_S
			# Names that come up only after the card was due have nothing to hold back.
			if names.y > 0.0 and names.x <= due:
				due = maxf(due, names.y + ScreenBusy.CHOICE_REST_S)
			t.check("the longer wait decides: %d Hz, names up from %.1f to %.1f s" % [hz, names.x, names.y],
				absf(came - due) <= 3.0 / hz, "due %.2f s, came %.2f s" % [due, came])
	quit(t.verdict())


func _comes_after(hz: int, names: Vector2) -> float:
	var events := GameEvents.new()
	var built := Built.new()
	var busy = ScreenBusy.new()
	root.add_child(events)
	root.add_child(busy)
	busy.setup({"flow": null, "events": events, "carry": BallCarry.new(), "build": built})
	busy.set_process(false)
	events.beacon_unsealed.emit(1)
	var came := -1.0
	for i in roundi(AT_MOST_S * hz):
		var at := float(i) / hz
		var was: bool = built.gates.up
		built.gates.up = at >= names.x and at < names.y
		if was and not built.gates.up and T.plant_active("--plant-one-after-the-other"):
			events.beacon_unsealed.emit(1)
		busy.step(1.0 / hz)
		if busy.may_show_gift("find:a"):
			came = at
			break
	busy.free()
	events.free()
	return came
