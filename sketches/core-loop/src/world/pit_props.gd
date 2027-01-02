extends Node3D
## The loads of the mines: each hangs on timber and falls when enough of it is knocked out.
## A row says what, where and which way. What the ball knocks out are ordinary destructibles,
## so nothing here ever writes the ball's velocity. Every motion is a function of the time
## since the fall began, so it ends the same at any physics rate.

const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")
const MineTrack := preload("res://src/world/mine_track.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const SiltBoil := preload("res://src/combat/silt_boil.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const GroundLie := preload("res://src/world/ground_lie.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const NearLens := preload("res://src/combat/near_lens.gd")

const MODELS := "res://assets/models/world_two/%s.glb"
const LOG_MODEL := "res://assets/models/world_two/camp_prop_crew_log.glb"
const SURFACE_WORLD := 2
const BALL_R := 1.0
const CRUSH_FORCE := 240.0
const LOG_FORCE := 90.0
const SHAKE_REACH_M := 70.0
## Below this rise a caught ball is lifted onto what fell; above it, it is set out to the side.
const LIFT_MAX_M := 4.0

const DECK_SIZE := Vector3(16.0, 0.74, 24.0)
const DECK_FALL_S := 0.7
const DECK_SAG_DEG := 2.0
const DECK_TILT_DEG := Vector2(8.0, 35.0)
const PROP_M := 6.0
const PROP_SPOTS := [Vector2(-6.5, 7.0), Vector2(6.5, 7.0), Vector2(-6.5, 14.0), Vector2(6.5, 14.0),
	Vector2(-6.5, 21.0), Vector2(6.5, 21.0)]
const HEAP_AHEAD_M := 11.0
const HEAP_R := 6.4
const HEAP_TOP_R := 0.6
const HEAP_SIDES := 18
const HEAP_H := 3.25
# The poured heap from its foot to its top, [radius, height]. Each stretch is a little steeper than the one below it,
# so a rolling ball is led up the heap. The first one runs on under the ground, for the bins that stand where it falls away.
# tools/blender/world_two/pit_ore_bin.py draws the same profile.
const HEAP_CONES := [Vector2(17.0, -0.96), Vector2(10.3, -0.09), Vector2(7.0, 0.338), Vector2(5.9, 0.624), Vector2(4.9, 1.014), Vector2(HEAP_TOP_R, HEAP_H)]
const POUR_S := 1.2
const BROW_FALL_S := 0.5
const BROW_POSTS := 8
const BROW_POST_Z := 1.75
# Open enough to pour, low enough that the chase camera passes over it.
const GATE_OPEN_DEG := 60.0
const BIN_LEGS := [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1)]
# The fallen wedge's side profile as [z, y], matching pit_shored_brow_fallen.glb.
const WEDGE := [Vector2(-2.6, 0.0), Vector2(5.8, 0.0), Vector2(5.4, 0.18), Vector2(1.8, 1.85),
	Vector2(-1.4, 3.35), Vector2(-2.6, 3.55)]
const CART_SIZE := Vector3(3.0, 2.4, 4.0)
const CART_LIP_REACH_M := 14.0
const CART_LIP_DROP_M := 2.0
const CART_MAX_SPEED := 48.0
const CART_MAX_LOFT := 6.0
# A rail cart from behind the start draws level with a ball rolling down the dump about halfway.
const RAIL_FROM_MPS := 24.0
const RAIL_ACCEL := 2.5
const RAIL_TOP_MPS := 36.0
const RAIL_REACH_M := 2.5
const RAIL_ORE_EVERY_S := 0.12
const RAIL_START_M := -8.0
# From the middle of the track to the lever of its switch.
const LEVER_ASIDE_M := 3.3
# Every load and every broken thing shares one small pool of dust clouds. A cart too far off to be watched takes none, and
# the carts together leave half of the pool to what the ball hits.
const RAIL_DUST_REACH_M := 150.0
const RAIL_DUST_MOST := 7
const LOG_R := 0.275
const LOG_LEN := 3.6
const LOG_SEATS := [Vector2(-0.58, 0.575), Vector2(0.0, 0.575), Vector2(0.58, 0.575), Vector2(-0.29, 1.05), Vector2(0.29, 1.05)]
const LOG_DT := 1.0 / 60.0
const LOG_STEPS := 480
const LOG_DRAG := 2.0
const LOG_KICK_SPEED := 6.0
const LOG_KICK_GAP_S := 0.6
# A roof slab: a piece of cave roof held up by timbers it shares with the rest of its group.
const ROOF_H := 18.0
const BEAM_COLOUR := Color(0.33, 0.22, 0.13)
const POST_HP := 40.0
const TOPPLE_S := 0.9
const SLAB_HALF := Vector2(7.2, 5.2)
## Each piece of the broken slab lies flush on the ground as it is, a tenth of a metre high at its middle.
const CHUNK_FLAT := 0.05
const CHUNK_SPREAD_M := 1.8
const CHUNK_LEAN_M := 1.8
const CHUNK_SINK_M := 0.06
const LAID_RINGS := 10
const LAID_SIDES := 24
const LAID_UNDER := -0.1
const LAID_SLOPE := 0.08
const CHUNK_BREAK_S := 0.35
## Speed added to a ball under a landing slab, along its own line. Nothing is ever taken from it.
const ROOF_PUSH := 9.0
# A shoring set: two posts and a cap across a drift. Either post brings the lot down into a low
# heap that a ball rolls over.
const SET_HALF_W := 4.1
const SET_POST_X := 3.6
const SET_TALL := 6.8
const SET_FALL_S := 0.45
const HEAP_DEPTH := 2.0
# That heap from its crest outward: as flat as a ball rolls over with its speed, the same all round, and running on under the
# ground, because a drift's floor is not level. tools/blender/world_two/sink_shoring_set.py draws the same shape.
const LOW_CREST_M := 2.0
const LOW_HIGH := 0.45
const LOW_ROUND_M := 1.0
const LOW_SLOPE := 0.11
const LOW_UNDER := -0.6
const LOW_TURN := 5
const SET_NET_M := 0.5

enum LoadState { HELD, WARN, FALLING, DOWN }
const STATE_NAMES: Array[String] = ["held", "warn", "falling", "down"]

signal fell(id: String, opens: String)


class LateSolid extends RefCounted:
	var body: StaticBody3D
	var half := Vector2.ZERO
	var high := 0.0
	func _init(p_body: StaticBody3D, p_half: Vector2, p_high: float) -> void:
		body = p_body; half = p_half; high = p_high


class CartPlan extends RefCounted:
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var v0 := 0.0
	var v := 0.0
	var roll_s := 0.0
	var fly_s := 0.0
	var vy := 0.0


class DeckProp extends RefCounted:
	var whole: Node3D
	var stump: Node3D
	func _init(p_whole: Node3D, p_stump: Node3D) -> void:
		whole = p_whole; stump = p_stump


class TimberPost extends RefCounted:
	var whole: Node3D
	var snap: Node3D
	var foot := Vector3.ZERO
	var t := -1.0
	var way := Vector3.ZERO
	func _init(p_whole: Node3D, p_snap: Node3D, p_foot: Vector3) -> void:
		whole = p_whole; snap = p_snap; foot = p_foot


class RoofBeam extends RefCounted:
	var posts: Array[String] = []
	var node: MeshInstance3D
	func _init(p_posts: Array[String], p_node: MeshInstance3D) -> void:
		posts = p_posts; node = p_node


class RoofChunk extends RefCounted:
	var node: Node3D
	var lean := Basis.IDENTITY
	var home := Transform3D.IDENTITY
	var mid := Vector3.ZERO
	var out := Vector3.ZERO
	var lift := 0.0
	var solid: LateSolid


class RollingLog extends RefCounted:
	var node: Node3D
	var path := PackedVector3Array()
	var run := PackedFloat32Array()
	var t := 0.0
	var delay := 0.0
	var seat := Vector2.ZERO
	var facing := Basis.IDENTITY
	var rolled := 0.0
	var moving := false
	var struck: Dictionary = {}
	var kicked_at := -10.0


class LoadHost extends RefCounted:
	var owner_node: Node3D
	var env: Dictionary = {}
	## The middle lines of the rails laid so far, seen from above.
	var tracks: Array[PackedVector2Array] = []
	var broken: Dictionary = {}
	var clock := 0.0
	# Who lives in this step, once somebody has asked.
	var living_now: Array = []
	var share_living := false
	var scenes: Dictionary = {}
	var marks: GuideMarks
	var beam_material: StandardMaterial3D
	var lamps := 0
	var on_knocked: Callable
	var on_cart_dust: Callable
	var on_hit: Callable
	var on_laid_set: Callable
	var on_push_clear: Callable
	var on_trigger_load: Callable
	var on_register_part: Callable
	var on_share_rail_track: Callable
	var on_mark_broken: Callable
	var on_roof_rank: Callable
	var on_roof_tie_owner: Callable
	var on_roof_hide_post_beams: Callable
	var on_roof_check_knocked: Callable
	var on_roof_is_owner: Callable
	var on_roof_owner_taken: Callable

	func clear() -> void:
		owner_node = null
		env = {}
		tracks.clear()
		broken = {}
		living_now.clear()
		scenes.clear()
		marks = null
		beam_material = null
		on_knocked = Callable()
		on_cart_dust = Callable()
		on_hit = Callable()
		on_laid_set = Callable()
		on_push_clear = Callable()
		on_trigger_load = Callable()
		on_register_part = Callable()
		on_share_rail_track = Callable()
		on_mark_broken = Callable()
		on_roof_rank = Callable()
		on_roof_tie_owner = Callable()
		on_roof_hide_post_beams = Callable()
		on_roof_check_knocked = Callable()
		on_roof_is_owner = Callable()
		on_roof_owner_taken = Callable()

	func height(at: Vector3) -> float: return float(env.height.call(at.x, at.z))
	func gravity() -> float: return float(env.gravity)

	func ball() -> Vector3:
		var player: Object = env.get("player")
		if is_instance_valid(player):
			var pos: Vector3 = player.call("shown_position")
			return pos
		return Vector3.INF

	func player_velocity() -> Vector3:
		var player: Variant = env.get("player")
		return player.state.velocity if is_instance_valid(player) else Vector3.ZERO

	func settle_broken(part_id: String) -> void:
		var pieces: Object = env.get("pieces")
		if is_instance_valid(pieces):
			pieces.call("settle_broken", part_id)

	func sound(id: String, at: Vector3, db := 0.0, pitch := 1.0) -> void:
		var sfx: Callable = env.get("sfx", Callable())
		if sfx.is_valid():
			sfx.call(id, at, db, pitch)

	func dust(at: Vector3, half: Vector3, kind: String, dir: Vector3, speed := 10.0) -> void:
		if env.has("pieces") and is_instance_valid(env.pieces):
			env.pieces.raise_dust(at, half, kind, dir, speed)

	func model(model_name: String, at: Vector3, facing: Basis, parent: Node) -> Node3D:
		var path := LOG_MODEL if model_name == "log" else MODELS % model_name
		if not scenes.has(path):
			scenes[path] = load(path)
		var node: Node3D = (scenes[path] as PackedScene).instantiate()
		if bool(env.get("draw", true)):
			EnemyCampBodies.dress(node, SURFACE_WORLD)
			# The brow is the cliff's own rock. Its models paint it dark for a lamp-lit cave, which reads
			# as flat black slabs beside the face in daylight, so it takes the mine's rock instead.
			if model_name.begins_with("pit_shored_brow"):
				EnemyCampBodies.dress_rock(node, "world_rock" if model_name == "pit_shored_brow" else "world_rock_loose")
			# A piece of cave roof is the stone of that roof. The models' own basalt is a blue grey, which nothing else there has.
			elif model_name.begins_with("sink_roof"):
				EnemyCampBodies.dress_rock(node, "plain_rock")
		parent.add_child(node)
		node.transform = Transform3D(facing, at)
		NearLens.stand(node)
		return node

	func register_part_piece(part_id: String, load_ref: RefCounted, world_at: Vector3, size: Vector3, yaw_deg: float, hp: float, dust_k: String, extra: Dictionary) -> void:
		on_register_part.call(part_id, load_ref)
		var row := {"id": part_id, "tier": 3, "at": world_at, "size": size,
			"yaw_deg": yaw_deg, "hp": hp, "scrap_reward": 0, "family": "timber",
			"dust_kind": dust_k, "drawn": false, "on_break": on_knocked}
		row.merge(extra)
		env.pieces.add_piece(row)

	func add_solid_body(parent: Node3D, shape: Shape3D, at: Transform3D, on: bool) -> StaticBody3D:
		var b := StaticBody3D.new()
		b.collision_layer = 1 if on else 0
		b.collision_mask = 0
		var holder := CollisionShape3D.new()
		holder.shape = shape
		b.add_child(holder)
		parent.add_child(b)
		b.transform = at
		return b

	# Only the camera meets this: it keeps the view out of what is drawn and has no other solid.
	func add_camera_block(parent: Node3D, at: Transform3D, size: Vector3) -> AnimatableBody3D:
		var b := ChaseCamera.camera_body()
		b.add_child(box_shape(size, Vector3.ZERO))
		parent.add_child(b)
		b.transform = at
		return b

	static func box_shape(size: Vector3, at: Vector3) -> CollisionShape3D:
		var shape := BoxShape3D.new()
		shape.size = size
		var holder := CollisionShape3D.new()
		holder.shape = shape
		holder.position = at
		return holder

	func add_mark(label: String, at: Vector3) -> Node3D:
		if marks == null:
			return null
		var m := marks.landing(label, Vector3(at.x, height(at), at.z), 3.8, SURFACE_WORLD)
		m.visible = false
		marks.add_child(m)
		return m

	# Everything that moves in one step asks the same list, in the order of the tree, which is the same in every run of a
	# seed. Whatever may kill or bring a machine has it made anew.
	func living() -> Array:
		if not share_living or living_now.is_empty():
			living_now = []
			if owner_node != null and owner_node.is_inside_tree():
				for enemy: Node in owner_node.get_tree().get_nodes_in_group("enemy"):
					if is_instance_valid(enemy) and not DamageDoor.dead(enemy) and not SiltBoil.set_piece(enemy):
						living_now.append(enemy)
		return living_now

	func flatten_home(home: String, silent: bool) -> void:
		var cb: Callable = env.get("flatten", Callable())
		if home != "" and cb.is_valid():
			cb.call(home, silent)
			living_now = []

	func open_sky_at(parent: Node3D, at: Vector3, top_m: float) -> void:
		var sky_open: Callable = env.get("sky_open", Callable())
		if sky_open.is_valid() and bool(env.get("draw", true)):
			sky_open.call(parent, lamps, at, top_m)
			lamps += 1

	func add_beam(parent: Node3D, from: Vector3, to: Vector3) -> MeshInstance3D:
		var node := MeshInstance3D.new()
		if beam_material == null:
			beam_material = Palette.solid(BEAM_COLOUR)
			Palette.surface_grain(beam_material)
		var box := BoxMesh.new()
		box.size = Vector3(0.6, 0.8, from.distance_to(to))
		node.mesh = box
		node.material_override = beam_material
		parent.add_child(node)
		node.transform = Transform3D(Basis.looking_at(to - from), (from + to) * 0.5)
		return node

	func taken_parts(parts: Array[String]) -> int:
		return parts.filter(func(part_id: String) -> bool: return broken.has(part_id)).size()

	# A low heap laid over the ground as it is: every point of it is as far above the ground under it as the level heap is,
	# so it leaves no foot in the air below a brow and no hollow above it.
	func laid_heap(at: Vector3, high: float) -> Dictionary:
		var rings: Array[PackedVector3Array] = []
		var top := -INF
		for i: int in LAID_RINGS + 1:
			var out := low_reach_at(LAID_UNDER, high, LAID_SLOPE) * i / LAID_RINGS
			var ring := PackedVector3Array()
			for k: int in LAID_SIDES:
				var a := TAU * k / LAID_SIDES
				var point := Vector3(cos(a) * out, 0.0, sin(a) * out)
				point.y = height(at + point) - at.y + low_height_at(out, high, LAID_SLOPE)
				top = maxf(top, point.y)
				ring.append(point)
			rings.append(ring)
		var faces := PackedVector3Array()
		for i: int in LAID_RINGS:
			for k: int in LAID_SIDES:
				var next := (k + 1) % LAID_SIDES
				faces.append_array([rings[i][k], rings[i + 1][k], rings[i + 1][next]])
				if i > 0:
					faces.append_array([rings[i][k], rings[i + 1][next], rings[i][next]])
		return {"faces": faces, "top": top}

	# How the ground leans over this reach.
	func lean(at: Vector3, reach: float) -> Basis:
		var along_x := Vector3(2.0 * reach, height(at + Vector3.RIGHT * reach) - height(at + Vector3.LEFT * reach), 0.0)
		var along_z := Vector3(0.0, height(at + Vector3.BACK * reach) - height(at + Vector3.FORWARD * reach), 2.0 * reach)
		return Basis(Quaternion(Vector3.UP, along_z.cross(along_x).normalized()))

	static func low_reach_at(h: float, high := LOW_HIGH, slope := LOW_SLOPE) -> float:
		return LOW_ROUND_M * 0.5 + (high - h) / slope

	static func low_height_at(out: float, high := LOW_HIGH, slope := LOW_SLOPE) -> float:
		return high - slope * (out * out / (2.0 * LOW_ROUND_M) if out < LOW_ROUND_M else out - LOW_ROUND_M * 0.5)

	# The brow and the bin are one mesh each. The pieces the ball can knock away are cut out of it:
	# `slot_of` takes a triangle's middle and names the piece it belongs to, or -1 for what stays.
	static func cut_mesh(mesh_model: Node3D, pieces: int, slot_of: Callable) -> Array:
		var nodes: Array = []
		var source := mesh_model.find_child("Base", true, false) as MeshInstance3D
		if source == null:
			return nodes
		var meshes: Array = []
		for _i: int in pieces + 1:
			meshes.append(ArrayMesh.new())
		for s: int in source.mesh.get_surface_count():
			var arrays: Array = source.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var sorted: Array = []
			for _i: int in pieces + 1:
				sorted.append(PackedInt32Array())
			for k: int in range(0, index.size(), 3):
				var found: int = slot_of.call((verts[index[k]] + verts[index[k + 1]] + verts[index[k + 2]]) / 3.0)
				var slot := pieces if found < 0 else found
				var list: PackedInt32Array = sorted[slot]
				list.append_array(PackedInt32Array([index[k], index[k + 1], index[k + 2]]))
				sorted[slot] = list
			for slot: int in pieces + 1:
				if (sorted[slot] as PackedInt32Array).is_empty():
					continue
				var mesh: ArrayMesh = meshes[slot]
				var piece := arrays.duplicate()
				piece[Mesh.ARRAY_INDEX] = sorted[slot]
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, piece)
				mesh.surface_set_material(mesh.get_surface_count() - 1, source.get_active_material(s))
		# The new meshes carry their materials; an override left on the old surface order would
		# land on the wrong surface once one has been cut away whole.
		for s: int in source.get_surface_override_material_count():
			source.set_surface_override_material(s, null)
		source.mesh = meshes[pieces]
		for i: int in pieces:
			var node := MeshInstance3D.new()
			node.name = "Cut%d" % i
			node.mesh = meshes[i]
			source.add_child(node)
			nodes.append(node)
		return nodes


@abstract
class FallingLoad extends RefCounted:
	var id := ""
	var row: Dictionary = {}
	var origin := Vector3.ZERO
	var basis := Basis.IDENTITY
	var rest := Vector3.ZERO
	var parts: Array[String] = []
	var needs := 1
	var broken := 0
	var state: LoadState = LoadState.HELD
	var t := 0.0
	var ball_velocity := Vector3.ZERO
	var root: Node3D
	var whole: Node3D
	var after: Node3D
	var solids: Array[StaticBody3D] = []
	var marks: Array[Node3D] = []
	var late: Array[LateSolid] = []

	func fwd() -> Vector3: return basis.z
	func world(local_pt: Vector3) -> Vector3: return origin + basis * local_pt
	func local(point: Vector3) -> Vector3: return basis.inverse() * (point - origin)

	@abstract func warn_seconds() -> float
	@abstract func land_sound() -> String
	@abstract func dust_kind() -> String
	@abstract func build_parts(host: LoadHost) -> void
	@abstract func on_trigger(host: LoadHost) -> void
	@abstract func advance(host: LoadHost) -> bool
	@abstract func settle_pose(host: LoadHost) -> void

	func landing_half() -> Vector3: return Vector3(3.0, 1.0, 3.0)
	func crushes_on_land() -> bool: return true
	func compute_needs() -> int: return mini(int(row.get("needs", needs)), parts.size())
	func show_broken(_host: LoadHost, _part: String) -> void: pass
	func on_partial_damage(_host: LoadHost) -> void: pass
	func on_release(_host: LoadHost) -> void: pass
	func step_after(_host: LoadHost, _delta: float) -> void: pass
	func under(_point: Vector3) -> bool: return false
	func clear_ball_target(_host: LoadHost, _ball: Vector3) -> Vector3: return Vector3.INF
	func after_land(_host: LoadHost) -> void: pass
	func restore_extra_taken(_host: LoadHost, taken: int) -> int: return taken
	func restore_as_down(_host: LoadHost) -> void: pass
	func restore_after_settle(_host: LoadHost) -> void: pass

	func shudder(_host: LoadHost, shake: float) -> void:
		whole.position = origin + basis.x * shake

	func on_part_knocked(host: LoadHost, _part_id: String) -> bool:
		if state != LoadState.HELD:
			return false
		broken += 1
		if broken < needs:
			host.dust(world(Vector3(0.0, 6.0, 2.0)), Vector3(4.0, 0.5, 2.0), dust_kind(), Vector3.DOWN, 2.0)
			on_partial_damage(host)
			return false
		return true

	func let_go(host: LoadHost) -> void:
		for part_id: String in parts:
			host.settle_broken(part_id)
			show_broken(host, part_id.trim_prefix("fall_%s_" % id))

	func settle(host: LoadHost) -> void:
		for m: Node3D in marks:
			m.visible = true
		settle_pose(host)

	func emit_land_dust(host: LoadHost, at: Vector3) -> void:
		host.dust(at + Vector3.UP * 0.5, landing_half(), dust_kind(), fwd(), 14.0)

	# Nothing is left inside what fell: a caught ball is set on top, or out to the side, with its speed as it was.
	func clear_ball_on_land(host: LoadHost) -> void:
		var ball := host.ball()
		if ball == Vector3.INF:
			return
		var to := clear_ball_target(host, ball)
		if to != Vector3.INF:
			host.env.player.shift_to(to)

	func restore(host: LoadHost) -> void:
		var taken := 0
		for part_id: String in parts:
			if host.broken.has(part_id):
				taken += 1
				host.settle_broken(part_id)
				show_broken(host, part_id.trim_prefix("fall_%s_" % id))
		taken = restore_extra_taken(host, taken)
		broken = taken
		if taken < needs or needs == 0:
			if taken > 0:
				on_partial_damage(host)
			return
		state = LoadState.DOWN
		let_go(host)
		restore_as_down(host)
		settle(host)
		flatten(host, true)
		restore_after_settle(host)

	func add_part(host: LoadHost, part_name: String, centre: Vector3, size: Vector3, hp: float, extra := {}, count_part := true) -> String:
		var part_id := "fall_%s_%s" % [id, part_name]
		if count_part:
			parts.append(part_id)
		host.register_part_piece(part_id, self, world(centre), size, rad_to_deg(basis.get_euler().y), hp, dust_kind(), extra)
		return part_id

	func add_solid(host: LoadHost, centre: Vector3, size: Vector3) -> StaticBody3D:
		var shape := BoxShape3D.new()
		shape.size = size
		return add_body(host, shape, Transform3D(basis, world(centre)), true)

	func add_body(host: LoadHost, shape: Shape3D, at: Transform3D, on: bool) -> StaticBody3D:
		var b := host.add_solid_body(root, shape, at, on)
		solids.append(b)
		return b

	func add_camera_block(host: LoadHost, centre: Vector3, size: Vector3) -> AnimatableBody3D:
		return host.add_camera_block(root, Transform3D(basis, world(centre)), size)

	func add_mark(host: LoadHost, label: String, at: Vector3) -> void:
		var m := host.add_mark("%s_%s" % [id, label], at)
		if m != null:
			marks.append(m)

	func flatten(host: LoadHost, silent: bool) -> void:
		host.flatten_home(String(row.get("falls_on", "")), silent)

	func open_sky(host: LoadHost, top_m: float) -> void:
		host.open_sky_at(root, origin, top_m)

	func add_beam(host: LoadHost, from: Vector3, to: Vector3) -> MeshInstance3D:
		return host.add_beam(root, from, to)

	func on_ground(at: Vector3, host: LoadHost) -> Vector3:
		return Vector3(at.x, at.y + host.height(world(at)) - origin.y, at.z)


@abstract
class CartLoad extends FallingLoad:
	var chocks: Array[Node3D] = []
	var chock_from: Array[Vector3] = []

	func warn_seconds() -> float: return 0.0
	func dust_kind() -> String: return "iron"
	func shudder(_host: LoadHost, _shake: float) -> void: pass

	func build_parts(host: LoadHost) -> void:
		whole = host.model("pit_ore_cart", origin, basis, root)
		for side: float in [-1.0, 1.0]:
			chocks.append(host.model("pit_ore_chock", world(Vector3(side * 1.1, 0.0, 2.35)), basis, root))
			var _chock_id := add_part(host, "chock%d" % int(side), Vector3(side * 1.1, 0.25, 2.35), Vector3(0.6, 0.5, 0.9), 10.0)
		var _cart_id := add_part(host, "cart", Vector3(0.0, CART_SIZE.y * 0.5, 0.0), CART_SIZE, 40.0)

	func record_chock_origins() -> void:
		chock_from = [chocks[0].position, chocks[1].position]

	# The chocks are kicked out sideways as the wheels climb them.
	func kick_chocks(elapsed: float) -> void:
		var kick := minf(elapsed, 0.6)
		for i: int in 2:
			var way := -1.0 if i == 0 else 1.0
			chocks[i].position = chock_from[i] + basis.x * way * 5.0 * kick + Vector3.UP * (4.0 * kick - 8.0 * kick * kick)
			chocks[i].rotation.z = way * kick * 9.0

	func hide_cart_and_chocks() -> void:
		whole.visible = false
		for chock: Node3D in chocks:
			chock.visible = false

	func under(point: Vector3) -> bool:
		return Vector2(point.x - rest.x, point.z - rest.z).length() < 5.0 and absf(point.y - rest.y) < 4.0


class OreCartLoad extends CartLoad:
	var plan: CartPlan

	func land_sound() -> String: return "chain_crash"
	func on_release(host: LoadHost) -> void: _plan_cart(host)
	func restore_as_down(host: LoadHost) -> void: _plan_cart(host)

	func on_trigger(host: LoadHost) -> void:
		host.sound("chain_crash", origin, 6.0, 1.2)
		host.dust(world(Vector3(0.0, 0.6, 2.0)), Vector3(1.5, 0.4, 1.0), "timber", fwd(), 6.0)

	func _plan_cart(host: LoadHost) -> void:
		var forward := fwd()
		var lip := 4.0
		var d := 1.0
		while d <= CART_LIP_REACH_M:
			if host.height(origin + forward * d) < origin.y - CART_LIP_DROP_M:
				lip = maxf(1.0, d - 1.0)
				break
			d += 1.0
		var from := origin + forward * lip
		from.y = host.height(from)
		var to := origin + forward * (lip + 30.0)
		var home_cb: Callable = host.env.get("home_at", Callable())
		var home: Variant = home_cb.call(String(row.get("falls_on", ""))) if home_cb.is_valid() and row.has("falls_on") else null
		if row.has("lands"):
			to = Vector3(float(row.lands[0]), 0.0, float(row.lands[1]))
		elif home is Vector2:
			var home_v2: Vector2 = home
			to = Vector3(home_v2.x, 0.0, home_v2.y)
		to.y = host.height(to)
		var g := host.gravity()
		var span := maxf(8.0, Vector2(to.x - from.x, to.z - from.z).length())
		var drop := maxf(0.0, from.y - to.y)
		# The longest flight that needs no more than a small hop off the lip.
		var longest := (CART_MAX_LOFT + sqrt(CART_MAX_LOFT * CART_MAX_LOFT + 2.0 * g * drop)) / g
		var behind := maxf(0.0, ball_velocity.dot(forward))
		var speed := minf(CART_MAX_SPEED, maxf(span / longest, behind * 1.15))
		var start_speed := clampf(behind * 1.1, 8.0, speed)
		plan = CartPlan.new()
		plan.from = from
		plan.to = to
		plan.v0 = start_speed
		plan.v = speed
		plan.roll_s = 2.0 * lip / (start_speed + speed)
		plan.fly_s = span / speed
		plan.vy = (to.y - from.y + 0.5 * g * plan.fly_s * plan.fly_s) / plan.fly_s
		rest = to
		record_chock_origins()
		host.sound("prop_crew_collapse", origin, 2.0, 1.3)

	func advance(host: LoadHost) -> bool:
		var at: Vector3
		var pitch := 0.0
		if t < plan.roll_s:
			var accel := (plan.v - plan.v0) / plan.roll_s
			at = origin + fwd() * (plan.v0 * t + 0.5 * accel * t * t)
			at.y = host.height(at)
		else:
			var f := minf(t - plan.roll_s, plan.fly_s)
			var u := f / plan.fly_s
			var flat := plan.from.lerp(plan.to, u)
			at = Vector3(flat.x, plan.from.y + plan.vy * f - 0.5 * host.gravity() * f * f, flat.z)
			pitch = u * u * PI * 0.55
		var facing := basis * Basis(Vector3.RIGHT, pitch)
		whole.transform = Transform3D(facing, at + Vector3.UP * 1.2 - facing * Vector3(0.0, 1.2, 0.0))
		kick_chocks(t)
		return t >= plan.roll_s + plan.fly_s

	func settle_pose(host: LoadHost) -> void:
		hide_cart_and_chocks()
		after = host.model("pit_ore_cart_broken", rest, basis, root)
		var _wreck := add_solid(host, local(rest + Vector3.UP * 0.7), Vector3(3.4, 1.4, 4.2))

	func clear_ball_target(_host: LoadHost, ball: Vector3) -> Vector3:
		var q := basis.inverse() * (ball - rest)
		if absf(q.x) < 1.7 + BALL_R and absf(q.z) < 2.1 + BALL_R and q.y < 1.4 + BALL_R:
			return Vector3(ball.x, rest.y + 1.4 + BALL_R + 0.1, ball.z)
		return Vector3.INF


class RailCartLoad extends CartLoad:
	var onward := Vector2.ZERO
	var bends := PackedVector2Array()
	var from_mps := 0.0
	var hit_ids: Dictionary = {}
	var puff_index := 0

	func land_sound() -> String: return "rockfall_boom"
	func on_release(host: LoadHost) -> void: _plan_rail(host)
	func restore_as_down(host: LoadHost) -> void: _plan_rail(host)
	func clear_ball_on_land(_host: LoadHost) -> void: pass

	func build_parts(host: LoadHost) -> void:
		# A track with a bend leaves its mouth on one line and runs the rest of the way on the row's yaw. With a
		# switch it forks from an earlier row's track at the bend and is clear of it at the switch's far end.
		onward = Vector2(basis.z.x, basis.z.z)
		bends = PackedVector2Array()
		for key: String in ["via", "switch"]:
			if row.has(key):
				bends.append(Vector2(float(row[key][0]), float(row[key][1])))
		if row.has("via"):
			var out := Vector3(bends[0].x, origin.y, bends[0].y) - origin
			basis = Basis(Vector3.UP, atan2(out.x, out.z))
		super.build_parts(host)
		var forks := row.has("switch")
		var line := MineTrack.lay(root, func(along: float) -> Transform3D: return Transform3D(_track_facing(host, along), _on_track(host, along)),
			RAIL_START_M, float(row.roll_m), id.hash(), host.tracks, forks)
		host.tracks.append(line)
		if not forks:
			return
		var fork := bends[0]
		host.on_share_rail_track.call(line, fork, bends[1])
		var out_dir := signf((bends[1] - fork).dot(Vector2(basis.x.x, basis.x.z)))
		var beside := Vector3(fork.x, 0.0, fork.y) + basis.x * out_dir * LEVER_ASIDE_M
		beside.y = host.height(beside)
		MineTrack.stand(root, Transform3D(basis * Basis(Vector3.UP, 0.0 if out_dir > 0.0 else PI), beside))

	func _on_track(host: LoadHost, along: float) -> Vector3:
		var seen := MineTrack.way(Vector2(origin.x, origin.z), bends, onward, along, MineTrack.SWITCH_EASE_M if row.has("switch") else 0.0)
		var at := Vector3(seen.x, 0.0, seen.y)
		at.y = host.height(at)
		return at

	func _track_facing(host: LoadHost, along: float) -> Basis:
		return Basis.looking_at(_on_track(host, along) - _on_track(host, along + 2.0), Vector3.UP)

	func on_trigger(host: LoadHost) -> void:
		host.sound("chain_crash", origin, 6.0, 1.2)
		host.on_cart_dust.call(world(Vector3(0.0, 0.6, 2.0)), Vector3(1.5, 0.4, 1.0), "timber", fwd(), 6.0, RAIL_DUST_MOST)

	func _plan_rail(host: LoadHost) -> void:
		from_mps = clampf(ball_velocity.dot(fwd()) + 3.0, RAIL_FROM_MPS, RAIL_TOP_MPS)
		hit_ids = {}
		puff_index = 0
		rest = _on_track(host, float(row.roll_m))
		record_chock_origins()

	# It has no solid: it passes through a ball and through what it hits, so it never takes speed.
	func advance(host: LoadHost) -> bool:
		var climb := minf(t, (RAIL_TOP_MPS - from_mps) / RAIL_ACCEL)
		var along := minf(from_mps * climb + 0.5 * RAIL_ACCEL * climb * climb + RAIL_TOP_MPS * (t - climb), float(row.roll_m))
		var at := _on_track(host, along)
		whole.transform = Transform3D(_track_facing(host, along), at)
		kick_chocks(t)
		var puff := int(t / RAIL_ORE_EVERY_S)
		if puff != puff_index:
			puff_index = puff
			host.on_cart_dust.call(at + Vector3.UP * 2.0, Vector3(1.0, 0.4, 1.4), "rock", -fwd(), 7.0, 1)
		for enemy: Node3D in host.living():
			var spot := enemy.global_position
			var half: Variant = enemy.get("half_height")
			var feet_y := spot.y - float(half if half != null else 0.0)
			if Vector2(spot.x - at.x, spot.z - at.z).length() < RAIL_REACH_M and absf(feet_y - at.y) < 3.0 \
					and not hit_ids.has(enemy.get_instance_id()):
				hit_ids[enemy.get_instance_id()] = true
				host.on_hit.call(self, enemy, CRUSH_FORCE, fwd())
		return along >= float(row.roll_m)

	func settle_pose(host: LoadHost) -> void:
		hide_cart_and_chocks()
		# Wreckage you roll through: it lies on the way down, where a solid would stop a ball.
		after = host.model("pit_ore_cart_broken", rest, _track_facing(host, float(row.roll_m) - 2.0), root)

	func emit_land_dust(host: LoadHost, at: Vector3) -> void:
		host.on_cart_dust.call(at + Vector3.UP * 0.5, landing_half(), dust_kind(), fwd(), 14.0, RAIL_DUST_MOST)


class DropDeckLoad extends FallingLoad:
	var body: AnimatableBody3D
	var tilt := 0.0
	var props: Dictionary = {}
	var planks_part_id := ""

	func warn_seconds() -> float: return 0.5
	func land_sound() -> String: return "prop_crew_collapse"
	func dust_kind() -> String: return "timber"
	func landing_half() -> Vector3: return Vector3(8.0, 1.0, 6.0)

	func build_parts(host: LoadHost) -> void:
		# The hinge sits on the cliff top; the ground at the origin itself may already be below it.
		origin.y = float(row.get("y", host.height(world(Vector3(0.0, 0.0, -2.0)))))
		body = AnimatableBody3D.new()
		body.name = "DeckBody"
		body.sync_to_physics = false
		body.collision_layer = 1
		body.collision_mask = 0
		body.add_child(LoadHost.box_shape(DECK_SIZE, Vector3(0.0, -DECK_SIZE.y * 0.5, DECK_SIZE.z * 0.5)))
		root.add_child(body)
		body.transform = Transform3D(basis, origin)
		var _deck_model := host.model("pit_drop_deck", Vector3.ZERO, Basis.IDENTITY, body)
		tilt = float(row.get("tilt_deg", _tilt_to_ground(host)))
		rest = world(Vector3(0.0, 0.0, DECK_SIZE.z * cos(deg_to_rad(tilt))))
		for i: int in PROP_SPOTS.size():
			var spot: Vector2 = PROP_SPOTS[i]
			var foot := world(Vector3(spot.x, 0.0, spot.y))
			foot.y = host.height(foot)
			var tall := origin.y - DECK_SIZE.y - foot.y
			if tall < 1.2:
				continue
			var part_name := "prop%d" % i
			var prop := host.model("pit_deck_prop", foot, basis, root)
			prop.scale = Vector3(1.0, tall / PROP_M, 1.0)
			var stump := host.model("pit_deck_prop_snapped", foot, basis, root)
			stump.scale = Vector3(1.0, minf(1.0, tall / PROP_M), 1.0)
			stump.visible = false
			props[part_name] = DeckProp.new(prop, stump)
			var _prop_id := add_part(host, part_name, local(foot + Vector3.UP * tall * 0.5), Vector3(0.8, tall, 0.8), 30.0)
		needs = parts.size()
		# A slam on the planks does the work of all the props. Rolling over them does nothing.
		planks_part_id = add_part(host, "planks", Vector3(0.0, -DECK_SIZE.y * 0.5, DECK_SIZE.z * 0.5), DECK_SIZE, 1.0,
			{"only_by": "slam", "solid": false}, false)
		add_mark(host, "top", world(Vector3(0.0, 0.0, -5.0)))
		add_mark(host, "foot", rest + fwd() * 5.0)

	func _tilt_to_ground(host: LoadHost) -> float:
		var deg := DECK_TILT_DEG.x
		while deg < DECK_TILT_DEG.y:
			var a := deg_to_rad(deg)
			var tip := world(Vector3(0.0, -sin(a) * DECK_SIZE.z, cos(a) * DECK_SIZE.z))
			if tip.y <= host.height(tip) + 0.2:
				break
			deg += 0.5
		return deg

	func _pose_deck(host: LoadHost, deg: float) -> void:
		var a := deg_to_rad(deg)
		body.transform = Transform3D(basis * Basis(Vector3.RIGHT, a), origin)
		# Planks coming down on a ball below them would pin it, so they only carry a ball that is on top.
		var ball := host.ball()
		if ball != Vector3.INF:
			var p := local(ball)
			var is_under := absf(p.x) < DECK_SIZE.x * 0.5 + BALL_R and p.z > 0.0 and p.z < DECK_SIZE.z \
				and p.y < -p.z * tan(a) - DECK_SIZE.y * 0.5
			body.collision_layer = 0 if is_under else 1

	func show_broken(_host: LoadHost, part_name: String) -> void:
		if props.has(part_name):
			var dp: DeckProp = props[part_name]
			dp.whole.visible = false
			dp.stump.visible = true

	func on_part_knocked(host: LoadHost, part_id: String) -> bool:
		if state != LoadState.HELD:
			return false
		broken = needs if part_id == planks_part_id else broken + 1
		if broken < needs:
			host.dust(world(Vector3(0.0, 6.0, 2.0)), Vector3(4.0, 0.5, 2.0), dust_kind(), Vector3.DOWN, 2.0)
			on_partial_damage(host)
			return false
		return true

	func on_partial_damage(host: LoadHost) -> void:
		_pose_deck(host, DECK_SAG_DEG * float(broken) / float(needs) * 0.6)

	func let_go(host: LoadHost) -> void:
		super.let_go(host)
		if planks_part_id != "":
			host.settle_broken(planks_part_id)

	func on_trigger(host: LoadHost) -> void:
		host.dust(world(Vector3(0.0, 0.0, 12.0)), Vector3(7.0, 0.5, 10.0), "timber", Vector3.DOWN, 2.0)

	func shudder(host: LoadHost, shake: float) -> void:
		_pose_deck(host, lerpf(0.0, DECK_SAG_DEG, t / warn_seconds()) + shake * 3.0)

	func advance(host: LoadHost) -> bool:
		var u := clampf(t / DECK_FALL_S, 0.0, 1.0)
		_pose_deck(host, lerpf(DECK_SAG_DEG, tilt, u * u))
		return u >= 1.0

	func settle_pose(_host: LoadHost) -> void:
		body.transform = Transform3D(basis * Basis(Vector3.RIGHT, deg_to_rad(tilt)), origin)
		body.collision_layer = 1

	func under(point: Vector3) -> bool:
		var p := local(point)
		return absf(p.x) < DECK_SIZE.x * 0.5 and p.z > 0.0 and p.z < DECK_SIZE.z and p.y < 1.5

	func clear_ball_target(host: LoadHost, ball: Vector3) -> Vector3:
		var p := local(ball)
		var a := deg_to_rad(tilt)
		var below := -p.z * tan(a) - DECK_SIZE.y
		if absf(p.x) < DECK_SIZE.x * 0.5 + BALL_R and p.z > 0.0 and p.z < DECK_SIZE.z * cos(a) + BALL_R \
				and p.y < -p.z * tan(a):
			var room := origin.y + below - host.height(ball)
			if room < BALL_R * 2.0 + 0.4:
				if -p.z * tan(a) - p.y + BALL_R < LIFT_MAX_M * 0.5:
					return world(Vector3(p.x, -p.z * tan(a) + BALL_R + 0.3, p.z))
				var side := signf(p.x) if p.x != 0.0 else 1.0
				var out := world(Vector3(side * (DECK_SIZE.x * 0.5 + BALL_R + 0.6), 0.0, p.z))
				out.y = host.height(out) + BALL_R + 0.1
				return out
		return Vector3.INF

	func restore_extra_taken(host: LoadHost, taken: int) -> int:
		return needs if planks_part_id != "" and host.broken.has(planks_part_id) else taken


class OreBinLoad extends FallingLoad:
	var leg_cuts: Array = []
	var heap_node: Node3D
	var stream_node: Node3D
	var heap_body: StaticBody3D

	func warn_seconds() -> float: return 0.45
	func land_sound() -> String: return "rockfall_boom"
	func dust_kind() -> String: return "rock"
	func landing_half() -> Vector3: return Vector3(HEAP_R, 1.0, HEAP_R)
	func after_land(host: LoadHost) -> void: _drop_cache(host)
	func restore_after_settle(host: LoadHost) -> void: _drop_cache(host)

	func build_parts(host: LoadHost) -> void:
		whole = host.model("pit_ore_bin", origin, basis, root)
		after = host.model("pit_ore_bin_empty", origin, basis, root)
		after.visible = false
		var _hopper := add_solid(host, Vector3(0.0, 9.5, 0.0), Vector3(9.4, 8.3, 9.4))
		leg_cuts = [LoadHost.cut_mesh(whole, BIN_LEGS.size(), _leg_of), LoadHost.cut_mesh(after, BIN_LEGS.size(), _leg_of)]
		for leg: Vector2i in BIN_LEGS:
			var _leg_id := add_part(host, "leg%d_%d" % [leg.x, leg.y], Vector3(3.85 * leg.x, 2.55, 3.85 * leg.y), Vector3(0.95, 5.1, 0.95), 40.0)
		var _gate_id := add_part(host, "gate", Vector3(0.0, 3.4, 3.99), Vector3(3.4, 1.95, 0.4), 30.0)
		var centre := world(Vector3(0.0, 0.0, HEAP_AHEAD_M))
		centre.y = host.height(centre)
		rest = centre
		heap_node = host.model("pit_ore_heap", centre, basis, root)
		heap_node.visible = false
		var mouth := world(Vector3(0.0, 0.0, 5.0))
		mouth.y = host.height(mouth)
		stream_node = host.model("pit_ore_stream", mouth, basis, root)
		stream_node.scale = Vector3(1.0, (origin.y + 4.3 - mouth.y) / 5.35, 1.0)
		stream_node.visible = false
		for k: int in HEAP_CONES.size() - 1:
			var cone := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for i: int in HEAP_SIDES:
				var a := TAU * float(i) / HEAP_SIDES
				for edge: Vector2 in [HEAP_CONES[k], HEAP_CONES[k + 1]]:
					points.append(Vector3(cos(a) * edge.x, edge.y, sin(a) * edge.x))
			cone.points = points
			if heap_body == null:
				heap_body = add_body(host, cone, Transform3D(basis, centre), false)
			else:
				var holder := CollisionShape3D.new()
				holder.shape = cone
				heap_body.add_child(holder)
		add_mark(host, "foot", centre + fwd() * (HEAP_R + 4.0))

	# The four corner legs, in BIN_LEGS order. The beams over them stay.
	static func _leg_of(mid: Vector3) -> int:
		if absf(mid.x) < 3.3 or absf(mid.z) < 3.3 or mid.y >= 4.9:
			return -1
		return BIN_LEGS.find(Vector2i(signi(int(mid.x * 10.0)), signi(int(mid.z * 10.0))))

	func show_broken(_host: LoadHost, part_name: String) -> void:
		if not part_name.begins_with("leg"):
			return
		var sides := part_name.trim_prefix("leg").split("_")
		var leg := BIN_LEGS.find(Vector2i(int(sides[0]), int(sides[1])))
		for cuts: Array in leg_cuts:
			if leg >= 0 and leg < cuts.size():
				(cuts[leg] as Node3D).visible = false

	func let_go(host: LoadHost) -> void:
		for part_id: String in parts:
			# The bin keeps standing on the legs the ball did not take.
			if part_id.contains("_leg"):
				continue
			host.settle_broken(part_id)
			show_broken(host, part_id.trim_prefix("fall_%s_" % id))

	func on_trigger(host: LoadHost) -> void:
		host.dust(world(Vector3(0.0, 3.6, 4.6)), Vector3(1.6, 0.5, 0.6), "rock", fwd(), 6.0)

	func shudder(host: LoadHost, shake: float) -> void:
		super.shudder(host, shake)
		var gate := whole.find_child("Gate", true, false) as Node3D
		if gate != null:
			gate.rotation.x = -deg_to_rad(GATE_OPEN_DEG) * clampf(t / warn_seconds(), 0.0, 1.0)

	func on_release(host: LoadHost) -> void:
		stream_node.visible = true
		heap_node.visible = true
		host.sound("cave_in_rumble", origin, 6.0, 1.15)

	func advance(host: LoadHost) -> bool:
		var u := clampf(t / POUR_S, 0.0, 1.0)
		var grow := 1.0 - (1.0 - u) * (1.0 - u)
		heap_node.scale = Vector3(lerpf(0.15, 1.0, grow), lerpf(0.05, 1.0, u), lerpf(0.15, 1.0, grow))
		if int(t * 8.0) != int((t - 1.0 / 60.0) * 8.0):
			host.dust(rest + Vector3.UP, Vector3(3.0 * grow, 0.5, 3.0 * grow), "rock", fwd(), 4.0)
		return u >= 1.0

	func settle_pose(_host: LoadHost) -> void:
		whole.visible = false
		after.visible = true
		stream_node.visible = false
		heap_node.visible = true
		heap_node.scale = Vector3.ONE
		heap_body.collision_layer = 1

	func under(point: Vector3) -> bool:
		return Vector2(point.x - rest.x, point.z - rest.z).length() < HEAP_R and absf(point.y - rest.y) < 5.0

	func clear_ball_target(_host: LoadHost, ball: Vector3) -> Vector3:
		var r := Vector2(ball.x - rest.x, ball.z - rest.z).length()
		var top := rest.y + _heap_top(r)
		if r < HEAP_CONES[0].x and ball.y - BALL_R < top and ball.y > rest.y - 2.0:
			return Vector3(ball.x, top + BALL_R + 0.2, ball.z)
		return Vector3.INF

	func _drop_cache(host: LoadHost) -> void:
		var cache_id := "fall_%s_cache" % id
		if host.broken.has(cache_id):
			return
		host.env.pieces.add_piece({"id": cache_id, "tier": 3, "at": rest + Vector3.UP * (HEAP_H + 0.6),
			"size": Vector3(1.6, 1.3, 1.6), "hp": 30.0, "scrap_reward": 18, "family": "scrap",
			"on_break": host.on_mark_broken})

	static func _heap_top(r: float) -> float:
		for k: int in HEAP_CONES.size() - 1:
			var low: Vector2 = HEAP_CONES[k]
			var high: Vector2 = HEAP_CONES[k + 1]
			if r >= high.x:
				return lerpf(low.y, high.y, clampf((low.x - r) / (low.x - high.x), 0.0, 1.0))
		return HEAP_H


class ShoredBrowLoad extends FallingLoad:
	var posts: Array = []
	var wall: Array[StaticBody3D] = []
	var cap: AnimatableBody3D
	var wedge_body: StaticBody3D

	func warn_seconds() -> float: return 0.55
	func land_sound() -> String: return "rockfall_boom"
	func dust_kind() -> String: return "rock"
	func landing_half() -> Vector3: return Vector3(10.0, 1.0, 4.0)

	func build_parts(host: LoadHost) -> void:
		origin.y = host.height(world(Vector3(0.0, 0.0, 2.0)))
		whole = host.model("pit_shored_brow", origin, basis, root)
		posts = LoadHost.cut_mesh(whole, BROW_POSTS, _post_of)
		after = host.model("pit_shored_brow_fallen", origin, basis, root)
		after.visible = false
		wall = [add_solid(host, Vector3(0.0, 2.55, -1.35), Vector3(19.6, 5.1, 2.2)),
			add_solid(host, Vector3(0.0, 6.32, 0.0), Vector3(20.0, 3.25, 4.95))]
		cap = add_camera_block(host, Vector3(0.0, 6.32, 0.0), Vector3(20.0, 3.25, 4.95))
		for i: int in BROW_POSTS:
			var _brow_post_id := add_part(host, "post%d" % i, Vector3(_post_x(i), 2.4, BROW_POST_Z), Vector3(0.6, 4.8, 0.6), 30.0)
		needs = 4
		var wedge := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for x: float in [-9.8, 9.8]:
			for p: Vector2 in WEDGE:
				points.append(Vector3(x, p.y, p.x))
		wedge.points = points
		wedge_body = add_body(host, wedge, Transform3D(basis, origin), false)
		rest = world(Vector3.ZERO)
		add_mark(host, "foot", world(Vector3(0.0, 0.0, 9.0)))

	static func _post_x(i: int) -> float: return -8.4 + 2.4 * i

	static func _post_of(mid: Vector3) -> int:
		# The sill and the cap beam run the whole width and stay.
		if absf(mid.z - BROW_POST_Z) >= 0.4 or mid.y <= 0.37 or mid.y >= 4.5:
			return -1
		var i := roundi((mid.x + 8.4) / 2.4)
		return i if i >= 0 and i < BROW_POSTS and absf(mid.x - _post_x(i)) < 0.4 else -1

	static func _wedge_top(z: float) -> float:
		for i: int in range(2, WEDGE.size() - 1):
			var a: Vector2 = WEDGE[i]
			var b: Vector2 = WEDGE[i + 1]
			if z <= a.x and z >= b.x:
				return lerpf(a.y, b.y, (a.x - z) / (a.x - b.x))
		return WEDGE[WEDGE.size() - 1].y if z < WEDGE[WEDGE.size() - 1].x else 0.0

	func show_broken(_host: LoadHost, part_name: String) -> void:
		if part_name.begins_with("post"):
			var i := int(part_name.trim_prefix("post"))
			if i >= 0 and i < posts.size():
				(posts[i] as Node3D).visible = false

	func on_trigger(host: LoadHost) -> void:
		host.dust(world(Vector3(0.0, 4.6, 2.0)), Vector3(9.0, 0.4, 1.0), "rock", Vector3.DOWN, 2.0)

	func advance(_host: LoadHost) -> bool:
		var u := clampf(t / BROW_FALL_S, 0.0, 1.0)
		whole.transform = Transform3D(basis * Basis(Vector3.RIGHT, 0.12 * u * u), origin + Vector3.DOWN * 4.6 * u * u)
		cap.transform = whole.transform.translated_local(Vector3(0.0, 6.32, 0.0))
		return u >= 1.0

	func settle_pose(_host: LoadHost) -> void:
		whole.visible = false
		after.visible = true
		for w: StaticBody3D in wall:
			w.collision_layer = 0
		wedge_body.collision_layer = 1
		cap.collision_layer = 0

	func under(point: Vector3) -> bool:
		var p := local(point)
		return absf(p.x) < 10.0 and p.z > WEDGE[0].x and p.z < WEDGE[1].x and p.y > -2.0 and p.y < 5.0

	func clear_ball_target(_host: LoadHost, ball: Vector3) -> Vector3:
		var p := local(ball)
		if absf(p.x) < 9.8 + BALL_R and p.z > WEDGE[0].x - BALL_R and p.z < WEDGE[1].x and p.y > -1.0:
			var top := _wedge_top(p.z)
			if p.y - BALL_R < top:
				return world(Vector3(p.x, top + BALL_R + 0.2, maxf(p.z, WEDGE[0].x + BALL_R)))
		return Vector3.INF


class LogRickLoad extends FallingLoad:
	var logs: Array[RollingLog] = []

	func warn_seconds() -> float: return 0.2
	func land_sound() -> String: return "destructible_timber"
	func dust_kind() -> String: return "timber"
	func crushes_on_land() -> bool: return false
	func advance(_host: LoadHost) -> bool: return true

	func build_parts(host: LoadHost) -> void:
		whole = host.model("pit_log_rick", origin, basis, root)
		after = host.model("pit_log_rick_broken", origin, basis, root)
		after.visible = false
		var _rick_id := add_part(host, "rick", Vector3(0.0, 1.2, 0.0), Vector3(3.6, 2.4, 3.5), 40.0)
		rest = origin

	func on_trigger(host: LoadHost) -> void:
		host.dust(world(Vector3(0.0, 1.0, 0.0)), Vector3(1.8, 0.6, 1.8), "timber", fwd(), 6.0)

	func on_release(host: LoadHost) -> void:
		whole.visible = false
		after.visible = true
		_start_logs(host)

	func settle_pose(_host: LoadHost) -> void:
		whole.visible = false
		after.visible = true

	func restore_after_settle(host: LoadHost) -> void:
		_start_logs(host)
		for stick: RollingLog in logs:
			stick.t = 30.0
			_pose_log(stick)

	func _start_logs(host: LoadHost) -> void:
		# Fast enough from a standing hit to clear the lip and cross the bench below.
		var speed := clampf(12.0 + maxf(0.0, ball_velocity.dot(fwd())) * 0.4, 12.0, 18.0)
		var track := _roll_path(host, origin, fwd(), speed, float(row.get("roll_m", 45.0)))
		logs.clear()
		for i: int in LOG_SEATS.size():
			var stick := RollingLog.new()
			stick.node = host.model("log", origin, basis, root)
			stick.facing = basis
			stick.seat = LOG_SEATS[i]
			stick.delay = 0.09 * [3, 2, 0, 4, 1][i]
			stick.path = track.path
			stick.run = track.run
			stick.moving = true
			logs.append(stick)
			_pose_log(stick)

	# Where a log goes from `from` heading `dir`: down the ground, over a lip, to rest or against a wall.
	func _roll_path(host: LoadHost, from: Vector3, dir: Vector3, speed: float, reach: float) -> Dictionary:
		var at := Vector3(from.x, host.height(from) + LOG_R, from.z)
		var path := PackedVector3Array([at])
		var run := PackedFloat32Array([0.0])
		var g := host.gravity()
		var v := speed
		var vy := 0.0
		var gone := 0.0
		for _i: int in LOG_STEPS:
			var next := at + dir * v * LOG_DT
			var ground := host.height(next) + LOG_R
			if ground - at.y > 0.9:
				break
			vy -= g * LOG_DT
			var y := at.y + vy * LOG_DT
			if y <= ground + 0.05:
				vy = minf(0.0, (ground - at.y) / LOG_DT)
				y = ground
				var slope := clampf(at.y - (host.height(at + dir) + LOG_R), -0.8, 0.8)
				v += (g * slope * 0.6 - LOG_DRAG - (12.0 if gone > reach else 0.0)) * LOG_DT
			at = Vector3(next.x, y, next.z)
			gone += v * LOG_DT
			path.append(at)
			run.append(gone)
			if v <= 0.5:
				break
			v = minf(v, 26.0)
		return {"path": path, "run": run}

	static func _pose_log(stick: RollingLog) -> void:
		var elapsed := maxf(0.0, stick.t - stick.delay)
		var k := mini(int(elapsed / LOG_DT), stick.path.size() - 1)
		var frac := clampf(elapsed / LOG_DT - k, 0.0, 1.0)
		var next := mini(k + 1, stick.path.size() - 1)
		var at := stick.path[k].lerp(stick.path[next], frac)
		stick.rolled = lerpf(stick.run[k], stick.run[next], frac)
		# A log leaves its seat in the stack as it starts to roll.
		var seated := clampf(1.0 - elapsed * 3.0, 0.0, 1.0)
		var yaw := (stick.seat.x * 0.14) * (1.0 - seated)
		at += stick.facing.z * stick.seat.x * (1.0 + (1.0 - seated) * 1.6) + Vector3.UP * (stick.seat.y - LOG_R) * seated
		stick.node.transform = Transform3D(stick.facing * Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, stick.rolled / LOG_R), at)
		stick.moving = k < stick.path.size() - 1

	func step_after(host: LoadHost, delta: float) -> void:
		if logs.is_empty():
			return
		var ball := host.ball()
		var v := host.player_velocity()
		var flat := Vector3(v.x, 0.0, v.z)
		for stick: RollingLog in logs:
			if stick.moving:
				stick.t += delta
				_pose_log(stick)
				if stick.t > stick.delay:
					_log_hits(host, stick)
			if ball == Vector3.INF or flat.length() < LOG_KICK_SPEED or host.clock - stick.kicked_at < LOG_KICK_GAP_S:
				continue
			if not stick.moving and _touches(stick, ball, BALL_R + LOG_R + 0.2):
				_kick_log(host, stick, flat)

	static func _touches(stick: RollingLog, point: Vector3, reach: float) -> bool:
		var p := stick.node.global_transform.affine_inverse() * point
		return p.distance_to(Vector3(clampf(p.x, -LOG_LEN * 0.5, LOG_LEN * 0.5), 0.0, 0.0)) < reach

	func _log_hits(host: LoadHost, stick: RollingLog) -> void:
		for enemy: Node3D in host.living():
			if stick.struck.has(enemy.get_instance_id()):
				continue
			var reach: float = float(enemy.get("half_height") if enemy.get("half_height") != null else 0.8) + LOG_R + 0.3
			if not _touches(stick, enemy.global_position, reach):
				continue
			stick.struck[enemy.get_instance_id()] = true
			host.on_hit.call(self, enemy, LOG_FORCE, stick.facing.z)
			host.sound("destructible_timber", stick.node.global_position, 2.0)

	func _kick_log(host: LoadHost, stick: RollingLog, flat: Vector3) -> void:
		stick.kicked_at = host.clock
		var dir := flat.normalized()
		var at := stick.node.global_position
		var track := _roll_path(host, at, dir, minf(22.0, flat.length() * 1.1), 30.0)
		stick.path = track.path
		stick.run = track.run
		stick.t = 0.0
		stick.delay = 0.0
		stick.seat = Vector2(0.0, LOG_R)
		stick.facing = Basis(Vector3.UP.cross(dir).normalized(), Vector3.UP, dir)
		stick.struck = {}
		stick.moving = true
		host.sound("destructible_timber", at, 0.0, 1.2)


class ShoringSetLoad extends FallingLoad:
	var heap_solid: LateSolid

	func warn_seconds() -> float: return 0.3
	func land_sound() -> String: return "prop_crew_collapse"
	func dust_kind() -> String: return "timber"
	func landing_half() -> Vector3: return Vector3(SET_HALF_W, 0.8, HEAP_DEPTH)
	func clear_ball_on_land(_host: LoadHost) -> void: pass

	func build_parts(host: LoadHost) -> void:
		whole = host.model("sink_shoring_set", origin, basis, root)
		after = host.model("sink_shoring_set_collapsed", origin, basis, root)
		after.visible = false
		rest = origin
		for side: int in [-1, 1]:
			var _set_post_id := add_part(host, "post%d" % side, Vector3(side * SET_POST_X, SET_TALL * 0.5, 0.0), Vector3(0.9, SET_TALL, 0.9), 30.0)
		needs = 1
		for view: MeshInstance3D in after.find_children("*", "MeshInstance3D", true, false):
			var to_load := after.transform.affine_inverse() * root.global_transform.affine_inverse() * view.global_transform
			GroundLie.view(view, to_load, on_ground.bind(host))
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(host.on_laid_set.call(self))
		var reach := LoadHost.low_reach_at(0.0)
		heap_solid = LateSolid.new(add_body(host, shape, Transform3D(basis, origin), false),
			Vector2(LOW_CREST_M + reach, reach), LOW_HIGH)

	func on_trigger(host: LoadHost) -> void:
		host.dust(world(Vector3(0.0, SET_TALL, 0.0)), Vector3(SET_HALF_W, 0.4, 0.6), "timber", Vector3.DOWN, 4.0)

	func advance(_host: LoadHost) -> bool:
		var u := clampf(t / SET_FALL_S, 0.0, 1.0)
		whole.transform = Transform3D(basis * Basis(Vector3.RIGHT, 0.5 * u * u), origin + Vector3.DOWN * 3.5 * u * u)
		return u >= 1.0

	func settle_pose(_host: LoadHost) -> void:
		whole.visible = false
		after.visible = true
		late = [heap_solid]

	func under(point: Vector3) -> bool:
		var p := local(point)
		return absf(p.x) < SET_HALF_W and absf(p.z) < HEAP_DEPTH and p.y > -3.0 and p.y < 5.0


class RoofSlabLoad extends FallingLoad:
	var top := ROOF_H
	var group := ""
	var rank := 0
	var beams: Array[RoofBeam] = []
	var timbers: Dictionary = {}
	var chunks: Array[RoofChunk] = []
	var spread := -1.0

	func warn_seconds() -> float: return 0.5
	func land_sound() -> String: return "rockfall_boom"
	func dust_kind() -> String: return "rock"
	func landing_half() -> Vector3: return Vector3(SLAB_HALF.x, 1.0, SLAB_HALF.y)
	func compute_needs() -> int: return int(row.get("needs", 2))
	# The other timbers of a roof still stand and still hold the rest of it.
	func let_go(_host: LoadHost) -> void: pass
	func clear_ball_on_land(host: LoadHost) -> void: host.on_push_clear.call(self)

	func _timber(key: String) -> TimberPost:
		var post: TimberPost = timbers[key]
		return post

	# The first load of a group stands the timbers; every slab of it hangs on all of them.
	func build_parts(host: LoadHost) -> void:
		top = float(row.get("top_m", ROOF_H))
		group = String(row.group)
		rank = int(host.on_roof_rank.call(group))
		var high := Vector3.UP * top
		whole = host.model("sink_roof_slab", origin + high, basis, root)
		var _rim := host.model("sink_roof_rim", origin + high, basis, root)
		after = host.model("sink_roof_slab_broken", origin, basis, root)
		after.visible = false
		_make_chunks(host)
		rest = origin
		var posts: Array = row.get("posts", [])
		if posts.is_empty():
			host.on_roof_tie_owner.call(group, self)
			return
		for i: int in posts.size():
			var foot := Vector3(float(posts[i][0]), 0.0, float(posts[i][1]))
			foot.y = host.height(foot)
			var tall := origin.y + top - foot.y
			var post_whole := host.model("sink_room_timber", foot, basis, root)
			post_whole.scale = Vector3(1.0, tall / ROOF_H, 1.0)
			var snap := host.model("sink_room_timber_snap", foot, basis, root)
			snap.visible = false
			var part_name := "post%d" % i
			timbers[part_name] = TimberPost.new(post_whole, snap, foot)
			var _timber_part_id := add_part(host, part_name, local(foot + Vector3.UP * tall * 0.5), Vector3(1.2, tall, 1.2), POST_HP)
		_ring_beams(host)
		tie_to_timbers(host, timbers, origin, top)

	# The roof the timbers hold up: a beam from each head to the next one round.
	func _ring_beams(host: LoadHost) -> void:
		var names: Array = timbers.keys()
		var middle := Vector3.ZERO
		for part_name: String in names:
			middle += _timber(part_name).foot / names.size()
		names.sort_custom(func(a: String, b: String) -> bool:
			var u := _timber(a).foot - middle
			var v := _timber(b).foot - middle
			return atan2(u.x, u.z) < atan2(v.x, v.z))
		for i: int in names.size():
			var curr: String = names[i]
			var next: String = names[(i + 1) % names.size()]
			beams.append(RoofBeam.new([curr, next], add_beam(host, _head(curr), _head(next))))

	# A slab hangs from the two heads nearest to it.
	func tie_to_timbers(host: LoadHost, owner_timbers: Dictionary, owner_origin: Vector3, owner_top: float) -> void:
		if owner_timbers.is_empty():
			return
		var names: Array = owner_timbers.keys()
		names.sort_custom(func(a: String, b: String) -> bool:
			var ta: TimberPost = owner_timbers[a]
			var tb: TimberPost = owner_timbers[b]
			return ta.foot.distance_squared_to(origin) < tb.foot.distance_squared_to(origin))
		var hook := origin + Vector3.UP * (top + 1.5)
		for part_name: String in names.slice(0, 2):
			var post: TimberPost = owner_timbers[part_name]
			var head_pos := Vector3(post.foot.x, owner_origin.y + owner_top - 0.5, post.foot.z)
			beams.append(RoofBeam.new([part_name], add_beam(host, head_pos, hook)))

	func _head(part_name: String) -> Vector3:
		var foot := _timber(part_name).foot
		return Vector3(foot.x, origin.y + top - 0.5, foot.z)

	func _make_chunks(host: LoadHost) -> void:
		chunks.clear()
		for node: MeshInstance3D in after.find_children("Chunk_*", "MeshInstance3D", true, false):
			var box := node.transform * node.get_aabb()
			var mid := box.get_center()
			var out := Vector3(mid.x, 0.0, mid.z).normalized() * CHUNK_SPREAD_M
			var h := box.size.y * CHUNK_FLAT
			var spot := world(Vector3(mid.x, 0.0, mid.z) + out)
			spot.y = host.height(spot)
			var lean := host.lean(spot, CHUNK_LEAN_M)
			var laid := host.laid_heap(spot, h - CHUNK_SINK_M)
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(laid.faces)
			var chunk := RoofChunk.new()
			chunk.node = node
			chunk.lean = basis.inverse() * lean * basis
			chunk.home = node.transform
			chunk.mid = Vector3(mid.x, 0.0, mid.z)
			chunk.out = out
			chunk.lift = spot.y - origin.y
			chunk.solid = LateSolid.new(add_body(host, shape, Transform3D(Basis.IDENTITY, spot), false),
				Vector2.ONE * LoadHost.low_reach_at(LAID_UNDER, h, LAID_SLOPE), float(laid.top))
			chunks.append(chunk)
		spread = -1.0

	# `u` 0 is the slab as it hit, 1 the pieces lying apart and flat.
	func _pose_chunks(u: float) -> void:
		for c: RoofChunk in chunks:
			var flat := Basis.from_scale(Vector3(1.0, lerpf(1.0, CHUNK_FLAT, u), 1.0))
			var at := c.mid + c.out * u + Vector3.UP * c.lift * u
			c.node.transform = Transform3D(Basis.IDENTITY.slerp(c.lean, u) * flat, at) * Transform3D(Basis.IDENTITY, -c.mid) * c.home

	# The timber goes over the way the ball was heading, its two halves flat on the floor and no longer solid.
	func show_broken(host: LoadHost, part_name: String) -> void:
		if not timbers.has(part_name):
			return
		var timber: TimberPost = timbers[part_name]
		if timber.t >= 0.0:
			return
		var v := host.player_velocity()
		var way := Vector3(v.x, 0.0, v.z)
		if way.length() < 1.0:
			var b := host.ball()
			way = timber.foot - b if b != Vector3.INF else fwd()
			way.y = 0.0
		timber.way = way.normalized() if way.length() > 0.01 else fwd()
		timber.t = 0.0
		timber.whole.visible = false
		timber.snap.visible = true
		host.on_roof_hide_post_beams.call(group, part_name)
		host.dust(timber.foot + Vector3.UP * 9.0, Vector3(1.0, 2.0, 1.0), "timber", timber.way, 10.0)
		host.sound("destructible_timber", timber.foot + Vector3.UP * 2.0, 4.0, 0.8)

	static func _pose_timber(timber: TimberPost) -> void:
		var u := timber.t / TOPPLE_S
		var fall := u * u
		var local_way := (timber.snap.global_transform.basis.inverse() * timber.way).normalized()
		var axis := Vector3.UP.cross(local_way).normalized()
		var bot := timber.snap.find_child("BotHalf", true, false) as Node3D
		if bot != null:
			bot.transform = Transform3D(Basis(axis, PI * 0.49 * fall), Vector3.UP * 0.8 * fall)
		var top_half := timber.snap.find_child("TopHalf", true, false) as Node3D
		if top_half != null:
			var pivot := Vector3(0.0, 13.3, 0.0)
			var turn := Basis(axis, PI * 0.5 * fall)
			top_half.transform = Transform3D(turn, pivot.lerp(local_way * 13.0 + Vector3.UP * 0.8, fall) - turn * pivot)

	# Every `needs` timbers gone brings down the next slab of the group, in the order of its rows.
	func on_part_knocked(host: LoadHost, _part_id: String) -> bool:
		host.on_roof_check_knocked.call(group, self)
		return false

	func on_trigger(host: LoadHost) -> void:
		# Grit pours from the seams and off the timbers for the half second before it goes.
		for x: float in [-5.0, 0.0, 5.0]:
			host.dust(world(Vector3(x, top - 1.0, 0.0)), Vector3(1.6, 0.6, 3.0), "rock", Vector3.DOWN, 9.0)

	func shudder(_host: LoadHost, shake: float) -> void:
		whole.position = origin + Vector3.UP * top + basis.x * shake * 2.0

	func advance(host: LoadHost) -> bool:
		var y := top - 0.5 * host.gravity() * t * t
		whole.position = origin + Vector3.UP * maxf(0.0, y)
		return y <= 0.0

	func step_after(_host: LoadHost, delta: float) -> void:
		for part_name: String in timbers:
			var timber: TimberPost = timbers[part_name]
			if timber.t >= 0.0 and timber.t < TOPPLE_S:
				timber.t = minf(TOPPLE_S, timber.t + delta)
				_pose_timber(timber)
		if state == LoadState.DOWN and spread < 1.0:
			spread = minf(1.0, spread + delta / CHUNK_BREAK_S)
			_pose_chunks(spread)

	func settle_pose(host: LoadHost) -> void:
		whole.visible = false
		after.visible = true
		open_sky(host, top)
		for b: RoofBeam in beams:
			if b.posts.size() == 1:
				b.node.visible = false
		if spread < 0.0:
			spread = 0.0
		late.clear()
		for c: RoofChunk in chunks:
			late.append(c.solid)

	func under(point: Vector3) -> bool:
		var p := local(point)
		return absf(p.x) < SLAB_HALF.x and absf(p.z) < SLAB_HALF.y and p.y > -3.0 and p.y < 5.0

	func restore(host: LoadHost) -> void:
		if bool(host.on_roof_is_owner.call(group, self)):
			for part_id: String in parts:
				if host.broken.has(part_id):
					host.settle_broken(part_id)
					show_broken(host, part_id.trim_prefix("fall_%s_" % id))
			for part_name: String in timbers:
				var timber: TimberPost = timbers[part_name]
				if timber.t >= 0.0:
					timber.t = TOPPLE_S
					_pose_timber(timber)
		if int(host.on_roof_owner_taken.call(group)) < needs * (rank + 1):
			return
		state = LoadState.DOWN
		spread = 1.0
		_pose_chunks(1.0)
		settle(host)
		flatten(host, true)


var _ctx := {}
var _host := LoadHost.new()
var _loads: Array[FallingLoad] = []
var _by_part: Dictionary = {}


func _init() -> void:
	_host.owner_node = self
	_host.on_knocked = _knocked
	_host.on_cart_dust = _cart_dust
	_host.on_hit = _hit
	_host.on_laid_set = _laid_set
	_host.on_push_clear = _push_clear
	_host.on_trigger_load = _trigger
	_host.on_register_part = _register_part
	_host.on_share_rail_track = _share_rail_track
	_host.on_mark_broken = _mark_broken
	_host.on_roof_rank = _roof_rank
	_host.on_roof_tie_owner = _roof_tie_owner
	_host.on_roof_hide_post_beams = _roof_hide_post_beams
	_host.on_roof_check_knocked = _roof_check_knocked
	_host.on_roof_is_owner = _roof_is_owner
	_host.on_roof_owner_taken = _roof_owner_taken


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _host != null:
			_host.clear()
		_loads.clear()
		_by_part.clear()
		_ctx = {}


func _register_part(part_id: String, load_ref: FallingLoad) -> void:
	_by_part[part_id] = load_ref


func _share_rail_track(line: PackedVector2Array, fork: Vector2, end: Vector2) -> void:
	for other: FallingLoad in _loads:
		if other is RailCartLoad:
			MineTrack.share(other.root, line, fork, end)


func _mark_broken(part_id: String, _at: Vector3) -> void:
	_host.broken[part_id] = true


func _roof_group(group: String) -> Array[RoofSlabLoad]:
	var out: Array[RoofSlabLoad] = []
	for o: FallingLoad in _loads:
		if o is RoofSlabLoad and (o as RoofSlabLoad).group == group:
			out.append(o as RoofSlabLoad)
	return out


func _roof_rank(group: String) -> int:
	return _roof_group(group).size()


func _roof_tie_owner(group: String, slab: RoofSlabLoad) -> void:
	var owner_slab: RoofSlabLoad = _roof_group(group)[0]
	slab.tie_to_timbers(_host, owner_slab.timbers, owner_slab.origin, owner_slab.top)


func _roof_hide_post_beams(group: String, part_name: String) -> void:
	for slab: RoofSlabLoad in _roof_group(group):
		for b: RoofBeam in slab.beams:
			if part_name in b.posts:
				b.node.visible = false


func _roof_check_knocked(group: String, owner_slab: RoofSlabLoad) -> void:
	var taken := _host.taken_parts(owner_slab.parts)
	for slab: RoofSlabLoad in _roof_group(group):
		if slab.state == LoadState.HELD and taken >= slab.needs * (slab.rank + 1):
			_trigger(slab)
		elif slab.state == LoadState.HELD:
			_host.dust(slab.world(Vector3(0.0, slab.top - 1.0, 0.0)), Vector3(4.0, 0.5, 2.0), "rock", Vector3.DOWN, 4.0)


func _roof_is_owner(group: String, slab: RoofSlabLoad) -> bool:
	return slab == _roof_group(group)[0]


func _roof_owner_taken(group: String) -> int:
	var owner_slab: RoofSlabLoad = _roof_group(group)[0]
	return _host.taken_parts(owner_slab.parts)


## ctx: height, pieces, player, gravity and, when present, ground (the guide rings sit on it), combat,
## flatten, home_at, sfx, shake, draw and, for a roof, sky_open(parent, index, foot, height) and sky_close.
## `broken` keeps the part ids already knocked out in this stage and is written to as more fall.
func build(fall_rows: Array, ctx: Dictionary, broken: Dictionary) -> void:
	teardown()
	_ctx = ctx
	_host.env = ctx
	_host.broken = broken
	if bool(ctx.get("draw", true)) and ctx.has("ground"):
		_host.marks = GuideMarks.new()
		add_child(_host.marks)
		_host.marks.setup(ctx.ground, SURFACE_WORLD)
	for row: Dictionary in fall_rows:
		_loads.append(_make(row))
	for l: FallingLoad in _loads:
		l.restore(_host)
	# A load can land between the camera and the pilot: it opens a window there instead of hiding them.
	HordeCover.register_hull(self)


func step(delta: float) -> void:
	_host.clock += delta
	_host.share_living = true
	_host.living_now = []
	for l: FallingLoad in _loads:
		if l.state == LoadState.HELD and l.row.has("leaves_s") and _host.clock >= float(l.row.leaves_s):
			_leave(l)
		match l.state:
			LoadState.WARN:
				l.t += delta
				var calm := 0.35 if MotionPrefs.reduced_motion else 1.0
				l.shudder(_host, sin(l.t * 55.0) * 0.07 * calm)
				var warn_s := l.warn_seconds()
				if l.t >= warn_s:
					l.t -= warn_s
					_release(l)
			LoadState.FALLING:
				l.t += delta
				if l.advance(_host):
					_land(l)
			LoadState.HELD, LoadState.DOWN:
				pass
		l.step_after(_host, delta)
		if l.state == LoadState.DOWN and not l.late.is_empty():
			_harden(l)
	_host.share_living = false
	if _host.marks != null and _ctx.has("player"):
		_host.marks.update(_host.ball(), get_viewport().get_camera_3d() if is_inside_tree() else null, delta)


func ids() -> Array[String]:
	var out: Array[String] = []
	for l: FallingLoad in _loads:
		out.append(l.id)
	return out


func state_of(id: String) -> String:
	var l := _load(id)
	return STATE_NAMES[int(l.state)] if l != null else ""


func parts_of(id: String) -> Array[String]:
	var l := _load(id)
	var out: Array[String] = []
	if l != null:
		out.assign(l.parts)
	return out


func needs_of(id: String) -> int:
	var l := _load(id)
	return l.needs if l != null else 0


## Where the load ends up: the cart's landing, the heap's middle, the deck's foot.
func rest_of(id: String) -> Vector3:
	var l := _load(id)
	return l.rest if l != null else Vector3.INF


func logs_of(id: String) -> Array[Vector3]:
	var l := _load(id)
	var out: Array[Vector3] = []
	if l is LogRickLoad:
		for stick: RollingLog in (l as LogRickLoad).logs:
			out.append(stick.node.global_position)
	return out


func teardown() -> void:
	var sky_close: Callable = _ctx.get("sky_close", Callable())
	if sky_close.is_valid():
		sky_close.call()
	_host.lamps = 0
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_loads.clear()
	_by_part.clear()
	_host.tracks.clear()
	_host.marks = null
	_host.clock = 0.0


func _load(id: String) -> FallingLoad:
	for l: FallingLoad in _loads:
		if l.id == id:
			return l
	return null


static func create_load(kind: String) -> FallingLoad:
	match kind:
		"ore_cart": return OreCartLoad.new()
		"rail_cart": return RailCartLoad.new()
		"drop_deck": return DropDeckLoad.new()
		"ore_bin": return OreBinLoad.new()
		"shored_brow": return ShoredBrowLoad.new()
		"log_rick": return LogRickLoad.new()
		"shoring_set": return ShoringSetLoad.new()
		"roof_slab": return RoofSlabLoad.new()
	assert(false, "Unknown pit prop kind: %s" % kind)
	return null


func _make(row: Dictionary) -> FallingLoad:
	var l := create_load(String(row.kind))
	l.id = String(row.id)
	l.row = row
	var at := Vector2(float(row.at[0]), float(row.at[1]))
	l.basis = Basis(Vector3.UP, deg_to_rad(float(row.get("yaw_deg", 0.0))))
	l.origin = Vector3(at.x, _host.height(Vector3(at.x, 0.0, at.y)), at.y)
	l.rest = l.origin
	l.root = Node3D.new()
	l.root.name = "Load_" + l.id
	add_child(l.root)
	l.build_parts(_host)
	l.needs = l.compute_needs()
	return l


func _cart_dust(at: Vector3, half: Vector3, kind: String, dir: Vector3, speed: float, most := RAIL_DUST_MOST) -> void:
	if not (_ctx.has("pieces") and is_instance_valid(_ctx.pieces)) or _host.ball().distance_to(at) >= RAIL_DUST_REACH_M:
		return
	var free := RAIL_DUST_MOST - int(_ctx.pieces.live_dust_clouds())
	_ctx.pieces.raise_dust(at, half, kind, dir, speed, mini(most, free))


# --- knocked out, warned, falling ---

# Nobody has to touch it: the mine is still working, and the cart goes when its time comes.
func _leave(l: FallingLoad) -> void:
	for part_id: String in l.parts:
		_host.broken[part_id] = true
	l.broken = l.needs
	_trigger(l)


func _knocked(part_id: String, at: Vector3) -> void:
	var l: FallingLoad = _by_part.get(part_id)
	if l == null:
		return
	_host.broken[part_id] = true
	l.show_broken(_host, part_id.trim_prefix("fall_%s_" % l.id))
	_host.sound("prop_crew_strain", at, 2.0)
	if l.on_part_knocked(_host, part_id):
		_trigger(l)


func _trigger(l: FallingLoad) -> void:
	l.state = LoadState.WARN
	l.t = 0.0
	l.ball_velocity = _host.player_velocity()
	# Whatever still holds the load goes with it, so nothing solid is left where it was.
	l.let_go(_host)
	_host.sound("cave_in_rumble", l.origin, 4.0)
	_host.sound("prop_crew_strain", l.origin, 5.0, 0.8)
	l.on_trigger(_host)
	if l.warn_seconds() <= 0.0:
		_release(l)


# The warning is over: the load starts to move.
func _release(l: FallingLoad) -> void:
	l.state = LoadState.FALLING
	l.on_release(_host)
	if l.advance(_host):
		_land(l)


# --- down ---

func _land(l: FallingLoad) -> void:
	l.state = LoadState.DOWN
	l.settle(_host)
	var at := l.rest
	_host.sound(l.land_sound(), at, 6.0)
	if l.crushes_on_land():
		_crush(l)
		l.flatten(_host, false)
		l.emit_land_dust(_host, at)
		l.clear_ball_on_land(_host)
		var shake: Callable = _ctx.get("shake", Callable())
		if shake.is_valid() and _host.ball().distance_to(at) < SHAKE_REACH_M:
			shake.call(at)
	l.after_land(_host)
	fell.emit(l.id, String(l.row.get("opens", "")))
	_living_changed()


func _living_changed() -> void:
	# A new list: somebody may still be going through the old one.
	_host.living_now = []


static func _feet(enemy: Node3D) -> Vector3:
	var half: Variant = enemy.get("half_height")
	return enemy.global_position - Vector3.UP * float(half if half != null else 0.0)


func _crush(l: FallingLoad) -> void:
	for enemy: Node3D in _host.living():
		if l.under(_feet(enemy)):
			_hit(l, enemy, CRUSH_FORCE, l.fwd())


# The game's own hit path, so armour, drops, tallies and the kill all count as the player's.
func _hit(l: FallingLoad, enemy: Node3D, force: float, push: Vector3) -> void:
	var combat: Variant = _ctx.get("combat")
	if not is_instance_valid(combat):
		return
	var source := "debris:fall_" + l.id
	var baited: bool = enemy.has_method("is_player_baited") and bool(enemy.is_player_baited())
	var cause: String = String(enemy.player_bait_cause()) if baited and enemy.has_method("player_bait_cause") else ""
	var at: Vector3 = enemy.global_position
	var kind := String(enemy.get("kind")) if enemy.get("kind") != null else ""
	var scrap := int(enemy.get("scrap_value")) if enemy.get("scrap_value") != null else 0
	if enemy.has_method("knock"):
		enemy.knock(push + Vector3.UP * 0.4, 14.0)
	combat.strike(enemy, "debris", force, "", source)
	_living_changed()
	if not is_instance_valid(enemy) or DamageDoor.dead(enemy):
		if baited:
			HazardHits.record_baited_kill(kind, at, source, cause, scrap)
	elif enemy.has_method("note_player_bait"):
		enemy.note_player_bait("debris")


# A heap or a slab piece turns solid only once the ball is clear of it, so a fall never holds or
# moves the ball.
func _harden(l: FallingLoad) -> void:
	var ball := _host.ball()
	var waiting: Array[LateSolid] = []
	for c: LateSolid in l.late:
		var solid_body := c.body
		if ball != Vector3.INF:
			var p := solid_body.global_transform.affine_inverse() * ball
			if absf(p.x) < c.half.x + BALL_R + 0.5 and absf(p.z) < c.half.y + BALL_R + 0.5 and p.y < c.high + BALL_R + 0.5 and p.y > -4.0:
				waiting.append(c)
				continue
		solid_body.collision_layer = 1
	l.late = waiting


# A ball under the landing is sent on along its own line, or out from the middle if it was still.
func _push_clear(l: FallingLoad) -> void:
	var player: Variant = _ctx.get("player")
	if not is_instance_valid(player) or not player.has_method("add_velocity"):
		return
	var ball: Vector3 = player.shown_position()
	var p := l.local(ball)
	if absf(p.x) > SLAB_HALF.x + 2.5 or absf(p.z) > SLAB_HALF.y + 2.5 or p.y > 6.0 or p.y < -4.0:
		return
	var v: Vector3 = player.state.velocity
	var way := Vector3(v.x, 0.0, v.z)
	if way.length() < 1.0:
		way = Vector3(ball.x - l.origin.x, 0.0, ball.z - l.origin.z)
	if way.length() < 0.1:
		way = l.fwd()
	player.add_velocity(way.normalized() * ROOF_PUSH)


# The low heap over the ground as it is, square by square, down to where it is under the ground on every side.
func _laid_set(l: FallingLoad) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var reach := low_reach(LAID_UNDER)
	var along := ceili((LOW_CREST_M + reach) / SET_NET_M)
	var across := ceili(reach / SET_NET_M)
	for i: int in range(-along, along):
		for k: int in range(-across, across):
			var corners := [Vector2i(i, k), Vector2i(i + 1, k), Vector2i(i + 1, k + 1), Vector2i(i, k + 1)].map(func(c: Vector2i) -> Vector3:
				var out := Vector2(maxf(absf(c.x * SET_NET_M) - LOW_CREST_M, 0.0), c.y * SET_NET_M).length()
				return l.on_ground(Vector3(c.x * SET_NET_M, low_height(out), c.y * SET_NET_M), _host))
			faces.append_array([corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]])
	return faces


# How far outside its crest the low heap has come down to this height.
static func low_reach(h: float, high := LOW_HIGH, slope := LOW_SLOPE) -> float:
	return LoadHost.low_reach_at(h, high, slope)


# How high the low heap still is this far outside its crest.
static func low_height(out: float, high := LOW_HIGH, slope := LOW_SLOPE) -> float:
	return LoadHost.low_height_at(out, high, slope)


static func low_heap(high := LOW_HIGH, crest_m := LOW_CREST_M) -> PackedVector3Array:
	var points := PackedVector3Array()
	for out: float in [0.0, LOW_ROUND_M / 3.0, LOW_ROUND_M * 2.0 / 3.0, LOW_ROUND_M, low_reach(LOW_UNDER, high)]:
		var y := low_height(out, high)
		for side: float in [1.0, -1.0]:
			for k: int in 2 * LOW_TURN + 1:
				var a := PI * (float(k) / (2 * LOW_TURN) - 0.5)
				points.append(Vector3(side * (crest_m + cos(a) * out), y, sin(a) * out))
	return points
