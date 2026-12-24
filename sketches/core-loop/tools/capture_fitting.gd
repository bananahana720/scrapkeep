extends RefCounted
# Compares parts where the player sees them: the same ball, place and lens for every picture, only the parts change.
# A shot: {"id", "fit": {"parts": [ids], "own", "bare", "pilot": bools, "turn": "beside" | "before",
# "place": [x, z]}, "view": "play" | "close" | "rack"}.
# "own" takes each part's own model instead of the shared shape. "play" is the game's own camera behind the resting
# ball, "close" looks at the last part of the list, "rack" hangs the first one on a road rack.
# The ball is rolled until the last part sits "beside" or "before" the pilot. "bare" hides
# the parts and "pilot": false the pilot, to measure what covers whom.

const Accretion := preload("res://src/build/accretion.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const Cams := preload("res://tools/capture_cameras.gd")
const ModelVariants := preload("res://src/presentation/model_variants.gd")

const SETTLE_TICKS := 150
const DRAW_FRAMES := 14
const PLACE := [128.0, -420.0]

var _stood := []
var _play_view := Transform3D.IDENTITY
var _rest := Basis.IDENTITY
var _play_fov := 65.0
var _hook: Node3D = null
var _hung: Node3D = null


func shoot(shot: Dictionary, host: Object) -> Dictionary:
	var fit: Dictionary = shot["fit"]
	var tree := host as SceneTree
	var camera: Camera3D = await host.park_camera()
	var facts := {}
	if shot["view"] == "rack":
		facts = await _hang(String(fit["parts"][0]), bool(fit.get("own", false)), host)
		if facts.has("error"):
			return facts
		var side := _hook.global_basis.z.normalized()
		var middle := _hung.global_position
		Cams.aim(camera, middle + side * 9.0 + _hook.global_basis.x.normalized() * 4.0 + Vector3.DOWN * 1.5, middle, 40.0)
	else:
		await _stand(fit.get("place", PLACE), tree, host.game)
		facts = _wear(fit, host.game)
		if shot["view"] == "play" or fit["parts"].is_empty():
			camera.global_transform = _play_view
			camera.fov = _play_fov
		else:
			var piece: Node3D = host.game.build.accretion.pieces().back()
			var out: Vector3 = (piece.global_position - host.game.player.shown_position()).normalized()
			var at: Vector3 = piece.global_position + out * 0.12
			Cams.aim(camera, at + (out * 0.9 + _back() * 1.3 + Vector3.UP * 0.5).normalized() * 2.3, at, 32.0)
	host.put_signs_away()
	for i in DRAW_FRAMES:
		await RenderingServer.frame_post_draw
	facts["image"] = tree.root.get_texture().get_image()
	return facts


func _stand(place: Array, tree: SceneTree, game: Node) -> void:
	if _stood == place:
		return
	_stood = place
	for enemy: Node in tree.get_nodes_in_group("enemy"):
		enemy.queue_free()
	game.ctx.calm = true
	tree.paused = false
	game.player.reset_to(game.ctx.terrain.drop_point(place[0], place[1], 1.2))
	game.camera.snap(Vector3.BACK)
	for i in SETTLE_TICKS:
		await tree.physics_frame
	tree.paused = true
	_rest = game.player.roll_node().global_basis
	_play_view = game.camera.cam.global_transform
	_play_fov = game.camera.cam.fov


func _wear(fit: Dictionary, game: Node) -> Dictionary:
	var worn: Node3D = game.build.accretion
	worn.show_build(0.0, [], [])
	ModelVariants.set_enabled(bool(fit.get("own", false)))
	worn.show_build(0.0, fit["parts"], [])
	ModelVariants.set_enabled(false)
	var seats := []
	for piece: Node3D in worn.pieces():
		piece.scale = Vector3.ONE
		seats.append(_measure(piece))
	if not worn.pieces().is_empty():
		_roll(worn.pieces().back(), String(fit.get("turn", "beside")), game)
	for piece: Node3D in worn.pieces():
		piece.visible = not bool(fit.get("bare", false))
	var pilot: Node3D = game.player.visual_root().find_child(BallLooks.PILOT_NODE, true, false)
	if pilot != null:
		pilot.visible = bool(fit.get("pilot", true))
	return {"seats": seats, "camera_m": _play_view.origin.distance_to(game.player.shown_position()), "on_ring": worn.on_ring(), "pilot_found": pilot != null}


# From the ball toward the lens behind it, level.
func _back() -> Vector3:
	return Vector3(_play_view.basis.z.x, 0.0, _play_view.basis.z.z).normalized()


# Rolls the shell until this part sits "beside" the pilot, up and to the right, or "before" the pilot, where it hides most.
func _roll(piece: Node3D, turn: String, game: Node) -> void:
	var ball: Node3D = game.player.roll_node()
	ball.global_basis = _rest
	var now := (piece.global_position - ball.global_position).normalized()
	var want := _back()
	if turn == "beside":
		want = (_play_view.basis.x * 0.75 + Vector3.UP * 0.45 + _back() * 0.5).normalized()
	ball.global_basis = Basis(Quaternion(now, want)) * _rest


# The size of a part in its own seat, in metres: "low" is how far its lowest point lies above the seat.
func _measure(piece: Node3D) -> Dictionary:
	var box := AABB()
	var first := true
	var triangles := 0
	var names := []
	for view: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		var room := (piece.global_transform.affine_inverse() * view.global_transform) * view.get_aabb()
		box = room if first else box.merge(room)
		first = false
		names.append(String(view.name))
		triangles += view.mesh.get_faces().size() / 3
	return {"part": String(piece.name), "low": box.position.y, "middle": [box.get_center().x, box.get_center().z],
		"size": [box.size.x, box.size.y, box.size.z], "triangles": triangles, "views": names}


# Hangs a part on the first hook in the size every ware has there.
func _hang(id: String, own: bool, host: Object) -> Dictionary:
	var racks: Node = await host.studio_racks()
	if _hook == null:
		var tree := host as SceneTree
		var stand: Vector3 = racks.wares()[0]["at"]
		_stood = []
		tree.paused = false
		host.game.player.reset_to(host.game.ctx.terrain.drop_point(stand.x + 9.0, stand.z - 9.0, 1.2))
		for i in SETTLE_TICKS:
			await tree.physics_frame
		tree.paused = true
		for rack in racks.racks:
			for hook in rack.hooks:
				if _hook == null and hook.part != null and hook.is_visible_in_tree():
					_hook = hook
		if _hook == null:
			return {"error": "no hook with a part on it"}
		_hook.part.hide()
	if own:
		ModelVariants.set_enabled(true)
		_hung = Accretion.piece(id)
		ModelVariants.set_enabled(false)
		for child in _hung.get_children():
			if child.name != "Own":
				_hung.remove_child(child)
				child.free()
		if _hung.get_child_count() == 0:
			return {"error": "no model of its own"}
		var view: MeshInstance3D = _hung.get_child(0)
		var room := view.mesh.get_aabb()
		view.scale = Vector3.ONE * racks.PART_M / room.get_longest_axis_size()
		view.position = -room.get_center() * view.scale.x
	else:
		_hung = racks.hung_piece(id)
	for old in _hook.get_children():
		if old.has_meta("studio"):
			old.free()
	_hung.set_meta("studio", true)
	_hook.add_child(_hung)
	_hung.transform = _hook.part.transform
	return {"seats": [_measure(_hung)]}
