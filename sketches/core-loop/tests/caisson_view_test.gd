extends SceneTree
# smoke: solo timeout=180s fixed-fps=60
# The Sinkhole's fight takes the Warden's parts off their layers while they stand in the view of the ball. However the fight
# ends, they get them back: when he is set aside, when his place is left and at the last blow. What somebody else has
# changed since stays as it is.
# PLANT --plant=forgets -> [set aside: his parts are on their layers again], [the last blow: ...] (nobody notices the end).

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const SINKHOLE := 4
const OTHER := 4

var _t := T.new("caisson_view_test")
var _game: Game
var _warden: Node3D
var _parts: Array = []
var _more: Array[MeshInstance3D] = []
# Those of his own that the fight hides now.
var _gone: Array = []
# The layers of each part before the fight.
var _own := {}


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
	_game.flow.enter_stage(SINKHOLE, Vector3.ZERO, false)
	for i in 6000:
		if _game.ctx.terrain.rows_ready(SINKHOLE) and _game.ctx.terrain.is_ready(SINKHOLE) and _game.flow.state_name() == "stage":
			break
		await physics_frame
	_game.flow.wake_warden()
	for i in 40:
		await physics_frame
	_warden = _game.flow.warden
	var rig: Node3D = _warden.mount_driver.caisson.rig
	var figure: Node3D = _warden.get_node("HeroWarden")
	# Three more parts in his middle, for what somebody else does to a part.
	var middle := _middle(figure)
	for i in 3:
		var part := MeshInstance3D.new()
		part.mesh = BoxMesh.new()
		figure.add_child(part)
		part.global_position = middle + Vector3(i - 1.0, 0.0, 0.0)
		_more.append(part)
	_parts = figure.find_children("*", "MeshInstance3D", true, false).filter(func(part) -> bool: return part.layers != 0 and part.is_visible_in_tree())
	for part: MeshInstance3D in _parts:
		_own[part] = part.layers
	var changed: MeshInstance3D = _more[0]
	var unseen: MeshInstance3D = _more[1]
	rig.set_process(not T.plant_active("--plant=forgets"))

	await _hide("set aside")
	changed.layers = OTHER
	unseen.visible = false
	_game.ctx.spawner.set_aside(_warden)
	await _wait()
	_back("set aside", [changed])
	_t.eq("set aside: what somebody else has changed since stays so", changed.layers, OTHER)
	_t.check("set aside: what somebody else has hidden since stays hidden", not unseen.visible)
	changed.layers = _own[changed]
	unseen.visible = true
	_game.ctx.spawner.bring_back(_warden)

	await _hide("left")
	_game.ctx.spawner.set_aside(_warden)
	var place := rig.get_parent()
	place.remove_child(rig)
	_back("left")
	place.add_child(rig)
	_game.ctx.spawner.bring_back(_warden)

	# One part is off its layers for a reason of its own all along, and one is hidden after the fight has hidden it.
	changed.layers = 0
	await _hide("the last blow")
	unseen.visible = false
	_warden.hp = 0.0
	_warden.take_damage(0.0)
	_t.check("the last blow: it falls while he is hidden", not _gone.is_empty() and _gone.all(func(part) -> bool: return part.layers == 0))
	# The wreck too makes way for a ball that stands in it (wreck_lens.gd), so the ball leaves.
	var figure_at := _middle(figure)
	for i in 60:
		_game.player.reset_to(figure_at + Vector3(0.0, 0.0, -30.0), Vector3.ZERO)
		_game.ctx.camera.snap(Vector3.FORWARD, 0.0)
		await process_frame
	_t.check("the last blow: his wreck is there", _parts.all(func(part) -> bool: return is_instance_valid(part) and part.is_inside_tree()))
	_back("the last blow", [changed])
	_t.eq("the last blow: a part that was off its layers before the fight took it stays off", changed.layers, 0)
	_t.check("the last blow: a part hidden for another reason stays hidden", not unseen.visible)
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


# The ball is held behind him, so that he stands in its view.
func _hide(case: String) -> void:
	for i in 240:
		# The fight lists all parts anew twice a second. These are none that open round the ball by themselves.
		for part in _more:
			part.remove_from_group(HordeCover.HULL_GROUP)
		_game.player.reset_to(_middle(_warden.get_node("HeroWarden")) + Vector3(0.0, 0.0, -4.0), Vector3.ZERO)
		_game.ctx.camera.snap(Vector3.FORWARD, 0.0)
		await process_frame
		_gone = _parts.filter(func(part) -> bool: return part.layers == 0 and not _more.has(part))
		if not _gone.is_empty() and _more.all(func(part) -> bool: return part.layers == 0):
			break
	_t.check(case + ": before, he is hidden in the fight", not _gone.is_empty() and _more.all(func(part) -> bool: return part.layers == 0), "%d of %d parts" % [_gone.size(), _parts.size()])


func _middle(figure: Node3D) -> Vector3:
	var box := AABB()
	for part: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if part.mesh != null and part.is_visible_in_tree():
			var own: AABB = part.global_transform * part.get_aabb()
			box = own if not box.has_surface() else box.merge(own)
	return box.get_center()


func _wait() -> void:
	for i in 12:
		await process_frame


func _back(case: String, but := []) -> void:
	var off := _parts.filter(func(part) -> bool: return not but.has(part) and (not is_instance_valid(part) or part.layers != _own[part]))
	_t.check(case + ": his parts are on their layers again", off.is_empty(), "%d of %d are not" % [off.size(), _parts.size()])
