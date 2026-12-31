extends SceneTree
# smoke: solo timeout=180s fixed-fps=60
# What dies while it is hidden at the lens is drawn again: its model lives on as a wreck, or in the pool, when the machine
# no longer lists it or is no longer there. The Sinkhole's own Warden, then a machine of the crowd and a big one whose model
# hangs on another node.
# PLANT --plant=lists -> [chaser, dead: every part of its model is drawn again]: only what the machine still lists comes back
# is given back).

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const SINKHOLE := 4
const WHOLE := Vector2(1.0, 0.0)
const STEP_S := 0.02

var _t := T.new("near_lens_wreck_test")
var _game: Game


# Keeps in mind what it was told to draw again. The engine does not say what it draws.
class Watch:
	extends "res://src/combat/near_lens.gd"
	# Not static: then the script would stay in memory after a test that preloads this one.
	var drawn: Dictionary[int, bool] = {}

	func _let_go(id: int) -> void:
		var state: State = _states[id]
		if T.plant_active("--plant=lists"):
			var host := instance_from_id(id) as Enemy if is_instance_id_valid(id) else null
			var listed: Array = host.drawn_parts().map(func(part: Node) -> int: return part.get_instance_id()) if host != null else []
			for ids: Dictionary in [state.hidden, state.told]:
				for part_id: int in ids.keys():
					if not listed.has(part_id):
						ids.erase(part_id)
		for part_id: int in state.hidden:
			drawn[part_id] = true
		super(id)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.force_warden = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	await _warden()
	_game.combat.set_process(false)
	for kind: String in ["chaser", "miniboss"]:
		for freed: bool in [false, true]:
			await _machine(kind, freed)
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _warden() -> void:
	_game.flow.enter_stage(SINKHOLE, Vector3.ZERO, false)
	for i in 6000:
		if _game.ctx.terrain.rows_ready(SINKHOLE) and _game.ctx.terrain.is_ready(SINKHOLE) and _game.flow.state_name() == "stage":
			break
		await physics_frame
	_game.flow.wake_warden()
	for i in 40:
		await physics_frame
	var warden: Enemy = _game.flow.warden
	var body := warden.get_node("HeroWarden") as Node3D
	var near := Watch.new()
	_game.combat.near_lens.clear()
	_game.combat.near_lens = near
	# The ball is held behind him, so that the lens is inside him.
	for i in 240:
		_game.player.reset_to(_middle(body) + Vector3(0.0, 0.0, -4.0), Vector3.ZERO)
		_game.ctx.camera.snap(Vector3.FORWARD, 0.0)
		await process_frame
		if warden.gone_at_lens:
			break
	var parts := body.find_children("*", "GeometryInstance3D", true, false).filter(func(part) -> bool: return near.hides(part))
	_t.check("the Sinkhole's Warden: he is hidden before the last blow", warden.gone_at_lens and parts.size() > 2, "%d parts" % parts.size())
	warden.hp = 0.0
	warden.take_damage(0.0)
	for i in 3:
		await process_frame
	_t.check("the Sinkhole's Warden: his body lies there as a wreck", is_instance_valid(body) and not warden_owns(warden, body))
	_given_back("the Sinkhole's Warden: every part of the wreck", near, parts)


static func _middle(body: Node3D) -> Vector3:
	var box := AABB()
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree() and part.mesh != null:
			var own: AABB = part.global_transform * part.get_aabb()
			box = own if not box.has_surface() else box.merge(own)
	return box.get_center()


static func warden_owns(warden: Variant, body: Node) -> bool:
	return is_instance_valid(warden) and warden.is_ancestor_of(body)


# It dies while it is gone, and its model hangs on another node by then. `freed`: the machine itself is no longer there.
func _machine(kind: String, freed: bool) -> void:
	var case := "%s, %s" % [kind, "freed" if freed else "dead"]
	var ball := Vector3(0.0, 300.0, 0.0)
	var view := Camera3D.new()
	root.add_child(view)
	view.look_at_from_position(ball + Vector3(0.0, 2.0, 20.0), ball)
	var body: Enemy = BakeWarm.kit_of(kind).new()
	_game.add_child(body)
	body.setup(_game.player, null, _game, func() -> bool: return false, 1.0, {"kind": kind})
	body.process_mode = Node.PROCESS_MODE_DISABLED
	body.global_position = view.global_position.move_toward(ball, 3.0)
	body.force_update_transform()
	var near := Watch.new()
	for i in 40:
		near.step([body], view, ball, STEP_S)
	var parts := body.drawn_parts().filter(func(part) -> bool: return near.hides(part))
	_t.check(case + ": it is hidden", near.gone(body) and not parts.is_empty(), "%d parts" % parts.size())
	var wreck := Node3D.new()
	root.add_child(wreck)
	for part: Node in parts:
		part.reparent(wreck)
	if freed:
		body.free()
		near.step([], view, ball, STEP_S)
	else:
		body.withdraw()
		near.step([body], view, ball, STEP_S)
		_t.check(case + ": it is no longer called gone", not body.gone_at_lens)
	_given_back(case + ": every part of its model", near, parts)
	wreck.free()
	view.free()
	await process_frame


func _given_back(case: String, near: Watch, parts: Array) -> void:
	var dark := parts.filter(func(part) -> bool: return near.hides(part) or not near.drawn.has(part.get_instance_id()))
	_t.check(case + " is drawn again", dark.is_empty(), "%d of %d are not" % [dark.size(), parts.size()])
	var thin := parts.filter(func(part) -> bool: return part.get_instance_shader_parameter(NearLens.VALUE) != WHOLE)
	_t.check(case + " has its whole paint", thin.is_empty(), "%d of %d have not" % [thin.size(), parts.size()])
