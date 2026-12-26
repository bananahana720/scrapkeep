extends SceneTree

# warning_rects says where the hostile marks are on screen, so that words and the player's own
# effects stand clear of them: one rect per mark, projected from the mark's cached box, and a
# mark that crosses the camera's near plane reaches the screen edge nearest the camera. No clock
# is read.
const T := preload("res://tests/support/t.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")

var t := T.new("warning_rects_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await _rects()
	await _near_plane()
	await _frames(2)
	quit(t.verdict())


# The screen rect of a box's corners, leaving out those behind the lens.
static func _in_front(box: AABB, cam: Camera3D) -> Rect2:
	var low := Vector2(INF, INF)
	var high := -low
	for c in 8:
		var corner := box.position + box.size * Vector3(c & 1, (c >> 1) & 1, (c >> 2) & 1)
		if not cam.is_position_behind(corner):
			low = low.min(cam.unproject_position(corner))
			high = high.max(cam.unproject_position(corner))
	return Rect2(low, high - low)


class FlatGround:
	extends RefCounted

	func height(_x: float, _z: float) -> float:
		return 0.0


# warning_rects on a scene of real hostile marks: committed Telegraph rings and boss Hazard
# annuli on a ground grid in front of a camera. One rect per mark, and it holds what the
# walk over the mark's lit ground finds.
func _rects() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0.0, 30.0, 30.0)
	cam.look_at(Vector3.ZERO)
	var ground := FlatGround.new()
	var margin := 0.0
	for count in [4, 16]:
		var marks: Array = []
		for k in count:
			var at := Vector3((k % 4 - 1.5) * 9.0, 0.0, (k / 4 - 1.5) * 7.0)
			if k % 2 == 0:
				marks.append(Telegraph.ring(world, ground, Threat.Type.INSTANT, at, 2.0))
			else:
				var hazard := Hazard.new()
				hazard.commit_annulus("bench_%d" % k, Threat.Type.INSTANT, at, Vector2(0.0, 2.0), 3.5, 2.0, 1.0)
				world.add_child(hazard)
				marks.append(hazard)
		await _frames(2)
		var tree := root.get_tree()
		var now := PlayerFx.warning_rects(tree, cam, margin)
		var walked := PlayerFx.warning_rects(tree, cam, margin, false)
		var contained := now.size() >= walked.size() and walked.size() > 0
		for r in walked:
			contained = contained and now.any(func(n: Rect2) -> bool: return n.grow(0.01).encloses(r))
		t.check("rects %d: a rect for every mark" % count, tree.get_nodes_in_group(Threat.GROUP).size() == count and now.size() == count, "%d marks, %d rects" % [tree.get_nodes_in_group(Threat.GROUP).size(), now.size()])
		t.check("rects %d: every lit ground lies inside a rect" % count, contained)
		# The box path is the one taken for both classes (lighting L7, #297): every mark answers
		# with a box, and its rect is the box's projection, not the mesh walk's.
		var boxed := true
		var projected := true
		for k in marks.size():
			var box: AABB = marks[k].screen_bound_box()
			boxed = boxed and box.size != Vector3.ZERO
			projected = projected and now.size() == marks.size() and now[k].is_equal_approx(_in_front(box, cam).grow(margin))
		t.check("rects %d: every telegraph and hazard answers with a box" % count, boxed)
		t.check("rects %d: warning_rects projects that box" % count, projected)
		var differs := false
		for k in mini(walked.size(), now.size()):
			differs = differs or not walked[k].is_equal_approx(now[k])
		t.check("rects %d: the forced mesh walk is a different, tighter path" % count, walked.size() == now.size() and differs)
		for mark in marks:
			mark.free()
		await _frames(1)
	world.free()


# A warning that crosses the camera's near plane reaches the screen edge nearest the camera,
# the bottom; projecting only the corners in front of the
# lens left that part out. The camera sits where the chase camera puts it: the arm is 8 m
# (chase_camera.gd:80, spring_length) at the default pitch (chase_camera.gd:36, -0.30 rad),
# fov 65 (chase_camera.gd:92), over a ball resting on flat ground at the origin.
func _near_plane() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var rig := ChaseCamera.new()
	var pitch: float = rig.pitch
	rig.free()
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.fov = 65.0
	cam.far = 700.0
	cam.current = true
	cam.basis = Basis(Vector3.RIGHT, pitch)
	cam.position = Basis(Vector3.RIGHT, pitch) * Vector3(0.0, 0.0, 8.0)
	await _frames(2)
	var vp: Vector2 = cam.get_viewport().get_visible_rect().size
	var forward := -cam.global_transform.basis.z
	var tree := root.get_tree()
	var ground := FlatGround.new()
	# A big ring on the camera's foot (the ball): the camera sits above its edge, so its box
	# crosses the near plane.
	var big := Telegraph.ring(world, ground, Threat.Type.INSTANT, Vector3.ZERO, 20.0)
	await _frames(2)
	var rects := PlayerFx.warning_rects(tree, cam, 0.0)
	# A point of the ring's own box, at its mid height, on the plane just past the near plane
	# and on the view's centre line: it is on the ring's footprint and on screen only by way
	# of the near-plane clip.
	var ring_box: AABB = big.screen_bound_box()
	var mid_y := ring_box.get_center().y
	var depth := cam.near + PlayerFx.NEAR_EPSILON
	var foot_z := cam.position.z + (depth - (mid_y - cam.position.y) * forward.y) / forward.z
	var just_in_front := Vector3(0.0, mid_y, foot_z)
	t.check("near plane: the probe point is inside the ring's box", ring_box.has_point(just_in_front), str(just_in_front))
	var behind := (just_in_front - cam.position).dot(forward)
	t.check("near plane: the probe point sits just past the near plane", absf(behind - depth) < 0.001, "%.4f m" % behind)
	t.check("near plane: the camera is above the ring and part of its box is behind it", cam.is_position_behind(Vector3(0.0, 0.0, 20.0)) and not cam.is_position_behind(Vector3(0.0, 0.0, -20.0)))
	var probe := cam.unproject_position(just_in_front)
	t.check("near plane: one rect for the ring", rects.size() == 1, str(rects.size()))
	if rects.size() == 1:
		t.check("near plane: the rect reaches the bottom of the viewport", rects[0].end.y >= vp.y - 1.0, "%s in %s" % [rects[0], vp])
		t.check("near plane: and covers the point just past the near plane", rects[0].has_point(probe), "%s in %s" % [probe, rects[0]])
	# The control: the old projection, which skipped corners behind, misses both.
	var skipped := _in_front(ring_box, cam)
	t.check("near plane control: the skip-only projection stops short of the bottom", skipped.end.y < vp.y - 1.0 and not skipped.has_point(probe), str(skipped))
	big.free()
	await _frames(1)

	# A merge case: one warning of two small flat marks, each fully in front of the lens, whose
	# merged box (the high one over the low one) has a corner behind it. The rect must still
	# cover each mark's own projection.
	var warning := Node3D.new()
	warning.add_to_group(Threat.GROUP)
	world.add_child(warning)
	var own: Array[Rect2] = []
	for at in [Vector3(0.0, 0.0, 7.0), Vector3(0.0, 8.0, 4.0)]:
		var plane := MeshInstance3D.new()
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(2.0, 2.0)
		plane.mesh = mesh
		plane.position = at
		warning.add_child(plane)
		var span := [Vector2(INF, INF), Vector2(-INF, -INF)]
		var behind_any := false
		for c in 8:
			var corner: Vector3 = plane.global_transform * (plane.get_aabb().position + plane.get_aabb().size * Vector3(c & 1, (c >> 1) & 1, (c >> 2) & 1))
			behind_any = behind_any or (corner - cam.position).dot(forward) <= cam.near
			span[0] = span[0].min(cam.unproject_position(corner))
			span[1] = span[1].max(cam.unproject_position(corner))
		t.check("merge: the mark at %s is fully in front" % at, not behind_any)
		own.append(Rect2(span[0], span[1] - span[0]))
	await _frames(1)
	var box := AABB()
	for plane: MeshInstance3D in warning.get_children():
		var own_box: AABB = plane.global_transform * plane.get_aabb()
		box = own_box if box.size == Vector3.ZERO else box.merge(own_box)
	var merged_behind := false
	for c in 8:
		merged_behind = merged_behind or ((box.position + box.size * Vector3(c & 1, (c >> 1) & 1, (c >> 2) & 1)) - cam.position).dot(forward) <= cam.near
	t.check("merge: the merged box has a corner behind the lens", merged_behind)
	var merged_rects := PlayerFx.warning_rects(tree, cam, 0.0)
	t.check("merge: one rect for the warning", merged_rects.size() == 1, str(merged_rects.size()))
	if merged_rects.size() == 1:
		t.check("merge: the rect covers both marks' own projections", merged_rects[0].grow(0.01).encloses(own[0]) and merged_rects[0].grow(0.01).encloses(own[1]), "%s vs %s" % [merged_rects[0], own])
	warning.free()
	world.free()
