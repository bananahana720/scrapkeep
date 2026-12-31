extends RefCounted

# Builds what the game is made of once, for tests/support/ready_play.gd. Most of it has no .tscn of its own: the player,
# the parks and the screens are built in code, so the real game is shown each of them.

const ReadyGame := preload("res://tests/support/ready_game.gd")
const MenuScreens := preload("res://tests/support/menu_screens.gd")

const LIVE_TICKS := 9
const STORED := PROPERTY_USAGE_SCRIPT_VARIABLE | PROPERTY_USAGE_EDITOR
# Somebody else's code: its editor windows and examples leave exports open for the user to fill.
const FOREIGN := "res://addons/"
# These two start the whole game, which is done once and for real (ready_game.gd).
const STARTED := ["res://src/boot/boot.tscn", "res://main.tscn"]

var ready: ReadyGame
var _shaders := ShaderErrors.new()


# What the engine says of a shader names a line and no file.
class ShaderErrors extends Logger:
	var _lock := Mutex.new()
	var _said := ""

	func _log_error(_function: String, _file: String, line: int, code: String, _rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SHADER:
			_lock.lock()
			_said = "line %d, %s" % [line, code]
			_lock.unlock()

	func take() -> String:
		_lock.lock()
		var said := _said
		_said = ""
		_lock.unlock()
		return said


func _init(shared: ReadyGame) -> void:
	ready = shared


# Every scene and resource file loads; a scene also instantiates, every node path it stores leads to a node, and no
# object it exports is empty. A shader compiles, which takes no graphics card.
func files(paths: PackedStringArray) -> void:
	OS.add_logger(_shaders)
	for file in paths:
		await _file(file)
	OS.remove_logger(_shaders)
	ready.check("%d scene, resource and shader files read" % paths.size(), not paths.is_empty())


func stages(numbers: PackedStringArray) -> void:
	for stage in numbers:
		await ready.enter(int(stage))
		for i in LIVE_TICKS:
			await ready.tree.physics_frame
		ready.check("the player is in stage %s" % stage, is_instance_valid(ready.game.player) and ready.game.player.body().is_inside_tree())


func _file(path: String) -> void:
	var resource := load(path)
	if resource == null:
		ready.check("%s loads" % path, false)
		return
	if resource is Shader:
		# The engine reads a shader's text when the first material asks for it.
		var _before := _shaders.take()
		var material := ShaderMaterial.new()
		material.shader = resource
		var said := _shaders.take()
		ready.check_quiet("%s compiles: %s" % [path, said], said == "")
		ready.check_quiet("%s has a shader in it" % path, (resource as Shader).code.strip_edges() != "")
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
	_connections(path, (resource as PackedScene).get_state(), scene)
	if not path.begins_with(FOREIGN) and not path in STARTED:
		ready.tree.root.add_child(scene)
		await ready.tree.process_frame
		await ready.tree.physics_frame
	if is_instance_valid(scene):
		scene.free()


# The engine connects a signal to a method that is not there without a word, and complains when it is sent.
func _connections(path: String, state: SceneState, scene: Node) -> void:
	for i in state.get_connection_count():
		var target := scene.get_node_or_null(state.get_connection_target(i))
		var method := state.get_connection_method(i)
		ready.check_quiet("%s: %s is connected to %s, which is there" % [path, state.get_connection_signal(i), method],
			target != null and target.has_method(method))


func _exports(label: String, object: Object, node: Node) -> void:
	for property in object.get_property_list():
		# Only these are read: many a property of a node outside the tree answers with an engine error.
		if property.type == TYPE_NODE_PATH and node != null:
			var value = object.get(property.name)
			if value is NodePath and not value.is_empty() and node.get_node_or_null(value) == null:
				ready.check("%s: %s leads to a node" % [label, property.name], false, str(value))
		elif property.type == TYPE_OBJECT and property.usage & STORED == STORED and not label.begins_with(FOREIGN):
			_value("%s: the export %s" % [label, property.name], object.get(property.name))
		elif property.type in [TYPE_ARRAY, TYPE_DICTIONARY] and property.usage & STORED == STORED and not label.begins_with(FOREIGN):
			_value("%s: the export %s" % [label, property.name], object.get(property.name))


# What an export holds, down into lists and into resources that are part of this file.
func _value(label: String, value: Variant) -> void:
	if value is Array or value is Dictionary:
		var typed: bool = value is Array and value.get_typed_builtin() == TYPE_OBJECT
		for key in (range(value.size()) if value is Array else value.keys()):
			var one: Variant = value[key]
			if one is Object or typed:
				_value("%s[%s]" % [label, key], one)
	elif value == null:
		ready.check("%s is set" % label, false)
	elif value is Resource and value.get_script() != null and (value.resource_path == "" or "::" in value.resource_path):
		_exports(label, value, null)


func screens() -> void:
	var menus := MenuScreens.new()
	menus.tree = ready.tree
	menus.game = ready.game
	menus.screens = ready.game.screens
	ready.game.ctx.calm = true
	await ready.tree.process_frame
	await ready.tree.process_frame
	var opened: int = await menus.visit(func(screen: String, _scope: Node, showing: bool):
		if not showing:
			ready.check("the screen %s opens" % screen, false))
	ready.check("%d screens open" % opened, opened > 0)
	ready.game.ctx.calm = false
