extends SceneTree

const HitEdge := preload("res://src/combat/hit_edge.gd")
const Game := preload("res://src/game.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("enemy_shader_autoregister_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.source = Intent.Scripted.new()
	for _i in 6:
		await physics_frame

	var at: Vector3 = game.player.shown_position() + Vector3(8.0, 0.0, 8.0)

	# 1. Chaser auto-discovers ChaserBody (surface override) + ChaserFin & ChaserClaws (mesh surface material)
	#    without manual register_shader_instance() calls, while leaving Paws (MultiMeshInstance3D) outside body flash.
	var chaser := game.combat.spawn_enemy("chaser", at) as Enemy
	chaser.set_hitstop_frozen(true)
	chaser.set_lod_tier(Enemy.LodTier.NEAR)
	var body_mi := chaser.find_child("ChaserBody", true, false)
	var body_mesh := body_mi.get_node_or_null("ChaserBody") as MeshInstance3D if body_mi != null else null
	var fin_mesh := chaser.find_child("ChaserFin", true, false) as MeshInstance3D
	var claws_mesh := chaser.find_child("ChaserClaws", true, false) as MeshInstance3D
	var paws := chaser.find_child("Paws", true, false) as MultiMeshInstance3D
	var registered := chaser.shader_instances()
	_t.check("ChaserBody auto-registered for archetype shader", body_mesh != null and registered.has(body_mesh))
	_t.check("ChaserFin auto-registered from mesh.surface_get_material", fin_mesh != null and registered.has(fin_mesh))
	_t.check("ChaserClaws auto-registered from mesh.surface_get_material", claws_mesh != null and registered.has(claws_mesh))
	_t.check("Chaser Paws MultiMeshInstance3D stays outside body flash list", paws != null and not registered.has(paws))
	var hulls := chaser.hull_parts()
	_t.check("Chaser archetype shader meshes are excluded from HordeCover hull_parts (native cutaway)",
		not hulls.has(body_mesh) and not hulls.has(fin_mesh) and not hulls.has(claws_mesh))
	chaser.flash()
	var fin_flash = fin_mesh.get_instance_shader_parameter("inst_flash_albedo")
	var claws_flash = claws_mesh.get_instance_shader_parameter("inst_flash_albedo")
	var fin_emit = fin_mesh.get_instance_shader_parameter("inst_emit_energy")
	var fin_edge = fin_mesh.get_instance_shader_parameter("inst_hit_edge")
	_t.check("ChaserFin receives hit-flash instance parameters automatically",
		fin_flash is Vector4 and fin_flash.w > 0.0 and fin_edge is Vector4 and is_equal_approx(fin_edge.w, HitEdge.HIT),
		"fin=%s edge=%s" % [fin_flash, fin_edge])
	_t.check("A hit adds no glow that would fill the ChaserFin", fin_emit is float and float(fin_emit) == 0.0, "emit=%s" % [fin_emit])
	_t.check("ChaserClaws receives hit-flash instance parameters automatically",
		claws_flash is Vector4 and claws_flash.w > 0.0, str(claws_flash))
	chaser.free()

	# 2. PitJaw auto-discovers Anvil (MeshInstance3D with material_override = jaw_iron) and preserves rest glow.
	var jaw := game.combat.spawn_enemy("pit_jaw", at + Vector3(4.0, 0.0, 0.0)) as Enemy
	jaw.set_hitstop_frozen(true)
	jaw.set_lod_tier(Enemy.LodTier.NEAR)
	var anvil := jaw.find_child("Anvil", true, false) as MeshInstance3D
	var jaw_reg := jaw.shader_instances()
	_t.check("PitJaw Anvil auto-registered via material_override", anvil != null and jaw_reg.has(anvil))
	_t.check("PitJaw Anvil excluded from HordeCover hull_parts", anvil != null and not jaw.hull_parts().has(anvil))
	jaw.flash()
	var anvil_flash = anvil.get_instance_shader_parameter("inst_flash_albedo")
	_t.check("PitJaw Anvil receives hit-flash automatically", anvil_flash is Vector4 and anvil_flash.w > 0.0, str(anvil_flash))
	jaw.free()

	# 3. Dynamic attachment: Enemy auto-discovers all three archetype ShaderMaterial attachment forms
	#    (material_override, surface_override, mesh surface) and ignores StandardMaterial3D & non-archetype ShaderMaterial.
	var probe := Enemy.new()
	probe.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(probe)
	var arch_mat := EnemyModelKit.shared_archetype_material("autoregister_probe", {"roughness": 0.5})
	var rig := Node3D.new()
	rig.name = "ProbeRig"
	probe.visual_root().add_child(rig)
	var via_override := MeshInstance3D.new()
	via_override.name = "ViaOverride"
	via_override.mesh = BoxMesh.new()
	via_override.material_override = arch_mat
	rig.add_child(via_override)
	var via_surface_override := MeshInstance3D.new()
	via_surface_override.name = "ViaSurfaceOverride"
	via_surface_override.mesh = BoxMesh.new()
	via_surface_override.set_surface_override_material(0, arch_mat)
	rig.add_child(via_surface_override)
	var surf_box := BoxMesh.new()
	surf_box.surface_set_material(0, arch_mat)
	var via_mesh_surface := MeshInstance3D.new()
	via_mesh_surface.name = "ViaMeshSurface"
	via_mesh_surface.mesh = surf_box
	rig.add_child(via_mesh_surface)
	var plain_std := MeshInstance3D.new()
	plain_std.name = "PlainStandard"
	plain_std.mesh = BoxMesh.new()
	plain_std.material_override = StandardMaterial3D.new()
	rig.add_child(plain_std)
	var foreign_shader := ShaderMaterial.new()
	foreign_shader.shader = Shader.new()
	foreign_shader.shader.code = "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(1.0); }\n"
	var foreign_mesh := MeshInstance3D.new()
	foreign_mesh.name = "ForeignShader"
	foreign_mesh.mesh = BoxMesh.new()
	foreign_mesh.material_override = foreign_shader
	rig.add_child(foreign_mesh)

	var probe_reg := probe.shader_instances()
	_t.check("Dynamic material_override archetype mesh auto-registered", probe_reg.has(via_override))
	_t.check("Dynamic surface_override archetype mesh auto-registered", probe_reg.has(via_surface_override))
	_t.check("Dynamic mesh.surface_get_material archetype mesh auto-registered", probe_reg.has(via_mesh_surface))
	_t.check("Non-archetype StandardMaterial3D not falsely registered", not probe_reg.has(plain_std))
	_t.check("Foreign non-sightline ShaderMaterial not falsely registered", not probe_reg.has(foreign_mesh))
	probe.flash()
	var dyn_ok := true
	for mi in [via_override, via_surface_override, via_mesh_surface]:
		var fv = mi.get_instance_shader_parameter("inst_flash_albedo")
		var ev = mi.get_instance_shader_parameter("inst_emit_energy")
		var edge = mi.get_instance_shader_parameter("inst_hit_edge")
		if not (fv is Vector4 and fv.w > 0.0 and ev is float and float(ev) == 0.0
				and edge is Vector4 and is_equal_approx(edge.w, HitEdge.HIT)):
			dyn_ok = false
	_t.check("All three auto-discovered archetype meshes receive hit-flash", dyn_ok)
	# Adding another archetype mesh AFTER first sync still auto-discovers cleanly.
	var late_mesh := MeshInstance3D.new()
	late_mesh.name = "LateMesh"
	late_mesh.mesh = surf_box
	rig.add_child(late_mesh)
	_t.check("Late-attached archetype mesh under rig is auto-discovered", probe.shader_instances().has(late_mesh))
	probe.free()

	game.free()
	await process_frame
	quit(_t.verdict())
