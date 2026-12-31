# smoke: solo timeout=300s
extends SceneTree
# The ending's far lands are brought in while the last boss stands: not in the fight's first seconds, spread
# over the fall when the boss goes early, given back on a death, and brought again after a quit. A win
# that had them unpacks nothing on the main thread.
# Planted by hand: EndingPrep.QUIET_S = 0.0 -> FAIL on the quiet start
# Planted by hand: FarLand.start not reading _ahead -> FAIL on "unpacked on the main thread"
# Planted by hand: EndingPrep without the player_died connection -> FAIL on "a death gives everything back"
# Planted by hand: EndingAhead.let_go keeping its sequence -> FAIL on "a death takes the half-built pictures away"
# Planted by hand: EndingPrep without the boss_defeated connection -> FAIL on "a boss that falls early"
# Planted by hand: EndingAhead.take_sequence returning null -> FAIL on "stood before the win", "the win itself adds" and "a third of the time"
# Planted by hand: ending_prep.gd without its time_scale line -> FAIL on "slow motion"
# Planted by hand: EndingSequence._set_worlds without picture.visible = false -> FAIL on "keeps its scans"
# Planted by hand: a picture's piece left out in setting() when set out ahead -> FAIL on "the same as built at once"
# Planted by hand: EndingSequence.set_out_step finishing the list -> FAIL on "more than one piece" and "bigger than one model"
# Planted by hand: EndingAhead._bring claiming two files -> FAIL on "more than one file"
# Planted by hand: RadioDeck.setup without MusicCredit.read_ahead -> FAIL on "read by a worker" and "no music manifest"
# Planted by hand: EndingSequence._build_stage without msaa_3d -> FAIL on "the smoothing the engine"
# Planted by hand: EndingAhead.release not releasing the far lands -> FAIL on "a quit leaves nothing"

const Game := preload("res://src/game.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const EndingPrep := preload("res://src/ui/ending_prep.gd")
const EndingAhead := preload("res://src/ui/ending_ahead.gd")
const EndingSequence := preload("res://src/ui/ending_sequence.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://ending_prep_test/"
const PATH := DIR + "run.json"
# The biggest piece had 78 nodes and the win 203 when this was written; the three pictures together have over 2000.
const PIECE_NODES := 150
const WIN_NODES := 350

var _t := T.new("ending_prep_test")
var _game
# The most that one tick of the last fight took on, and where each count stood a tick ago.
var _most := {"files": 0, "pieces": 0, "nodes": 0}
var _was := {"files": 0, "pieces": 0, "nodes": 0}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = PATH
	root.add_child(_game)
	await _frames(2)


func _prep():
	return _game.screens.get_node("EndingPrep")


func _arena() -> void:
	_game.flow.enter_stage(_game.ctx.stages.COUNT, Vector3(0.0, 0.0, 14.0), false)
	_game.flow.enter_boss(Vector3(15.0, 0.0, 0.0))
	await _frames(5)


# Seconds of the fight, without playing them.
func _fight(seconds: float) -> void:
	_prep()._physics_process(seconds)


func _all_unpacked() -> bool:
	if FarLand.brought_ahead().size() != EndingAhead.maps().size():
		return false
	return EndingAhead.maps().all(func(map: String) -> bool: return FarLand.bring_ahead(map))


# `ticks` stays below the quiet start where the fight's own clock must not be what brought them.
func _wait_for_all(ticks := 3600) -> bool:
	for i in ticks:
		if _all_unpacked():
			return true
		await physics_frame
	return false


func _until(done: Callable, ticks := 3600) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return false


func _counts() -> Dictionary:
	var ahead: EndingSequence = _prep().sequence_ahead()
	return {"files": _prep().held(), "pieces": ahead.pieces_done() if ahead != null else 0, "nodes": _nodes(ahead) if ahead != null else 0}


func _nodes(node: Node) -> int:
	var sum := 1
	for child in node.get_children(true):
		sum += _nodes(child)
	return sum


# Work instead of time: a busy machine makes a step longer, never bigger.
func _weigh() -> void:
	var now := _counts()
	for kind: String in now:
		_most[kind] = maxi(_most[kind], now[kind] - _was[kind])
	_was = now


# The same ending built at once, with every file in hand: as today, and the measure for the time it takes.
func _compare(seq: EndingSequence) -> void:
	var fresh := EndingSequence.new()
	_game.screens.add_child(fresh)
	fresh.start(_game, {}, true)
	_t.check("the pictures cost the win less than a third of the time", seq.prepare_usec * 3 < fresh.prepare_usec, "%d and %d usec" % [seq.prepare_usec, fresh.prepare_usec])
	var one := _looks(seq.viewport)
	var other := _looks(fresh.viewport)
	_t.check("there is something to compare", one.size() > 1500, str(one.size()))
	var at := 0
	while at < mini(one.size(), other.size()) and one[at] == other[at]:
		at += 1
	_t.check("they are the same as built at once, in the same order", one == other,
		"" if one == other else "%d and %d nodes, first at %d: %s | %s" % [one.size(), other.size(), at, one[mini(at, one.size() - 1)], other[mini(at, other.size() - 1)]])
	fresh.free()


# Every node from top to bottom with what shows of it.
func _looks(node: Node) -> Array[String]:
	var said := "%s %s" % [node.get_class(), "" if "@" in node.name else String(node.name)]
	if node is Node3D:
		said += " %s %s" % [node.visible, node.transform]
	if node is GeometryInstance3D:
		said += " %d %d %s" % [node.layers, node.cast_shadow, _paint(node.material_override)]
	if node is MeshInstance3D and node.mesh != null:
		said += " %s %s" % [node.mesh.resource_path, node.mesh.get_aabb()]
		for i in node.get_surface_override_material_count():
			said += _paint(node.get_surface_override_material(i))
	if node is MultiMeshInstance3D:
		said += " %d %s" % [node.multimesh.instance_count, node.multimesh.mesh.resource_path]
	if node is Light3D:
		said += " %s %s" % [node.light_color, node.light_energy]
	var all: Array[String] = [said]
	for child in node.get_children():
		all.append_array(_looks(child))
	return all


func _paint(material: Material) -> String:
	if material is ShaderMaterial:
		return " %s %s" % [material.resource_name, material.shader.resource_path]
	if material is BaseMaterial3D:
		return " %s %s %s" % [material.resource_name, material.albedo_color, material.roughness]
	return " -"


func _start() -> void:
	await _boot()
	@warning_ignore("return_value_discarded")
	_t.check("the music manifests are read by a worker while the game starts", await _until(MusicCredit.all_read))
	MusicCredit.read_in_place = 0
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _frames(3)


func _run() -> void:
	await _start()
	await _arena()
	_fight(16.0)
	await _frames(120)
	_t.eq("nothing is brought in during the fight's first 18 seconds", FarLand.brought_ahead().size() + _prep().held(), 0)
	_fight(5.0)
	_t.check("after it, every far land of the ending arrives", await _wait_for_all(), str(FarLand.brought_ahead()))
	_t.eq("every file asked for is there", EndingAhead.files().filter(func(path: String) -> bool: return not ResourceLoader.exists(path)), [])
	_t.check("the files are asked for", await _until(func() -> bool: return _prep().held() == EndingAhead.files().size()))
	_t.eq("with the ground scans and the models", _prep().held(), EndingAhead.files().size())

	_game.events.player_died.emit()
	for i in 600:
		if FarLand.brought_ahead().is_empty() and _prep().held() == 0:
			break
		await physics_frame
	_t.eq("a death gives everything back", FarLand.brought_ahead().size() + _prep().held(), 0)

	await _arena()
	_fight(EndingPrep.QUIET_S + 1.0)
	_t.check("another try gets as far as the first piece", await _until(func() -> bool: return _counts().pieces > 0))
	var half: EndingSequence = _prep().sequence_ahead()
	_t.check("and more are still to come", half.pieces_left() > 0)
	_game.events.player_died.emit()
	var was: WeakRef = weakref(half)
	_t.check("a death takes the half-built pictures away", await _until(func() -> bool: return was.get_ref() == null and _prep().sequence_ahead() == null, 600))
	_t.check("and what they were built from", await _until(func() -> bool: return FarLand.brought_ahead().is_empty() and _prep().held() == 0, 600))

	await _arena()
	physics_frame.connect(_weigh)
	_fight(EndingPrep.QUIET_S + 1.0)
	_t.check("the second try brings them again", await _wait_for_all(), str(FarLand.brought_ahead()))
	_t.eq("and each of them once", FarLand.brought_ahead().size(), EndingAhead.maps().size())

	var in_place: int = FarLand.unpacked_in_place
	_t.check("the pictures begin to stand", await _until(func() -> bool: return _prep().sequence_ahead() != null))
	var ahead: EndingSequence = _prep().sequence_ahead()
	# Headless makes no pipelines, so there is nothing to count here. Drawn, any other smoothing than the project's made 130
	# of them while the three pictures waited, and this one none.
	_t.eq("their view has the smoothing the engine makes pipelines ahead for", ahead.viewport.msaa_3d, ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d"))
	var ground: RefCounted = WorldSurface.active()
	Engine.time_scale = 0.5
	await _frames(3)
	var left := ahead.pieces_left()
	await _frames(20)
	_t.eq("nothing is built in slow motion", ahead.pieces_left(), left)
	Engine.time_scale = 1.0
	_t.check("the pictures stand before the win", await _until(_prep().is_set_out))
	_t.check("the park keeps its scans meanwhile", WorldSurface.active() == ground)
	_t.check("and nobody sees them", not ahead.is_visible_in_tree() and not ahead.worlds.any(func(picture: Node3D) -> bool: return picture.visible))

	physics_frame.disconnect(_weigh)
	_weigh()
	_t.check("no tick of the fight asks for more than one file or builds more than one piece", _most.files == 1 and _most.pieces == 1, str(_most))
	_t.check("and no piece is bigger than one model", _most.nodes > 0 and _most.nodes <= PIECE_NODES, "%d nodes" % _most.nodes)
	_game.events.boss_defeated.emit()
	_game.flow.physics_step(_game.flow.VICTORY_SECONDS + _game.flow.victory_veil + _game.flow.WIN_TELL_CAP + 0.01)
	var seq = _game.screens.ending_sequence
	_t.check("the win opens the ending", is_instance_valid(seq))
	_t.eq("nothing was unpacked on the main thread, in the fight or at the win", FarLand.unpacked_in_place, in_place)
	_t.eq("and it holds what was brought in", FarLand.brought_ahead().size(), 0)
	_t.check("the ending on the screen is the one that stood before the win", seq == ahead and seq.built_late == 0, "%d pieces built late" % seq.built_late)
	var late: int = _nodes(seq) - int(_was.nodes)
	_t.check("the win itself adds only the ball, the crew and the words", late > 0 and late <= WIN_NODES, "%d nodes" % late)
	_t.eq("and no music manifest was read on the main thread, in the fight or at the win", MusicCredit.read_in_place, 0)
	_compare(seq)
	for i in 600:
		if _prep().held() == 0:
			break
		await physics_frame
	_t.eq("the files asked for ahead are let go once the pictures stand", _prep().held(), 0)
	_game.free()
	await _frames(2)

	# A boss that falls inside the quiet start.
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
	await _start()
	await _arena()
	_fight(2.0)
	_game.events.boss_defeated.emit()
	_t.check("a boss that falls early still has them brought during the fall", await _wait_for_all(int((EndingPrep.QUIET_S - 6.0) * Engine.physics_ticks_per_second)), str(FarLand.brought_ahead()))
	_game.free()
	await _frames(2)

	# A quit in the fight and Continue.
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)
	FarLand.reset_for_tests()
	await _start()
	await _arena()
	_fight(EndingPrep.QUIET_S + 1.0)
	_t.check("a quit can come while they are on their way", await _until(func() -> bool: return not FarLand.brought_ahead().is_empty()))
	_game.free()
	_t.eq("a quit leaves nothing on its way", FarLand.brought_ahead().size(), 0)
	await _frames(2)
	await _boot()
	_t.check("the run continues", _game.flow.resume_run())
	await _frames(5)
	if not _game.flow.in_arena:
		_game.flow.enter_boss(Vector3(15.0, 0.0, 0.0))
		await _frames(5)
	_fight(EndingPrep.QUIET_S + 1.0)
	_t.check("after Continue the fight brings them in", await _wait_for_all(), str(FarLand.brought_ahead()))
	_game.free()
	FarLand.reset_for_tests()
	quit(_t.verdict())
