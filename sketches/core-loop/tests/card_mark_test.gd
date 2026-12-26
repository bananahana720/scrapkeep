extends SceneTree

# A card that names a thing nobody has seen yet puts a board over it: the post where the lightning will land at the
# Crown, and the furnace of the Admiral. The board goes away again, and the cards of the other Wardens put up none.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const TagSign := preload("res://src/presentation/tag_sign.gd")
const Rows := preload("res://src/presentation/flourish_rows.gd")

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
		cues._play(Rows.reveal_of(warden.family, warden.variant), 0.0, {"warden": warden})
		await process_frame
		var signs := _signs(cues)
		if stage != 6:
			_t.check("(a) the card of park %d puts up no board" % stage, signs.is_empty(), str(signs))
			continue
		var mind = warden.mount_driver
		var post: Vector3 = warden.home + mind.perch_offsets[mind.perch]
		_t.check("(b) at the Crown one board stands over the post he sits on", signs.size() == 1 and _flat(signs[0].global_position, post) < 1.0,
			"%s, post %s" % [signs.map(func(s) -> Vector3: return s.global_position.round()), post.round()])
		await _gone(cues, "at the Crown")
	_game.flow.enter_stage(2, Vector3.ZERO, true)
	_game.flow.enter_boss(Vector3.ZERO)
	for i in 10:
		await physics_frame
	var boards := _signs(cues)
	_t.check("(c) one board stands over the Admiral's furnace", boards.size() == 1 and boards[0].global_position.distance_to(_game.boss.works.mouth()) < NEAR_M, str(boards))
	await _gone(cues, "at the Admiral")
	_game.free()
	await physics_frame
	quit(_t.verdict())


func _signs(cues) -> Array:
	return cues.get_children().filter(func(node: Node) -> bool: return node is TagSign and node.visible)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _gone(cues, where: String) -> void:
	var waited := 0.0
	while not _signs(cues).is_empty() and waited < LONGEST_S * 2.0:
		await process_frame
		waited += root.get_process_delta_time()
	_t.check("the board %s is gone after at most %.0f s" % [where, LONGEST_S], waited <= LONGEST_S, "%.1f s" % waited)

