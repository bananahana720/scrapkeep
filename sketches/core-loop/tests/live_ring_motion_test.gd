extends SceneTree

# PF-16 (w42 first-timer film, pictures 099-104): Brindle's live slag ring read as floor paint,
# because a live ring's fill read no time and so never moved. The hazard's descriptor now carries
# the live age, and the ground light then holds the ring full with its bars creeping (share 2.0,
# assets/shaders/ground_paint.gdshaderinc). Only the bars move: warning seconds, live seconds and
# the ring's contains() are the committed numbers.

const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")

const DT := 1.0 / 60.0

var _t := T.new("live_ring_motion_test")


func _initialize() -> void:
	_run.call_deferred()


func _ring() -> Node:
	var h := Hazard.new()
	h.commit_annulus("slag", Threat.Type.INSTANT, Vector3.ZERO, Vector2(16.0, 21.0), 1.8, 2.5, 6.0)
	root.add_child(h)
	return h


# The light's share filled, fill kind, front half width and strength.
func _fill(h: Node) -> Vector4:
	return h.light().get_instance_shader_parameter("fill")


func _step_to(h: Node, age: float) -> void:
	var guard := 0
	while h.age < age and guard < 2000:
		h.step(DT)
		guard += 1


func _run() -> void:
	for look in ["clear", "classic"]:
		Threat.set_look("haze" if look == "clear" else look)
		var h := _ring()
		_step_to(h, 1.0)
		var early := _fill(h)
		_step_to(h, 2.0)
		_t.check("%s: during the warning the fill only grows, and nothing creeps" % look,
			early.x < _fill(h).x and _fill(h).x <= 1.0 and not h.descriptor().has("live_age"), "%s then %s" % [early, _fill(h)])
		_step_to(h, 2.5 + 0.0 + DT)
		_t.check("%s: live now" % look, h.state == Hazard.LIVE and h.descriptor().has("live_age"))
		_step_to(h, 2.5 + 0.2)
		var a_live := _fill(h)
		_step_to(h, 2.5 + 0.7)
		var b_live := _fill(h)
		_t.check("%s: the live ring stays full with creeping bars" % look,
			a_live.x == 2.0 and b_live.x == 2.0 and int(a_live.y) == GroundLight.AREA, "%s then %s" % [a_live, b_live])
		_t.near("%s: and its strength does not pulse" % look, a_live.w, b_live.w)
		# The committed numbers.
		_t.near("%s: warn_seconds" % look, h.warn_seconds, 2.5)
		_t.near("%s: live_seconds" % look, h.live_seconds, 6.0)
		_t.check("%s: contains() in the band" % look, h.contains(Vector3(18.0, 0.0, 0.0)))
		_t.check("%s: contains() inside the hole" % look, not h.contains(Vector3(10.0, 0.0, 0.0)))
		_t.check("%s: contains() beyond the rim" % look, not h.contains(Vector3(23.0, 0.0, 0.0)))
		h.free()
	Threat.set_look("haze")
	quit(_t.verdict())
