extends RefCounted

# A ball with its pilot in it, only to be looked at: for the title's deck and for Camp, which may stand before the title.

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const ALIASES := {"patch": "line_splicer"}


static func key_of(pilot_id: String) -> String:
	return String(ALIASES.get(pilot_id, pilot_id))


# What the ball of this pilot is made of, for whoever reads it in beforehand.
static func files(pilot: String) -> Array[String]:
	var painter := HeroAssets.previewing()
	var out: Array[String] = painter.files_of(pilot)
	painter.free()
	return out


# Empty, and `holder` as it was, where a model is missing or brings something solid along.
static func seat(holder: Node3D, pilot: String, color: Color) -> Dictionary:
	var painter := HeroAssets.previewing()
	var shell: Dictionary = painter.fit_shell_into(holder, pilot, "", 1, {"class": color})
	if shell.is_empty():
		painter.free()
		return {}
	shell.core.name = "Core"
	shell.pod.name = "Pod"
	var fitted: Dictionary = painter.fit_pilot_into(shell.pod, pilot, color)
	painter.free()
	freeze(shell.core)
	freeze(shell.pod)
	if fitted.is_empty() or not visual_only(holder):
		shell.core.free()
		shell.pod.free()
		return {}
	if fitted.animator != null:
		for skeleton in fitted.pilot.find_children("*", "Skeleton3D", true, false):
			skeleton.reset_bone_poses()
	return {"holder": holder, "core": shell.core, "pod": shell.pod, "pilot": fitted.pilot, "animator": fitted.animator}


static func visual_only(model: Node) -> bool:
	var pending: Array[Node] = [model]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is CollisionObject3D:
			return false
		pending.append_array(node.get_children())
	return true


static func freeze(model: Node) -> void:
	model.process_mode = Node.PROCESS_MODE_DISABLED
	for animator in model.find_children("*", "AnimationPlayer", true, false):
		animator.stop()
