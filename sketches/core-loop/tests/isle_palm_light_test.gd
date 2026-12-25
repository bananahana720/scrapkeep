# smoke: fixed-fps=90 timeout=600s
extends "res://tests/island_ram_test.gd"

# "Hit here" on the Islands' Warden: a cream gap low in the middle of his palm, and the mark over it. It is lit from the cut
# until the blow, also while he swings round for another try, and it is the only light that says so. A ball that rolls
# straight at him strikes within a metre of it, one from 3 m beside strikes the hand that carries it. Real balls, 60, 90 and
# 120 Hz.
# PLANT --plant-low -> [a straight ball strikes within a metre of the light]
# PLANT --plant-late -> [it is lit from the cut until the blow]
# PLANT --plant-stays -> [it is out from the blow on]
# PLANT --plant-two -> [no other light says so]
const BossSpot := preload("res://src/ui/boss_spot.gd")

var _lit_wrong := 0
var _two := 0


func _run() -> void:
	t.suite = "isle_palm_light_test"
	physics_interpolation = false
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		_hz = hz
		for speed: float in [14.0, 28.0]:
			for beside: float in [-3.0, 0.0, 3.0]:
				await _ram(speed, beside)
		await _missed()
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _light() -> Vector3:
	return _hand.global_position + Vector3.DOWN * 8.0 if T.plant_active("--plant-low") else BossSpot.spot_of(_hand)


# One tick, and whether the light is right in it: he has lost a rope he has not paid for, and does not fly off.
func _tick() -> void:
	await physics_frame
	var lit: bool = _driver.view().palm_lit()
	if T.plant_active("--plant-late"):
		lit = _hand.staggered()
	var may: bool = _driver.gone.count(true) > _driver.hits
	_lit_wrong += int(may and not (lit and _hand.shows_open()))
	var others: Array = _driver.view().eye.get_children().filter(func(rim: MeshInstance3D) -> bool:
		return rim.visible and rim.material_override.get_shader_parameter("inner_light") > 0.0)
	_two += int(may and (not others.is_empty() or _hand.find_child("CoreDischarge", true, false).visible or T.plant_active("--plant-two")))


func _ram(speed: float, beside: float) -> void:
	var what := "%d Hz, %d m/s, %+d m beside" % [_hz, speed, beside]
	_lit_wrong = 0
	_two = 0
	_build(true)
	await physics_frame
	t.check("%s: it is dark before a rope is cut" % what, not _driver.view().palm_lit() and not _hand.shows_open())
	await _start(0, speed, beside)
	var light := Vector3.INF
	var struck := Vector3.INF
	var middle := Vector3.INF
	var faces := 0.0
	for i in int(2.2 * _hz):
		light = _light()
		struck = _hand.nearest_point(_player.shown_position())
		middle = _hand.global_position
		faces = _driver.view().get_node("PalmLight").global_basis.z.dot(-_driver.meets().way)
		await _tick()
		if _driver.hits > 0:
			break
	t.eq("%s: he is hit once" % what, _driver.hits, 1)
	var apart := light.distance_to(struck)
	if beside == 0.0:
		t.check("%s: a straight ball strikes within a metre of the light" % what, apart <= 1.0, "%.2f m" % apart)
	else:
		t.check("%s: a ball from beside strikes the hand that carries the light" % what, apart <= 4.0 and struck.distance_to(middle) < 5.0, "%.2f m" % apart)
	t.check("%s: it looks at the ball that comes" % what, faces > 0.95, "%.3f" % faces)
	t.eq("%s: it is lit from the cut until the blow" % what, _lit_wrong, 0)
	t.eq("%s: no other light says so" % what, _two, 0)
	var after := 0
	for i in _hz:
		await physics_frame
		after += int(_driver.view().palm_lit() or _hand.shows_open() or T.plant_active("--plant-stays"))
	t.eq("%s: it is out from the blow on" % what, after, 0)
	_world.free()


# He is passed by, swings through and comes down again.
func _missed() -> void:
	_lit_wrong = 0
	_two = 0
	_build(true)
	_player.reset_to(Vector3(0, GROUND + 1.0, 450), Vector3.BACK * 28.0)
	await physics_frame
	_driver.gone[0] = true
	await physics_frame
	for i in _hz / 2:
		await _tick()
	t.eq("%d Hz: it is lit from the cut until the blow, also while he comes down" % _hz, [_lit_wrong, _driver.hits], [0, 0])
	await _start(0, 28.0, 9.5)
	for i in 3 * _hz:
		await _tick()
	t.eq("%d Hz: missed, he can still be hit" % _hz, _driver.hits, 0)
	t.eq("%d Hz: missed, it stays lit" % _hz, [_lit_wrong, _two], [0, 0])
	_world.free()
