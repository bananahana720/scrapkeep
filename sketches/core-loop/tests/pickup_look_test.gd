extends SceneTree

# PLANT --plant-bare -> [the scrap pieces carry their enamel]
# PLANT --plant-smeared -> [cogs, spilled scrap and boss rewards carry none]
# PLANT --plant-unmarked -> [every drawn piece knows its edges]
# PLANT --plant-shiny-steel -> [only the paint of a laid piece shines]
# PLANT --plant-dark-laid -> [only a piece that lies fallen has a dark foot]

const Game := preload("res://src/game.gd")
const Field := preload("res://src/build/scrap_field.gd")
const Edges := preload("res://src/build/scrap_edges.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")
const SHADER := "res://assets/shaders/pickup.gdshader"
# The shader's lines that _paint repeats. A change to one of them belongs there too.
const REPEATED := [
	"uniform float worn_dark = 0.6;",
	"uniform float worn_pale = 1.7;",
	"uniform float clean_dark = 0.28;",
	"clean = worn * (1.0 - smoothstep(0.8, 1.0, u));",
	"vec3 base_col = ALBEDO * mix(body_tone, 1.0, worn) * cool_tint * mix(0.40, 1.04, hemi);",
	"base_col = mix(base_col, clean_color.rgb * mix(clean_dark, 1.0, pale) * mix(0.75, 1.0, hemi), clean);",
]

var t := T.new("pickup_look_test")


func _initialize() -> void:
	_run.call_deferred()


func _pickup(material: Material, color: Color, label: String) -> void:
	var mat := material as ShaderMaterial
	t.check(label + " vertex paint with bounded rim emission", mat != null,
		"pickup must use the opaque vertex-colour rim shader")
	if mat == null:
		return
	t.check(label + " shared pickup shader", mat.shader != null and mat.shader.resource_path == SHADER)
	t.eq(label + " palette glow", mat.get_shader_parameter("glow_color"), color)
	t.near(label + " face emission", mat.get_shader_parameter("face_energy"), 0.06)
	t.near(label + " rim emission", mat.get_shader_parameter("rim_energy"), 1.25)
	t.near(label + " emission ceiling", mat.get_shader_parameter("emission_ceiling"), 1.35)
	var code := mat.shader.code
	t.check(label + " original opaque painted faces", code.contains("ALBEDO = COLOR.rgb;")
		and not code.contains("ALPHA") and not code.contains("unshaded"))
	# The vertex stage is there for one thing: a dropped piece's fall.
	var vertex_stage := code.get_slice("void vertex()", 1).get_slice("void fragment()", 0)
	t.check(label + " vertices move only along a fall", vertex_stage.contains("if (INSTANCE_CUSTOM.w > 0.0)")
		and not vertex_stage.get_slice("if (INSTANCE_CUSTOM.w > 0.0)", 0).contains("VERTEX"))
	t.check(label + " view-dependent glow with a ceiling", code.contains("dot(normalize(NORMAL), normalize(VIEW))")
		and code.contains("EMISSION = glow_color.rgb * min(") and code.contains("emission_ceiling"))
	t.check(label + " gentle pulse cannot extinguish rim", code.contains("0.9 + 0.1 * sin(TIME * 2.0)"))


func _enamel(mat: ShaderMaterial) -> Color:
	var set_to: Variant = mat.get_shader_parameter("enamel")
	return set_to if set_to is Color else Color.TRANSPARENT


# A piece's paint seen face on from above, before the light, at `u` of its fall.
func _paint(mat: ShaderMaterial, paint: Color, u: float) -> Color:
	var pale := minf(paint.r * 0.45 + paint.g * 0.9 + paint.b * 0.15, 1.0)
	var boost: Variant = mat.get_shader_parameter("metal_boost")
	var cool := Color.WHITE.lerp(Color(0.84, 0.90, 0.96), 0.32 if boost == null else float(boost))
	var worn: Color = (mat.get_shader_parameter("worn_color") as Color).srgb_to_linear()
	var tone := 1.04 * lerpf(0.6, 1.7, pale)
	var lying := Color(worn.r * cool.r, worn.g * cool.g, worn.b * cool.b) * tone
	var flying: Color = (mat.get_shader_parameter("clean_color") as Color).srgb_to_linear() * lerpf(0.28, 1.0, pale)
	var out := lying.lerp(flying, 1.0 - smoothstep(0.8, 1.0, u))
	out.a = 1.0
	return out


# How much light a paint gives back, and the same as a lightness from 0 to 100.
func _light(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


func _lightness(c: Color) -> float:
	return 116.0 * pow(_light(c), 1.0 / 3.0) - 16.0


# Flying, a piece is clean metal; lying, the same metal a little duller, never near black.
func _flying_metal() -> void:
	var code: String = (load(SHADER) as Shader).code
	t.check("the paint below is the shader's", REPEATED.all(func(line): return code.contains(line)),
		str(REPEATED.filter(func(line): return not code.contains(line))))
	var field := Field.new()
	root.add_child(field)
	field.setup()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	field.drop_cogs(Vector3(0.0, 1.0, 0.0), 1)
	field.drop(Vector3(5.0, 1.0, 0.0), 1, rng)
	var seen := []
	for view: MultiMeshInstance3D in field.find_children("*", "MultiMeshInstance3D", true, false):
		var mat := view.material_override as ShaderMaterial
		if view.multimesh.visible_instance_count == 0 or mat == null or mat.get_shader_parameter("worn_color") == null:
			continue
		if t.plant_active("plant_dim"):
			mat.set_shader_parameter("clean_color", mat.get_shader_parameter("worn_color"))
		var bright := Color.BLACK
		var dark := Color.WHITE
		for surface in view.multimesh.mesh.get_surface_count():
			for paint: Color in view.multimesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]:
				if _light(paint) > _light(bright):
					bright = paint
				if _light(paint) < _light(dark):
					dark = paint
		var gear := float(mat.get_shader_parameter("body_tone")) < 0.5
		var name := "gear" if gear else "scrap"
		seen.append(name)
		var lies := _paint(mat, bright, 1.0)
		var flies := _paint(mat, bright, 0.2)
		var said := "lightness %.0f flying, %.0f lying" % [_lightness(flies), _lightness(lies)]
		if t.plant_active("plant_black"):
			var worn: Color = mat.get_shader_parameter("worn_color")
			mat.set_shader_parameter("worn_color", worn.darkened(0.55))
			lies = _paint(mat, bright, 1.0)
		t.check("lying %s reads as metal, a little duller than flying" % name,
			_lightness(lies) >= 50.0 and _light(lies) >= 0.5 * _light(flies) and _light(lies) < _light(flies),
			"lightness %.0f flying, %.0f lying" % [_lightness(flies), _lightness(lies)])
		t.check("flying %s is light metal" % name, _lightness(flies) >= 64.0 and _lightness(flies) <= 72.0 and _light(flies) > _light(lies), said)
		var joint := _lightness(_paint(mat, dark, 0.2))
		t.check("flying %s keeps dark joints that are not black" % name, joint >= 20.0 and joint <= 45.0, "lightness %.0f" % joint)
	seen.sort()
	t.eq("scrap and gears were both measured", seen, ["gear", "scrap"])
	field.free()


# The four numbers per corner that tell the paint how far the sharp edges are.
func _to_edges(mesh: Mesh) -> PackedFloat32Array:
	var said: Variant = mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	return said if said is PackedFloat32Array else PackedFloat32Array()


# Paint breaks at the edges, so the drawn pieces have to know them, and they stay the same pieces.
func _broken_edges() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.6
	var arrays := box.get_mesh_arrays()
	var white := PackedColorArray()
	white.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	white.fill(Color.WHITE)
	arrays[Mesh.ARRAY_COLOR] = white
	var cube := ArrayMesh.new()
	cube.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var far := _to_edges(Edges.of(cube))
	var wrong := 0
	for corner in floori(far.size() / 4.0):
		var four := Array(far.slice(corner * 4, corner * 4 + 4))
		four.sort()
		if absf(four[0]) > 0.001 or absf(four[1]) > 0.001 or absf(four[2] - 0.6) > 0.001 or absf(four[3] - 0.6) > 0.001:
			wrong += 1
	t.check("a corner of a cube touches two edges and is a side away from the other two", far.size() == 36 * 4 and wrong == 0,
		"%d numbers, %d corners wrong" % [far.size(), wrong])
	var field := Field.new()
	root.add_child(field)
	field.setup()
	var known := []
	var same := []
	var feet := []
	var kit := (load(Field.PICKUP_GLB) as PackedScene).instantiate()
	var assets := Field.PICKUP_VARIANTS.map(func(part: String) -> Mesh: return (kit.find_child(part, true, false) as MeshInstance3D).mesh)
	kit.free()
	var drawn := Field.drawn_meshes()
	for i in drawn.size():
		var piece: Mesh = assets[i] if t.plant_active("--plant-unmarked") else drawn[i]
		var touch := 0
		var edges := _to_edges(piece)
		for corner in floori(edges.size() / 4.0):
			touch += 1 if edges[corner * 4] < 0.001 else 0
		known.append(touch / maxf(edges.size() / 4.0, 1.0))
		var heights: Variant = piece.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		var share := Array(heights).map(func(at: Vector2) -> float: return at.x) if heights is PackedVector2Array else [-1.0]
		feet.append([share.min(), share.max()])
		var was: Array = assets[i].surface_get_arrays(0)
		var corners: int = (was[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if typeof(was[Mesh.ARRAY_INDEX]) != TYPE_NIL else was[Mesh.ARRAY_VERTEX].size()
		same.append((drawn[i] as Mesh).get_aabb().is_equal_approx(assets[i].get_aabb())
			and (drawn[i] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() == corners)
	t.check("every drawn piece knows its edges", known.size() == 4 and known.all(func(share: float) -> bool: return share > 0.3), "%s" % [known])
	t.check("every drawn piece keeps its size and its triangles", same.size() == 4 and not same.has(false), "%s" % [same])
	t.check("every drawn piece knows its foot from its head", feet.size() == 4 and feet.all(func(ends: Array) -> bool:
		return absf(ends[0]) < 0.001 and absf(ends[1] - 1.0) < 0.001), "%s" % [feet])
	field.free()
	var code: String = (load(SHADER) as Shader).code
	if t.plant_active("--plant-dark-laid"):
		code = code.replace("float lying = worn * (1.0 - clean);", "float lying = 1.0;")
	t.check("only a piece that lies fallen has a dark foot", code.contains("float lying = worn * (1.0 - clean);")
		and code.contains("foot_dark * lying *") and code.contains("flank_ink * lying *"))
	if t.plant_active("--plant-shiny-steel"):
		code = code.replace("* coat * (1.0 - worn) * shine", "* shine")
	t.check("only the paint of a laid piece shines", code.contains("EMISSION += glow_color.rgb * coat * (1.0 - worn) * shine;")
		and code.contains("* (1.0 - bare);"))


func _run() -> void:
	_flying_metal()
	_broken_edges()
	var field := Field.new()
	root.add_child(field)
	field.setup()
	for i in 32:
		var item := field._add(Vector3(i * 1.37, 1.4, i * 0.41))
		_pickup(item.material_override, Palette.ARC, "scrap %d" % i)
	var recovery := field._add(Vector3.ZERO, field._cluster_mesh, field._cluster_material)
	_pickup(recovery.material_override, Palette.AMBER, "recovery")
	var scrap_mat := field._material as ShaderMaterial
	var cog_mat := field._cog_material as ShaderMaterial
	t.near("scrap flash_scale defaults to 1.0", float(scrap_mat.get_shader_parameter("flash_scale")), 1.0)
	t.near("cog flash_scale defaults to 1.0", float(cog_mat.get_shader_parameter("flash_scale")), 1.0)
	Field.reduce_flashes = true
	t.near("reduce_flashes dims live scrap flash_scale to 0.55", float(scrap_mat.get_shader_parameter("flash_scale")), 0.55)
	t.near("reduce_flashes dims live cog flash_scale to 0.55", float(cog_mat.get_shader_parameter("flash_scale")), 0.55)
	var dimmed := Field._pickup_material(Palette.ARC)
	t.near("a new pickup material made under reduce_flashes starts at 0.55", float(dimmed.get_shader_parameter("flash_scale")), 0.55)
	if T.plant_active("--plant-bare"):
		scrap_mat.set_shader_parameter("enamel", Color.TRANSPARENT)
	if T.plant_active("--plant-smeared"):
		cog_mat.set_shader_parameter("enamel", Field.ENAMEL)
	t.check("the scrap pieces carry their enamel", _enamel(scrap_mat) == Field.ENAMEL, "%s" % _enamel(scrap_mat))
	var others := [cog_mat, recovery.material_override as ShaderMaterial, dimmed]
	t.check("cogs, spilled scrap and boss rewards carry none", others.all(func(mat: ShaderMaterial) -> bool: return _enamel(mat).a == 0.0),
		"%s" % [others.map(_enamel)])
	Field.reset_for_tests()
	t.eq("reset_for_tests clears reduce_flashes", Field.reduce_flashes, false)
	t.near("reset_for_tests restores live scrap flash_scale to 1.0", float(scrap_mat.get_shader_parameter("flash_scale")), 1.0)
	field.free()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.ctx.calm = true
	var arena := Node3D.new()
	game.add_child(arena)
	game.ctx.boss.arena = arena
	game.ctx.boss._spawn_pickup(Vector3(3, 4, 5), 7, "spill")
	var brindle: Node3D = game.ctx.boss._pickups[0].node
	var canister := brindle.find_child("RewardCanister", false, false) as MeshInstance3D
	_pickup(canister.material_override, Palette.AMBER, "Brindle")
	var reward_material := canister.material_override as ShaderMaterial
	t.check("Brindle reward body is amber", reward_material != null
		and reward_material.get_shader_parameter("glow_color") == Palette.AMBER
		and (canister.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR][0] == Palette.AMBER)
	t.check("Brindle reward uses the shared field shader", canister.material_override is ShaderMaterial
		and reward_material.shader.resource_path == SHADER
		and reward_material.get_shader_parameter("glow_color") == Palette.AMBER)
	t.check("Brindle reward uses a canister silhouette", brindle.name == "BrindleReward"
		and canister != null and canister.mesh is ArrayMesh
		and canister.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() > 0)
	t.check("Brindle reward has a bone band", brindle.find_child("BoneBand", true, false) is MeshInstance3D)
	var rested_y := brindle.position.y
	t.near("Brindle reward has zero vertical hover offset", rested_y, 3.1)
	var reward_aabb := canister.mesh.get_aabb()
	t.near("Brindle reward bottom sits on ground", canister.global_position.y
		+ reward_aabb.position.y * canister.scale.y * brindle.scale.y, 3.1, 0.05)
	t.check("Brindle reward is readable at arena distance", reward_aabb.size.y * canister.scale.y * brindle.scale.y >= 0.5)
	game.ctx.boss._step_trail(Vector3(200, 200, 200))
	t.near("Brindle reward has zero hover offset", brindle.position.y, rested_y)
	t.check("Brindle reward remains grounded after a field tick", is_equal_approx(brindle.position.y, rested_y))
	var vault = game.ctx.spawner.spawn_enemy("vault", Vector3(0, 30, 0))
	var lamp := vault.find_child("VaultLamp", true, false) as MeshInstance3D
	t.check("vault has its modelled lamp", lamp != null)
	if lamp != null:
		var material := lamp.get_active_material(0) as StandardMaterial3D
		t.check("vault lamp reads as lit amber while locked", material != null
			and material.albedo_color.is_equal_approx(Palette.AMBER)
			and material.emission.is_equal_approx(Palette.AMBER)
			and material.emission_enabled and material.emission_energy_multiplier > 0.0)
	var hatches := 0
	for side in 4:
		var hatch: Node = vault.find_child("VaultHatch%d" % side, true, false)
		hatches += 1 if hatch is Node3D else 0
	t.eq("vault has four hatch rings", hatches, 4)
	t.check("vault combines hatches into one charcoal draw", vault.find_child("VaultHatches", true, false) is MeshInstance3D)
	t.check("vault adds no per-instance light", vault.find_children("*", "Light3D", true, false).is_empty())
	vault.hp = 1.0
	game.combat.strike(vault, "runner", 10.0)
	t.check("vault opening extinguishes the lamp", vault._opened and vault._lamp_material.emission_energy_multiplier == 0.0)
	t.check("vault open cue drops the hatch ring", vault._hatch_model.position.y < 0.0)
	_credit_flight(game)
	game.free()
	quit(t.verdict())


func _credit_flight(game: Game) -> void:
	var build = game.ctx.build
	var flight = game.presentation.vfx.root.get_node("PickupFlight")
	var at := Vector3(40.0, 4.0, 80.0)
	var speed := Vector3(23.0, 0.0, -7.0)
	game.player.reset_to(at, speed)
	build.scrap.clear()
	game.presentation.vfx.clear()
	var scrap: int = game.run.scrap
	var cogs: int = game.run.cogs
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	build.scrap.drop_line(at - Vector3.UP * 1.2, Vector3.RIGHT, 0.0, 1, rng)
	build.scrap.drop_cogs(at - Vector3.UP * 1.2, 2)
	build.collect_pickups(at, speed.length(), 1.0 / 90.0)
	t.check("both rewards credited before flight", game.run.scrap == scrap + 1 and game.run.cogs == cogs + 2 and flight.visible)
	flight.step(0.15, at, Basis.IDENTITY, Vector3.ONE)
	t.check("each receipt carries its own shape", flight.get_node("Plates").multimesh.visible_instance_count == 1
		and flight.get_node("Gears").multimesh.visible_instance_count == 2)
	flight.step(1.0, at + speed, Basis.IDENTITY, Vector3.ONE)
	t.check("landing neither pays again nor slows the ball", game.run.scrap == scrap + 1 and game.run.cogs == cogs + 2
		and game.player.state.velocity.is_equal_approx(speed) and not flight.visible)
	var reduced: bool = game.camera.reduced_motion
	game.camera.reduced_motion = true
	game.events.scrap_collected.emit(1, at, game.run.scrap)
	game.events.cogs_collected.emit(2, game.run.cogs)
	t.check("reduced motion skips the flight", not flight.visible)
	game.camera.reduced_motion = reduced
