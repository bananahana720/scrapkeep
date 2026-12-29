extends SceneTree

# A card that names a thing nobody has seen yet puts a board over it: the post where the lightning will land at the
# Crown, and at the Admiral the first load that hangs, then the furnace once a load was hooked, in the order of the words. The card shows the same
# picture as the board, nothing in the world hides the board, and it goes away again. The cards of the other Wardens put
# up none. A ball that flies straight into the fight still gets its card for the whole time.
# PLANT --plant-blank -> [(d) the card and the board show the same picture at the Crown]
# PLANT --plant-cut -> [(e) the card stays its time when the fight starts at once]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Pictures := preload("res://src/presentation/card_pictures.gd")
const TagSign := preload("res://src/presentation/tag_sign.gd")

const NEAR_M := 14.0
const LONGEST_S := 5.0

var _game
var _t := preload("res://tests/support/t.gd").new("card_mark_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var cues = _game.presentation.flourish_cues
	for stage: int in [2, 6]:
		_game.flow.enter_stage(stage, Vector3.ZERO, stage == 6)
		for i in 20:
			await physics_frame
		var warden = _game.flow.warden
		_game.events.warden_sighted.emit(stage)
		await process_frame
		var signs := _signs(cues)
		if stage != 6:
			_t.check("(a) the card of park %d puts up no board" % stage, signs.is_empty(), str(signs))
			continue
		var mind = warden.mount_driver
		var post: Vector3 = warden.home + mind.perch_offsets[mind.perch]
		_t.check("(b) at the Crown one board stands over the post he sits on", signs.size() == 1 and _flat(signs[0].global_position, post) < 1.0,
			"%s, post %s" % [signs.map(func(s) -> Vector3: return s.global_position.round()), post.round()])
		_pictures(cues, "at the Crown")
		var player = _game.presentation.flourish
		_game.events.warden_engaged.emit(stage)
		if "--plant-cut" in OS.get_cmdline_user_args():
			player.stop_all()
		var stayed := 0.0
		while player.playing and stayed < 5.0:
			await process_frame
			stayed += root.get_process_delta_time()
		_t.check("(e) the card stays its time when the fight starts at once", stayed > 1.2 and stayed < 4.5, "%.1f s" % stayed)
		await _gone(cues, "at the Crown")
	_game.flow.enter_stage(2, Vector3.ZERO, true)
	_game.flow.enter_boss(Vector3.ZERO)
	for i in 10:
		await physics_frame
	var works = _game.boss.works
	var seen := []
	var spent := 0.0
	works.lift(0, _game.player.shown_position(), _game.run)
	while spent < LONGEST_S * 2.0:
		var boards := _signs(cues)
		if boards.size() > 1:
			seen.append("two at once")
		elif boards.size() == 1:
			var at: Vector3 = boards[0].global_position
			var name := "furnace" if at.distance_to(works.mouth()) < NEAR_M and _texture(boards[0]) == Pictures.of("fire") else ("load" if works.loads.any(func(l) -> bool:
				return l.global_position.distance_to(at) < 3.0) and _texture(boards[0]) == Pictures.of("load") else "nothing")
			if seen.is_empty() or seen[-1] != name:
				seen.append(name)
		if spent > 3.0 and works.loads[0].hooks == 0:
			works.loads[0].hooks = 1
		await process_frame
		spent += root.get_process_delta_time()
	_t.check("(c) at the Admiral the board hangs over a load, then over the furnace, then is gone", seen == ["load", "furnace"] and _signs(cues).is_empty(), str(seen))
	_game.flow.new_run()
	_game.flow.enter_stage(6, Vector3.ZERO, true)
	for i in 20:
		await physics_frame
	_game.events.warden_sighted.emit(6)
	await process_frame
	var up_before: bool = _signs(cues).size() == 1
	_game.flow.enter_stage(2, Vector3.ZERO, true)
	await process_frame
	await process_frame
	_t.check("(f) leaving stage 6 clears the board instead of leaking it into stage 2",
		up_before and _signs(cues).is_empty() and cues.get_children().filter(func(n: Node) -> bool: return n is TagSign).is_empty(),
		"up_before=%s signs=%s" % [up_before, cues.get_children().filter(func(n: Node) -> bool: return n is TagSign).size()])
	var orphan_target := TargetStub.new()
	root.add_child(orphan_target)
	var orphan := TagSign.new(Pictures.of("lightning"))
	cues.add_child(orphan)
	orphan.stand_over(orphan_target.card_mark, 5.0)
	await process_frame
	var orphan_up := orphan.visible
	orphan_target.free()
	await process_frame
	await process_frame
	_t.check("(g) a board frees itself when its target is freed", orphan_up and not is_instance_valid(orphan),
		"orphan_up=%s valid=%s" % [orphan_up, is_instance_valid(orphan)])
	_game.free()
	await physics_frame
	quit(_t.verdict())


func _signs(cues) -> Array:
	return cues.get_children().filter(func(node: Node) -> bool: return node is TagSign and node.visible)


func _texture(sign) -> Texture2D:
	var face := sign.get_node_or_null("Picture") as MeshInstance3D
	return (face.material_override as StandardMaterial3D).albedo_texture if face != null else null


func _pictures(cues, where: String) -> void:
	var boards := _signs(cues)
	var row: Control = _game.presentation.flourish.find_child("Pictures", true, false)
	if row != null and "--plant-blank" in OS.get_cmdline_user_args():
		for face in row.find_children("*", "TextureRect", true, false):
			face.texture = null
	var shown := row.find_children("*", "TextureRect", true, false).map(func(face) -> Texture2D: return face.texture) if row != null else []
	_t.check("(d) the card and the board show the same picture " + where, boards.size() == 1 and _texture(boards[0]) != null and shown == [_texture(boards[0])], str(shown))
	var free: bool = not boards.is_empty() and boards[0].get_children().all(func(part) -> bool: return (part.material_override as BaseMaterial3D).no_depth_test)
	_t.check("(d) nothing in the world hides the board " + where, free)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _gone(cues, where: String) -> void:
	var waited := 0.0
	while not _signs(cues).is_empty() and waited < LONGEST_S * 2.0:
		await process_frame
		waited += root.get_process_delta_time()
	_t.check("the board %s is gone after at most %.0f s" % [where, LONGEST_S], waited <= LONGEST_S, "%.1f s" % waited)


class TargetStub extends Node3D:
	func card_mark() -> Vector3:
		return global_position

