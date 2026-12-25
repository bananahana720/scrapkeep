extends SceneTree
# smoke: fixed-fps=60

# A machine may strike only once the player has had it in view for a moment itself (combat/enemy.gd, "arrival_state").
#   alone   of a pack of two, one before the camera and one behind it, the first is let in and the second is not;
#   turned  the second is let in once it stands before the camera too.
# With the sight asked once for a whole pack, as it was, [the one behind is not let in by its mate] is red.

const Game := preload("res://src/game.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const PACK := 7
const AWAY_M := 30.0
const WAIT_S := 2.0 * Enemy.ARRIVAL_LEAD_S

var t := T.new("arrival_seen_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 30:
		await physics_frame
	var front := _machine(1.0)
	var behind := _machine(-1.0)
	await _wait()
	t.eq("the one in view is let in", front.get_meta("arrival_state"), "live")
	t.eq("the one behind is not let in by its mate", behind.get_meta("arrival_state"), "entering")
	behind.global_position = _spot(1.0) + Vector3.UP
	await _wait()
	t.eq("it is once it has been in view itself", behind.get_meta("arrival_state"), "live")
	game.free()
	quit(t.verdict())


func _spot(side: float) -> Vector3:
	var cam: Camera3D = game.camera.cam
	var ahead := Vector3(-cam.global_basis.z.x, 0.0, -cam.global_basis.z.z).normalized()
	return game.player.shown_position() + ahead * AWAY_M * side + Vector3.UP * 2.0


func _machine(side: float) -> Node3D:
	var enemy: Node3D = game.combat.spawn_enemy("chaser", _spot(side))
	enemy.set_meta("pack_seq", PACK)
	return enemy


func _wait() -> void:
	for i in ceili(WAIT_S * Engine.physics_ticks_per_second):
		await physics_frame
