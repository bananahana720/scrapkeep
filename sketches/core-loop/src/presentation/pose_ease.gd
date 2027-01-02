extends RefCounted
## Starts a clip again from where the body is, not from the clip's first pose. Godot can't blend a clip into itself: it
## plays on, or it cuts. What the clip moves is led over from its last place while the clip runs its first `seconds`.

var _player: AnimationPlayer
var _clip := ""
var _seconds := 0.0
var _bones: Dictionary[int, Transform3D] = {}
var _nodes: Dictionary[Node3D, Transform3D] = {}
var _skeleton: Skeleton3D


static func again(player: AnimationPlayer, clip: String, seconds: float) -> void:
	var ease_over: RefCounted = (load("res://src/presentation/pose_ease.gd") as GDScript).new()
	ease_over.call("start", player, clip, seconds)


func start(player: AnimationPlayer, clip: String, seconds: float) -> void:
	_player = player
	_clip = clip
	_seconds = seconds
	_remember()
	player.stop(true)
	player.play(clip, 0.0)
	# The player keeps the newest one alive, and with it the one before is gone.
	if player.has_meta("pose_ease"):
		var before: RefCounted = player.get_meta("pose_ease")
		before.call("end")
	player.set_meta("pose_ease", self)
	var _linked := player.mixer_applied.connect(_lead)


func end() -> void:
	if is_instance_valid(_player) and _player.mixer_applied.is_connected(_lead):
		_player.mixer_applied.disconnect(_lead)


func _remember() -> void:
	var clip := _player.get_animation(_clip)
	var top := _player.get_node(_player.root_node)
	for track in clip.get_track_count():
		if not clip.track_is_enabled(track) or not clip.track_get_type(track) in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			continue
		var path := clip.track_get_path(track)
		var node := top.get_node_or_null(NodePath(path.get_concatenated_names()))
		if node is Skeleton3D and path.get_subname_count() > 0:
			_skeleton = node as Skeleton3D
			var bone := _skeleton.find_bone(path.get_subname(0))
			if bone >= 0:
				_bones[bone] = _skeleton.get_bone_pose(bone)
		elif node is Node3D:
			var part := node as Node3D
			_nodes[part] = part.transform


func _lead() -> void:
	var at := _player.current_animation_position if _player.is_playing() and _player.current_animation == _clip else _seconds
	if at >= _seconds:
		end()
		_player.remove_meta("pose_ease")
		return
	var share := smoothstep(0.0, _seconds, at)
	for bone in _bones:
		var to := _skeleton.get_bone_pose(bone)
		if _has_size(_bones[bone]) and _has_size(to):
			_skeleton.set_bone_pose(bone, _bones[bone].interpolate_with(to, share))
	for node: Variant in _nodes.keys():
		if is_instance_valid(node):
			var part: Node3D = node
			if _has_size(_nodes[part]) and _has_size(part.transform):
				part.transform = _nodes[part].interpolate_with(part.transform, share)


# A part that is gone has no size, so it has no turn to blend or to set: the clip alone places it.
func _has_size(pose: Transform3D) -> bool:
	return not is_zero_approx(pose.basis.determinant())
