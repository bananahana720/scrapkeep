extends SceneTree

# Builds what the game is made of once, for scripts/ready.mjs. Most of it has no .tscn of its own: the player, the parks
# and the screens are built in code, so the real game is started and shown each of them.
#   -- --files=LIST          every scene and resource file named in LIST loads; a scene also instantiates, every node path
#                            it stores leads to a node, and no object it exports is empty
#   -- --stages=1,2 [--screens]  the game's own screens open, then these stages of the run stand with the player in them

const ReadyGame := preload("res://tests/support/ready_game.gd")
const MenuScreens := preload("res://tests/support/menu_screens.gd")

const LIVE_TICKS := 9
const STORED := PROPERTY_USAGE_SCRIPT_VARIABLE | PROPERTY_USAGE_EDITOR
# Somebody else's code: its editor windows and examples leave exports open for the user to fill.
const FOREIGN := "res://addons/"

var ready := ReadyGame.new(self)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var lists := ReadyGame.words("--files=", "")
	if not lists.is_empty():
		var files := FileAccess.get_file_as_string(lists[0]).split("\n", false)
		for file in files:
			_file(file)
		ready.check("%d scene and resource files read" % files.size(), not files.is_empty())
	var stages := ReadyGame.words("--stages=", "")
	if not stages.is_empty() and await ready.boot():
		if "--screens" in OS.get_cmdline_user_args():
			await _screens()
		ready.start_run()
		for stage in stages:
			await ready.enter(int(stage))
			for i in LIVE_TICKS:
				await physics_frame
			ready.check("the player is in stage %s" % stage, is_instance_valid(ready.game.player) and ready.game.player.body().is_inside_tree())
	await ready.end()


func _file(path: String) -> void:
	var resource := load(path)
	if resource == null:
		ready.check("%s loads" % path, false)
		return
	if not resource is PackedScene:
		_exports(path, resource, null)
		return
	var scene := (resource as PackedScene).instantiate()
	if scene == null:
		ready.check("%s instantiates" % path, false)
		return
	for node: Node in [scene] + scene.find_children("*", "", true, false):
		_exports("%s node %s" % [path, scene.get_path_to(node)], node, node)
	scene.free()


func _exports(label: String, object: Object, node: Node) -> void:
	for property in object.get_property_list():
		# Only these are read: many a property of a node outside the tree answers with an engine error.
		if property.type == TYPE_NODE_PATH and node != null:
			var value = object.get(property.name)
			if value is NodePath and not value.is_empty() and node.get_node_or_null(value) == null:
				ready.check("%s: %s leads to a node" % [label, property.name], false, str(value))
		elif property.type == TYPE_OBJECT and property.usage & STORED == STORED and not label.begins_with(FOREIGN):
			ready.check_quiet("%s: the export %s is set" % [label, property.name], object.get(property.name) != null)


func _screens() -> void:
	var menus := MenuScreens.new()
	menus.tree = self
	menus.game = ready.game
	menus.screens = ready.game.screens
	ready.game.ctx.calm = true
	await process_frame
	await process_frame
	var opened: int = await menus.visit(func(screen: String, _scope: Node, showing: bool):
		if not showing:
			ready.check("the screen %s opens" % screen, false))
	ready.check("%d screens open" % opened, opened > 0)
	ready.game.ctx.calm = false
