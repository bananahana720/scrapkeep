# smoke: fixed-fps=60 timeout=600s
extends "res://tests/isle_again_test.gd"

# The four posts by the Islands' two starting wheels in the real game: they stand on the ground when the fight is built, and a
# ball breaks one, as it breaks other things of the park. A retry builds them new. When the Warden is beaten the ones that are
# left stay in the park with their sails down, and a ball still breaks them. When the park is loaded again with the Warden
# beaten, from the title or by a game that was closed, none is built and nothing stands in their places.
# What the park can break is what is seen: no post is left in its list whose sign has gone, and none is seen that is not in it.
# PLANT --plant-ghost -> [the park lists the posts that are seen, and no other]
# PLANT --plant-built -> [no post is built]
# PLANT --plant-few -> [four posts stand]
# PLANT --plant-hard -> [a ball breaks a post]
# PLANT --plant-lost -> [the posts that are left stay when he is beaten]

const Moorings := preload("res://src/combat/island_moorings.gd")
const Tuning := preload("res://src/movement/tuning.gd")


func _go() -> void:
	t.suite = "isle_posts_test"
	_case = "posts"
	run = Continued.new(self, "isle_posts")
	await run.start(5)
	game = run.game
	await _fight_stands()
	_stand_whole("at first")
	await _ram("west", "in the fight")
	game.flow.retry_stage()
	await run.built()
	await _fight_stands()
	_stand_whole("after a retry")
	await _ram("east", "after a retry")
	for rope in 3:
		await _cut(rope)
		await _hit()
	await _until(func() -> bool: return not is_instance_valid(game.flow.warden), 8.0)
	await _wait(3.0)
	var left := _signs()
	t.check(_named("the posts that are left stay when he is beaten"), left.size() == 2 and _whole().size() >= 1 and not T.plant_active("--plant-lost"), "%d signs, whole: %s" % [left.size(), _whole()])
	_no_ghost("when he is beaten")
	for board: Node3D in left:
		for sails: Node3D in board.find_children("*Carriage", "Node3D", true, false):
			if not sails.is_visible_in_tree():
				continue
			t.check(_named("their sails are down"), sails.global_position.y < _floor(sails.global_position.x, sails.global_position.z) + 7.0, "%.1f m up" % (sails.global_position.y - _floor(sails.global_position.x, sails.global_position.z)))
	if not _whole().is_empty():
		await _ram("", "when he is beaten")
	# The posts stand near the park's edge. A ball that rolls on over it has its card and leaves for the next park.
	game.player.reset_to(Vector3(-60, _floor(-60, 430) + 1.0, 430))
	await _until(func() -> bool: return _tip_up() < 0.0, 20.0)
	await _until(func() -> bool: return _road() != null, 3.0)
	await _wait(0.8)
	game.flow.show_title()
	await _wait(0.5)
	t.check(_named("Continue takes the run up from the title"), game.flow.resume_run())
	await _none_stand("after the title")
	t.check(_named("Continue takes the run up in a new game"), await run.again())
	game = run.game
	await run.built()
	await _none_stand("in a new game")
	run.close()
	await _wait(0.1)
	quit(t.verdict())


func _none_stand(when: String) -> void:
	await _until(func() -> bool: return _rig() != null and _road() != null, 8.0)
	t.check(_named("the Warden is beaten %s" % when), not game.flow.sealed and not is_instance_valid(game.flow.warden))
	if T.plant_active("--plant-built"):
		for wheel: Dictionary in Islands.WHEELS:
			var board: Node3D = _rig().wheel_sign()
			board.add_to_group(Moorings.SIGN_GROUP)
			board.transform = Transform3D(Basis.looking_at(wheel.way), wheel.mouth)
			game.world.contraptions[5].add_child(board)
	await _wait(0.5)
	t.check(_named("no post is built %s" % when), _signs().is_empty() and _whole().is_empty(), "%d signs, %s" % [_signs().size(), _whole()])
	_no_ghost(when)
	for wheel: Dictionary in Islands.WHEELS:
		for side: float in [-1.0, 1.0]:
			var at: Vector3 = wheel.mouth + wheel.way.normalized().cross(Vector3.UP) * Islands.POSTS_M * side
			at.y = _floor(at.x, at.z) + 3.0
			var probe := PhysicsShapeQueryParameters3D.new()
			probe.shape = SphereShape3D.new()
			probe.shape.radius = 1.2
			probe.transform.origin = at
			var met := []
			for hit in game.player.body().get_world_3d().direct_space_state.intersect_shape(probe):
				met.append(hit.collider.name)
			var way := Vector3.BACK
			game.run.hp = game.run.max_hp
			game.player.reset_to(Vector3(at.x, _floor(at.x, at.z - 5.0) + Tuning.RADIUS * 1.05, at.z - 5.0), way * 8.0)
			await _until(func() -> bool: return game.player.shown_position().z > at.z + 3.0, 3.0)
			var end: Vector3 = game.player.shown_position()
			t.check(_named("nothing stands in a post's place %s" % when), met.is_empty() and end.z > at.z + 3.0 and absf(end.x - at.x) < 1.5,
					"(%.0f, %.0f): %s, the ball came %.1f m past it, %.1f m aside" % [at.x, at.z, met, end.z - at.z, end.x - at.x])


func _signs() -> Array[Node]:
	return get_nodes_in_group(Moorings.SIGN_GROUP).filter(func(board: Node) -> bool: return not board.is_queued_for_deletion())


# The park's own list of what can be broken.
func _whole() -> Array:
	var pieces = game.ctx.destructibles
	return Array(pieces.ids()).filter(func(id: String) -> bool: return id.begins_with("wheel_sign_") and pieces.state_of(id) == "intact")


func _stand_whole(when: String) -> void:
	var count := _whole().size() - (1 if T.plant_active("--plant-few") else 0)
	t.check(_named("four posts stand %s" % when), count == 4 and _signs().size() == 2, "%d in the park's list, %d signs" % [count, _signs().size()])
	_no_ghost(when)
	for board: Node3D in _signs():
		for foot: MeshInstance3D in board.find_children("Foot", "MeshInstance3D", true, false):
			var at: Vector3 = foot.global_transform * foot.get_aabb().position
			var post: Vector3 = (foot.get_parent() as Node3D).global_position
			# The foot goes 1 m into the ground.
			var over := at.y + 1.0 - _floor(post.x, post.z)
			t.check(_named("a post stands on the ground %s" % when), absf(over) < 0.6, "%.2f m over it at (%.0f, %.0f)" % [over, post.x, post.z])


func _no_ghost(when: String) -> void:
	var pieces = game.ctx.destructibles
	var seen: Array[Vector2] = []
	for board: Node3D in _signs():
		for shaft: Node3D in board.find_children("*Shaft", "Node3D", true, false):
			if shaft.is_visible_in_tree():
				seen.append(Vector2(shaft.global_position.x, shaft.global_position.z))
	var listed := _whole().map(func(id: String) -> Vector2:
		var at: Vector3 = pieces.bounds_of(id).get_center()
		return Vector2(at.x, at.z))
	if T.plant_active("--plant-ghost"):
		listed.append(Vector2.ZERO)
	t.check(_named("the park lists the posts that are seen, and no other, %s" % when), seen.size() == listed.size()
			and seen.all(func(at: Vector2) -> bool: return listed.any(func(other: Vector2) -> bool: return at.distance_to(other) < 0.5)), "seen %s, listed %s" % [seen, listed])


func _ram(side: String, when: String) -> void:
	var pieces = game.ctx.destructibles
	var ids := _whole().filter(func(id: String) -> bool:
		var x: float = pieces.bounds_of(id).get_center().x
		return side == "" or (x < 0.0) == (side == "west"))
	if not t.check(_named("a post is left to ram %s" % when), not ids.is_empty()):
		return
	var at: Vector3 = pieces.bounds_of(ids[0]).get_center()
	var way := Vector3.BACK
	var from := at - way * 14.0
	from.y = _floor(from.x, from.z) + Tuning.RADIUS * 1.05
	game.run.hp = game.run.max_hp
	game.player.reset_to(from, way * 28.0 * (0.0 if T.plant_active("--plant-hard") else 1.0))
	await _until(func() -> bool: return pieces.state_of(ids[0]) != "intact", 1.5)
	t.check(_named("a ball breaks a post %s" % when), pieces.state_of(ids[0]) != "intact" and _gone_from_sight(at), ids[0])


func _gone_from_sight(at: Vector3) -> bool:
	for board: Node3D in _signs():
		for shaft: Node3D in board.find_children("*Shaft", "Node3D", true, false):
			if Vector2(shaft.global_position.x - at.x, shaft.global_position.z - at.z).length() < 2.0:
				return not shaft.visible
	return false
