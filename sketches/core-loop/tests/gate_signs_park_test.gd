# smoke: fixed-fps=60 timeout=180s (one game, five parks; the signs are read after counted frames)
extends SceneTree

# Three reward gates in a real park, seen from the player's own camera behind the ball. From READ_M in, every gate shows
# what its part does, not only its name: at 14 m/s that is 2.9 s before the line. No sign lies on another, on the ball
# or outside the picture, and on the whole way in the signs change between one row and two heights at most twice.
# The marks beside the topper are MARK_PX tall at READ_M on a picture 1920 wide, lie on no other mark, and on level ground
# stay whole in the picture down to MARK_M: nearer, the sign's words have long said the same.
# Evidence limit: a ball put down on the middle gate's line at each metre; how it reads is for eyes.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const T := preload("res://tests/support/t.gd")

const STAGES := [1, 2, 3, 5, 6]
const PARTS := [["impact_driver", "brace_frame", "chain_arc"], ["rime_rounds", "riveted_shell", "runner_overclock"]]
const FROM_M := 60
const READ_M := 40
# Nearer than this the outer gates leave the picture at its sides.
const TO_M := 13
const MARK_M := 23
const MARK_PX := 42.0
const LEVEL_M := 2.0

var _t := T.new("gate_signs_park_test")


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for stage: int in STAGES:
		await _park(game, stage)
	quit(_t.verdict())


func _park(game, stage: int) -> void:
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 3000:
		await physics_frame
		if game.run.stage == stage and game.ctx.terrain.is_ready(stage):
			break
	var slot: Dictionary = game.ctx.terrain.map().gate_slots[1]
	var facing: Vector3 = slot["facing"]
	var line := Vector3(slot["at"].x, 0.0, slot["at"].y)
	_put(game, line, facing, FROM_M)
	game.flow.unseal()
	for i in 900:
		await physics_frame
		if i > 60 and not game.flow.choice_blocked():
			break
	var gates = game.ctx.build.gates
	for ids: Array in PARTS:
		gates.close()
		_put(game, line, facing, FROM_M)
		gates.open(ids, game.player.shown_position(), facing)
		for i in 90:
			await physics_frame
		await _way_in(game, gates, line, facing, "park %d, %s" % [stage, ids[0]])


func _way_in(game, gates, line: Vector3, facing: Vector3, what: String) -> void:
	var unread := []
	var touching := []
	var changes := 0
	var last: Array = []
	var small := []
	var cut := []
	for m in range(FROM_M, TO_M - 1, -1):
		_put(game, line, facing, m)
		game.camera.snap(facing)
		for i in 3:
			await process_frame
		var signs: Array = gates.signs_now()
		if m <= READ_M and not signs.all(func(s: Dictionary) -> bool: return s["shown"] and s["detail"]):
			unread.append(m)
		var at_ball: Vector3 = game.player.shown_position()
		var ball := ScreenRegions.ball_box(root.get_camera_3d(), at_ball)
		var rects: Array[Rect2] = gates.keep_clear_rects()
		for i in rects.size():
			if rects[i].intersects(ball) or not root.get_visible_rect().encloses(rects[i]) or range(i).any(func(k: int) -> bool: return rects[k].intersects(rects[i])):
				touching.append(m)
		if m <= READ_M and m >= MARK_M:
			var row: Node = gates
			for gate: Node3D in row.find_children("*", "Node3D", false, false):
				if not gate.has_meta("topper_mat") or not gate.has_node("Name"):
					continue
				var marks := _marks(gate)
				if m == READ_M:
					for plate: MeshInstance3D in gate.find_children("HeroPlate*", "MeshInstance3D", false, false):
						var wide := plate.mesh.get_aabb().size.x * plate.scale.x
						if absf(wide - RewardGates.GLYPH_SEEN_M) > 0.1:
							small.append("a plate of %.1f m" % wide)
					for mark: Rect2 in marks:
						if mark.size.y * 1920.0 / root.get_visible_rect().size.x < MARK_PX:
							small.append(roundi(mark.size.y * 1920.0 / root.get_visible_rect().size.x))
				var level := gate.global_position.y - at_ball.y < LEVEL_M
				for i in marks.size():
					if (level and marks[i].position.y < 0.0) or range(i).any(func(k: int) -> bool: return marks[k].intersects(marks[i])):
						cut.append(m)
		var lowered: Array = signs.map(func(s: Dictionary) -> bool: return s["lowered"])
		changes += int(m < FROM_M and lowered != last)
		last = lowered
	_t.check("%s: from %d m in, every gate shows what its part does" % [what, READ_M], unread.is_empty(), "not at %s m" % [unread])
	_t.check("%s: no sign lies on another, on the ball or outside the picture" % what, touching.is_empty(), "at %s m" % [touching])
	var _large := _t.check("%s: at %d m the marks are at least %d pixels tall, each on a plate of its size" % [what, READ_M, MARK_PX], small.is_empty(), "%s" % [small])
	var _whole := _t.check("%s: no mark is cut off or covered before %d m" % [what, MARK_M], cut.is_empty(), "at %s m" % [cut])
	_t.check("%s: the signs change their heights at most twice" % what, changes <= 2, "%d changes" % changes)


# Where the marks of a gate lie in the picture. They always face the camera.
func _marks(gate: Node3D) -> Array[Rect2]:
	var camera := root.get_camera_3d()
	var out: Array[Rect2] = []
	for node: Sprite3D in gate.find_children("Glyph*", "Sprite3D", false, false):
		var half := node.pixel_size * node.texture.get_height() * 0.5
		var from := camera.unproject_position(node.global_position + (camera.global_basis.y - camera.global_basis.x) * half)
		var to := camera.unproject_position(node.global_position - (camera.global_basis.y - camera.global_basis.x) * half)
		out.append(Rect2(from, to - from))
	return out


func _put(game, line: Vector3, facing: Vector3, metres: float) -> void:
	var at := line - facing * metres
	game.player.reset_to(game.ctx.terrain.drop_point(at.x, at.z, 1.05), Vector3.ZERO)
