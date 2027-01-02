extends SceneTree

# What is loose, burst or thrown never fills the picture. Every way a piece comes loose is asked for a real one, and that
# piece is thrown straight through the lens. A way that gives no piece is red.
# `-- --plant=<way>` puts the old paints back on one way, which has to turn red: `-- --plant=all` does so for each in turn.

const T := preload("res://tests/support/t.gd")
const Cover := preload("res://tests/support/eye_cover.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const MachineFx := preload("res://src/presentation/machine_fx.gd")
const Palette := preload("res://src/core/palette.gd")
const Bodies := preload("res://src/world/enemy_camp_bodies.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const DeathLeavings := preload("res://src/world/death_leavings.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const BracedPlate := preload("res://src/presentation/braced_plate.gd")
const BallBreak := preload("res://src/presentation/ball_break.gd")
const BarrowShow := preload("res://src/presentation/barrow_show.gd")
const DamBarrel := preload("res://src/presentation/dam_barrel.gd")
const BrindleFall := preload("res://src/presentation/brindle_fall.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const RivalScrap := preload("res://src/combat/rival_scrap.gd")
const Ballast := preload("res://src/combat/island_ballast.gd")
const PerchPhrase := preload("res://src/world/events/perch_phrase.gd")
const HoistRig := preload("res://src/combat/pit_hoist_rig.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Breach := preload("res://src/boss/brindle_breach.gd")
const CraneLoad := preload("res://src/boss/crane_load.gd")
const CrateToss := preload("res://src/boss/crate_toss.gd")
const PlateOff := preload("res://src/boss/mind_plate_off.gd")
const Events := preload("res://src/core/game_events.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Roster := preload("res://src/combat/roster.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const Broken := preload("res://src/world/broken.gd")
const CampFence := preload("res://src/world/camp_fence.gd")
const SmashKits := preload("res://src/world/smash_kits.gd")
const SceneSet := preload("res://src/world/scene_set.gd")
const SmashShow := preload("res://src/world/smash_show.gd")
const TroughBurst := preload("res://src/world/trough_burst.gd")
const TroughTimber := preload("res://src/presentation/trough_timber.gd")
const Trough := preload("res://src/world/trough.gd")
const CaveIn := preload("res://src/world/events/cave_in_view.gd")

# The chase arm at rest, one pulled in, and the nearest the lens comes on a slope.
const ARMS := [8.1, 5.0, 1.9]
const QUARTER := 0.25
# A cloth of ten metres covers a little more where the rule about the ball already wants it whole.
const BUILDING := 0.3
const FROM_M := 9.0
const STEP_M := 0.5
const POSES := 3
# Nothing thins from here. Glass is as clear as it ever is.
const FAR_M := 1000.0
# Who lets a load down on a rope, and the way that throws it through the lens.
const LETS_DOWN: Dictionary[String, String] = {"island_ballast.gd": "island Warden: stone", "perch_phrase.gd": "the hand: jar",
	"pit_ore_fall.gd": "hoist Warden: bucket of ore"}

class Ground:
	func height(_x: float, _z: float) -> float:
		return -40.0
	func ground_below(_at: Vector3) -> float:
		return -40.0

class Ball extends Node3D:
	func ball_position() -> Vector3:
		return Vector3(0.0, 0.0, -60.0)
	func shown_position() -> Vector3:
		return ball_position()
	func roll_node() -> Node3D:
		return get_child(0).get_child(0)
	func pod_mount() -> Node3D:
		return get_child(1)
	func class_color() -> Color:
		return Palette.BRASS

class Fight:
	var ctx := {"player": null, "run": RefCounted.new(), "events": null, "camera": null, "terrain": null}

# The mark a crate has just come down on.
class Mark:
	var centre := Vector3.ZERO
	var age := 1.0
	var aim_seconds := 0.5
	var warn_seconds := 1.0
	func is_done() -> bool:
		return false
	func is_live() -> bool:
		return true
	func fill_fraction() -> float:
		return 1.0

class Deck extends Node3D:
	func angle_of(_at: Vector3) -> float:
		return 0.0
	func ground(_at: Vector3) -> float:
		return 0.0

var _t := T.new("loose_paint_test")
var _lens: Camera3D
var _yard: Node3D
var _ground := Ground.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	EnemyMotion.headless_idle = true
	EnemyMotion.motion_scale = 1.0
	var before := Node.get_orphan_node_ids()
	_lens = Camera3D.new()
	_lens.fov = 75.0
	root.add_child(_lens)
	_lens.current = true
	# Without it a broken camp stands in other paints than in the game.
	Bodies.set_surface_applier(CampSurfaces.apply_to_node)
	_rule()
	_opened()
	_hung_all()
	var plant := ""
	for word in OS.get_cmdline_user_args():
		plant = word.trim_prefix("--plant=") if word.begins_with("--plant=") else plant
	var ways := _ways()
	if plant != "" and plant != "all":
		_t.check("the planted way is known", ways.has(plant), plant)
	for way: String in ways:
		var seen := _way(way, ways[way], plant == way)
		_t.check("%s: it gives a piece" % way, seen.pieces > 0)
		if plant == "all":
			var bare := _way(way, ways[way], true)
			_t.check("%s: planted, without its paint it is red" % way, bare.pieces == 0 or bare.near != "" or bare.most > QUARTER, "%s most %.2f" % [bare.near, bare.most])
			continue
		_t.check("%s: gone nearer than its own size, whole before the ball" % way, seen.near == "", seen.near)
		_t.check("%s: never more than a quarter of the picture" % way, seen.most <= (QUARTER if seen.size <= LoosePaint.LARGEST_M else BUILDING), "%.0f %%, longest %.1f m" % [seen.most * 100.0, seen.size])
	_left_behind()
	_arrivals()
	await _goes_dull()
	_t.check("every paint a loose piece wears can thin", LoosePaint.refused().is_empty(), str(LoosePaint.refused()).left(400))
	_t.check("planted: nothing thrown is no piece", _way("none", func() -> Array: return [], false).pieces == 0)
	_all_game()
	# Some ways build a whole machine and hand out one piece of it. What never hung in the yard goes here, while its
	# paint still lives.
	for id in Node.get_orphan_node_ids():
		var left := instance_from_id(id) as Node
		if left != null and left.get_parent() == null and not id in before:
			left.free()
	await process_frame
	quit(_t.verdict())


# Last, because it leaves hundreds of paints behind.
func _all_game() -> void:
	var worn := StandardMaterial3D.new()
	var passing := StandardMaterial3D.new()
	_look(INF)
	LoosePaint.own(worn, 0.0, true)
	LoosePaint.own(passing)
	for i in LoosePaint.KEPT * 3:
		LoosePaint.own(StandardMaterial3D.new())
	for i in 20:
		LoosePaint.look(3.0)
	_t.check("a paint worn all game long still follows the lens after hundreds of others", worn.distance_fade_max_distance <= 1.5, str(worn.distance_fade_max_distance))
	_t.check("the oldest of the others made room", passing.distance_fade_max_distance > 1.5, str(passing.distance_fade_max_distance))


# As the pictures of a fight ask it, until every paint has followed.
static func _look(ball_m: float) -> void:
	for i in ceili(LoosePaint.KEPT * 2.0 / LoosePaint.A_PICTURE):
		LoosePaint.look(ball_m)


# The paint alone, for each size and place of the ball.
func _rule() -> void:
	var plain := StandardMaterial3D.new()
	for size: float in [0.3, 2.0, 3.0, 5.5, 7.0, 12.0]:
		var paint := LoosePaint.of(plain, LoosePaint.clearance(size)) as StandardMaterial3D
		_look(INF)
		_t.check("%.1f m: gone nearer than its own size" % size, paint.distance_fade_min_distance >= minf(size, LoosePaint.LARGEST_M), str(paint.distance_fade_min_distance))
		@warning_ignore("return_value_discarded")
		_t.check("%.1f m: no zone of dots" % size, paint.distance_fade_max_distance - paint.distance_fade_min_distance <= 0.1, str(paint.distance_fade_max_distance - paint.distance_fade_min_distance))
		for arm: float in ARMS:
			_look(arm)
			_t.check("%.1f m, ball at %.1f m: whole 1.5 m before it" % [size, arm], paint.distance_fade_max_distance <= arm - LoosePaint.BEFORE_BALL_M + 0.001 and paint.distance_fade_max_distance > paint.distance_fade_min_distance, str(paint.distance_fade_max_distance))
	_look(INF)
	var many := range(150).map(func(i: int) -> StandardMaterial3D:
		var paint := StandardMaterial3D.new()
		LoosePaint.own(paint, i % 9 * 0.5)
		return paint)
	for i in 6:
		LoosePaint.look(5.0 - i * 0.5)
	_t.check("150 paints: none is left behind while the lens keeps moving", many.all(func(paint: StandardMaterial3D) -> bool: return paint.distance_fade_max_distance <= 3.6), "")
	_t.check("the paint it was copied from stays as it was", plain.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED)


# A piece that still hangs on a living Warden is opened round the ball like his own plates: the coat that opens it takes
# its place, so it has to thin where the piece did.
func _opened() -> void:
	var coat := ShaderMaterial.new()
	coat.shader = ModelKit.shared_archetype_material("foreground").shader
	var plain := StandardMaterial3D.new()
	var drum := LoosePaint.of(plain, 4.0) as StandardMaterial3D
	for arm: float in ARMS:
		_look(arm)
		HordeCover.copy_paint(coat, drum)
		_t.check("ball at %.1f m: the coat that opens a loose piece thins where the piece does" % arm,
			coat.get_shader_parameter("lens_fade") == Vector2(drum.distance_fade_min_distance, drum.distance_fade_max_distance), str(coat.get_shader_parameter("lens_fade")))
	HordeCover.copy_paint(coat, plain)
	_t.check("the same coat on a machine's plate thins as ever", coat.get_shader_parameter("lens_fade") == ModelKit.LENS_FADE, str(coat.get_shader_parameter("lens_fade")))
	_look(INF)


# Every way of coming loose, and what does it. Each gives back what flies.
func _ways() -> Dictionary:
	var out := {}
	for kind: String in ["burrower", "chaser", "plated_brute", "winch_drone"]:
		out["camp machine %s" % kind] = _camp.bind(kind)
	for kit: String in SmashKits.KITS:
		if SmashKits.KITS[kit].has("parts"):
			out["kit %s" % kit] = _kit.bind(kit)
			out["wall of another as %s" % kit] = _wall.bind(kit)
	out["shard of a broken thing"] = _shard
	for world: int in DeathLeavings.LEAVES:
		out["elite leaves %s" % DeathLeavings.LEAVES[world]] = _leaving.bind(world)
	out["name tag"] = _tag
	for id: String in ["arc_fizz", "brass_spark", "steel_spark", "seam_motes", "arc_crawl"]:
		out["light of a machine: %s" % id] = _spark.bind(id)
	for kit: Script in [preload("res://src/combat/plated_brute.gd"), preload("res://src/combat/drill_crew.gd"), preload("res://src/combat/burrower.gd"),
			preload("res://src/combat/foreman.gd"), preload("res://src/combat/lobber.gd"), preload("res://src/combat/miniboss.gd"), preload("res://src/combat/boom_tender.gd")]:
		out["wreck of %s" % BakeWarm.kind_of(kit)] = _wreck.bind(kit)
	for kind: String in MachineBody.BUILT:
		if MachineBody.parts_scene(kind) != null:
			out["own pieces of a crew machine: %s" % kind] = _crew_pieces.bind(kind)
	out["crowd scrap"] = _crowd
	out["scrap that bursts out of a wreck"] = _pickups
	out["plate of the brute"] = _brute_plate
	out["roof of the prop crew"] = _crew_roof
	out["steel door"] = _door
	out["cage"] = _cage
	out["camp fence"] = _fence
	out["barrow load"] = _barrow
	out["set piece"] = _scene_set
	out["cloth and cover"] = _blown
	out["trough"] = _trough
	out["cave-in"] = _cave_in
	out["the ball's own shell"] = _ball_shell
	out["rogue's piece"] = _rogue
	out["dam Warden: barrel"] = _barrel
	out["hoist Warden: props and ore"] = _hoist
	out["hoist Warden: bucket of ore"] = _ore_load.bind(true)
	out["hoist Warden: falling ore"] = _ore_load.bind(false)
	out["the hand: jar"] = _jar
	out["island Warden: stone"] = _stone.bind(false)
	out["island Warden: its pieces"] = _stone.bind(true)
	out["Brindle: sheets"] = _sheets
	out["Brindle: glass"] = _glass
	out["Brindle: crate"] = _crate.bind(false)
	out["Brindle: broken crate"] = _crate.bind(true)
	out["Brindle: stolen load"] = _load
	out["Brindle: his fall"] = _brindle_fall
	out["Mind: plate"] = _mind_plate
	return out


func _way(_name: String, throws: Callable, bare: bool) -> Dictionary:
	_yard = Node3D.new()
	root.add_child(_yard)
	var out := {"pieces": 0, "near": "", "most": 0.0, "size": 0.0}
	var loose: Array = throws.call()
	for piece: Node3D in loose:
		if piece == null:
			continue
		piece.visible = true
		var views: Array = LoosePaint.views_of(piece).filter(func(view: Node) -> bool:
			# The puff of dust and sparks is light and air. It has a clock of its own.
			return view.name != &"ShellBurst" and ((view is MeshInstance3D and view.mesh != null) or view is MultiMeshInstance3D))
		if views.is_empty():
			continue
		out.pieces += 1
		if out.pieces > 6:
			continue
		if bare:
			_strip(views)
		_ask(piece, views, out)
	_yard.free()
	_look(INF)
	return out


func _ask(piece: Node3D, views: Array, out: Dictionary) -> void:
	var size := LoosePaint.size_of(piece, views)
	out.size = maxf(out.size, size)
	var eye := Vector3(0.0, 500.0, 0.0)
	for arm: float in ARMS:
		_look(arm)
		var whole := arm - LoosePaint.BEFORE_BALL_M
		for view: GeometryInstance3D in views:
			for paint in _paints(view):
				var band: float = LoosePaint.SOFT_M if LoosePaint.see_through(paint) else LoosePaint.BAND_M
				var gone := minf(minf(size, LoosePaint.LARGEST_M), whole - band - LoosePaint.LENS_STEP_M)
				if gone > 0.0 and Cover.kept(view, paint, gone * 0.98, eye) > 0.0:
					out.near = "%s drawn %.1f m from the lens, ball at %.1f m, it is %.1f m long" % [view.name, gone, arm, size]
				if Cover.kept(view, paint, whole, eye) < (Cover.kept(view, paint, FAR_M, eye) if _see_through(paint) else 1.0):
					out.near = "%s pale at %.1f m, ball at %.1f m" % [view.name, whole, arm]
	_look(ARMS[0])
	_lens.global_transform = Transform3D(Basis.IDENTITY, eye)
	piece.top_level = true
	var middle := _middle(piece, views)
	var grown := piece.global_basis.get_scale()
	for pose in POSES:
		var turn := Basis(Vector3(1.0, 0.4, 0.2).normalized(), pose * PI / POSES).scaled_local(grown)
		var far := FROM_M
		while far > 0.0:
			piece.global_transform = Transform3D(turn, eye + Vector3.FORWARD * far - turn * middle)
			var share := 0.0
			for id in (Cover.of(_lens, views) as Dictionary).values():
				share += id
			out.most = maxf(out.most, share)
			far -= STEP_M


func _middle(piece: Node3D, views: Array) -> Vector3:
	var all := AABB()
	var home := piece.global_transform.affine_inverse()
	for view: GeometryInstance3D in views:
		var box: AABB = home * view.global_transform * view.get_aabb()
		all = all.merge(box) if all.has_surface() else box
	return all.get_center()


static func _see_through(paint: Material) -> bool:
	return paint is BaseMaterial3D and (paint as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED


static func _paints(view: GeometryInstance3D) -> Array:
	if view.material_override != null:
		return [view.material_override]
	if view is MeshInstance3D:
		return range(view.mesh.get_surface_count()).map(func(i: int) -> Material: return view.get_active_material(i))
	return [view.multimesh.mesh.surface_get_material(0)]


# As it was before there was a rule: the same paint, whole at every distance.
static func _strip(views: Array) -> void:
	for view: GeometryInstance3D in views:
		if view.material_override != null:
			view.material_override = _whole(view.material_override)
		elif view is MeshInstance3D:
			for i in view.mesh.get_surface_count():
				view.set_surface_override_material(i, _whole(view.get_active_material(i)))


static func _whole(paint: Material) -> Material:
	if paint == null:
		return null
	var out := paint.duplicate() as Material
	if out is BaseMaterial3D:
		out.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
	else:
		(out as ShaderMaterial).set_shader_parameter(LoosePaint.FIELD, LoosePaint.WHOLE)
	return out


# A broken camp machine leaves its flat steel foot, and a wall of crust its ring. The lens goes through both.
func _left_behind() -> void:
	_yard = Node3D.new()
	root.add_child(_yard)
	var left := {}
	for kind: String in Roster.world_kinds(1) + Roster.world_kinds(2) + Roster.world_kinds(3):
		if String(Bodies.spec_for(kind).get("remains_model", "")) != "":
			left[kind] = Bodies.build_remains(kind)
	left["crust_wall"] = SmashKits.rows([{"id": "kit", "kit": "crust_wall", "at": [0.0, 0.0]}], func(_x: float, _z: float) -> float: return 0.0, true)[0].remains
	_t.check("what a break leaves: there is some", left.size() > 10, "%d kinds" % left.size())
	_look(ARMS[0])
	for kind: String in left:
		_yard.add_child(left[kind])
		var views: Array = LoosePaint.views_of(left[kind])
		var thins := views.all(func(view: GeometryInstance3D) -> bool: return _paints(view).all(func(paint: Material) -> bool:
			return Cover.kept(view, paint, LoosePaint.LENS_FADE.x, Vector3.ZERO) == 0.0 and Cover.kept(view, paint, LoosePaint.LENS_FADE.y, Vector3.ZERO) == 1.0))
		_t.check("what a break leaves of %s thins as a machine does" % kind, not views.is_empty() and thins, "%d views" % views.size())
	_yard.free()


# Broken off, a machine's parts go dull. One that lives does not.
@warning_ignore_start("return_value_discarded")
func _goes_dull() -> void:
	_yard = Node3D.new()
	root.add_child(_yard)
	var kind: String = MachineBody.BUILT.filter(func(one: String) -> bool: return MachineBody.parts_scene(one) != null)[0]
	MachineBody.stand(kind, _yard, 0.0)
	var living := _yard.find_children("*", "MeshInstance3D", true, false)
	var parts := _crew_pieces(kind)
	for i in ceili(0.5 * Engine.physics_ticks_per_second):
		await physics_frame
	var dim := func(view: MeshInstance3D) -> bool: return view.get_instance_shader_parameter(&"inst_dim") == 1.0
	_t.check("broken-off parts are dull within half a second", not parts.is_empty() and parts.all(dim), "%d parts" % parts.size())
	_t.check("a living machine is not dulled", not living.is_empty() and living.all(func(view: MeshInstance3D) -> bool: return view.get_instance_shader_parameter(&"inst_dim") in [null, 0.0]))
	# Without a screen a batch keeps no colours, so the rule itself is asked.
	var fresh := HordePool.dulled(Color.RED, 0.0)
	var old := HordePool.dulled(Color.RED, 0.5)
	_t.check("a crowd's splinters start in their paint and lose it", fresh == Color.RED and old.s < 0.01 and old.get_luminance() > 0.1 and old.get_luminance() < fresh.get_luminance(), "%s, then %s" % [fresh, old])
	var code := FileAccess.get_file_as_string("res://assets/shaders/worn_surface.gdshader")
	_t.check("the worn paint declares inst_dim and mixes by it", code.contains("instance uniform float inst_dim") and code.contains("mix(col, dull, inst_dim)"))
	_yard.free()
@warning_ignore_restore("return_value_discarded")


# Five ancient machines arrive 0.9 to 2.7 m from the eye, and once more from 5 m on. Without a screen no particle flies, so
# the streaks are set where their row throws them, in the paint and on the mesh the emitter has.
func _arrivals() -> void:
	var count: int = MachineFx.MOMENTS["ancient"]["arrive"]["arc_fizz"]
	var near := _burst([0.9, 1.35, 1.8, 2.25, 2.7], count)
	var far := _burst([5.0, 5.5, 6.0, 6.5, 7.0], count)
	_t.check("arrival: planted, without the rule the streaks fill more than a quarter", near.bare > QUARTER, "%.0f %%" % (near.bare * 100.0))
	_t.check("arrival: five of them right before the lens cover next to nothing", near.now <= 0.05, "%.0f %% before, %.0f %% now" % [near.bare * 100.0, near.now * 100.0])
	# The motes that stay, at the most: every one of five arrivals a full square, side by side, none on another.
	var motes: int = 5 * int(MachineFx.MOMENTS["ancient"]["arrive"]["seam_motes"])
	var tall := 2.0 * tan(deg_to_rad(_lens.fov) * 0.5)
	var paint: ShaderMaterial = (FxLibrary.build("seam_motes").draw_pass_1 as QuadMesh).material
	var side: float = float(paint.get_shader_parameter("near_scale")) * (FxLibrary.look_mesh("glow", FxLibrary.spec("seam_motes").size, "add") as QuadMesh).size.x
	var share := motes * side * side / (tall * tall * 16.0 / 9.0)
	_t.check("arrival: the motes that stay before the lens are there and cover at most a tenth", share > 0.0 and share <= 0.1, "%.1f %%" % (share * 100.0))
	_t.check("arrival: from 5 m on it is as it was", far.bare > 0.0 and far.now >= far.bare * 0.9, "%.1f %% before, %.1f %% now" % [far.bare * 100.0, far.now * 100.0])


# The most of the picture that they cover in the life of the burst: {"now", "bare"}.
func _burst(offs: Array, count: int) -> Dictionary:
	var row: Dictionary = FxLibrary.spec("arc_fizz")
	var rng := RandomNumberGenerator.new()
	rng.seed = FxLibrary.SEED
	_yard = Node3D.new()
	root.add_child(_yard)
	var eye := Vector3(0.0, 500.0, 0.0)
	_lens.global_transform = Transform3D(Basis.IDENTITY, eye)
	var flying := []
	for i in offs.size():
		var from: Vector3 = eye + Vector3.FORWARD.rotated(Vector3.UP, (i - 2) * 0.3) * offs[i]
		for k in count:
			var way := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			var one: Node3D = _spark("arc_fizz")[0]
			one.scale = Vector3.ONE
			flying.append({"view": one, "from": from, "way": way, "speed": rng.randf_range(row.speed[0], row.speed[1]), "size": rng.randf_range(FxLibrary.SCALE[0], FxLibrary.SCALE[1])})
	var views := flying.map(func(one: Dictionary) -> Node3D: return one.view)
	var out := {"now": 0.0, "bare": 0.0}
	for key: String in ["now", "bare"]:
		if key == "bare":
			_strip(views)
		_look(ARMS[0])
		for step in 4:
			var t: float = 0.01 + step * 0.04
			for one: Dictionary in flying:
				var at: Vector3 = one.from + one.way * one.speed * t
				var side: Vector3 = one.way.cross((eye - at).normalized()).normalized()
				one.view.global_transform = Transform3D(Basis(side, one.way, side.cross(one.way)).scaled(Vector3.ONE * one.size * (1.0 - t / row.life)), at)
			var share := 0.0
			for part in (Cover.of(_lens, views) as Dictionary).values():
				share += part
			out[key] = maxf(out[key], share)
	# The paint outlives the views: one freed under its view is asked for once more by the renderer, an error line each.
	var paints := views.map(func(view: Node3D) -> Array: return _paints(view))
	_yard.free()
	paints.clear()
	_look(INF)
	return out


# --- the ways ---

# What wears the paint of a loose piece by now.
func _worn() -> Array:
	return get_nodes_in_group(LoosePaint.PIECES).filter(func(one: Node) -> bool: return _yard.is_ancestor_of(one))


func _camp(kind: String) -> Array:
	var things := Destructibles.new()
	_yard.add_child(things)
	things.build([Bodies.make_piece_row("camp", kind, Vector3.ZERO, 0.0, 10.0, "", 0, true)], {"root": _yard, "seed": 7})
	things.finish_build()
	var twins := things.find_children("LooseTwin*", "", true, false).size()
	var had := LoosePaint.made()
	things.hit_piece("camp", "ram", 9999.0, Vector3(0.0, 1.0, 3.0), Vector3.FORWARD, 20.0)
	_t.check("%s camp: its paints were made with the stage, not at the blow" % kind, twins > 0 and LoosePaint.made() == had, "%d twins, %d new" % [twins, LoosePaint.made() - had])
	return _worn()


func _kit(kit: String) -> Array:
	var rows := SmashKits.rows([{"id": "kit", "kit": kit, "at": [0.0, 0.0]}], func(_x: float, _z: float) -> float: return 0.0, true)
	var things := Destructibles.new()
	_yard.add_child(things)
	things.build(rows, {"root": _yard, "seed": 7})
	things.finish_build()
	things.hit_piece("kit", "ram", 9999.0, Vector3(0.0, 1.0, 3.0), Vector3.FORWARD, 20.0)
	return _longest_first(_worn())


func _wall(kit: String) -> Array:
	var body := Node3D.new()
	_yard.add_child(body)
	SmashKits.dress_wall(_yard, body, kit, SmashKits.KITS[kit].size).call(Transform3D.IDENTITY, Vector3.FORWARD)
	return _longest_first(_worn())


func _longest_first(pieces: Array) -> Array:
	pieces.sort_custom(func(a: Node3D, b: Node3D) -> bool: return LoosePaint.size_of(a, LoosePaint.views_of(a)) > LoosePaint.size_of(b, LoosePaint.views_of(b)))
	return pieces


func _shard() -> Array:
	var things := Destructibles.new()
	_yard.add_child(things)
	things.build([{"id": "box", "tier": 2, "at": [0.0, 1.0, 0.0], "size": [2.0, 2.0, 2.0]}], {"root": _yard, "seed": 7})
	things.finish_build()
	things.hit_piece("box", "ram", 9999.0, Vector3(0.0, 1.0, 1.0), Vector3.FORWARD, 20.0)
	things.on_ball(Vector3(0.0, 1.0, 1.0), Vector3.FORWARD * 30.0, 4)
	return things.pool_nodes().filter(func(one: MeshInstance3D) -> bool: return one.visible)


func _fight() -> Fight:
	var fight := Fight.new()
	var ball := Ball.new()
	for i in 2:
		ball.add_child(Node3D.new())
	ball.get_child(0).add_child(Node3D.new())
	_yard.add_child(ball)
	var events := Events.new()
	_yard.add_child(events)
	fight.ctx.player = ball
	fight.ctx.events = events
	fight.ctx.terrain = _ground
	return fight


func _leaving(world: int) -> Array:
	var leader := Node3D.new()
	_yard.add_child(leader)
	var kinds := Roster.world_kinds(world).filter(func(kind: String) -> bool: return DeathLeavings.of(kind) == DeathLeavings.LEAVES[world])
	DeathLeavings.leave(leader, kinds[0], Vector3.FORWARD, 1.0, _fight(), _ground)
	return _worn()


func _tag() -> Array:
	var body := Node3D.new()
	_yard.add_child(body)
	return [EnemyMotion.pop_shift_tag(body, "chaser", Vector3.FORWARD)]


# One streak or mote at its largest, as the emitter draws it.
func _spark(id: String) -> Array:
	var emitter := FxLibrary.build(id)
	var one := MeshInstance3D.new()
	one.mesh = emitter.draw_pass_1
	one.scale = Vector3.ONE * float(FxLibrary.SCALE[1])
	emitter.free()
	_yard.add_child(one)
	return [one]


func _spawn(kit: Script) -> Node3D:
	return BakeWarm.spawn_view(kit, _yard, _fight().ctx.player, null).get_child(0)


func _wreck(kit: Script) -> Array:
	var body := _spawn(kit)
	var node := EnemyMotion.scatter_alone(body, body.kind, Vector3.FORWARD)
	return node.get_children().filter(func(one: Node) -> bool: return one is MeshInstance3D) if node != null else []


# What a crew machine breaks into, by the game's own way.
func _crew_pieces(kind: String) -> Array:
	var node := EnemyMotion.break_machine(MachineBody.stand(kind, _yard, 0.0), kind, _yard, Vector3.FORWARD)
	return node.get_children().filter(func(one: Node) -> bool: return one is MeshInstance3D) if node != null else []


func _crowd() -> Array:
	var pool := HordePool.new()
	pool.setup(_yard)
	pool.spawn_death_scatter(Vector3.ZERO, Vector3.FORWARD, 6, 1.0, "pop", Callable())
	pool.step_scatter(1.0 / Engine.physics_ticks_per_second)
	return _yard.find_children("PooledDeathScatter", "", true, false)


func _pickups() -> Array:
	var out := ScrapField.warm_views()
	for view in out:
		_yard.add_child(view)
	return out


func _brute_plate() -> Array:
	MachineBody.enabled = false
	var brute := _spawn(preload("res://src/combat/plated_brute.gd"))
	MachineBody.enabled = true
	brute.world_root = _yard
	brute.strip_plate()
	var flung := _yard.find_child("FlungBrutePlate", true, false)
	return flung.get_children().filter(func(one: Node) -> bool: return one is MeshInstance3D) if flung != null else []


func _crew_roof() -> Array:
	var crew := _spawn(preload("res://src/combat/prop_crew.gd"))
	crew.world_root = _yard
	crew.terrain = _ground
	crew.knock_prop()
	return _worn()


func _door() -> Array:
	BracedPlate.burst(_yard, Transform3D.IDENTITY, Vector3(6.0, 5.0, 0.4), Vector3.ZERO, Vector3.FORWARD * 20.0)
	return _yard.get_children().filter(func(one: Node) -> bool: return one is BracedPlate.Shard)


func _cage() -> Array:
	var wreck := Broken.new()
	_yard.add_child(wreck)
	var door := _board(Vector3(2.46, 3.0, 0.2))
	wreck.add_child(door)
	wreck.fling(door, Vector3(2.46, 3.0, 0.2), Vector3(0.0, 4.0, -14.0), Vector3.RIGHT, 1, func(_at: Vector3) -> float: return -2.0)
	return [door]


func _board(size: Vector3) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = BoxMesh.new()
	out.mesh.size = size
	out.material_override = Palette.solid(Palette.RUST)
	return out


func _fence() -> Array:
	var fence := CampFence.new()
	_yard.add_child(fence)
	fence.setup(Transform3D.IDENTITY, _ground, null)
	fence.step(1.0 / Engine.physics_ticks_per_second, fence.spot(0) + Vector3.BACK * 0.5, Vector3.FORWARD * 20.0)
	return _worn()


func _barrow() -> Array:
	var show := BarrowShow.new()
	show.open = func(_path: String) -> AudioStream: return AudioStreamGenerator.new()
	_yard.add_child(show)
	show.setup({"way": [[0.0, 0.0], [0.0, 100.0]], "wide_m": 8.0}, 3, func(_x: float, _z: float) -> float: return 0.0)
	return show.load_out()


func _scene_set() -> Array:
	var rows := []
	for file in DirAccess.get_files_at(SceneSet.FILE_DIR):
		if file.ends_with(".json"):
			rows.append_array(SceneSet.rows_of(file.get_basename()))
	for row: Dictionary in rows:
		var place := SceneSet.new()
		_yard.add_child(place)
		place.setup(row, {"ground": func(_x: float, _z: float) -> float: return 0.0, "gravity": 20.0})
		place.set_physics_process(false)
		# The ball rolls to and fro over it until all of it is down.
		for x in range(-12, 13, 2):
			for z in range(-14, 15):
				place.step_ball(place.to_global(Vector3(x, 1.2, z)), place.global_basis * Vector3.BACK * 20.0, 0.05)
	var out := _worn()
	return _longest_first(out)


func _blown() -> Array:
	var show := SmashShow.new()
	_yard.add_child(show)
	show.setup(Color.WHITE, _ground.height)
	var line: Node3D = show.dress("cloth_line", 1.2, "line", 0)["remains"]
	var wheel: Node3D = show.dress("wheel_cover", 1.2, "cover", 0)["remains"]
	for torn in [line, wheel]:
		_yard.add_child(torn)
	show.broke("line", "", 0, Vector3.ZERO, Vector3.FORWARD * 20.0)
	show.broke("cover", "", 0, Vector3.ZERO, Vector3.FORWARD * 20.0)
	return _worn()


func _trough() -> Array:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))
	var trough := Trough.from_row(Trough.row_in(park, "trough_big"))
	var timber := TroughTimber.new()
	var burst := TroughBurst.new()
	_yard.add_child(burst)
	burst.setup(trough, TroughBurst.bake(trough, timber), timber, _ground.height)
	burst.burst(Vector2(30.0, 50.0), Transform3D.IDENTITY, Transform3D.IDENTITY, trough.line.at(40.0) + Vector3.UP, trough.line.tangent(40.0) * 20.0)
	return [TroughBurst.STAVE, TroughBurst.BEAM, TroughBurst.HOOP].map(func(kind: int) -> Node3D: return burst.pieces_of(kind)[0])


func _cave_in() -> Array:
	var view := CaveIn.new()
	_yard.add_child(view)
	view.begin(Vector3.ZERO, 5.0, 1.0, INF, func(_x: float, _z: float) -> float: return 0.0, Palette.SANDSTONE)
	view.visible = true
	return _worn()


func _ball_shell() -> Array:
	var shell := BallBreak.new()
	_yard.add_child(shell)
	var fight := _fight()
	shell.setup(fight.ctx)
	shell.burst(Vector3.INF)
	return shell.plates()


func _rogue() -> Array:
	var from := _board(Vector3(2.2, 1.0, 0.2))
	var out := RivalScrap.throw_off(_yard, _ground, from.mesh, from.material_override, Transform3D.IDENTITY, Vector3.UP * 5.0)
	from.free()
	return [out]


func _barrel() -> Array:
	var barrel := DamBarrel.new()
	_yard.add_child(barrel)
	barrel.wear(Palette.solid(Palette.RUST))
	return _worn()


func _hoist() -> Array:
	var rig := HoistRig.new()
	_yard.add_child(rig)
	var rock := rig.make_rock(1.8)
	rig.shatter_rock(rock)
	var prop := _board(Vector3(0.6, 9.0, 0.6))
	rig.add_child(prop)
	rig.props = [prop] as Array[MeshInstance3D]
	rig.show_event({"kind": Hoist.PROP_OUT})
	var out := _worn()
	out.reverse()
	return out


# Its rope runs up into the sky and never flies at anybody.
func _hung(load_node: Node3D) -> Array:
	var rope := load_node.get_node_or_null("Rope")
	if rope != null:
		var thins: bool = _paints(rope).all(func(paint: Material) -> bool: return paint != null and LoosePaint.fade_of(paint).y > LoosePaint.LENS_FADE.y)
		var _told: bool = _t.check("its rope thins too", thins)
		rope.free()
	return [load_node]


func _ore_load(hung: bool) -> Array:
	var rig := HoistRig.new()
	_yard.add_child(rig)
	return _hung(rig.make_load(hung))


func _jar() -> Array:
	var jar := Node3D.new()
	_yard.add_child(jar)
	PerchPhrase.new(null, null).dress_jar(jar)
	return _hung(jar)


# Every script that lets a load down on a rope has to be one whose load is thrown through the lens here.
func _hung_all() -> void:
	var found: Array[String] = []
	var dirs: Array[String] = ["res://src"]
	while not dirs.is_empty():
		var dir: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			dirs.append(dir.path_join(sub))
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".gd") and "HungLoad.pose(" in FileAccess.get_file_as_string(dir.path_join(file)):
				found.append(file)
	found.sort()
	var _all: bool = _t.eq("every load that hangs on a rope is looked at here", found, LETS_DOWN.keys())
	var ways := _ways()
	var _each: bool = _t.check("and each has its way", LETS_DOWN.values().all(func(way: String) -> bool: return ways.has(way)), str(LETS_DOWN))


func _stone(broken: bool) -> Array:
	var stone := Ballast.new()
	_yard.add_child(stone)
	stone.fall(Vector3.ZERO, Vector3.FORWARD, 1.0)
	if broken:
		stone.shatter(_ground)
	return stone.get_children().filter(func(one: Node) -> bool: return one is Node3D and not one is Decal and one.visible)


func _sheets() -> Array:
	var works := Works.new()
	_yard.add_child(works)
	var had := works.get_child_count()
	works.scatter_sheets(Vector3.ZERO, Vector3.FORWARD)
	return works.get_children().slice(had)


func _glass() -> Array:
	var breach := Breach.new()
	_yard.add_child(breach)
	breach.build(Vector3.ZERO, func(_key: String, make: Callable) -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		make.call(st)
		st.generate_normals()
		return st.commit())
	breach.step(true, false, 1.0, false, 0.1)
	breach.shatter()
	breach.step(true, false, 1.0, false, 0.1)
	return breach.get_children().filter(func(one: Node) -> bool: return one is MultiMeshInstance3D and one.visible)


func _crate(broken: bool) -> Array:
	var toss := CrateToss.new()
	_yard.add_child(toss)
	toss.build(func(_a: Variant, _b: Variant, _c: Variant, _d: Variant) -> void: pass)
	toss.throw(Mark.new(), toss, Vector3.UP * 4.0, 0.0)
	var crate: Node3D = _worn()[0]
	if not broken:
		return [crate]
	toss.step(1.0 / Engine.physics_ticks_per_second)
	return _worn().filter(func(one: Node3D) -> bool: return one != crate)


func _load() -> Array:
	var events := Events.new()
	_yard.add_child(events)
	var bundle := CraneLoad.new()
	_yard.add_child(bundle)
	bundle.build(events)
	bundle.show()
	return _worn()


func _brindle_fall() -> Array:
	var deck := Deck.new()
	_yard.add_child(deck)
	var fall := BrindleFall.new()
	deck.add_child(fall)
	fall.stage(null, Vector3(0.0, 4.0, 8.0), 1.0, null)
	return _worn()


func _mind_plate() -> Array:
	var from := _board(Vector3(3.4, 2.6, 0.3))
	var off := PlateOff.new()
	_yard.add_child(off)
	off.throw(from, Vector3.ZERO, Vector3.FORWARD * 6.0)
	from.free()
	return [off]
