extends SceneTree

const MindRoom := preload("res://src/boss/mind_room.gd")
const MindClockHand := preload("res://src/boss/mind_clock_hand.gd")
const T := preload("res://tests/support/t.gd")

# The Mind's room never covers the ball. A cabinet's cards, burst by a ball at three speeds from eight sides, stay out of
# the line from the camera to the ball for as long as they live, and end by themselves. The cards, the arrows on the
# kick ramps and the whole of the clock's hand thin out before they reach the lens.
#
# Evidence limit: the camera is a point behind and above the ball, which rolls straight on. Nothing is drawn.

const TICK := 1.0 / 90.0
const EYE_BACK := 9.0
const EYE_UP := 3.5
const COVER := 0.8

var _t := T.new("mind_clear_view_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	for speed in [8.0, 14.0, 24.0]:
		var covered := 0
		var burst := 0
		var left := 0
		for side in 8:
			var room := MindRoom.new()
			root.add_child(room)
			room.build()
			var before := room.get_child_count()
			var ahead := Vector3.FORWARD.rotated(Vector3.UP, TAU * side / 8.0)
			var ball: Vector3 = room.cabinets_at()[0] - ahead * (MindRoom.CABINET_REACH - 0.1) + Vector3.UP * 0.6
			burst += room.burst_near(ball, ahead * speed)
			await process_frame
			var cards := room.get_children().slice(before - 1)
			for i in 270:
				ball += ahead * speed * TICK
				room.step(TICK, ball, null)
				var eye := ball - ahead * EYE_BACK + Vector3.UP * EYE_UP
				for card in cards:
					if is_instance_valid(card) and not card.is_queued_for_deletion():
						var near := Geometry3D.get_closest_point_to_segment(card.global_position, eye, ball)
						covered += int(near.distance_to(card.global_position) < COVER)
			left += cards.filter(func(card): return is_instance_valid(card) and not card.is_queued_for_deletion()).size()
			if side == 0:
				_t.check("the cards thin out near the lens (%d m/s)" % speed, cards.size() > 0 and cards.all(_thins_out))
			room.free()
		_t.eq("eight cabinets burst at %d m/s" % speed, burst, 8)
		_t.eq("no card between the camera and the ball at %d m/s" % speed, covered, 0)
		_t.eq("the cards are gone at %d m/s" % speed, left, 0)
	var room := MindRoom.new()
	root.add_child(room)
	room.build()
	var ramps := room.get_children().filter(func(node): return node.name.begins_with("Kicker"))
	_t.eq("four ramps", ramps.size(), MindRoom.KICKERS)
	_t.check("the arrows thin out near the lens", ramps.all(func(ramp): return _thins_out(ramp.get_child(1))))
	room.free()
	var hand := MindClockHand.new()
	var views := hand.find_children("*", "MeshInstance3D", true, false)
	_t.check("the clock's hand and its arrows thin out near the lens", views.size() >= 2 and views.all(_thins_out), "%d parts" % views.size())
	hand.free()
	quit(_t.verdict())


static func _thins_out(view) -> bool:
	var look: BaseMaterial3D = view.material_override
	return look.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED and look.distance_fade_max_distance >= EYE_BACK
