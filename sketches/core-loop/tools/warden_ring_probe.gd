extends SceneTree

# Measures Wardens. `-- rule` prints the armour ring's gain rule alone, `-- table=4,5` compares the picture
# with the solid body of those stages' Wardens in the real parks. `-- tick=5` times
# whole physics ticks there with the plain drum and with the shapes by turns (start it at --fixed-fps 30).

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const Contact := preload("res://src/movement/contact.gd")

const CRUISE := 14.0
const HEFTS := {3: [1.0, 2.8, 4.34, 7.93], 4: [1.0, 2.0, 2.8, 9.12, 11.86], 5: [1.0, 2.0, 2.8, 16.94, 18.73], 6: [1.0, 2.8, 27.97]}

var game


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or "rule" in args:
		_rule()
	for arg in args:
		if arg.begins_with("table="):
			await _wardens(Array(arg.trim_prefix("table=").split(",")).map(func(n): return int(n)))
		if arg.begins_with("tick="):
			await _tick(int(arg.trim_prefix("tick=")))
	quit(0)


func _rule() -> void:
	print("stage | heft | hit | every | hits to open | seconds | ring after each hit")
	for stage in HEFTS:
		var row: Dictionary = AlphaDefs.DEFS[stage - 1]
		for heft: float in HEFTS[stage]:
			for hit in [["ram", 0.55, false], ["ram", 1.0, false], ["ram", 1.7, false], ["ram", 1.7, true], ["slam", 2.5, true]]:
				for every: float in [2.0, 4.0, 6.0]:
					var rule := BossPosture.new(row["posture"])
					var damage: Array = Contact.STRIKE_DAMAGE[hit[0]]
					var punch: float = (damage[0] + CRUISE * hit[1] * damage[1]) * heft
					var rings := []
					var hits := 0
					while hits < 40 and not rule.staggered:
						if hits > 0:
							for i in roundi(every * Engine.physics_ticks_per_second):
								rule.step(1.0 / Engine.physics_ticks_per_second)
						hits += 1
						rule.apply(rule.judge({"kind": hit[0], "punch": punch, "plating": row["warden_plating"], "smash": hit[2], "heft": heft,
							"speed_ratio": hit[1], "mount": row["warden_family"], "frame": hits * 100}), hits * 100)
						if rings.size() < 8:
							rings.append(snappedf(rule.posture, 0.1))
					print("%d | %.2f | %s%s x%.2f | %.0f | %s | %.0f | %s" % [stage, heft, hit[0], " smash" if hit[2] else "", hit[1], every,
						str(hits) if rule.staggered else "never", (hits - 1) * every, rings])


# How far the drawn points of a body lie from its solid shapes, and the outline of both around its centre.
func _table_row(label: String, body: Node3D) -> void:
	var at := body.global_position
	var points := []
	for view in body.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or view.layers == 0 or not view.is_visible_in_tree():
			continue
		var skeleton := view.get_node_or_null(view.skeleton) as Skeleton3D if view.skin != null else null
		for s in view.mesh.get_surface_count():
			var arrays: Array = view.mesh.surface_get_arrays(s)
			var from: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var each: int = arrays[Mesh.ARRAY_BONES].size() / from.size() if skeleton != null else 0
			for i in range(0, from.size(), maxi(1, from.size() / 150)):
				var to: Transform3D = view.global_transform
				if skeleton != null:
					var best := i * each
					for k in range(best, best + each):
						if arrays[Mesh.ARRAY_WEIGHTS][k] > arrays[Mesh.ARRAY_WEIGHTS][best]:
							best = k
					var bind: int = arrays[Mesh.ARRAY_BONES][best]
					var bone: int = view.skin.get_bind_bone(bind)
					if bone < 0:
						bone = skeleton.find_bone(view.skin.get_bind_name(bind))
					to = skeleton.global_transform * skeleton.get_bone_global_pose(bone) * view.skin.get_bind_pose(bind)
				points.append([to * from[i], String(view.name)])
	var solid := AABB()
	var shapes := 0
	var bodies: Array = body.find_children("*", "CollisionObject3D", true, false)
	bodies.append(body)
	for each in bodies:
		if not each is CollisionObject3D or each.collision_layer & 5 == 0:
			continue
		for owner in each.get_shape_owners():
			if each.is_shape_owner_disabled(owner):
				continue
			for i in each.shape_owner_get_shape_count(owner):
				var box: AABB = each.global_transform * each.shape_owner_get_transform(owner) * each.shape_owner_get_shape(owner, i).get_debug_mesh().get_aabb()
				solid = box if shapes == 0 else solid.merge(box)
				shapes += 1
	var ball := SphereShape3D.new()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 5
	var past := {}
	var over := 0
	var farthest := [0.0, "", Vector3.ZERO]
	var drawn := AABB(points[0][0], Vector3.ZERO) if not points.is_empty() else AABB()
	for point in points:
		drawn = drawn.expand(point[0])
		var far := 20.0
		for r: float in [0.5, 1.0, 2.0, 3.0, 4.0, 6.0, 8.0, 12.0]:
			ball.radius = r
			query.transform = Transform3D(Basis.IDENTITY, point[0])
			if root.world_3d.direct_space_state.intersect_shape(query, 16).any(func(hit): return hit.collider in bodies):
				far = r
				break
		if far > 1.0:
			over += 1
			past[point[1]] = maxf(past.get(point[1], 0.0), far)
		if far > farthest[0]:
			farthest = [far, point[1], point[0] - at]
	print("TABLE %s | %d shapes | picture %s to %s | solid %s to %s | %d%% of %d drawn points more than 1 m off | farthest within %.1f m: %s at %s | %s" % [label, shapes,
		(drawn.position - at).snappedf(0.1), (drawn.end - at).snappedf(0.1), (solid.position - at).snappedf(0.1), (solid.end - at).snappedf(0.1),
		100 * over / maxi(1, points.size()), points.size(), farthest[0], farthest[1], farthest[2].snappedf(0.1), past])


func _start(table: String) -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = table
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame


func _wardens(stages: Array) -> void:
	await _start("park")
	for stage in stages:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 2000:
			await physics_frame
			if i > 40 and game.ctx.terrain.is_ready(stage):
				break
		for i in 20:
			await physics_frame
		_table_row("stage %d %s" % [stage, game.flow.warden.mounting], game.flow.warden)


# Two physics ticks in one drawn frame follow each other without anything between, so their distance is one whole tick.
func _tick(stage: int) -> void:
	Engine.physics_ticks_per_second = 90
	await _start("park")
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(stage):
			break
	game.run.set_max_hp(99999.0)
	var warden = game.flow.warden
	var skeleton: Skeleton3D = game.presentation.hero_assets.warden_of(warden).skeleton
	var home: Vector3 = warden.global_position
	var took := {"drum": [], "shapes": []}
	var worst := {"drum": [], "shapes": []}
	for block in 16:
		var kind := "drum" if block % 2 == 0 else "shapes"
		warden.wear_solid(null if kind == "drum" else skeleton)
		game.player.source.hold = {"move": Vector2(0, 1)}
		var out := Vector3.FORWARD.rotated(Vector3.UP, (block >> 1) * TAU / 8.0)
		game.player.reset_to(game.ctx.terrain.drop_point(home.x + out.x * 30.0, home.z + out.z * 30.0, 1.05), -out * 20.0)
		var frame := -1
		var since := 0
		var most := 0
		for i in 5 * Engine.physics_ticks_per_second:
			await physics_frame
			var now := Time.get_ticks_usec()
			if frame == Engine.get_process_frames() and i > 30:
				took[kind].append(now - since)
				most = maxi(most, now - since)
			frame = Engine.get_process_frames()
			since = now
		worst[kind].append(most)
	for kind in took:
		var all: Array = took[kind]
		all.sort()
		print("TICK stage %d %s: %d ticks, median %.3f ms, 99th of 100 %.3f ms, worst %.3f ms, worst of each block %s us" % [stage, kind, all.size(),
			all[all.size() / 2] / 1000.0, all[all.size() * 99 / 100] / 1000.0, all[-1] / 1000.0, worst[kind]])
