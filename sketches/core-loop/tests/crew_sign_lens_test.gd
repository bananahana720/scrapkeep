extends SceneTree

# A crew's big sign makes room for the lens by the rule of the bet crate (src/world/lens_room.gd): all of it, its lamp and
# lit paper too, by distance alone. A stake beside a pickup stays.
# PLANT --plant-stays -> [nothing of it is drawn near the lens]
# PLANT --plant-gone -> [all of it is drawn from farther away]
# PLANT --plant-paper -> [every piece knows how to go]

const T := preload("res://tests/support/t.gd")
const LensRoom := preload("res://src/world/lens_room.gd")
const CrewSign := preload("res://src/world/crew_sign.gd")
const Palette := preload("res://src/core/palette.gd")
const CUT_AWAY := preload("res://assets/shaders/clear_view_prop.gdshader")
const NEAR_M := CrewSign.LENS_M.x - 0.1
const FAR_M := CrewSign.LENS_M.y + 0.2
# From the middle of the picture to its edge, below it and before it.
const EDGES := {"steel": Vector2(CrewSign.WIDTH_M * 0.65, 0.1), "boards": Vector2(CrewSign.WIDTH_M * 0.575, CrewSign.WIDTH_M * 0.575)}

var _t := T.new("crew_sign_lens_test")
var _lens := Camera3D.new()


func _initialize() -> void:
	if T.plant_active("--plant-stays"):
		_plant("1.0 - smoothstep(", "0.0 * smoothstep(")
	if T.plant_active("--plant-gone"):
		_plant("1.0 - smoothstep(", "1.0 - 0.0 * smoothstep(")
	_run.call_deferred()


func _plant(was: String, now: String) -> void:
	var code := LensRoom as GDScript
	assert(code.source_code.contains(was))
	code.source_code = code.source_code.replace(was, now)
	code.reload()


func _run() -> void:
	root.add_child(_lens)
	_lens.make_current()
	for style: String in EDGES:
		await _style(style)
	var stake: Node3D = CrewSign.make("cross", Color.WHITE, 1.0, 2.0)
	root.add_child(stake)
	_lens.global_position = Vector3(0.0, 2.0, 1.0)
	await _ticks(3)
	_t.check("a stake stays whole beside the lens", _fades(stake).all(func(fade: float) -> bool: return fade == 0.0))
	stake.free()
	quit(_t.verdict())


func _style(style: String) -> void:
	var post: Node3D = CrewSign.make("skull", Palette.LEDGER_CREAM, CrewSign.WIDTH_M, CrewSign.CENTRE_M, {"sign": style})
	root.add_child(post)
	post.flag("cross")
	if T.plant_active("--plant-paper"):
		(post.find_child("Lamp", true, false) as MeshInstance3D).material_override = StandardMaterial3D.new()
	_t.check("%s: every piece knows how to go" % style, _pieces(post).all(func(view: MeshInstance3D) -> bool:
		return view.material_override is ShaderMaterial and (view.material_override as ShaderMaterial).shader == CUT_AWAY))
	var edge: Vector2 = EDGES[style]
	for way: String in ["below", "before"]:
		for step: Array in [[NEAR_M, 1.0, "nothing of it is drawn near the lens"], [FAR_M, 0.0, "all of it is drawn from farther away"]]:
			var off := Vector3.DOWN * (edge.x + float(step[0])) if way == "below" else Vector3.BACK * (edge.y + float(step[0]))
			_lens.global_position = Vector3.UP * CrewSign.CENTRE_M + off
			await _ticks(3)
			var fades := _fades(post)
			_t.check("%s, %s: %s" % [style, way, step[2]], fades.size() > 5 and fades.all(func(fade: float) -> bool: return fade == step[1]), str(fades))
	_lens.global_position = Vector3.UP * CrewSign.CENTRE_M + Vector3.BACK * (edge.y + NEAR_M)
	await _ticks(3)
	post.flag("disc")
	_t.check("%s: a flag hung up while it is gone does not show" % style, _fades(post).all(func(fade: float) -> bool: return fade == 1.0))
	post.free()


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _pieces(post: Node3D) -> Array:
	return post.find_children("*", "MeshInstance3D", true, false)


func _fades(post: Node3D) -> Array:
	return _pieces(post).map(func(view: MeshInstance3D) -> float:
		var fade: Variant = view.get_instance_shader_parameter("rout_fade")
		return 0.0 if fade == null else float(fade))
