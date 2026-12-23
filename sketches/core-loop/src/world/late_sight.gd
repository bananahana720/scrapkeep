extends RefCounted

# Whether a late tick would be noticed at this moment: the ball has been slow on the ground for a while, nothing
# threatens, and the arm of a machine at work stands in the distance, well inside the picture and in the open.
# It only looks. The ball and the camera stay the player's.
const Threat := preload("res://src/combat/threat_grammar.gd")

const SLOW_MPS := 8.0
const SLOW_FOR_S := 0.5
# The arms stand on roofs and the camera looks down, so an arm nearer than this is above the picture.
const NEAR_M := 20.0
const FAR_M := 60.0
# Where in the picture the arm has to be, in shares of its width and height.
const IN_VIEW := Rect2(1.0 / 6.0, 1.0 / 12.0, 4.0 / 6.0, 5.0 / 6.0 - 1.0 / 12.0)
# A blade so close to a card on the screen is half behind it.
const CLEAR_OF_CARDS_PX := 24.0
# Everything that warns of a blow or carries one is in one of these for as long as it does.
const WARNINGS := [Threat.GROUP, "telegraph", "enemy_shot"]

var _slow_s := 0.0


func reset() -> void:
	_slow_s = 0.0


func step(delta: float, ctx, camera: Camera3D) -> bool:
	var ball = ctx.player
	if ball == null or not ball.state.grounded or ball.state.velocity.length() > SLOW_MPS:
		_slow_s = 0.0
		return false
	_slow_s += delta
	if _slow_s < SLOW_FOR_S or camera == null or not is_instance_valid(ctx.destructibles):
		return false
	var cards := _cards(ctx)
	return ctx.destructibles.arms_at_work(ball.shown_position(), NEAR_M, FAR_M).any(func(arm: Vector3) -> bool:
		return in_view(camera, arm, cards) and in_the_open(camera, arm)) and not threatened(ctx)


static func in_view(camera: Camera3D, at: Vector3, cards: Array[Rect2] = []) -> bool:
	if camera.is_position_behind(at):
		return false
	var spot := camera.unproject_position(at)
	return IN_VIEW.has_point(spot / camera.get_viewport().get_visible_rect().size) \
		and not cards.any(func(card: Rect2) -> bool: return card.grow(CLEAR_OF_CARDS_PX).has_point(spot))


static func in_the_open(camera: Camera3D, at: Vector3) -> bool:
	return camera.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(camera.global_position, at, 1)).is_empty()


# A fight, a warning or a blow under way, wherever in the park it is.
func threatened(ctx) -> bool:
	if is_instance_valid(ctx.screen_busy) and ctx.screen_busy.fighting():
		return true
	var world = ctx.root.get("world")
	if is_instance_valid(world) and world.events != null and world.events.warning():
		return true
	var tree: SceneTree = ctx.root.get_tree()
	return WARNINGS.any(func(group: StringName) -> bool:
			return tree.get_nodes_in_group(group).any(func(node: Node) -> bool: return not node.is_queued_for_deletion())) \
		or tree.get_nodes_in_group("world_telegraphs").any(func(node: Node) -> bool:
			return node.has_method("telegraphs") and not node.telegraphs(ctx.player.shown_position()).is_empty()) \
		or tree.get_nodes_in_group("enemy").any(func(enemy: Node) -> bool: return enemy.has_method("winding_up") and enemy.winding_up())


static func _cards(ctx) -> Array[Rect2]:
	var hud = ctx.root.get("hud")
	var none: Array[Rect2] = []
	return hud.card_rects() if is_instance_valid(hud) and hud.visible else none
