extends SceneTree

# Nothing in the last bowl of the Islands may look like the switch of the fight except the ropes: no guide beacon and no
# lit goal mast, from the way there until the Warden is beaten. The player is still shown where to go.
# PLANT --plant-beacon -> [no beacon stands in the bowl, seen from in the bowl]
# PLANT --plant-mast -> [no goal mast stands in the bowl, seen from far away], [no goal mast stands in the bowl, seen from before the bowl]
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 5
# On the way there, on the last deck before the bowl, in the bowl and beside the Warden.
const PLACES := {"far away": Vector2(0, -400), "before the bowl": Vector2(-60, 60), "in the bowl": Vector2(-70, 440), "under the mountain": Vector2(6, 508)}

var t := T.new("island_bowl_signs_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	StageLocks.active = false
	seed(1)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 20:
		await physics_frame
	_game.flow.force_warden = true
	_game.ctx.calm = true
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 600:
		await physics_frame
		if i > 60 and is_instance_valid(_game.flow.warden):
			break
	var warden = _game.flow.warden
	if t.check("the Islands' Warden waits", is_instance_valid(warden) and warden.mount_driver is Islands):
		if T.plant_active("--plant-beacon"):
			_game.flow.beacon.visible = true
		if T.plant_active("--plant-mast"):
			warden.set_meta("hides_goal_mast", false)
		for place: String in PLACES:
			await _look(place, PLACES[place])
	_game.free()
	quit(t.verdict())


func _look(place: String, at: Vector2) -> void:
	_game.player.reset_to(Vector3(at.x, _game.ctx.terrain.height(at.x, at.y) + 1.05, at.y), Vector3.ZERO)
	_game.run.hp = _game.run.max_hp
	for i in 6:
		await physics_frame
	var markers = _game.hud.edge_markers
	markers._process(0.1)
	t.check("no beacon stands in the bowl, seen from %s" % place, not _game.flow.beacon.is_visible_in_tree())
	t.check("no goal mast stands in the bowl, seen from %s" % place, not _game.world.goal_mast.is_visible_in_tree())
	t.check("the way is still shown, %s" % place, not markers.targets().is_empty())
