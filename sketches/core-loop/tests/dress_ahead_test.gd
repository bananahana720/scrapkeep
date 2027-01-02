extends SceneTree
# guards: src/world/terrain.gd dress_ahead; src/world/park/park_terrain.gd dress_ahead _square_shader _name_values; src/game.gd _ahead_script

# As a Warden wakes the next park begins behind the fight, and the game must not stand still for it. So the ground that
# is free gets the next park's looks on the way into this one, under the cover.
#   ready   after the way into a park the free ground wears the looks, the paint and the masks of the next park
#   begins  as the next park begins none of them is made a second time
#   worn    Terrain3D does not hang a shader of its own in again behind the paint that the game gave the ground
#   held    the script that works ahead for the next park is in memory by then
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration", "unsafe_cast")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("dress_ahead_test")
var _game
var _heard := Heard.new()


# Terrain3D tells of each shader it hangs in and of each value it gets. cliff_mask is one that only the painting sets.
class Heard:
	extends Logger

	var last := {}
	var hung := 0

	func _log_message(message: String, _error: bool) -> void:
		var who := message.get_slice(":", 0)
		if message.contains("Updating shader"):
			hung += 1
			last[who] = "its own"
		elif message.contains("Setting shader parameter: cliff_mask"):
			last[who] = "the paint"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	for node: Node in _game.find_children("ParkRender*", "", true, false):
		node.debug_level = 2
	OS.add_logger(_heard)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for stage: int in [1, 2, 4]:
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 4:
			await physics_frame
		if stage == 1:
			_t.check("the script that works ahead is held", ResourceLoader.has_cached(Game.PARK_AHEAD_PATH))
		_ahead(stage)
		_t.check("park %d: every ground wears its paint" % stage, _heard.hung > 0 and not _heard.last.is_empty()
				and _heard.last.values().all(func(what: String) -> bool: return what == "the paint"), str(_heard.last))
	OS.remove_logger(_heard)
	quit(_t.verdict())


func _ahead(stage: int) -> void:
	var land = _game.ctx.terrain
	var free: Node3D = null
	for node: Node in _game.find_children("ParkRender*", "", true, false):
		if not node.visible:
			free = node
	var next := String(land.maps[stage].title)
	_t.check("park %d: the next park is not begun yet" % stage, land.park_ground(stage + 1) == null)
	var wants := ParkTerrain.make_render(_game, "Wanted", next)
	_t.eq("park %d: the free ground wears the next park's looks" % stage, _looks(free), _looks(wants))
	_t.check("park %d: and its paint" % stage, free.material.shader_override == wants.material.shader_override
			and free.material.shader_override_enabled == wants.material.shader_override_enabled)
	_t.check("park %d: and its masks" % stage, (free.material.get_shader_param("cliff_mask") != null) == (wants.material.get_shader_param("cliff_mask") != null))
	wants.queue_free()
	var assets: Object = free.assets
	var kept := ParkTerrain.prewarm_stats()
	land.prepare(stage + 1)
	_t.check("park %d: the next one begins on that ground" % stage, land.park_ground(stage + 1).terrain3d == free)
	_t.check("park %d: with the same looks" % stage, free.assets == assets)
	_t.eq("park %d: no paint is made then" % stage, ParkTerrain.prewarm_stats().override_shaders, kept.override_shaders)
	land.park_ground(stage + 1).finish()
	_t.eq("park %d: nor for its squares" % stage, ParkTerrain.prewarm_stats().square_shaders, kept.square_shaders)


func _looks(render: Node3D) -> Array:
	return range(render.assets.get_texture_count()).map(func(i: int) -> Array:
		var look: Object = render.assets.get_texture(i)
		return [look.name, look.albedo_color, look.uv_scale])
