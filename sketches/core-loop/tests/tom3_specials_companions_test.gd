extends SceneTree

const T := preload("res://tests/support/t.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const Nemesis := preload("res://src/combat/nemesis.gd")
const Foreman := preload("res://src/combat/foreman.gd")
const SectorCarver := preload("res://src/combat/sector_carver.gd")
const CrewFitter := preload("res://src/combat/crew_fitter.gd")
const Counter := preload("res://src/combat/counter.gd")
const Vault := preload("res://src/combat/vault.gd")
const CatchTrap := preload("res://src/combat/catch_trap.gd")
const ReactorRelic := preload("res://src/combat/reactor_relic.gd")
const MindHand := preload("res://src/combat/mind_hand.gd")
const CompanionBody := preload("res://src/presentation/companion_body.gd")
const HarpoonPhysicsRig := preload("res://src/presentation/harpoon_physics_rig.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")

const OWNED_FILES := [
	"res://src/combat/foreman.gd",
	"res://src/combat/sector_carver.gd",
	"res://src/combat/crew_fitter.gd",
	"res://src/combat/counter.gd",
	"res://src/combat/vault.gd",
	"res://src/combat/catch_trap.gd",
	"res://src/combat/ramp_flipper.gd",
	"res://src/combat/plated_brute.gd",
	"res://src/combat/reactor_relic.gd",
	"res://src/combat/mind_hand.gd",
	"res://src/combat/splitter_pod.gd",
	"res://src/combat/linker.gd",
	"res://src/combat/miniboss.gd",
	"res://src/combat/nemesis.gd",
	"res://src/combat/elite_affixes.gd",
	"res://src/combat/swarm.gd",
	"res://src/combat/swarm_remnant.gd",
	"res://src/presentation/grapple_rig.gd",
	"res://src/presentation/harpoon_physics_rig.gd",
	"res://src/presentation/line_view.gd",
]
const FORBIDDEN_PRIMITIVES := [
	"BoxMesh.new()",
	"CylinderMesh.new()",
	"SphereMesh.new()",
	"TorusMesh.new()",
	"PrismMesh.new()",
	"CapsuleMesh.new()",
]

var t := T.new("tom3_specials_companions_test")


func _initialize() -> void:
	_run.call_deferred()


func _find_raw_primitives(source: String) -> Array:
	var hits: Array = []
	for token in FORBIDDEN_PRIMITIVES:
		if source.contains(token):
			hits.append(token)
	return hits


func _run() -> void:
	MotionPrefs.reduced_motion = false
	FlashGuard.on = false

	_test_zero_raw_primitives_and_planted_trap()
	_test_sector_carver_analytic_faces()
	_test_crafted_meshes()
	_test_elite_affix_crowns_and_reduced_motion_trap()
	_test_nemesis_signifiers_and_reduced_motion_trap()
	_test_companion_expression_and_reduced_motion_trap()
	_test_harpoon_tension_and_bite_spark()

	MotionPrefs.reduced_motion = false
	FlashGuard.on = false
	_reset_all_caches()
	quit(t.verdict())


func _test_zero_raw_primitives_and_planted_trap() -> void:
	var planted_hits := _find_raw_primitives("var bad := BoxMesh.new()\nvar bad2 := TorusMesh.new()")
	t.check("planted raw-greybox trap catches BoxMesh and TorusMesh", planted_hits.size() == 2)
	for path in OWNED_FILES:
		var source := FileAccess.get_file_as_string(path)
		t.check("readable owned source " + path, not source.is_empty())
		var hits := _find_raw_primitives(source)
		t.eq("zero raw primitives in " + path, hits, [])


func _test_sector_carver_analytic_faces() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 4.0, 6.0)
	var box_faces := SectorCarver.collider_faces(box)
	t.eq("box collider yields 12 analytic triangles", box_faces.size(), 12)
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.5
	cyl.height = 3.0
	var cyl_faces := SectorCarver.collider_faces(cyl)
	t.check("cylinder collider yields analytic side+cap triangles", cyl_faces.size() >= 12 and cyl_faces.size() % 4 == 0)


func _test_crafted_meshes() -> void:
	t.check("foreman horn bell is ArrayMesh", Foreman._build_horn_bell_mesh() is ArrayMesh and Foreman._build_horn_bell_mesh().get_surface_count() > 0)
	t.check("foreman mend bead is ArrayMesh", Foreman._build_mend_bead_mesh() is ArrayMesh and Foreman._build_mend_bead_mesh().get_surface_count() > 0)
	t.check("crew fitter weld spark is ArrayMesh", CrewFitter._weld_spark_mesh() is ArrayMesh and CrewFitter._weld_spark_mesh().get_surface_count() > 0)
	t.check("counter head is ArrayMesh", Counter._head_mesh() is ArrayMesh and Counter._head_mesh().get_surface_count() > 0)
	t.check("counter ear is ArrayMesh", Counter._ear_mesh() is ArrayMesh and Counter._ear_mesh().get_surface_count() > 0)
	t.check("vault beacon is ArrayMesh", Vault._beacon_mesh() is ArrayMesh and Vault._beacon_mesh().get_surface_count() > 0)
	t.check("vault hatch is ArrayMesh", Vault._hatch_mesh() is ArrayMesh and Vault._hatch_mesh().get_surface_count() > 0)
	t.check("catch trap cup is ArrayMesh", CatchTrap._build_cup_mesh() is ArrayMesh and CatchTrap._build_cup_mesh().get_surface_count() > 0)
	t.check("reactor dome is ArrayMesh", ReactorRelic._reactor_dome_mesh() is ArrayMesh and ReactorRelic._reactor_dome_mesh().get_surface_count() > 0)
	t.check("mind hand lens is ArrayMesh", MindHand._build_lens_mesh(0.7) is ArrayMesh)
	t.check("mind hand finger is ArrayMesh", MindHand._build_finger_mesh() is ArrayMesh)
	t.check("companion fin is ArrayMesh", CompanionBody._build_fin_mesh() is ArrayMesh)
	t.check("companion exhaust is ArrayMesh", CompanionBody._build_exhaust_mesh() is ArrayMesh)


func _test_elite_affix_crowns_and_reduced_motion_trap() -> void:
	for id in EliteAffixes.ROWS:
		var mesh := EliteAffixes.crown_mesh(id)
		t.check("crown ArrayMesh built for " + id, mesh is ArrayMesh and mesh.get_surface_count() > 0)
	t.check("rank energy escalates across tiers", EliteAffixes.rank_energy(3) > EliteAffixes.rank_energy(1))
	var host := Node3D.new()
	root.add_child(host)
	var first := EliteAffixes.attach_affix_rig(host, "arc_fence", 1, 1.8, 1.6)
	var first_crown := first.get_node("AffixCrown") as MeshInstance3D
	var rig := EliteAffixes.attach_affix_rig(host, "arc_fence", 3, 1.8, 1.6)
	t.check("elite affix rig attached", rig != null)
	var crown := rig.get_node("AffixCrown") as MeshInstance3D
	t.check("higher tiers grow the same piece of equipment", crown.mesh == first_crown.mesh and crown.scale.x > first_crown.scale.x)
	var yaw_before := crown.rotation.y
	MotionPrefs.reduced_motion = false
	EliteAffixes.step_affix_rig(rig, 0.2, 0.8, false)
	t.eq("bolted elite attachment does not spin when motion enabled", crown.rotation.y, yaw_before)
	var auger := EliteAffixes.attach_affix_rig(host, "burrow_ambush", 2, 1.8, 1.6)
	var auger_crown := auger.get_node("AffixCrown") as MeshInstance3D
	var auger_before := auger_crown.rotation.y
	EliteAffixes.step_affix_rig(auger, 0.2, 0.8, false)
	var auger_normal := auger_crown.rotation.y
	t.check("auger attachment turns when motion enabled", absf(auger_normal - auger_before) > 0.05)
	MotionPrefs.reduced_motion = true
	EliteAffixes.step_affix_rig(auger, 0.2, 0.8, false)
	t.eq("reduced_motion trap freezes auger rotation", auger_crown.rotation.y, auger_normal)
	MotionPrefs.reduced_motion = false
	host.free()


func _test_nemesis_signifiers_and_reduced_motion_trap() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var rig := Nemesis.attach_nemesis_signifier(host, "demolitions_caster", 1.4, 1.5)
	t.check("nemesis signifier attached", rig != null)
	t.eq("nemesis axis matches pilot", String(rig.get_meta("nemesis_axis")), "fuse")
	var crest := rig.get_node("NemesisCrest") as MeshInstance3D
	var yaw_before := crest.rotation.y
	MotionPrefs.reduced_motion = false
	Nemesis.step_nemesis_signifier(rig, 0.2, false)
	var yaw_after := crest.rotation.y
	t.check("nemesis crest rotates when motion enabled", absf(yaw_after - yaw_before) > 0.05)
	MotionPrefs.reduced_motion = true
	Nemesis.step_nemesis_signifier(rig, 0.2, false)
	t.eq("reduced_motion trap freezes nemesis crest rotation", crest.rotation.y, yaw_after)
	MotionPrefs.reduced_motion = false
	host.free()


func _test_companion_expression_and_reduced_motion_trap() -> void:
	var body := CompanionBody.new()
	root.add_child(body)
	MotionPrefs.reduced_motion = false
	body.cue("assist_full")
	t.check("companion chirp lean activates on cue", body.expression_lean() > 0.5)
	t.check("companion cheer impulse activates on assist_full", body.expression_impulse().x > 0.5)
	body.cue("escape_acted")
	t.check("companion startle impulse activates on escape_acted", body.expression_impulse().y > 0.5)
	MotionPrefs.reduced_motion = true
	var body_calm := CompanionBody.new()
	root.add_child(body_calm)
	body_calm.cue("assist_full")
	t.eq("reduced_motion trap suppresses companion chirp lean", body_calm.expression_lean(), 0.0)
	t.eq("reduced_motion trap suppresses companion impulses", body_calm.expression_impulse(), Vector2.ZERO)
	MotionPrefs.reduced_motion = false
	body.free()
	body_calm.free()


func _test_harpoon_tension_and_bite_spark() -> void:
	var spark := HarpoonPhysicsRig.bite_spark_mesh()
	t.check("bite spark mesh is valid ArrayMesh", spark is ArrayMesh and spark.get_surface_count() > 0)
	var head := HarpoonPhysicsRig.make_head()
	root.add_child(head)
	head.set_mode("bite", true, false)
	FlashGuard.on = false
	head.step_head(0.016, true, true, Color(0.2, 0.8, 1.0), 0.0)
	var mat := head.core_node.material_override as StandardMaterial3D
	var low_energy := mat.emission_energy_multiplier
	head.step_head(0.016, true, true, Color(0.2, 0.8, 1.0), 1.0)
	var high_energy := mat.emission_energy_multiplier
	t.check("harpoon core emission intensifies under live line tension", high_energy > low_energy + 0.5)
	FlashGuard.on = true
	head.step_head(0.016, true, true, Color(0.2, 0.8, 1.0), 1.0)
	var guarded_energy := mat.emission_energy_multiplier
	t.check("FlashGuard clamps high-tension harpoon glow", guarded_energy < high_energy)
	FlashGuard.on = false
	head.free()


func _reset_all_caches() -> void:
	EnemyBossCraft.reset_for_tests()
	EliteAffixes.reset_for_tests()
	Nemesis.reset_for_tests()
	Foreman.reset_for_tests()
	CrewFitter.reset_for_tests()
	Counter.reset_for_tests()
	Vault.reset_for_tests()
	CatchTrap.reset_for_tests()
	ReactorRelic.reset_for_tests()
	MindHand.reset_for_tests()
	CompanionBody.reset_for_tests()
	HarpoonPhysicsRig.reset_for_tests()
