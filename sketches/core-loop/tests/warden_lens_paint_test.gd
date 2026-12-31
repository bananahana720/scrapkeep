# smoke: timeout=120s fixed-fps=60
extends SceneTree
# guards: src/presentation/hero_assets.gd
# The fallen swarm Warden fades where the lens comes near. All he wears then is asked of the driver as he is built,
# so the picture in which the lens reaches him waits for nothing.
# Planted: hero_assets.gd without _ask_lens_paint -> FAIL on "all he wears near the lens was asked for".
# Planted: LensPaint that keeps no paints -> FAIL on "the engine reports no lost paint".

const Game := preload("res://src/game.gd")
const Warden := preload("res://src/combat/warden.gd")
const Materials := preload("res://tools/code_materials.gd")
const T := preload("res://tests/support/t.gd")
const AWAY := Vector3(60.0, 6.0, 0.0)
const FALLS_FRAMES := 480
const IN_A_ROW := 6
const BETWEEN_FRAMES := 45

var _t := T.new("warden_lens_paint_test")


class ErrorLog extends Logger:
	var lost_paint := 0

	func _log_error(_function: String, _file: String, _line: int, code: String, _rationale: String, _editor_notify: bool,
			_error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if code.contains("material") and code.contains("null"):
			lost_paint += 1


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("return_value_discarded", "unsafe_method_access")


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(1)
	for i in 30:
		await physics_frame
	game.run.set_max_hp(99999.0)
	var reports := ErrorLog.new()
	OS.add_logger(reports)
	for i in IN_A_ROW:
		var earlier := _build(game)
		for picture in BETWEEN_FRAMES:
			await process_frame
		earlier.queue_free()
		await process_frame
	_t.eq("several in one game, and the engine reports no lost paint", reports.lost_paint, 0)
	OS.remove_logger(reports)
	var warden := _build(game)
	var dresser: Node = game.presentation.hero_assets
	var asked := {}
	var rec := {}
	for i in 30:
		if asked.is_empty():
			asked = _kinds(dresser, true)
			rec = dresser.warden_of(warden)
		await process_frame
	_t.check("he is asked for as he is built", not asked.is_empty())
	_t.eq("and nothing of that stays", _kinds(dresser, true).size(), 0)
	if not _t.check("he wears his body", rec.has("body")):
		quit(_t.verdict())
		return
	var body: Node3D = rec.body
	warden.give_out()
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.make_current()
	for i in FALLS_FRAMES:
		if rec.has("open") or not is_instance_valid(body):
			break
		lens.global_position = body.global_position + Vector3.UP * 3.0
		await process_frame
	if _t.check("the lens reaches him where he lies", rec.has("open") and is_instance_valid(body)):
		var worn := _kinds(body, false)
		var late := worn.keys().filter(func(kind: String) -> bool: return not asked.has(kind))
		_t.check("he wears more than one kind of mesh", worn.size() > 1)
		_t.eq("all he wears near the lens was asked for", late, [])
	game.queue_free()
	await process_frame
	quit(_t.verdict())


func _build(game: Game) -> Warden:
	var warden := Warden.new()
	game.ctx.root.add_child(warden)
	warden.global_position = game.player.shown_position() + AWAY
	var spec: Dictionary = game.ctx.spawner.fleet.dress("warden", {"family": "swarm", "stage": 4, "plating": 90.0, "hp": 650.0, "reach": 30.0})
	spec.merge({"harpoon_anchor": true, "family": "swarm", "mounting": "sinkhole", "variant": ""}, true)
	warden.setup(game.player, game.ctx.terrain, game.ctx.root, Callable(game.flow, "in_play"), 1.0, spec)
	return warden


# Every kind of mesh and lens paint under `top`: of the views that only ask, or of the others.
func _kinds(top: Node, asking: bool) -> Dictionary:
	var out := {}
	for part: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
		if part.name.begins_with("LensPaint") != asking or part.is_queued_for_deletion() or not part.mesh is ArrayMesh:
			continue
		for i in part.mesh.get_surface_count():
			var paint := part.get_active_material(i) as BaseMaterial3D
			if paint != null and paint.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER:
				var mesh: ArrayMesh = part.mesh
				out["%s %x bends %s" % [Materials.kind_of(Materials.bare(paint)), mesh.surface_get_format(i), part.skin != null]] = true
	return out
