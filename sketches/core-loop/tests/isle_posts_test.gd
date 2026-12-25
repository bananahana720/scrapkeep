# smoke: fixed-fps=60 timeout=600s
extends "res://tests/isle_again_test.gd"

# The four posts by the Islands' two starting wheels in the real game: they stand on the ground when the fight is built, and a
# ball breaks one, as it breaks other things of the park. A retry builds them new. When the Warden is beaten the ones that are
# left stay in the park with their sails down, and a ball still breaks them.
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
	for board: Node3D in left:
		for sails: Node3D in board.find_children("*Carriage", "Node3D", true, false):
			t.check(_named("their sails are down"), sails.global_position.y < _floor(sails.global_position.x, sails.global_position.z) + 7.0, "%.1f m up" % (sails.global_position.y - _floor(sails.global_position.x, sails.global_position.z)))
	if not _whole().is_empty():
		await _ram("", "when he is beaten")
	run.close()
	await _wait(0.1)
	quit(t.verdict())


func _signs() -> Array[Node]:
	return get_nodes_in_group(Moorings.SIGN_GROUP).filter(func(board: Node) -> bool: return not board.is_queued_for_deletion())


# The park's own list of what can be broken.
func _whole() -> Array:
	var pieces = game.ctx.destructibles
	return Array(pieces.ids()).filter(func(id: String) -> bool: return id.begins_with("wheel_sign_") and pieces.state_of(id) == "intact")


func _stand_whole(when: String) -> void:
	var count := _whole().size() - (1 if T.plant_active("--plant-few") else 0)
	t.check(_named("four posts stand %s" % when), count == 4 and _signs().size() == 2, "%d in the park's list, %d signs" % [count, _signs().size()])
	for board: Node3D in _signs():
		for foot: MeshInstance3D in board.find_children("Foot", "MeshInstance3D", true, false):
			var at: Vector3 = foot.global_transform * foot.get_aabb().position
			var post: Vector3 = (foot.get_parent() as Node3D).global_position
			# The foot goes 1 m into the ground.
			var over := at.y + 1.0 - _floor(post.x, post.z)
			t.check(_named("a post stands on the ground %s" % when), absf(over) < 0.6, "%.2f m over it at (%.0f, %.0f)" % [over, post.x, post.z])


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
