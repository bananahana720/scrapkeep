extends Node3D

# The ring lane: roll up the old spillway chute, fly off its lip, and go through one of three rings.
# Rolling off the lip is all it takes to play. Nine balls make a game, and the ball is never moved for you.

const BallStep := preload("res://src/movement/ball_step.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Records := preload("res://src/world/camp_records.gd")

const PIECE := "camp_skee_lane"
const BALLS := 9
# How far from a ring's middle a ball's own middle may pass and still be through it.
const RINGS := {
	"ring_30": {"points": 30, "through": 1.75, "word": "CLUNK!"},
	"ring_50": {"points": 50, "through": 1.1, "word": "CLANG!"},
	"ring_100": {"points": 100, "through": 0.75, "word": "KA-CHING!!"},
}
const MISS_WORD := "FWUP."
const BEAT_S := 2.5
# A game is over when its ball has been this far from the lane, or this long off the lip.
const LEAVE_M := 62.0
const LEAVE_S := 45.0
# No flight to the rings takes longer.
const FLIGHT_S := 1.8
const LIP_X := 2.7
const LIP_Y := [0.3, 4.0]

# A ball went through a ring there, in the world's metres.
signal scored(at: Vector3, points: int)

var hub
var records
var match_state := Match.new()
var playing := false
var score_label: Label3D

var _lane := Transform3D.IDENTITY
var _lip := Vector3.ZERO
var _rings := {}
var _plane_z := 0.0
var _last := Vector3.INF
var _in_air := false
var _since := 0.0


class Match:
	var balls_total := BALLS
	var balls_left := BALLS
	var score := 0
	var rolls: Array = []

	func reset(balls := BALLS) -> void:
		balls_total = balls
		balls_left = balls
		score = 0
		rolls = []

	func roll(points: int) -> void:
		if balls_left <= 0:
			return
		balls_left -= 1
		score += points
		rolls.append(points)

	func over() -> bool:
		return balls_left <= 0

	func board() -> String:
		return "SCORE %d   BALLS %d" % [score, balls_left]


static func attach(hub_ref) -> void:
	if hub_ref.piece(PIECE) == null:
		push_warning("camp_skee: camp piece %s is missing; left out" % PIECE)
		return
	var lane := new()
	lane.name = "CampSkee"
	hub_ref.root.add_child(lane)
	lane.setup(hub_ref)


static func points_for(id: String) -> int:
	return int(RINGS[id]["points"]) if RINGS.has(id) else 0


func setup(hub_ref, records_ref = null) -> void:
	hub = hub_ref
	records = records_ref if records_ref != null else Records.new(hub.get("camp_store"))
	_lane = hub.piece(PIECE).global_transform
	var home := _lane.affine_inverse()
	_lip = home * hub.socket(PIECE, "lip").origin
	for id: String in RINGS:
		_rings[id] = home * hub.socket(PIECE, id).origin
		_plane_z = _rings[id].z
	score_label = _board_label()
	_show_idle()
	hub.walk_left.connect(func():
		_last = Vector3.INF
		_in_air = false
		end_game(true))


func _board_label() -> Label3D:
	var label := Label3D.new()
	label.name = "SkeeBoard"
	label.font = UiFonts.mono()
	label.font_size = 64
	label.pixel_size = 0.0085
	label.modulate = Palette.LEDGER_CREAM
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	hub.root.add_child(label)
	label.global_transform = Transform3D(_lane.basis.orthonormalized(), hub.socket(PIECE, "score").origin - _lane.basis.z * 0.2)
	return label


func _show_idle() -> void:
	var best: int = records.skee_best()
	score_label.text = "BEST %d" % best if best > 0 else "%d BALLS" % BALLS


func _physics_process(delta: float) -> void:
	if hub == null or hub.ball == null or (hub.get("walking") == false):
		return
	step(delta, _lane.affine_inverse() * hub.ball.shown_position())


# `at` is the ball in the lane's own metres.
func step(delta: float, at: Vector3) -> void:
	var from := _last
	_last = at
	_since += delta
	if playing:
		if not _in_air and (_since > LEAVE_S or Vector2(at.x, at.z).length() > LEAVE_M):
			end_game(true)
	if not BallStep.rolled(from, at, 6.0, _lane):
		_in_air = false
		return
	if from.z > _lip.z and at.z <= _lip.z and absf(at.x - _lip.x) < LIP_X and at.y > _lip.y + LIP_Y[0] and at.y < _lip.y + LIP_Y[1]:
		_in_air = true
		_since = 0.0
		if not playing:
			playing = true
			match_state.reset(BALLS)
	if not _in_air:
		return
	if from.z > _plane_z and at.z <= _plane_z:
		_book(through(from.lerp(at, (from.z - _plane_z) / (from.z - at.z))), at)
	elif at.z > _lip.z + 0.5 or at.y < _lip.y - 2.6 or _since > FLIGHT_S:
		_book("", at)


# The ring a ball goes through at that point of their plane, or nothing.
func through(at: Vector3) -> String:
	for id: String in _rings:
		if Vector2(at.x - _rings[id].x, at.y - _rings[id].y).length() < RINGS[id]["through"]:
			return id
	return ""


func _book(id: String, at: Vector3) -> void:
	_in_air = false
	var points := points_for(id)
	match_state.roll(points)
	score_label.text = match_state.board()
	if id == "":
		_say(MISS_WORD, _lane * at + Vector3.UP * 2.0, false)
	else:
		var middle: Vector3 = _lane * (_rings[id] as Vector3)
		_say(RINGS[id]["word"], middle + Vector3.UP * 1.2, points >= 100)
		scored.emit(middle, points)
	if match_state.over():
		end_game(false)


func end_game(left: bool) -> void:
	if not playing:
		return
	playing = false
	var total := match_state.score
	var fresh: bool = records.submit_skee(total)
	score_label.text = "GAME OVER   %d" % total if left else "FINAL %d   BEST %d" % [total, records.skee_best()]
	if fresh and total > 0:
		_say("NEW BEST!", hub.socket(PIECE, "score").origin + Vector3.UP * 1.2, true)
	get_tree().create_timer(BEAT_S * 2.0).timeout.connect(func():
		if not playing:
			_show_idle())


func _say(word: String, at: Vector3, big: bool) -> void:
	var label := Label3D.new()
	label.text = word
	label.font = UiFonts.bold()
	label.font_size = 160 if big else 96
	label.pixel_size = 0.012
	label.modulate = Palette.AMBER if big else Palette.LEDGER
	label.outline_modulate = Palette.CHARCOAL
	label.outline_size = 24 if big else 16
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.shaded = false
	label.no_depth_test = true
	label.render_priority = 5
	hub.root.add_child(label)
	label.global_position = at
	label.scale = Vector3.ONE * 0.2
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "scale", Vector3.ONE * (1.3 if big else 1.0), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "position:y", label.position.y + (3.0 if big else 1.8), BEAT_S)
	tween.tween_property(label, "modulate:a", 0.0, 0.6).set_delay(BEAT_S - 0.6)
	tween.chain().tween_callback(label.queue_free)
