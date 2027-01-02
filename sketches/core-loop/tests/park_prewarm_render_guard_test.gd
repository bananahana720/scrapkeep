extends SceneTree

# Guards Stage 2 ground render prewarming against Regression 2 (8e7373692):
# 1. During Stage 1, unowned ParkRender2 stays hidden with shader_override_enabled == false,
#    while prewarm_render() warms the next park's textures and pre-assigns the cached
#    immutable override Shader.
# 2. When Stage 2 claims ParkRender2, dress_floor() reuses the Flume's cached override Shader
#    resource and binds the shared Shader RID to ParkRender2's material without compiling
#    a fresh override Shader.
# 3. Switching across World 2 (Pit/Sinkhole), World 3 (Islands, then the Crown on the same granite), and back to
#    World 1 (Flume) keeps each cached override Shader immutable and reuses it cleanly.
# 4. ParkTerrain.reset_for_tests() clears all static prewarm caches for --shuffle runs.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const SLICKROCK := preload("res://assets/park/spillway_slickrock.gdshaderinc")
const CANYON := preload("res://assets/park/flume_canyon.gdshaderinc")
const STRATA := preload("res://assets/park/pit_strata.gdshaderinc")
const GRANITE := preload("res://assets/park/highdraft_ground.gdshaderinc")
const BASALT := preload("res://assets/park/sinkhole_strata.gdshaderinc")

var _t := T.new("park_prewarm_render_guard_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.reset_for_tests()
	SimClock.ticks = true

	var w := Node3D.new()
	root.add_child(w)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.current = true

	var terrain := Terrain.new(ParkDefs)
	terrain.build(w)
	await process_frame

	var r1: Node3D = w.get_node_or_null("ParkRender1")
	var r2: Node3D = w.get_node_or_null("ParkRender2")
	_t.check("terrain.build creates ParkRender1 and ParkRender2", r1 != null and r2 != null)
	if r1 == null or r2 == null:
		quit(_t.verdict())
		return

	terrain.use(1)
	await process_frame

	# 1. Unowned ParkRender2 is prewarmed without activating shader_override_enabled or visibility.
	var stats1: Dictionary = ParkTerrain.prewarm_stats()
	_t.check("Stage 1 ParkRender1 activates slickrock override",
		r1.visible and r1.material.shader_override_enabled and _paint(r1) != null
		and _paint(r1).code.count(SLICKROCK.code) == 1)
	_t.check("Stage 1 unowned ParkRender2 stays hidden with shader_override_enabled false",
		not r2.visible and not r2.material.shader_override_enabled)
	_t.check("Stage 1 prewarm assigns cached canyon Shader to unowned ParkRender2",
		_paint(r2) != null and not is_same(_paint(r2), _paint(r1))
		and _paint(r2).code.count(CANYON.code) == 1,
		"r2=%s r1=%s" % [_paint(r2), _paint(r1)])
	_t.eq("Stage 1 prewarm compiles one override per distinct bank shader", int(stats1["override_shaders"]), 2)
	_t.check("Stage 1 prewarm caches floor textures and binds shared shader RID",
		int(stats1["warm_textures"]) >= 2 and int(stats1["shared_shader_binds"]) >= 1, str(stats1))
	_t.check("ParkRender1 and ParkRender2 keep independent Terrain3DAssets",
		r1.assets != null and r2.assets != null and r1.assets != r2.assets)

	# 2. Claiming Stage 2 reuses the Flume's cached override Shader and binds its shared RID.
	var warm_shader: Shader = _paint(r2)
	var s1_shader: Shader = _paint(r1)
	var binds_before_s2 := int(stats1["shared_shader_binds"])
	terrain.prepare(2)
	terrain.use(2)
	await process_frame
	var stats2: Dictionary = ParkTerrain.prewarm_stats()
	_t.check("Stage 2 ParkRender2 activates canyon using the exact prewarmed Shader resource",
		r2.visible and r2.material.shader_override_enabled and is_same(_paint(r2), warm_shader))
	_t.eq("Stage 2 adds 0 new override shaders to cache", int(stats2["override_shaders"]), int(stats1["override_shaders"]))
	_t.check("Stage 2 binds the shared compiled Shader RID on ParkRender2",
		int(stats2["shared_shader_binds"]) > binds_before_s2, "%d -> %d" % [binds_before_s2, int(stats2["shared_shader_binds"])])
	_t.eq("Stage 2 shader carries canyon exactly once", _paint(r2).code.count(CANYON.code), 1)
	_t.check("Stage 2 shader compiles with uniforms", not _paint(r2).get_shader_uniform_list().is_empty())

	# 3. World transitions (Pit -> Sinkhole -> Islands -> Crown -> Flume) keep cached shaders immutable and reusable.
	terrain.prepare(3)
	terrain.use(3)
	await process_frame
	var r_pit: Node3D = terrain.park_ground(3).terrain3d
	var pit_shader: Shader = _paint(r_pit)
	_t.check("Stage 3 Pit gets its own immutable STRATA shader without mutating SLICKROCK shader",
		r_pit.material.shader_override_enabled and not is_same(pit_shader, s1_shader)
		and pit_shader.code.count(STRATA.code) == 1
		and s1_shader.code.count(SLICKROCK.code) == 1 and s1_shader.code.count(STRATA.code) == 0)

	terrain.prepare(4)
	terrain.use(4)
	await process_frame
	var r_sink: Node3D = terrain.park_ground(4).terrain3d
	var sink_shader: Shader = _paint(r_sink)
	_t.check("Stage 4 Sinkhole gets its own immutable BASALT shader",
		r_sink.material.shader_override_enabled and sink_shader.code.count(BASALT.code) == 1
		and not is_same(sink_shader, s1_shader) and not is_same(sink_shader, pit_shader))

	terrain.prepare(5)
	terrain.use(5)
	await process_frame
	var r_decks: Node3D = terrain.park_ground(5).terrain3d
	var deck_shader: Shader = _paint(r_decks)
	_t.check("Stage 5 Islands gets its own immutable granite shader",
		r_decks.material.shader_override_enabled and deck_shader.code.count(GRANITE.code) == 1
		and not is_same(deck_shader, s1_shader) and not is_same(deck_shader, sink_shader)
		and sink_shader.code.count(GRANITE.code) == 0)
	_t.check("Stage 5 granite compiles with uniforms", not deck_shader.get_shader_uniform_list().is_empty())
	var count_before_crown := int(ParkTerrain.prewarm_stats()["override_shaders"])

	terrain.prepare(6)
	terrain.use(6)
	await process_frame
	var r_sky: Node3D = terrain.park_ground(6).terrain3d
	_t.check("Stage 6 Crown reuses the Islands' cached granite shader with 0 new cache entries",
		r_sky.material.shader_override_enabled and is_same(_paint(r_sky), deck_shader)
		and _paint(r_sky).code.count(GRANITE.code) == 1
		and int(ParkTerrain.prewarm_stats()["override_shaders"]) == count_before_crown)

	var count_before_return := int(ParkTerrain.prewarm_stats()["override_shaders"])
	terrain.prepare(2)
	terrain.use(2)
	await process_frame
	var r_back: Node3D = terrain.park_ground(2).terrain3d
	_t.check("Returning to Stage 2 reuses cached canyon shader with 0 new cache entries",
		r_back.material.shader_override_enabled and is_same(_paint(r_back), warm_shader)
		and int(ParkTerrain.prewarm_stats()["override_shaders"]) == count_before_return)

	# Terrain3D compiles a copy of the shader it has each time it takes new looks, and the paint of a park takes it a tenth
	# of a second. So it never gets to see that one.
	@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
	var spare: Node3D = ParkTerrain.make_render(w, "Spare", String(terrain.maps[0].title))
	var held: Array[String] = []
	spare.assets_changed.connect(func() -> void: held.append(spare.material.shader_override.code))
	ParkTerrain.dress_floor(spare, String(terrain.maps[2].title))
	held.append(spare.material.shader_override.code)
	_t.check("Terrain3D holds no paint while it takes new looks, nor after", held.size() == 2
		and held.all(func(code: String) -> bool: return code.contains("uniform") and not code.contains("fragment")), str(held))
	_t.check("and the floor wears the park's own", is_same(_paint(spare), pit_shader) and spare.material.shader_override_enabled)

	@warning_ignore_restore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")

	# 4. reset_for_tests clears static caches for --shuffle determinism.
	w.free()
	SimClock.ticks = false
	ParkTerrain.reset_for_tests()
	var after_reset: Dictionary = ParkTerrain.prewarm_stats()
	_t.check("ParkTerrain.reset_for_tests clears override_shaders, warm_textures, and generated code",
		int(after_reset["override_shaders"]) == 0 and int(after_reset["warm_textures"]) == 0
		and not bool(after_reset["has_generated_code"]) and int(after_reset["shared_shader_binds"]) == 0,
		str(after_reset))

	await process_frame
	quit(_t.verdict())


# What paints the floor: Terrain3D itself only holds a shader that names the values.
@warning_ignore("unsafe_property_access")
func _paint(render: Node3D) -> Shader:
	var material: Object = render.material
	@warning_ignore("unsafe_property_access")
	var named: Shader = material.shader_override
	return named.get_meta(ParkTerrain.PAINTER)
