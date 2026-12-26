extends RefCounted

const AppShell := preload("res://src/core/app_shell.gd")

# The incline skip travels 334.7 m in 9 s. Its smoothstep peaks at
# 1.5 times the mean, or 55.8 m/s. Leave room for discrete contacts.
const LIMIT_MPS := 60.0
# The most a machine may strike the ball with. A faster one lets the ball pass (fast_solids.gd). The contact lies up to a
# ball's radius from where that is measured.
const MOST_MPS := 55.0
# The most a touch of a Warden or a boss gives the ball, and the speed from which a smaller machine lets the ball pass:
# it would throw the ball by 17 m/s, more than any written shove of a small machine.
const THROWS_MPS := 14.0


static func fault(state: PhysicsDirectBodyState3D, i: int, speed: float) -> String:
	var rid := state.get_contact_collider(i)
	var collider := state.get_contact_collider_object(i)
	var path := str(collider.get_path()) if collider is Node and collider.is_inside_tree() else str(rid)
	if collider is Node and "kind" in collider:
		path += " (%s)" % collider.kind
	var travel: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY) * state.step
	var spin: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY) * state.step
	return "Solid contact %s shape %d at %s, %.2f m/s, step %d travel %s m turn %.2f deg" % [
		path, state.get_contact_collider_shape(i), state.get_contact_collider_position(i), speed,
		Engine.get_physics_frames(), travel, rad_to_deg(spin.length())]


static func verify(state: PhysicsDirectBodyState3D, tree: SceneTree) -> bool:
	var peak := LIMIT_MPS
	var message := ""
	for i in state.get_contact_count():
		var speed := state.get_contact_collider_velocity_at_position(i).length()
		if speed > LIMIT_MPS and speed >= peak:
			var detail := fault(state, i, speed)
			if speed > peak or detail < message:
				peak = speed
				message = detail
	if message.is_empty():
		return true
	push_error(message)
	# A watched game goes on, a headless run ends red.
	if not AppShell.headless():
		return true
	tree.quit(1)
	return false
