extends SceneTree

const Game := preload("res://src/game.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Rival := preload("res://src/combat/rival.gd")
const Scrap := preload("res://src/combat/rival_scrap.gd")

# What a rival wears over its body and loses piece by piece: each piece is drawn on its own.
const WORN_DRAWS := 10
const WORN_VERTICES := 1500
# The warning lamp of a rogue is a model of its own: its paint and its glass.
const LAMP := "WarningLamp"
const LAMP_TRIS := 3500

# The three rogue GLBs (assets/models/rogues, PR #388) as the live game assembles them: each
# spawn renders its sculpted body in the shared enemy budget with no primitive or stamp left,
# keeps its row's collider, and its work drives its bones. The hatch plates swing out from
# their outer hinges in the vented window and close when it stalks; the crane's hook and the
# tender's harpoon run out along a committed lane; the skip's bucket tips for the dump. A
# scene that breaks the contract is refused, so the primitive body takes its place.

var failures := 0
var game


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	game.ctx.calm = true
	for kind in Rogue.ROWS:
		var rogue = game.ctx.spawner.spawn_enemy(kind, Vector3(0, 40, 0))
		rogue.set_physics_process(false)
		_assembly(rogue, kind)
		if rogue._rig != null:
			_poses(rogue, kind)
		rogue._clear_telegraph()
		rogue.free()
		_site_size(kind)
	_torn_piece_goes()
	var empty := Node3D.new()
	_check(not Rogue._model_ok(empty, Rogue.MODELS.rogue_crane), "a scene without the contract is refused")
	empty.free()
	print("enemy_rogue_asset_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	game.free()
	quit(0 if failures == 0 else 1)


# A piece torn off comes to rest within seconds and is gone after its time, so none of them pile up.
func _torn_piece_goes() -> void:
	var at: Vector3 = game.player.shown_position()
	var mesh := BoxMesh.new()
	var piece := Scrap.throw_off(game.ctx.root, game.ctx.terrain, mesh, null, Transform3D(Basis.IDENTITY, at + Vector3.UP * 3.0), Vector3(12.0, 9.0, 0.0))
	piece.set_physics_process(false)
	var step := 1.0 / Engine.physics_ticks_per_second
	var rests_at := Vector3.INF
	var ticks := 0
	while not piece.is_queued_for_deletion() and ticks * step < Scrap.LIES_S * 2.0:
		piece._physics_process(step)
		ticks += 1
		if is_equal_approx(ticks * step, 10.0):
			rests_at = piece.global_position
	_check(piece.global_position == rests_at, "a torn piece lies still after ten seconds")
	_check(piece.is_queued_for_deletion() and absf(ticks * step - Scrap.LIES_S) < 0.1, "a torn piece is gone after its time: %.1f s" % (ticks * step))


func _site_size(kind: String) -> void:
	var rogue = game.ctx.spawner.spawn_enemy(kind, Vector3(17, 40, 38))
	rogue.set_hitstop_frozen(true)
	rogue.rotation_degrees.y = 33.0
	var rig := rogue.visual_root().get_node("RogueBody") as Node3D
	var shape := rogue.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D
	var capsule := shape.shape as CapsuleShape3D
	if rogue is Rival:
		_stays_whole(rogue, kind, rig, shape)
		rogue.free()
		return
	for site in [[20.0, 0.6], [44.0, 1.1]]:
		rogue.set_lod_tier(Rogue.LodTier.MID)
		var batch = game.find_child("HordeFarProxy_" + kind, true, false)
		if batch == null or not rogue.is_proxy_rendered():
			_check(false, kind + " appears in the crowd")
			break
		rogue.fit_site(site[0])
		var scale_factor := float(site[1])
		var radius := float(Rogue.ROWS[kind].radius) * scale_factor
		var pose: Transform3D = batch.pose(0)
		_check(is_equal_approx(capsule.radius, radius) and pose.basis.get_scale().is_equal_approx(Vector3.ONE * scale_factor),
			"%s fits the %d m site as soon as its capsule changes" % [kind, site[0]])
		rogue.set_lod_tier(Rogue.LodTier.FAR)
		rogue.global_position += Vector3.LEFT
		pose = batch.pose(0)
		rogue.set_lod_tier(Rogue.LodTier.NEAR)
		_check(rig.is_visible_in_tree() and not shape.disabled and pose.is_equal_approx(rig.global_transform),
			"%s keeps its fitted size and position on promotion" % kind)
	rogue.free()


# A rival is one of a kind and never becomes part of the crowd: it shows its own body at every distance.
func _stays_whole(rogue, kind: String, rig: Node3D, shape: CollisionShape3D) -> void:
	for site in [[20.0, 0.6], [44.0, 1.1]]:
		rogue.fit_site(site[0])
		for tier in [Rogue.LodTier.MID, Rogue.LodTier.FAR, Rogue.LodTier.NEAR]:
			rogue.set_lod_tier(tier)
			_check(not rogue.is_proxy_rendered() and rig.is_visible_in_tree()
				and is_equal_approx((shape.shape as CapsuleShape3D).radius, float(Rogue.ROWS[kind].radius) * float(site[1]))
				and rig.global_basis.get_scale().is_equal_approx(Vector3.ONE * float(site[1])),
				"%s shows its own body, fitted to the %d m site, in tier %d" % [kind, site[0], tier])


func _assembly(rogue, kind: String) -> void:
	var tris := 0
	var vertices := 0
	var draws := 0
	var worn := [0, 0]
	var primitive := false
	var lamps := 0
	var cracks := 0
	for child in rogue.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		primitive = primitive or mi.mesh is PrimitiveMesh
		# Drawn only while the next blow gets through, and counted on their own.
		if mi.name == "FractureChevron":
			cracks += int(not mi.is_visible_in_tree())
			continue
		if mi.name == LAMP:
			lamps += 1
			var lamp_tris := 0
			for s in mi.mesh.get_surface_count():
				lamp_tris += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			_check(mi.mesh.get_surface_count() == 2 and lamp_tris <= LAMP_TRIS, "%s: its lamp is paint and glass, %d T" % [kind, lamp_tris])
			continue
		if rogue is Rival and rogue.wears(mi):
			worn[0] += 1
			worn[1] += (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			continue
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			vertices += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var indices = arrays[Mesh.ARRAY_INDEX]
			tris += (indices.size() if indices != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
			draws += 1
	print("%s live: %d T / %d V / %d D, and %d pieces worn with %d V" % [kind, tris, vertices, draws, worn[0], worn[1]])
	_check(worn[0] <= WORN_DRAWS and worn[1] <= WORN_VERTICES, kind + " wears few and plain pieces")
	_check(cracks == 2, "%s has a hidden crack for each leaf of its armour, %d" % [kind, cracks])
	_check(lamps == int(Rogue.MODELS[kind].has("lamp")), kind + " has its warning lamp")
	_check(rogue._rig != null, kind + " loads its GLB")
	_check(tris > 0 and tris <= 8800 and vertices <= 4900 and draws == 3, kind + " fits the shared enemy budget")
	_check(not primitive and rogue.find_children("*", "Label3D", true, false).is_empty(),
		kind + " shows no primitive part or stamp")
	_check(rogue._core != null and rogue._core.name == String(Rogue.MODELS[kind].prefix) + "Core", kind + " core is the GLB hatch core")  # gone-name-ok
	var shapes: Array = rogue.find_children("*", "CollisionShape3D", true, false)
	var capsule := shapes[0].shape as CapsuleShape3D if shapes.size() == 1 else null
	var row: Dictionary = Rogue.ROWS[kind]
	_check(capsule != null and is_equal_approx(capsule.radius, row.radius)
		and is_equal_approx(capsule.height, maxf(float(row.half_height) * 2.0, float(row.radius) * 2.0 + 0.01)), kind + " keeps its row's collider")


func _turn(rogue, part: String) -> float:
	var rig: Skeleton3D = rogue._rig
	return rig.get_bone_pose_rotation(rogue._bones[part]).get_euler().y


func _offset(rogue, part: String) -> Vector3:
	var rig: Skeleton3D = rogue._rig
	var index: int = rogue._bones[part]
	return rig.get_bone_pose_position(index) - rig.get_bone_rest(index).origin


func _poses(rogue, kind: String) -> void:
	rogue.state = Rogue.State.WEAK
	rogue._pose_model(0.016, 1.0)
	_check(_turn(rogue, "PlateLeft") < -0.9 and _turn(rogue, "PlateRight") > 0.9, kind + " vented: plates swing open")
	rogue.state = Rogue.State.STALK
	rogue._pose_model(0.016, 1.0)
	_check(absf(_turn(rogue, "PlateLeft")) < 0.01 and absf(_turn(rogue, "PlateRight")) < 0.01, kind + " stalking: plates shut")
	rogue._begin_attack(Vector3(0, 0, -10))
	var length: float = rogue.telegraph().length
	rogue.state = Rogue.State.STRIKE
	rogue._out = 1.0
	rogue._pose_model(0.016, 1.0)
	match kind:
		"rogue_crane":
			_check(is_equal_approx(-_offset(rogue, "Hook").z, length - 6.9), "crane sweep: the hook runs to the lane's end")
		"rogue_tender":
			_check(is_equal_approx(-_offset(rogue, "Harpoon").z, length - 6.0), "tender harpoon: the harpoon flies to the lane's end")
		"rogue_skip":
			rogue.attack = "dump"
			rogue._pose_model(0.016, 1.0)
			var tip: float = (rogue._rig as Skeleton3D).get_bone_pose_rotation(rogue._bones["Bucket"]).get_euler().x
			_check(is_equal_approx(tip, -0.7), "skip dump: the bucket tips forward")
