extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const MindGloves := preload("res://src/boss/mind_gloves.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const BossHarness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")

# A part of a boss that the camera is inside of is not drawn. When that rule ends, in whatever way, every part it took is
# drawn again on the layers it had, under parents that show. A part that somebody else hid stays hidden.
#
# Evidence limit: layers, visibility and the fade number of the real nodes. Nothing is drawn.

var _t := T.new("boss_parts_drawn_again_test")
var _tick := 1.0 / Engine.physics_ticks_per_second
var _lens: Camera3D


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	_lens = Camera3D.new()
	root.add_child(_lens)
	_owners()
	_gloves()
	await _mind()
	await _brindle()
	quit(_t.verdict())


# Every mesh under `at` that is drawn now, with its layers.
static func _drawn(at: Array) -> Dictionary:
	var out := {}
	for part in at:
		if is_instance_valid(part) and part.layers != 0 and _shows(part):
			out[part] = part.layers
	return out


# Asked of each parent by hand, so that it also holds for a part whose arena has just left the tree.
static func _shows(part: Node) -> bool:
	while part != null:
		if part is Node3D and not part.visible:
			return false
		part = part.get_parent()
	return true


static func _meshes(at: Node) -> Array:
	return at.find_children("*", "MeshInstance3D", true, false)


# `before` is what was drawn. The lens has taken some of it, `end` ends the rule.
func _ends(label: String, parts: Array, before: Dictionary, end: Callable) -> void:
	var taken := before.keys().filter(func(part): return part.layers == 0)
	_t.check(label + ": the lens inside takes parts away", not taken.is_empty(), "%d of %d" % [taken.size(), before.size()])
	end.call()
	var after := _drawn(parts)
	var missing := taken.filter(func(part): return not is_instance_valid(part) or after.get(part, 0) != before[part])
	_t.check(label + ": every one is drawn again", missing.is_empty(), "%d missing" % missing.size())


func _into(part: MeshInstance3D) -> void:
	_lens.make_current()
	_lens.global_position = part.global_transform * part.mesh.get_aabb().get_center()


func _box() -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = BoxMesh.new()
	view.layers = 5
	root.add_child(view)
	return view


func _owners() -> void:
	var far := Vector3.RIGHT * 50.0
	var holder := Node3D.new()
	root.add_child(holder)
	var ours := _box()
	var hidden_before := _box()
	hidden_before.layers = 0
	var hidden_since := _box()
	var set_since := _box()
	var under := _box()
	under.reparent(holder)
	var gone := _box()
	var all := [ours, hidden_before, hidden_since, set_since, under, gone]
	BossModel.clear_around(all, Vector3.ZERO)
	_t.check("the rule takes what the lens is in", all.all(func(view): return view.layers == 0))
	hidden_since.visible = false
	holder.visible = false
	set_since.layers = 2
	gone.free()
	BossModel.give_back(all)
	_t.eq("a part comes back on its own layers", ours.layers, 5)
	_t.eq("a part without layers before stays so", hidden_before.layers, 0)
	_t.check("a part that somebody hid since stays hidden", not hidden_since.visible and not _shows(hidden_since))
	_t.check("and so does one under a hidden parent", not holder.visible and not _shows(under))
	_t.eq("layers set since stay", set_since.layers, 2)
	ours.layers = 0
	BossModel.give_back([ours])
	BossModel.clear_around([ours], far)
	_t.eq("what was given back once is not given back again", ours.layers, 0)
	ours.layers = 5
	BossModel.clear_around([ours], Vector3.ZERO)
	BossModel.clear_around([ours], far)
	_t.eq("a lens that leaves gives it back", ours.layers, 5)
	ours.layers = 0
	BossModel.clear_around([ours], far)
	_t.eq("and a part hidden after that stays hidden", ours.layers, 0)
	holder.free()
	for view in [ours, hidden_before, hidden_since, set_since]:
		view.free()


func _gloves() -> void:
	var ends := {
		"gloves leave": func(gloves): root.remove_child(gloves),
		"gloves without a camera": func(gloves):
			_lens.clear_current(false)
			gloves._process(_tick),
	}
	for label: String in ends:
		var gloves := MindGloves.new()
		root.add_child(gloves)
		for i in 180:
			gloves.step(_tick, MindGuard.SIDES, MindGuard.GLOVES, false, false)
		var parts := _meshes(gloves.find_child("GloveModel", true, false))
		var before := _drawn(parts)
		_into(before.keys()[0])
		gloves._process(_tick)
		_ends(label, parts, before, ends[label].bind(gloves))
		gloves.free()


func _game() -> Node:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.player.source = Intent.Scripted.new()
	return game


func _mind() -> void:
	var ends := {
		"the camera cuts far away": func(_mod, dress):
			_lens.global_position += Vector3.UP * 200.0
			dress._process(_tick),
		"no camera": func(_mod, dress):
			_lens.clear_current(false)
			dress._process(_tick),
		"the dress is taken off": func(mod, dress): mod.remove_child(dress),
		"the dress is freed": func(_mod, dress): dress.free(),
		"its module goes": func(_mod, dress):
			dress.module = null
			dress._physics_process(_tick)
			dress.get_parent().remove_child(dress),
		"the arena is left": func(mod, _dress): mod.exit_arena(),
	}
	for label: String in ends:
		var game = await _game()
		Harness.boot(game)
		Harness.enter_world(game, 3)
		for i in 5:
			await physics_frame
		var mod = Harness.module(game, 3)
		var dress = mod.find_child("MindDress", true, false)
		var kit: Node3D = dress.kit
		# As after the last blow: the machine stays on the floor of its arena.
		dress.lay_down()
		_t.check(label + ": the kit is on the arena's floor", kit.get_parent() == mod.pad)
		var parts := _meshes(kit)
		var before := _drawn(parts)
		_into(kit.find_child("ClockYoke", true, false))
		dress._process(_tick)
		_ends(label, parts, before, ends[label].bind(mod, dress))
		if is_instance_valid(dress) and dress.get_parent() == null:
			dress.free()
		game.free()
		await process_frame


func _brindle() -> void:
	var ends := {
		"Brindle's view leaves": func(_boss, view): view.get_parent().remove_child(view),
		"Brindle's view is freed": func(_boss, view): view.free(),
		"Brindle's view without a player": func(boss, view):
			view.bind(boss.arena, null, boss.ship)
			view._process(_tick),
		"Brindle's arena is left": func(boss, _view): boss.exit_arena(),
	}
	for label: String in ends:
		var game = await _game()
		BossHarness.start_run(game)
		BossHarness.enter(game, Vector3(18.0, 0.0, 0.0))
		for i in 3:
			await physics_frame
		var boss = game.boss
		var view = boss.works.get_node("Sightline")
		var ship = boss.ship
		var hull := ship.model.find_child("Hull", true, false) as MeshInstance3D
		var parts := _meshes(ship)
		var before := _drawn(parts)
		# Between the lens and the rider who falls after the win.
		var rider := Node3D.new()
		boss.arena.add_child(rider)
		for other in get_nodes_in_group("brindle_rout_focus"):
			other.remove_from_group("brindle_rout_focus")
		rider.add_to_group("brindle_rout_focus")
		var plate := MeshInstance3D.new()
		plate.mesh = BoxMesh.new()
		(plate.mesh as BoxMesh).size = Vector3(40.0, 40.0, 0.1)
		plate.material_override = ClearViewProps.material(StandardMaterial3D.new())
		boss.arena.add_child(plate)
		view.guard(plate)
		_into(hull)
		view.rout = true
		rider.global_position = _lens.global_position + Vector3.FORWARD * 14.0
		plate.global_position = _lens.global_position + Vector3.FORWARD * 7.0
		view.clear_view(_lens, hull.global_transform * hull.get_aabb().get_center())
		_t.check(label + ": what stands before the rider is thinned", float(plate.get_instance_shader_parameter("rout_fade")) > 0.5)
		_ends(label, parts, before, ends[label].bind(boss, view))
		_t.check(label + ": and is solid again", is_zero_approx(plate.get_instance_shader_parameter("rout_fade")))
		if is_instance_valid(view) and view.get_parent() == null:
			view.free()
		game.free()
		await process_frame
