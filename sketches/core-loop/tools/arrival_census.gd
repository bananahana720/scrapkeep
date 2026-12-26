extends RefCounted

const Chaser := preload("res://src/combat/chaser.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
# A call from behind announces a machine as well as a look at it does, when it comes this long before the first warning.
# Measured on open ground with five kinds, 12 to 24 m behind the ball: the warning came 1.0 s or more after the call and
# the first blow 2.5 s or more after it. A ball that turned to the call half a second later and rolled was never hit by
# that blow, 88 of 88. One that stayed where it was always was. The rest up to 1.0 s is the tick the sample may miss.
const HEARD_LEAD_S := 0.95

var _active := {}
var _rows := {}


func spawned(body: Node3D, kind: String, stage := 1) -> void:
	if kind in ["warden", "vault"]:
		return
	var row := {"kind": kind, "stage": stage, "ref": weakref(body), "died": false, "seen": false, "pop_in": false, "called_in": false, "warned": false, "unheard": false,
		"seen_before_warning_s": 0.0, "heard_before_warning_s": 0.0, "waited_s": 0.0, "heard": false}
	var id := body.get_instance_id()
	# The game uses the body of a dead machine again for a new one. What the first one did still counts.
	if _rows.has(id):
		_rows["%d before %d" % [id, _rows.size()]] = _rows[id]
	_rows[id] = row
	_active[id] = {"ref": row.ref, "row": row, "was_visible": false, "points": _points(body)}
	if body.has_signal("died"):
		body.connect("died", func(_at: Vector3, _scrap: int): row.died = true, CONNECT_ONE_SHOT)
	if body.has_signal("attack_phase"):
		body.connect("attack_phase", _phase.bind(row))
	if body.has_signal("special_tell"):
		# A Foreman's horn gathers its crew and strikes nobody. Its whistle comes before a blast.
		var whistles: int = body.get("overtime_whistles") if kind == "foreman" else 0
		body.connect("special_tell", func(moment: String):
			if moment == "tell" and (kind != "foreman" or body.get("overtime_whistles") > whistles):
				_warns(row))


func _phase(fact: Dictionary, row: Dictionary) -> void:
	if fact.get("phase") == "windup":
		_warns(row)


func _warns(row: Dictionary) -> void:
	if not row.warned:
		row.unheard = not row.seen and not _called_in_time(row)
	row.warned = true


func _points(body: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	if body is CollisionObject3D:
		for owner in body.get_shape_owners():
			var transform: Transform3D = body.shape_owner_get_transform(owner)
			for index in body.shape_owner_get_shape_count(owner):
				var mesh: Mesh = body.shape_owner_get_shape(owner, index).get_debug_mesh()
				if mesh == null:
					continue
				var box := mesh.get_aabb()
				var centre := box.get_center()
				points.append(transform * centre)
				for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
					var offset: Vector3 = axis * box.size * 0.5
					points.append(transform * (centre - offset))
					points.append(transform * (centre + offset))
	if points.is_empty():
		points.append(Vector3.ZERO)
	return points


func _visible(cam: Camera3D, body: Node3D, points: PackedVector3Array) -> bool:
	if not body.is_visible_in_tree():
		return false
	for local in points:
		var point := body.to_global(local)
		if cam.is_position_in_frustum(point):
			var ray := PhysicsRayQueryParameters3D.create(cam.global_position, point, 1)
			ray.hit_from_inside = true
			if cam.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				return true
	return false


# A machine that is near the ball, not in view and not yet let in waits: the player neither sees nor hears it.
func sample(cam: Camera3D, delta: float, ball := Vector3.INF) -> void:
	for id in _active.keys():
		var track: Dictionary = _active[id]
		var body: Node3D = track.ref.get_ref()
		if body == null or not body.is_inside_tree() or body.is_queued_for_deletion() or (body.has_method("is_dead") and body.is_dead()):
			_active.erase(id)
			continue
		var row: Dictionary = track.row
		if row.seen and row.warned:
			_active.erase(id)
			continue
		if track.was_visible and not row.warned:
			row.seen_before_warning_s += delta
		if row.heard and not row.warned:
			row.heard_before_warning_s += delta
		if row.kind == "swarm_remnant" and not WindupRows.state_facts(body).is_empty():
			_warns(row)
		var visible := _visible(cam, body, track.points)
		track.was_visible = visible
		row.heard = row.heard or bool(body.get_meta("arrival_heard", false))
		if not visible and not row.heard and body.get_meta("arrival_state", "live") == "entering" and ball.distance_to(body.global_position) <= Enemy.CALL_NEAR_M:
			row.waited_s += delta
		if visible and not row.seen:
			row.seen = true
			# Ready to strike at first sight: it popped in, unless its call came first.
			var ready: bool = body.get_meta("arrival_state", "live") == "live"
			row.pop_in = ready and not row.heard
			row.called_in = ready and row.heard


func reading(ids = null) -> Dictionary:
	var out := {"crews": 0, "seen": 0, "pop_ins": 0, "called_in": 0, "unheard": 0, "warnings": 0,
		"early_warnings": 0, "short_unwarned": 0, "seen_before_warning_s": null, "heard": 0, "longest_wait_s": 0.0}
	for id in (_rows.keys() if ids == null else ids):
		if not _rows.has(id):
			continue
		var row: Dictionary = _rows[id]
		out.crews += 1
		out.seen += int(row.seen)
		out.pop_ins += int(row.pop_in)
		out.called_in += int(row.called_in)
		out.unheard += int(row.unheard)
		out.heard += int(row.heard)
		out.longest_wait_s = maxf(out.longest_wait_s, row.waited_s)
		var lead := float(row.seen_before_warning_s)
		if not row.warned and not _enough_lead(lead):
			out.short_unwarned += 1
		if row.warned:
			out.warnings += 1
			if not _enough_lead(lead) and not _called_in_time(row):
				out.early_warnings += 1
			if out.seen_before_warning_s == null or lead < out.seen_before_warning_s:
				out.seen_before_warning_s = lead
	out["crew_coverage_complete"] = out.crews > 0 and out.seen == out.crews and out.short_unwarned == 0
	return out


static func _enough_lead(seconds: float) -> bool:
	return seconds + 0.000001 >= Chaser.WINDUP


static func _called_in_time(row: Dictionary) -> bool:
	return row.heard and row.heard_before_warning_s >= HEARD_LEAD_S


func _observation(row: Dictionary) -> String:
	if not row.seen:
		return "unseen"
	if row.warned:
		return "warned" if _enough_lead(row.seen_before_warning_s) or _called_in_time(row) else "early_warning"
	return "lead_observed" if _enough_lead(row.seen_before_warning_s) else "short_unwarned"


func ordinary_reading(ending: String) -> Dictionary:
	var out := reading()
	var members := []
	for row: Dictionary in _rows.values():
		var body: Node3D = row.ref.get_ref()
		var fate := "present_at_end"
		if row.died:
			fate = "died"
		elif body == null or not body.is_inside_tree() or body.is_queued_for_deletion():
			fate = "removed"
		members.append({"spawn": members.size() + 1, "stage": row.stage, "kind": row.kind,
			"fate": fate, "observation": _observation(row), "warned": row.warned,
			"seen_before_warning_s": row.seen_before_warning_s, "heard_before_warning_s": row.heard_before_warning_s, "pop_in": row.pop_in, "unheard": row.unheard, "heard": row.heard, "waited_s": row.waited_s})
	out["members"] = members
	out["ending"] = ending
	return out
