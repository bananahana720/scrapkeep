extends SceneTree

# Rule: what is hung on a machine for a moment makes it look at that one thing, not at all its parts again. Its lists of
# parts are at any time those a search of the whole body would give: what lights up at a hit, what opens for the ball,
# what is drawn.
# PLANT --plant-search -> [bola_thrower: a scrape costs one look], [chaser: a scrape costs one look], [hooker: a scrape costs one look], [mag_trapper: a scrape costs one look], [pit_jaw: a scrape costs one look], [plated_brute: a scrape costs one look], [reactor_relic: a scrape costs one look], [the Warden: a scrape costs one look]: every new part starts a search of the whole body
# PLANT --plant-deaf -> [bola_thrower: what came is on the lists], [chaser: what came is on the lists], [hooker: what came is on the lists], [mag_trapper: what came is on the lists], [pit_jaw: what came is on the lists], [plated_brute: what came is on the lists], [reactor_relic: what came is on the lists], [the Warden: what came is on the lists]: a machine does not hear that a part came
const Game := preload("res://src/game.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const KINDS := ["chaser", "plated_brute", "mag_trapper", "bola_thrower", "hooker", "reactor_relic", "pit_jaw"]
const SCRAPES := 10

var _t := T.new("parts_looked_at_once_test")
var _game
var _paint: Material


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_paint = EnemyModelKit.shared_archetype_material("parts_probe", {"roughness": 0.5})
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 30:
		await physics_frame
	var at: Vector3 = _game.player.shown_position() + Vector3(20.0, 0.0, 0.0)
	for kind: String in KINDS:
		var body := _game.combat.spawn_enemy(kind, at) as Enemy
		at += Vector3(0.0, 0.0, 6.0)
		await physics_frame
		await _probe(kind, body)
		body.free()
	await _probe("the Warden", _game.flow.warden)
	_game.free()
	await process_frame
	quit(_t.verdict())


func _probe(label: String, body: Enemy) -> void:
	_settle(body)
	if T.plant_active("--plant-search"):
		body.child_entered_tree.connect(func(_part: Node) -> void: body.sync_shader_instances(true))
	if T.plant_active("--plant-deaf"):
		for link in body.child_entered_tree.get_connections():
			if link["callable"].get_object() == body:
				body.child_entered_tree.disconnect(link["callable"])
	var parts := body.find_children("*", "Node3D", true, false).size()
	_same(label + ": before", body)
	var looked := body.parts_looked_at
	for i in SCRAPES:
		var scrape := _box(null)
		body.add_child(scrape)
		_settle(body)
		if i == 0:
			_t.check(label + ": what came is on the lists", body.drawn_parts().has(scrape) and body.hull_parts().has(scrape))
		scrape.free()
		_settle(body)
	var cost := body.parts_looked_at - looked
	_t.check(label + ": a scrape costs one look", cost <= SCRAPES, "%d looks for %d scrapes on %d parts" % [cost, SCRAPES, parts])
	_same(label + ": after the scrapes", body)

	# A rig with a part that lights up below it, and one hung on that later.
	var rig := Node3D.new()
	var lamp := _box(_paint)
	rig.add_child(lamp)
	body.visual_root().add_child(rig)
	_same(label + ": a rig came", body)
	_t.check(label + ": its lamp lights up at a hit", body.shader_instances().has(lamp))
	var late := _box(_paint)
	lamp.add_child(late)
	lamp.add_child(_box(null))
	_same(label + ": more hung on it", body)
	# Taken off and put back before anybody asks, and once with somebody asking in between.
	body.visual_root().remove_child(rig)
	body.visual_root().add_child(rig)
	_same(label + ": off and on", body)
	body.visual_root().remove_child(rig)
	_settle(body)
	_t.check(label + ": what went is off the lists", not body.drawn_parts().has(late))
	body.visual_root().add_child(rig)
	_same(label + ": on again", body)
	# The whole machine leaves the park and comes back with one part more.
	var home := body.get_parent()
	home.remove_child(body)
	var packed := _box(null)
	body.add_child(packed)
	home.add_child(body)
	_same(label + ": out of the park and back", body)
	packed.free()
	rig.free()
	_same(label + ": all of it gone", body)
	await physics_frame
	_same(label + ": one step later", body)


func _settle(body: Enemy) -> void:
	body.shader_instances()
	body.hull_parts()


func _same(label: String, body: Enemy) -> void:
	_settle(body)
	var lights := body.shader_instances()
	var drawn := body.find_children("*", "GeometryInstance3D", true, false)
	var hull := drawn.filter(func(part: Node) -> bool: return part is MultiMeshInstance3D or part is MeshInstance3D and not lights.has(part))
	var lit := drawn.filter(func(part: Node) -> bool: return part is MeshInstance3D and _lights_up(part))
	var wrong := PackedStringArray()
	if not _alike(body.drawn_parts(), drawn):
		wrong.append("drawn %d, should be %d" % [body.drawn_parts().size(), drawn.size()])
	if not _alike(body.hull_parts(), hull):
		wrong.append("hull %d, should be %d" % [body.hull_parts().size(), hull.size()])
	if not _alike(lights.filter(func(part: Node) -> bool: return body.is_ancestor_of(part)), lit):
		wrong.append("lights %d, should be %d" % [lights.size(), lit.size()])
	_t.check(label + ", its lists are right", wrong.is_empty(), ", ".join(wrong))


func _lights_up(part: MeshInstance3D) -> bool:
	for i in part.mesh.get_surface_count() if part.mesh != null else 0:
		var paint := part.get_active_material(i) as ShaderMaterial
		if paint != null and EnemyModelKit.uses_sightline(paint.shader):
			return true
	return false


func _alike(a: Array, b: Array) -> bool:
	return a.size() == b.size() and a.all(func(part: Node) -> bool: return b.has(part))


func _box(paint: Material) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = BoxMesh.new()
	out.material_override = paint
	return out
