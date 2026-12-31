extends SceneTree

# Warm the same surfaces that a death draws at rest and during a hit flash.
const LookCensus := preload("res://tools/look_census.gd")
const T := preload("res://tests/support/t.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const Director := preload("res://src/world/director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MachinePaint := preload("res://src/presentation/machine_paint.gd")
const OffShift := preload("res://src/combat/off_shift.gd")

var _t := T.new("death_warm_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var sent := _sent()
	var kits := BakeWarm.WORLD_KITS[1].filter(func(kit): return BakeWarm.kind_of(kit) in sent)
	_t.check("every warmed kind is under test", kits.size() == sent.size(), "%d of %d" % [kits.size(), sent.size()])
	for kit in kits:
		var kind := BakeWarm.kind_of(kit)
		var warm := BakeWarm.spawn_view(kit, world, null, null)
		# A crew machine breaks into its own parts, and all of them have to be warm.
		var body: Node3D = warm.get_child(0)
		var own: int = mini(EnemyMotion.MACHINE_PIECES, body.machine.parts().size()) if body.machine != null else 0
		await process_frame
		var census := LookCensus.new()
		census.absorb(warm)
		BakeWarm.glow_warm(warm)
		census.absorb(warm)
		@warning_ignore("return_value_discarded")
		_t.check("%s: its paint is known before the blow" % kind, MachinePaint.known(kind))
		var standins := warm.get_children().filter(func(child): return child is MeshInstance3D)
		_t.check("%s: the preview draws only the body and its own break-up" % kind, standins.is_empty() and warm.has_node("LooseParts" if own > 0 else "DeathScatter"))
		_t.check("%s: the preview draws every piece" % kind, own == 0 or warm.get_node("LooseParts").get_child_count() == own, str(own))
		warm.free()
		for flash in [false, true]:
			var live := BakeWarm.spawn_view(kit, world, null, null)
			await process_frame
			var enemy: Node3D = live.get_child(0)
			if not flash and OffShift.manner_of(kind) != "":
				_t.eq("%s: what it will lie on is known before the blow" % kind, enemy.find_children("*", "MeshInstance3D", true, false).filter(
					func(view): return view.mesh != null and not view.mesh is ImmediateMesh and view.is_visible_in_tree() and not view.mesh.has_meta(_mark(kind, view))).map(func(view): return view.name), [])
			if flash:
				enemy.flash()
				live.process_mode = Node.PROCESS_MODE_INHERIT
				await physics_frame
				await physics_frame
				_t.check("%s: the hit flash actually advanced" % kind, enemy.flash_amount() > 0.0 and enemy.flash_amount() < 1.0)
			var debris := EnemyMotion.scatter_alone(enemy, kind, Vector3.FORWARD)
			var missing: Array = census.scan(debris, 0) if debris != null else []
			_t.check("%s: death surfaces warmed (flash %s)" % [kind, flash],
				debris != null and debris.get_child_count() >= EnemyMotion.PARTS_MIN and missing.is_empty(), str(missing.slice(0, 3)))
			live.free()
	world.free()
	quit(_t.verdict())


# Where the points it will lie on are kept. One that falls flat may come down on any side, so it keeps others.
func _mark(kind: String, view: MeshInstance3D) -> StringName:
	var row: Dictionary = OffShift.MANNERS[OffShift.manner_of(kind)]
	if not row.falls:
		return OffShift.POINTS_META
	return OffShift.HULL_META if view.skeleton.is_empty() else OffShift.ALL_ROUND_META


# Every kind world 1's stages can send on the launch table (Director.kinds_sent): the list the warm
# stands.
func _sent() -> Array:
	var out := []
	for row: Dictionary in ParkDefs.DEFS:
		if int(row["world"]) == 1:
			for kind in Director.kinds_sent(row, ParkDefs):
				if not out.has(kind):
					out.append(kind)
	return out
