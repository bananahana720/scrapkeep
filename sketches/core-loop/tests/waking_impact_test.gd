extends SceneTree

const Attacks := preload("res://src/boss/waking_attacks.gd")
const Burrow := preload("res://src/boss/waking_burrow.gd")
const Mantle := preload("res://src/boss/waking_mantle.gd")
const Rupture := preload("res://src/boss/attack_rupture.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("waking_impact_test")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for hz in [60, 90, 120]:
		_stroke(hz)
	quit(_t.verdict())


func _stroke(hz: int) -> void:
	var floor_body := Node3D.new()
	root.add_child(floor_body)
	var mantle := Mantle.new(5.0)
	floor_body.add_child(mantle)
	var chips: MultiMesh = mantle.get_node("Spall").multimesh
	var stroke := Rupture.Motion.new()
	stroke.family = "burrow"
	stroke.target = Vector3.BACK * 25.0
	var lane = Attacks.build(Attacks.burrow(7, stroke.target, Vector3.ZERO, 1, 36.0)[0])
	floor_body.add_child(lane)
	var seam := Burrow.new()
	seam.attach(lane, floor_body)
	var dt := 1.0 / hz
	var peak := -INF
	var previous := INF
	var jump := 0.0
	var planted := INF
	var recovered := false
	var burst := false
	var cooled := false
	var primed := false
	var heave := 0.0
	var contact := INF
	var rebound := 0.0
	var front := -1.0
	var traveling := true
	for tick in 4 * hz:
		lane.step(dt)
		stroke.wind = 0.0 if lane.is_live() or lane.is_done() else lane.warn_fraction()
		stroke.recoil = 1.0 - smoothstep(0.0, 0.75, lane.live_fraction()) if lane.is_live() else 0.0
		if T.plant_active("--plant-snap") and stroke.wind > 0.78:
			stroke.wind = 0.78
		mantle.pose(dt, 1, stroke, false, stroke.target)
		if T.plant_active("--plant-still"):
			mantle.position.y = 0.0
		var height := mantle.leading_tip().y
		if stroke.wind > 0.6:
			heave = maxf(heave, mantle.position.y)
		if is_finite(previous):
			jump = maxf(jump, absf(height - previous))
		previous = height
		peak = maxf(peak, height)
		if not seam.is_queued_for_deletion():
			seam.advance(dt)
		var beat: Vector4 = seam.material_override.get_shader_parameter("beat")
		if lane.is_live():
			if T.plant_active("--plant-static-front"):
				beat.x = 1.0
			traveling = traveling and beat.x > front and is_equal_approx(beat.x, lane.live_fraction())
			front = beat.x
			if lane.live_fraction() > 0.3:
				rebound = maxf(rebound, mantle.position.y)
		if lane.is_live() and lane.live_fraction() < 0.15:
			contact = minf(contact, mantle.position.y)
			planted = minf(planted, height)
			if T.plant_active("--plant-no-spall"):
				chips.visible_instance_count = 0
			burst = burst or chips.visible_instance_count > 0
		if stroke.wind > 0.5 and beat.y < 0.0:
			primed = is_equal_approx(beat.x, lane.warn_fraction())
		if lane.is_done() and lane.age > lane.warn_seconds + lane.live_seconds + 0.6:
			recovered = height > 4.0 and chips.visible_instance_count == 0
			if T.plant_active("--plant-cold"):
				seam.queue_free()
			cooled = cooled or (not seam.is_queued_for_deletion() and beat.y > lane.live_seconds)
	_t.check("%d Hz carriage lifts, slams and rebounds" % hz, heave > 3.0 and contact < 0.05 and rebound > 1.0 and is_zero_approx(mantle.position.y))
	_t.check("%d Hz discharge traverses the live lane" % hz, traveling and front > 0.95)
	_t.check("%d Hz committed descent reaches deck without snapping" % hz, peak > 5.0 and absf(planted) < 0.15 and jump < 1.0, str([peak, planted, jump]))
	_t.check("%d Hz cutters shed fragments then lift clear" % hz, burst and recovered)
	_t.check("%d Hz rails charge with the hazard then cool and retire" % hz, primed and cooled and seam.is_queued_for_deletion())
	floor_body.free()
