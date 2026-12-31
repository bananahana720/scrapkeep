# smoke: fixed-fps=90
extends SceneTree

# The gates come up in the picture of the blow that ends the Warden's fight. Nothing they share is made in that picture,
# and what a roll remembers about a part is what the part's row says, in an ordinary run and in a harder one.
# Every paint a gate wears stands in the world before, on a gate nobody sees.
# PLANT --plant-late-mesh -> [every shape a gate wears stood ready]
# PLANT --plant-wrong-bucket -> [a remembered part is the part of the row]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const CraftMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Parts := preload("res://src/build/parts.gd")
const RunTier := preload("res://src/core/run_tier.gd")

const AUTHORED := "res://assets/models/reward_gate.glb"
const SHAPES := ["post", "crossbar", "status_strips", "lock_bar", "lit", "relic_heart", "stripe", "curtain",
	"topper_common", "topper_rare", "topper_relic"]
const OFFERED := ["magnet_coil", "load_dividend", "hot_rivets"]

var t := T.new("gates_ready_test")


class Run extends RefCounted:
	var events := self
	var tier := 0

	func selected_run_tier() -> int:
		return tier


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	await _shapes()
	_remembered()
	quit(t.verdict())


func _shapes() -> void:
	CraftMeshes.reset_for_tests()
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	@warning_ignore("unsafe_method_access")
	game.flow.press_start()
	@warning_ignore("unsafe_method_access")
	game.flow.choose_class(0)
	for i in 30:
		await physics_frame
	var wanted := SHAPES.duplicate()
	if T.plant_active("--plant-late-mesh"):
		wanted.append("never_made")
	var late := wanted.filter(func(shape: String) -> bool: return not CraftMeshes.has_cached_mesh("gate_" + shape))
	@warning_ignore("return_value_discarded")
	t.check("every shape a gate wears stood ready", late.is_empty(), "missing %s" % [late])
	@warning_ignore("return_value_discarded")
	t.check("the authored gate was read before a gate stands", ResourceLoader.has_cached(AUTHORED))
	# The names above are the shapes: a gate that stands up wears no mesh the list does not know.
	var known := SHAPES.map(func(shape: String) -> Mesh: return CraftMeshes.cached_mesh("gate_" + shape, func() -> ArrayMesh: return null))
	@warning_ignore("unsafe_property_access")
	var gates: Node3D = game.build.gates
	var stood: Array[Node] = gates.get_children(true).filter(func(gate: Node) -> bool: return gate not in gates.get_children())
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.check("one gate stands ready, and nobody sees or meets it", stood.size() == 1 and not stood[0].get(&"visible"), str(stood))
	var ready_paints := _paints(stood)
	@warning_ignore("unsafe_method_access")
	game.build.gates.open(OFFERED, game.player.ball_position(), Vector3.FORWARD)
	var strange := []
	var worn := 0
	@warning_ignore("unsafe_method_access")
	for view: MeshInstance3D in game.build.gates.find_children("*", "MeshInstance3D", true, false):
		worn += 1
		# The painted ground follows the slope under its own gate.
		if view.name != &"Chevrons" and not String(view.name).begins_with("Hero") and view.mesh not in known:
			strange.append(view.name)
	@warning_ignore("return_value_discarded")
	t.check("a gate wears only those shapes", worn > 0 and strange.is_empty(), "%d worn, strange %s" % [worn, strange])
	await process_frame
	var fresh := _paints(gates.get_children()).keys().filter(func(paint: String) -> bool: return not ready_paints.has(paint))
	@warning_ignore("return_value_discarded")
	t.check("a gate that stands up wears no paint that is new", ready_paints.size() > 4 and fresh.is_empty(), "%d ready, new %s" % [ready_paints.size(), fresh])
	game.free()
	await process_frame


# The kinds of paint on these gates: what the graphics driver has to read once for all of a kind.
func _paints(on: Array) -> Dictionary:
	var out := {}
	for gate: Node in on:
		for view: Node in gate.find_children("*", "MeshInstance3D", true, false):
			var seen := view as MeshInstance3D
			for i in seen.mesh.get_surface_count():
				var paint := seen.get_active_material(i)
				while paint != null:
					out[_kind(paint)] = true
					paint = paint.next_pass
	return out


func _kind(paint: Material) -> String:
	if paint is ShaderMaterial:
		return "shader %d" % (paint as ShaderMaterial).shader.get_instance_id()
	var plain := paint as BaseMaterial3D
	return "plain %d %d %d %s" % [plain.transparency, plain.cull_mode, plain.shading_mode,
			range(BaseMaterial3D.FEATURE_MAX).map(func(feature: int) -> bool: return plain.get_feature(feature as BaseMaterial3D.Feature))]


func _remembered() -> void:
	var run := Run.new()
	var ids := Parts.ids()
	var fresh := {}
	for tier: int in [RunTier.BASE, RunTier.HARD]:
		run.tier = tier
		for id: String in ids:
			Parts.reset_for_tests()
			Parts.bind_run(run)
			fresh["%d %s" % [tier, id]] = _read(id)
	if T.plant_active("--plant-wrong-bucket"):
		fresh["%d %s" % [RunTier.HARD, OFFERED[0]]] = []
	Parts.reset_for_tests()
	Parts.bind_run(run)
	var wrong := []
	# Twice there and back: what one tier remembered must not answer for the other.
	for tier: int in [RunTier.BASE, RunTier.HARD, RunTier.BASE, RunTier.HARD]:
		run.tier = tier
		for id: String in ids:
			if _read(id) != fresh["%d %s" % [tier, id]]:
				wrong.append(id)
	@warning_ignore("return_value_discarded")
	t.check("a remembered part is the part of the row", wrong.is_empty(), "%d parts, wrong %s" % [ids.size(), wrong])
	Parts.reset_for_tests()


func _read(id: String) -> Array:
	return [Parts.bucket_of(id)] + Parts.KITS.keys().map(func(pilot: String) -> bool: return Parts.in_kit(pilot, id))
