extends Node

# The iron of a beaten Warden has slammed shut round the ball.
signal iron_shut

const FieldTools := preload("res://src/core/field_tools.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const IconShapes := preload("res://src/core/icon_shapes.gd")
const Rows := preload("res://src/presentation/rows.gd")
const CodexStyle := preload("res://src/presentation/codex_style.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Augments := preload("res://src/movement/augments.gd")
const EdgeFlash := preload("res://src/presentation/edge_flash.gd")
const HitScrape := preload("res://src/presentation/hit_scrape.gd")
const Interactables := preload("res://src/world/interactables.gd")
const Palette := preload("res://src/core/palette.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Density := preload("res://src/presentation/density.gd")
const DullHit := preload("res://src/presentation/dull_hit.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Hunts := preload("res://src/build/hunts.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftedGear := preload("res://src/build/crafted_ball_gear.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const KillMark := preload("res://src/presentation/kill_mark.gd")
const HitRing := preload("res://src/presentation/hit_ring.gd")
const HeroFx := preload("res://src/presentation/hero_fx.gd")
const OwnFx := preload("res://src/presentation/own_fx.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const ImpactSpray := preload("res://src/presentation/impact_spray.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const PickupFlight := preload("res://src/presentation/pickup_flight.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const GroundGives := preload("res://src/presentation/ground_gives.gd")
const WardenBands := preload("res://src/presentation/warden_bands.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const RollContact := preload("res://src/presentation/roll_contact.gd")
const RollGlass := preload("res://src/presentation/roll_glass.gd")
const RollResponse := preload("res://src/presentation/roll_response.gd")
const RollTrack := preload("res://src/presentation/roll_track.gd")
const RollTrail := preload("res://src/presentation/roll_trail.gd")


const POOL := 48
const GLYPH_PRIORITY := -2
const TRAIL_PRIORITY := -4
const GLYPH_SHADER := preload("res://assets/shaders/fx_glyph.gdshader")
const INK_SHAPES := ["burst", "star", "cross", "arc"]
const POP_SHAPES := ["flash", "star", "burst"]
const SPARKLE_POOL := 6
const TRAIL_WIDTH := [0.0, 0.075, 0.105, 0.135]
const TRAIL_LIFT := Vector3.UP * 0.26
const TRAIL_NEAR := Vector2(0.32, 0.62)
const LINES_PER_TIER := [0, 0, 2, 2]
const BURSTS := {
	"debris": {"pool": 6, "max": 12, "life": 0.7, "speed": [4.0, 9.0], "spread": 55.0, "gravity": -26.0, "size": Vector3.ONE * 0.24},
	"dust": {"pool": 4, "max": 14, "life": 0.5, "speed": [2.0, 5.0], "spread": 85.0, "gravity": 1.5, "size": Vector3.ONE * 0.4, "soft": true},
	"fountain": {"pool": 3, "max": 24, "life": 0.9, "speed": [6.0, 10.0], "spread": 22.0, "gravity": -18.0, "size": Vector3.ONE * 0.18},
}
const BACK_SPREAD := 30.0
const BURST_LOOKS := {"debris": "chunk", "dust": "puff", "fountain": "bead"}
const PIPS := 8
const PIP_RADIUS := 0.9
const PIP_HEIGHT := 2.5
const KILL_MARK_M := 3.0
## The combo ring stands about two machines wide, so the machine inside it stays in sight.
const FUSION_MARK_MAX_M := 3.2
const BREAK_RING := "break_ring"
const SHOCKWAVE_MIN_SPEED := 14.0
const SHOCKWAVE_FULL_SPEED := 36.0
const FUSION_SIGNATURES := {
	"arc+frost": {"style": 0, "primary": Palette.ICE, "accent": Palette.ARC, "shapes": ["diamond", "ring"],
		"burst": "dust", "burst_count": 10, "fx": ["spark_core", "spark_halo"], "life": 0.42},
	"arc+kinetic": {"style": 1, "primary": Palette.COBALT, "accent": Palette.BRASS, "shapes": ["burst", "bolt"],
		"burst": "debris", "burst_count": 10, "fx": ["crit_core", "crit_halo"], "life": 0.38},
	"frost+kinetic": {"style": 2, "primary": Palette.ANCIENT, "accent": Palette.COPPER, "shapes": ["star", "square"],
		"burst": "debris", "burst_count": 10, "fx": ["spark_core"], "life": 0.48},
	"frost+heat": {"style": 3, "primary": Palette.SODIUM, "accent": Palette.ICE, "shapes": ["star", "wave"],
		"burst": "dust", "burst_count": 12, "fx": ["crit_core", "crit_halo"], "life": 0.42},
	"arc+heat": {"style": 4, "primary": Palette.DAWN_VIOLET, "accent": Palette.APRICOT, "shapes": ["wave", "bolt"],
		"burst": "fountain", "burst_count": 14, "fx": ["spark_core", "spark_halo"], "life": 0.46},
	"heat+kinetic": {"style": 5, "primary": Palette.AMBER, "accent": Palette.COPPER, "shapes": ["burst", "ring"],
		"burst": "debris", "burst_count": 12, "fx": ["crit_core", "crit_halo"], "life": 0.44},
}

var ctx
var player
var camera
var root: Node3D
var spawned := {}

var _glyphs: Array = []
var _meshes := {}
var _ring_mat: ShaderMaterial
var _flash_mat: ShaderMaterial
var _chevron_mat: ShaderMaterial
var _mark := QuadMesh.new()
var _armed_at := -INF
var _sparkles: Array = []
var _sparkle_next := 0
var _scrap_sparkle_frame := -1
var _scrap_sparkle_in_frame := 0
var _trail: MeshInstance3D
# Transparent passes need explicit order even when they share a mesh.
var _trail_ink := _trail_material(TRAIL_PRIORITY - 2)
var _trail_fill := _trail_material(TRAIL_PRIORITY - 1)
var _trail_shine := _trail_material()
var _route := RollTrail.new()
var _lines: MeshInstance3D
var _streaks: Array = []
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _launch_boost := 0.0
var _rings := {}
var _heft_class := 1
var _found_wired := false
var _fusion_wired := false
var _bursts := {}
var _burst_next := {}
var _fx := {}
var _fx_next := {}
var _roll: RollContact
var _motion := RollResponse.new()
var _track: RollTrack
var _glass: RollGlass
var _pips: Array = []
var _pip_mat: Material
var _chain := 0
var _chain_rung := 0
var _pip_pop := 0.0
var edge: Control
var scrape: HitScrape
var _root_cached: Node = null
var might := 0.0
const MIGHT_GLYPH := 0.15
var heat := 0.0
const HEAT_GLYPH := Color(1.0, 0.5, 0.12)
# The speed ribbons and the slivers along them. Off: beside a boosting or landing ball they read as two
# feathers dropping seeds.
var trails := false
var pops := PopGate.new()
var kill_mark: KillMark
var hit_ring: HitRing
var hero_fx: HeroFx
var _impact_spray: ImpactSpray
var _pickup_flight: PickupFlight
var _gives: GroundGives
var _bands: WardenBands
# The ball was made heavier in this picture, and the park the bands were last counted in.
var _heavier := false
var _iron_park := -1
var _ground_known := false
# A weight that waits to be shown until the ball is on the ground, and for how long.
var _weight_due := 0.0
var _weight_waits := 0.0
var _fill_scale := 1.0
var _density_target := 0.0
var _density_wait := 0.0
const THREAT_DUCK_SECONDS := 0.45
const THREAT_DUCK_BOOST := 0.55
const HORDE_GOVERNED_GLYPH_CAP := 2
const HORDE_GOVERNED_GLYPH_THREAT_CAP := 1
const HORDE_MOOK_GLYPH_CAP := 1
const HORDE_MOOK_THREAT_CAP := 1
const HORDE_BURST_CAP := 1
const HORDE_BURST_THREAT_CAP := 1
const HORDE_FX_CAP := 1
const HORDE_FX_THREAT_CAP := 1
const HORDE_GLYPH_GAP := 0.045
const MOOK_GLYPH_KINDS := ["enemy_struck", "shot_fired", "strike_deflected"]
var _threat_duck_until := 0.0
var _threat_node_wired := false
var _vfx_bucket_id := -1
var _bucket_governed_glyphs := 0
var _bucket_mook_glyphs := 0
var _bucket_bursts := 0
var _bucket_fx := 0
var _pips_hidden := true
var _ring_accum := 0.0
var _trail_accum := 0.0
var _shot_glyph_at := -INF
var _struck_glyph_at := -INF
var _elem_glyph_at := -INF
var _last_pip_tint := Color(-1, -1, -1, -1)


class PopGate:
	extends RefCounted

	var ring := PackedFloat64Array([-1.0e9, -1.0e9, -1.0e9])
	var oldest := 0
	var pending: Array = []
	const EMITTED_KEEP := 64
	var emitted: Array = []

	func add(clock: float, at: Vector3, reach: float) -> void:
		var nearest: Dictionary = {}
		var best := INF
		for cluster in pending:
			var d: float = (cluster["sum"] / cluster["n"]).distance_to(at)
			if d < best:
				best = d
				nearest = cluster
		if not nearest.is_empty() and (best <= reach or pending.size() >= Density.KILL_POPS_PER_WINDOW):
			nearest["sum"] += at
			nearest["n"] += 1
			return
		pending.append({"sum": at, "n": 1, "since": clock})

	func ready(clock: float, wait: float) -> Array:
		var out: Array = []
		while not pending.is_empty() and clock - ring[oldest] >= Density.KILL_POP_WINDOW \
				and clock - float(pending[0]["since"]) >= wait:
			var cluster: Dictionary = pending.pop_front()
			ring[oldest] = clock
			oldest = (oldest + 1) % ring.size()
			cluster["at"] = cluster["sum"] / cluster["n"]
			cluster["scale"] = Density.pop_scale(cluster["n"])
			emitted.append([clock, cluster["n"], cluster["scale"]])
			if emitted.size() > EMITTED_KEEP:
				emitted.pop_front()
			out.append(cluster)
		return out

	func clear() -> void:
		pending.clear()
		emitted.clear()
		ring = PackedFloat64Array([-1.0e9, -1.0e9, -1.0e9])
		oldest = 0


func setup(ctx_ref, staged := false) -> void:
	if staged:
		set_process(false)
	ctx = ctx_ref
	name = "Vfx"
	player = ctx.player
	camera = ctx.camera
	_rng.seed = 7
	root = Node3D.new()
	root.name = "PresentationFx"
	ctx.root.add_child(root)
	_build_glyphs()
	if staged:
		await get_tree().process_frame
	hero_fx = HeroFx.new()
	root.add_child(hero_fx)
	hero_fx.setup()
	_impact_spray = ImpactSpray.new()
	root.add_child(_impact_spray)
	_pickup_flight = PickupFlight.new()
	root.add_child(_pickup_flight)
	_gives = GroundGives.new()
	root.add_child(_gives)
	_bands = WardenBands.new()
	_bands.shut.connect(_on_bands_shut)
	player.pod_mount().add_child(_bands)
	for i in SPARKLE_POOL:
		_sparkles.append(_make_sparkle())
	if staged:
		await get_tree().process_frame
	_build_bursts()
	_motion.setup(ctx)
	await _build_fx(staged)
	if staged:
		await get_tree().process_frame
	_build_pips()
	var layer := CanvasLayer.new()
	layer.name = "EdgeFlashLayer"
	# Under the instruments: a hit must not hide how much health is left.
	layer.layer = 0
	add_child(layer)
	edge = EdgeFlash.new()
	layer.add_child(edge)
	scrape = HitScrape.new()
	scrape.setup(ctx.camera, player)
	layer.add_child(scrape)
	_build_trail()
	if staged:
		set_process(true)
	var events = ctx.events
	events.landed.connect(_on_landed)
	events.slammed.connect(_on_slammed)
	events.mounted.connect(_on_mounted)
	events.dismounted.connect(_on_dismounted)
	events.grapple_fired.connect(func(anchor: Vector3): glyph("grapple_fired", anchor, 0.25, 0.7, 0.25, Vector3.ZERO, "", player.class_color()))
	events.harpoon_bit.connect(func(_enemy: Node3D, at: Vector3):
		glyph("harpoon_bit", at, 0.3, 1.0, 0.3, Vector3.ZERO, "", player.class_color())
		play_fx("harpoon_bit", at, player.class_color(), "", player.shown_position() - at))
	# A hook into smash draws no mark of its own: the struck metal throws its sparks and the
	# floor gives up dust and grit, thicker the harder the ball came in.
	events.harpoon_smashed.connect(func(_enemy: Node3D, at: Vector3, speed: float):
		if speed < SHOCKWAVE_MIN_SPEED:
			return
		var force := clampf(inverse_lerp(SHOCKWAVE_MIN_SPEED, SHOCKWAVE_FULL_SPEED, speed), 0.25, 1.0)
		burst("dust", at + Vector3.UP * 0.2, Palette.SANDSTONE, int(round(lerpf(6.0, 12.0, force))))
		if force >= 0.55:
			burst("debris", at + Vector3.UP * 0.35, Palette.CHARCOAL, int(round(lerpf(6.0, 10.0, force)))))
	events.shot_fired.connect(_on_shot)
	events.enemy_struck.connect(_on_struck)
	SignalWire.listen(events, "enemy_killed", _on_wreck)
	events.scrap_collected.connect(_on_scrap)
	SignalWire.listen(events, "cogs_collected", _on_cogs)
	events.part_gained.connect(func(id: String, source: String):
		if source != StartPicks.SOURCE and not (ctx.get("run") != null and Hunts.closes(id, ctx.run.parts)):
			glyph("part_gained", player.shown_position() + Vector3.UP * 2.2, 0.4, 1.1, 0.5))
	events.milestone_won.connect(func(_id: String): glyph("milestone_won", player.shown_position() + Vector3.UP * 2.5, 0.5, 1.6, 0.7))
	events.launched.connect(func(v: Vector3):
		_launch_boost = 1.2
		glyph("launched", player.shown_position(), 0.55, 1.45, 0.22, v))
	events.stage_entered.connect(func(_stage: int, _retry: bool):
		_ground_known = false
		clear())
	if events.has_signal("stage_content_cleared"):
		events.stage_content_cleared.connect(func(_reason: String): clear())
	events.run_started.connect(func(_class_id: String): clear_rings())
	wire_optional()


func wire_optional() -> void:
	var events = ctx.events
	SignalWire.listen(events, "field_tool", _on_tool)
	SignalWire.listen(events, "heft_class_changed", _on_heft_class)
	SignalWire.listen(events, "weight_lifted", _on_weight_lifted)
	SignalWire.listen(events, "world_fact", _on_world_fact_fx)
	SignalWire.listen(events, "stage_entered", func(_stage: int, _retry: bool): stop_embers())
	SignalWire.listen(events, "stage_content_cleared", func(_reason: String): stop_embers())
	SignalWire.listen(events, "heft_class_dropped", _on_heft_class)
	SignalWire.listen(events, "scrap_lost", _on_scrap_lost)
	SignalWire.listen(events, "strike_deflected", _on_deflected)
	SignalWire.listen(events, "core_gained", _on_core)
	SignalWire.listen(events, "synergy_discovered", _on_synergy)
	SignalWire.listen(events, "cause_armed", _on_cause_armed)
	SignalWire.listen(events, "hunt_closed", _on_hunt_closed)
	SignalWire.listen(events, "cause_fired", _on_cause_fired)
	SignalWire.listen(events, "element_resolved", _on_element)
	SignalWire.listen(events, "interact_armed", _on_interact_armed)
	SignalWire.listen(events, "interact_fired", _on_interact_fired)
	SignalWire.listen(events, "ambush_ended", _on_ambush_ended)
	SignalWire.listen(events, "bet_resolved", _on_bet_resolved)
	if events.has_signal("interaction_found") and not _found_wired:
		_found_wired = true
		var argc := SignalWire.arg_count(events, "interaction_found")
		events.connect("interaction_found", _on_found.unbind(argc) if argc > 0 else _on_found)
	SignalWire.listen(events, "boss_attack_telegraphed", _on_boss_telegraph_duck)
	SignalWire.listen(events, "attack_cued", _on_attack_cued_duck)
	SignalWire.listen(events, "enemy_spawned", _on_enemy_spawned_duck)
	if is_inside_tree() and not _threat_node_wired:
		var tree := get_tree()
		if tree != null and not tree.node_added.is_connected(_on_node_added_duck):
			tree.node_added.connect(_on_node_added_duck)
			_threat_node_wired = true
	var build_node = ctx.get("build") if ctx != null else null
	var field = build_node.get("field") if build_node != null else null
	if field != null and not _fusion_wired:
		_fusion_wired = true
		SignalWire.listen(field, "fused", _on_fusion_result)
		SignalWire.listen(field, "extended_fused", _on_fusion_result)


func _on_tool(id: String, phase: String, at: Vector3) -> void:
	if id == FieldTools.REEL and phase == "active":
		glyph("field_tool", at, 1.54, 1.54, 0.44, Vector3.ZERO, Rows.shape("jumped"))


func _on_interact_armed(family: String, _id: String, at: Vector3) -> void:
	var row := Interactables.row(family)
	glyph("interact_armed", at + Vector3.UP * 2.0, 0.4, 1.2, 0.3, Vector3.ZERO, String(row["shape"]), row["color"])


func _on_interact_fired(family: String, _id: String, at: Vector3) -> void:
	var row := Interactables.row(family)
	glyph("interact_fired", at + Vector3.UP * 2.0, 0.6, 2.4, 0.45, Vector3.ZERO, String(row["shape"]), row["color"])


func _on_ambush_ended(_id: String, won: bool, at: Vector3) -> void:
	glyph("ambush_ended", at + Vector3.UP * 3.0, 0.6, 2.2 if won else 1.2, 0.5, Vector3.ZERO, "star" if won else "cross", Interactables.color("fight"))


func _on_bet_resolved(_id: String, won: bool, _stake: int, at: Vector3) -> void:
	glyph("bet_resolved", at + Vector3.UP * 5.0, 0.6, 2.6 if won else 1.0, 0.5, Vector3.ZERO, "star" if won else "cross", Palette.ARC if won else Palette.RUST)


# A beaten Warden's metal flies onto the ball, and the ground gives way under it.
const WEIGHT_WAITS_S := 3.0
const WEIGHT_MOTES := 22
const ON_GROUND_M := 0.6
const WEIGHT_DB := 7.0
const WEIGHT_PITCH := 0.6
# From so far off his iron comes, so that it is seen to come.
const IRON_FROM_M := 14.0


func _on_weight_lifted(_heft: float) -> void:
	_heavier = true


func _still_pictures() -> bool:
	return MotionPrefs.reduced_motion or (camera != null and camera.get("reduced_motion") == true)


# The bands on the ball are as many as the Wardens beaten in this run. A new one flies in, and as it slams shut the ground
# breaks under the ball. With reduced motion it is there at once and nothing flies.
func _step_bands(delta: float) -> void:
	_bands.step(delta)
	var flow = ctx.get("flow")
	var due: int = flow.warden_iron() if flow != null and flow.has_method("warden_iron") else -1
	var park: int = ctx.run.stage if due >= 0 else -1
	due = maxi(0, due)
	# A Warden that falls to a ball which is heavy already leaves his iron too.
	var comes := _heavier or (due > _bands.worn and park == _iron_park)
	_heavier = false
	_iron_park = park
	if comes and not _still_pictures():
		_pickup_flight.gather(player.shown_position(), _clock)
		if due > _bands.worn:
			var warden = flow.warden
			var from: Vector3 = warden.global_position if is_instance_valid(warden) else player.shown_position() + Vector3.UP * IRON_FROM_M
			_bands.wear(due, player.shown_position() + (from - player.shown_position()).limit_length(IRON_FROM_M))
			return
	if due != _bands.worn:
		_bands.wear(due)
	if comes:
		_on_bands_shut()


func _on_bands_shut() -> void:
	show_weight(1.0)
	iron_shut.emit()


# "This happened because the ball is heavy": the ground gives way under it, with a deep thud. `strength` from 0 to 1. A ball
# in the air shows it as it lands, if that is soon. It does nothing to the ball.
func show_weight(strength: float) -> void:
	_weight_due = strength
	_weight_waits = WEIGHT_WAITS_S


func _step_weight(delta: float) -> void:
	if _gives == null:
		return
	if not _ground_known:
		_learn_ground()
	var at: Vector3 = player.shown_position()
	_gives.step(delta, at, player.state.grounded)
	if _weight_due <= 0.0:
		return
	_weight_waits -= delta
	if player.state.grounded:
		var terrain = ctx.get("terrain")
		# On a deck or a machine there is no ground to break. The thud and the dust still say it.
		var park = terrain.map().get("park") if terrain.has_method("map") else null
		if park != null and at.y - terrain.height(at.x, at.z) < Tuning.RADIUS + ON_GROUND_M:
			if not _still_pictures():
				_gives.give(at, player.planar_velocity(), _weight_due)
		var foot: Vector3 = at - player.state.contact_normal * Tuning.RADIUS
		FxLibrary.burst(root, "slam_dust", foot, roundi(WEIGHT_MOTES * _weight_due))
		var audio = Anchor.WorldSound.audio
		if is_instance_valid(audio):
			audio.play_at("landed", foot, WEIGHT_DB, WEIGHT_PITCH, "SFX", "drop_thud")
	elif _weight_waits > 0.0:
		return
	_weight_due = 0.0


# What the ground of this park is made of, as soon as it stands, so that nothing is made ready in the picture that shows it.
func _learn_ground() -> void:
	var terrain = ctx.get("terrain")
	var park = terrain.map().get("park") if terrain != null and terrain.has_method("map") and terrain.map() != null else null
	if park == null:
		return
	_ground_known = true
	_gives.setup(func(x: float, z: float) -> float: return terrain.height(x, z), ParkTerrain.loose_ground_material(String(park.map)))


func _on_heft_class(heft_class: int, _heft: float) -> void:
	if heft_class < _heft_class:
		_heft_class = heft_class
		var down: Vector3 = player.state.contact_normal if player.state.grounded else Vector3.UP
		glyph("scrap_lost", player.shown_position() - down * 0.9, 5.0, 1.0, 0.4, down, "ring")
		return
	if heft_class == _heft_class:
		return
	_heft_class = heft_class
	var normal: Vector3 = player.state.contact_normal if player.state.grounded else Vector3.UP
	var at: Vector3 = player.shown_position() - normal * 0.9
	glyph("heft_class_changed", at, 1.2, 7.0, 0.5, normal, "ring")
	glyph("heft_class_changed", at + normal * 0.05, 0.8, 4.5, 0.4, normal, "ring")


func _on_scrap_lost(_amount: int, at: Vector3, _total: int, _cause: String) -> void:
	glyph("scrap_lost", at + Vector3.UP * 0.8, 0.5, 1.4, 0.35)


func _on_deflected(enemy: Node3D, _kind: String, _punch: float, _plating: float) -> void:
	# A hit that changes nothing has its one answer at the place struck; see DullHit.
	if is_instance_valid(enemy) and enemy.is_inside_tree() and not DullHit.futile(ctx, enemy):
		var row := EventKinds.state_row("glancing")
		glyph("strike_deflected", enemy.global_position + Vector3.UP * 0.6, 0.35, 0.7, 0.15, Vector3.ZERO,
			String(row["shape"]), EventKinds.state_color("glancing"))


func _on_core(_source: String, at: Vector3, _count: int) -> void:
	glyph("core_gained", at + Vector3.UP * 1.2, 0.5, 1.6, 0.5)
	glyph("core_gained", at + Vector3.UP * 0.2, 0.6, 3.0, 0.45, Vector3.UP, "ring")


func _on_hunt_closed(pair_id: String) -> void:
	burst("fountain", ctx.build.arrival_point(Hunts.halves(pair_id)[1]), EventKinds.color("hunt_closed"), HUNT_SPARKS)


func _on_synergy(id: String, category: String, _first_time: bool) -> void:
	if Hunts.has(id):
		return
	if not is_instance_valid(_root_cached):
		_root_cached = ctx.get("root") if ctx != null else null
	if Engine.is_in_physics_frame() and ((_root_cached != null and bool(_root_cached.get_meta("horde_active", false))) or (ctx != null and ctx.flow != null and ctx.flow.in_play())):
		add_ring.call_deferred(id, CodexStyle.category_color(category))
		return
	add_ring(id, CodexStyle.category_color(category))


const ARMED_SECONDS := 0.6
const HUNT_SPARKS := 24


func _on_cause_armed(id: String) -> void:
	if _clock == _armed_at:
		return
	var row: Dictionary = Synergies.row(id)
	var shapes: Array = EventKinds.cause_glyphs(row["tags"]) if row.has("tags") else []
	if shapes.is_empty() or EventKinds.cause_row(id).is_empty():
		return
	_armed_at = _clock
	var tint := EventKinds.cause_color(id)
	var side := Vector3.RIGHT
	if camera != null and camera.cam != null:
		side = camera.cam.global_basis.x
	var top: Vector3 = player.shown_position() + Vector3.UP * 2.4
	glyph("cause_armed", top - side * 0.8, 0.7, 0.8, ARMED_SECONDS, Vector3.ZERO, shapes[0], tint, "P4")
	glyph("cause_armed", top + side * 0.8, 0.7, 0.8, ARMED_SECONDS, Vector3.ZERO, shapes[1], tint, "P4")
	glyph("cause_armed", top, 0.2, 1.2, ARMED_SECONDS, side, "bar", tint, "P4")


func _on_cause_fired(id: String, target: Node3D, at: Vector3) -> void:
	# Lattice fires on every shot at the muzzle. The arcs already show
	# the jump. A second billboard here would hang in the chase path.
	var ring: Dictionary = _rings.get(id, {})
	if not ring.is_empty() and _clock >= float(ring.get("again_at", 0.0)):
		ring["shown_until"] = _clock + OwnFx.MOMENT_S
		ring["again_at"] = _clock + RING_AGAIN_S
	if id == "storm_lattice":
		return
	var shape := String(EventKinds.cause_row(id).get("shape", ""))
	if shape == "":
		return
	if not is_instance_valid(_root_cached):
		_root_cached = ctx.get("root") if ctx != null else null
	if _root_cached != null and bool(_root_cached.get_meta("horde_active", false)):
		if _clock - _shot_glyph_at < 0.05:
			return
	var where := at
	if target != null and is_instance_valid(target):
		where = target.global_position + Vector3.UP * 0.8
	glyph("cause_fired", where, 0.8, 3.2, 0.45, Vector3.ZERO, shape, EventKinds.cause_color(id), "P4")


func _on_found() -> void:
	glyph("interaction_found", player.shown_position() + Vector3.UP * 2.0, 0.3, 0.9, 0.4)


func _on_element(_element: String, _material: String, behaviour: String, at: Vector3) -> void:
	if not is_instance_valid(_root_cached):
		_root_cached = ctx.get("root") if ctx != null else null
	var horde_on := _root_cached != null and bool(_root_cached.get_meta("horde_active", false))
	if horde_on and _clock - _elem_glyph_at < 0.06:
		return
	if horde_on:
		_elem_glyph_at = _clock
	if behaviour == "steam_cloud":
		glyph("element_resolved", at + Vector3.UP * 0.6, 0.8, 2.8, 0.42, Vector3.UP, "wave", Palette.LEDGER_CREAM)
		burst("dust", at + Vector3.UP * 0.4, Palette.LEDGER_CREAM, 5 if horde_on else 10)
		return
	if behaviour == "flash_melt":
		glyph("element_resolved", at + Vector3.UP * 0.6, 0.7, 3.2, 0.36, Vector3.ZERO, "star", Palette.SODIUM)
		impact_shockwave(at + Vector3.UP * 0.2, 24.0, Vector3.UP, Palette.SODIUM, "shatter_shockwave")
		return
	var sound := Rows.element_sound(behaviour)
	var shape: String = {"ice_form": "diamond", "zap_hum": "burst", "shatter": "star"}.get(sound, "burst")
	glyph("element_resolved", at + Vector3.UP * 0.5, 0.4, 1.5, 0.3, Vector3.ZERO, shape)
	if sound == "shatter":
		impact_shockwave(at + Vector3.UP * 0.2, 22.0, Vector3.UP, Palette.ICE, "shatter_shockwave")


static func fusion_key(raw: String) -> String:
	var pair := raw.split("+")
	if pair.size() != 2:
		return raw
	return "%s+%s" % [pair[0], pair[1]] if pair[0] < pair[1] else "%s+%s" % [pair[1], pair[0]]


static func fusion_signature(key: String) -> Dictionary:
	return FUSION_SIGNATURES.get(fusion_key(key), {})


func _on_fusion_result(result: Dictionary) -> void:
	var key := String(result.get("key", ""))
	if key == "":
		return
	var at: Vector3 = result.get("at", Vector3.ZERO)
	var radius := float(result.get("radius", 4.5))
	play_fusion(key, at, radius)


func play_fusion(key: String, at: Vector3, radius := 4.5) -> Dictionary:
	var canonical := fusion_key(key)
	var sig := fusion_signature(canonical)
	if sig.is_empty() or root == null or not root.is_inside_tree():
		return {}
	var primary: Color = sig["primary"]
	var accent: Color = sig["accent"]
	var shapes: Array = sig["shapes"]
	var life := float(sig["life"])
	var scale_m := clampf(radius * 0.72, 2.4, FUSION_MARK_MAX_M) * (1.0 + MIGHT_GLYPH * might)
	var governed := _govern_fx("fusion_glyph")
	if kill_mark != null and OwnFx.claim(3, at):
		kill_mark.reduced_motion = camera != null and camera.get("reduced_motion") == true
		kill_mark.fusion_burst(at + Vector3.UP * 0.9, scale_m, primary, accent, int(sig["style"]), governed)
	glyph("fusion_glyph", at + Vector3.UP * 0.7, 0.8, maxf(2.4, radius * 0.7), life, Vector3.ZERO, String(shapes[0]), primary, "P5")
	glyph("fusion_glyph", at + Vector3.UP * 0.22, 0.9, maxf(2.8, radius), life * 0.92, Vector3.UP, String(shapes[1]), accent, "P5")
	burst(String(sig["burst"]), at + Vector3.UP * 0.5, accent if String(sig["burst"]) != "debris" else Palette.CHARCOAL, int(sig["burst_count"]))
	for fx_id in sig["fx"]:
		if _fx.has(fx_id):
			_fire_fx(String(fx_id), "enemy_struck", maxi(1, int(round(16.0 * governed.y))), at + Vector3.UP * 0.6, primary, Vector3.ZERO, governed)
	spawned["fusion_" + canonical] = int(spawned.get("fusion_" + canonical, 0)) + 1
	return sig


func impact_shockwave(at: Vector3, speed: float, normal := Vector3.UP, tint := Color.TRANSPARENT, kind := "dunk_shockwave") -> Dictionary:
	if root == null or not root.is_inside_tree():
		return {}
	var intensity := clampf((speed - SHOCKWAVE_MIN_SPEED) / (SHOCKWAVE_FULL_SPEED - SHOCKWAVE_MIN_SPEED), 0.25, 1.0)
	var primary: Color = tint if tint.a > 0.0 else (player.class_color() if player != null and player.has_method("class_color") else Palette.AMBER)
	var accent := Palette.LEDGER_CREAM
	var axis := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var radius := lerpf(2.8, 5.4, intensity) * (1.0 + MIGHT_GLYPH * might)
	var governed := Density.live().apply(Density.class_of_kind("slammed"), 1.0, 1.0, 1.0)
	if kill_mark != null and OwnFx.claim(2, at):
		kill_mark.reduced_motion = camera != null and camera.get("reduced_motion") == true
		kill_mark.shockwave(at + axis * 0.25, radius, primary, accent, governed)
	glyph("shockwave_glyph", at + axis * 0.14, 0.9, radius * 1.18, lerpf(0.24, 0.36, intensity), axis, "ring", primary)
	# What breaks flies as pieces of itself. A star of steel and sparks over it would say metal.
	var bare := kind == BREAK_RING
	if not bare:
		glyph("shockwave_glyph", at + axis * 0.65, 0.55, radius * 0.72, lerpf(0.18, 0.28, intensity), Vector3.ZERO, "star", accent)
	if not bare and intensity >= 0.45 and not (camera != null and camera.get("reduced_motion") == true):
		var arc_tint := Palette.ARC.lerp(primary, 0.28)
		var base_right := Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		base_right = (base_right - axis * base_right.dot(axis)).normalized()
		var base_fwd := base_right.cross(axis).normalized()
		if not is_instance_valid(_root_cached):
			_root_cached = ctx.get("root") if ctx != null else null
		var sw_horde := _root_cached != null and bool(_root_cached.get_meta("horde_active", false))
		if not sw_horde:
			for k in 3:
				var ang := float(k) * (TAU / 3.0) + 0.35
				var ray_dir := (base_right * cos(ang) + base_fwd * sin(ang) + axis * 0.48).normalized()
				glyph("shockwave_glyph", at + axis * 0.45 + ray_dir * 0.35, 0.85, radius * 0.88, lerpf(0.14, 0.24, intensity), ray_dir, "arc", arc_tint)
		glyph("shockwave_glyph", at + axis * 0.5, 0.7, radius * 0.62, lerpf(0.14, 0.22, intensity), Vector3.ZERO, "burst", accent)
	burst("dust", at + axis * 0.2, Palette.SANDSTONE, int(round(lerpf(6.0, 12.0, intensity))))
	if intensity >= 0.55:
		burst("debris", at + axis * 0.35, Palette.CHARCOAL, int(round(lerpf(6.0, 10.0, intensity))))
	spawned[kind] = int(spawned.get(kind, 0)) + 1
	return {"kind": kind, "intensity": intensity, "radius": radius, "color": primary, "accent": accent}


func anticipation_coil(at: Vector3, normal := Vector3.UP, strength := 0.35, tint := Color.TRANSPARENT) -> void:
	if root == null or not root.is_inside_tree():
		return
	if camera != null and camera.get("reduced_motion") == true:
		return
	var intensity := clampf((strength - 0.20) / 0.30, 0.25, 1.0)
	var axis := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var on_ground: bool = player != null and player.state.grounded and axis.dot(player.state.contact_normal) > 0.95
	var sand: Material = _fx["roll_dust"][0].material_override if on_ground and _roll != null else null
	_burst("dust", at + axis * (0.06 if on_ground else 0.14), Palette.SANDSTONE, int(round(lerpf(8.0, 14.0, intensity))), sand)
	spawned["anticipation_coil"] = int(spawned.get("anticipation_coil", 0)) + 1
	# A hard landing already has its own low pressure ring.
	if on_ground and player.state.planar_speed() > 6.0:
		return
	var primary: Color = tint if tint.a > 0.0 else (player.class_color() if player != null and player.has_method("class_color") else Palette.AMBER)
	var base_right := Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	base_right = (base_right - axis * base_right.dot(axis)).normalized()
	var base_fwd := base_right.cross(axis).normalized()
	glyph("landed", at + axis * 0.08, 1.15, lerpf(1.95, 2.55, intensity), 0.22, axis, "ring", Palette.AMBER.lerp(primary, 0.35))
	var cyan_tick := Palette.ARC.lerp(Palette.LEDGER_CREAM, 0.22)
	var amber_tick := Palette.AMBER.lerp(Palette.LEDGER_CREAM, 0.14)
	for k in 6:
		var ang := float(k) * (TAU / 6.0) + 0.28
		var radial := (base_right * cos(ang) + base_fwd * sin(ang)).normalized()
		var tick_dir := (radial * 0.72 + axis * 0.69).normalized()
		glyph("landed", at + radial * 1.24 + axis * 0.22, 0.46, lerpf(0.82, 1.10, intensity), 0.22, tick_dir, "arc", cyan_tick if k % 2 == 0 else amber_tick)


const MAX_RINGS := 4
const RING_ALPHA := 0.8
const RING_REST := 0.3
const RING_READ := 2.5
const RING_SETTLE := 1.0
# A settled ring is gone from the ball; its combo firing brings it back, no oftener than this.
const RING_AGAIN_S := 1.5


func add_ring(id: String, tint: Color) -> void:
	if _rings.has(id) or _rings.size() >= MAX_RINGS:
		return
	var ring := ring_view(_rings.size(), tint)
	player.juice_node().add_child(ring)
	_rings[id] = {"node": ring, "tilt": 0.5 + 0.35 * _rings.size(), "speed": 1.4 + 0.5 * _rings.size(), "born": _clock}


static func ring_alpha(age: float) -> float:
	return lerpf(RING_ALPHA, RING_ALPHA * RING_REST, smoothstep(RING_READ, RING_READ + RING_SETTLE, age))


const RING_SHADER_META := &"_vfx_ring_shader"
const RING_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec3 tint : source_color;
uniform float opacity;
uniform float travel;
varying vec2 radial;
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	radial = VERTEX.xz;
	VERTEX.y *= 0.48;
}
void fragment() {
	float arc = fract(atan(radial.y, radial.x) * 3.0 / TAU - travel);
	float tail = smoothstep(0.04, 0.76, arc) * (1.0 - smoothstep(0.79, 0.83, arc));
	ALBEDO = mix(tint, vec3(1.0, 0.84, 0.55), 0.55 * smoothstep(0.68, 0.8, arc));
	ALPHA = opacity * tail * 0.65 * friendly_coverage(VERTEX, horde_ball_view);
}
"""


static func _ring_shader() -> Shader:
	var loop := Engine.get_main_loop()
	if loop != null and loop.has_meta(RING_SHADER_META):
		var cached: Variant = loop.get_meta(RING_SHADER_META)
		if cached is Shader:
			return cached as Shader
	var shader := Shader.new()
	shader.code = RING_SHADER_CODE
	if loop != null:
		loop.set_meta(RING_SHADER_META, shader)
	return shader


static func ring_view(index: int, tint: Color) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var radius := Tuning.RADIUS * 1.04 + 0.035 * index
	ring.mesh = CraftedGear.synergy_ring_mesh(radius, radius + 0.045, 64)
	var mat := ShaderMaterial.new()
	mat.shader = _ring_shader()
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("opacity", FlashGuard.info(RING_ALPHA))
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.name = "SynergyRing"
	return ring


func ring_count() -> int:
	return _rings.size()


func clear_rings() -> void:
	for entry in _rings.values():
		if is_instance_valid(entry["node"]):
			entry["node"].queue_free()
	_rings.clear()


func clear() -> void:
	OwnFx.reset_for_tests()
	_warnings = []
	_warning_wait = 0.0
	_armed_at = -INF
	for g in _glyphs:
		g["t"] = 1.0
		g["node"].visible = false
	for kind in _bursts:
		for p in _bursts[kind]:
			p.emitting = false
	_chain = 0
	_chain_rung = 0
	_pip_pop = 0.0
	if kill_mark != null:
		kill_mark.clear()
	if hit_ring != null:
		hit_ring.clear()
	if hero_fx != null:
		hero_fx.clear()
	if _impact_spray != null:
		_impact_spray.clear()
	if _pickup_flight != null:
		_pickup_flight.clear()
	if _gives != null:
		_gives.clear()
	_weight_due = 0.0
	_motion.clear()
	_launch_boost = 0.0
	if _roll != null:
		_roll.clear()
	if _track != null:
		_track.clear()
	if _glass != null:
		_glass.show_speed(0.0, false)
	_reset_trail()
	pops.clear()
	Density.live().reset()
	_density_target = 0.0
	_density_wait = 0.0
	_threat_duck_until = 0.0
	_vfx_bucket_id = -1
	_bucket_governed_glyphs = 0
	_bucket_mook_glyphs = 0
	_bucket_bursts = 0
	_bucket_fx = 0
	_publish_fill_scale(1.0)
	if ctx != null and ctx.run != null and ctx.run.has_method("heft_class"):
		_heft_class = int(ctx.run.heft_class())


func _build_glyphs() -> void:
	_build_meshes()
	_ring_mat = _make_glyph_fx_mat(_GLYPH_RING_SHADER)
	_flash_mat = _make_glyph_fx_mat(_GLYPH_FLASH_SHADER)
	_chevron_mat = _make_glyph_fx_mat(_GLYPH_CHEVRON_SHADER)
	for i in POOL:
		var glyph := MeshInstance3D.new()
		var mat := ShaderMaterial.new()
		mat.shader = GLYPH_SHADER
		mat.render_priority = GLYPH_PRIORITY
		mat.set_shader_parameter("ink_colour", Palette.CHARCOAL)
		mat.set_shader_parameter("tint", Color.WHITE)
		mat.set_shader_parameter("alpha", 0.0)
		mat.set_shader_parameter("heat", 0.0)
		mat.set_shader_parameter("mode", 0)
		glyph.material_override = mat
		glyph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glyph.visible = false
		root.add_child(glyph)
		_glyphs.append({"node": glyph, "mat": mat, "fx_mode": "std", "t": 1.0, "life": 1.0, "from": 1.0, "to": 1.0, "color": Color.WHITE})
	kill_mark = KillMark.new()
	root.add_child(kill_mark)
	hit_ring = HitRing.new()
	root.add_child(hit_ring)


const _GLYPH_RING_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec3 ink_colour : source_color = vec3(0.08, 0.09, 0.11);
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float alpha = 1.0;
instance uniform float heat = 0.0;
instance uniform float progress = 0.0;
varying vec3 glyph_view;
varying float v_rad;
varying float v_ang;

void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	v_rad = length(VERTEX.xz);
	v_ang = atan(VERTEX.z, VERTEX.x);
	glyph_view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Etched dual-rim hollow shockwave ring: razor bright outer lip, dark ink
	// framing line, delicate inner harmonic arc, and clean open center.
	float r = clamp((v_rad - 0.88) / 0.12, 0.0, 1.0);
	float seg = 0.84 + 0.16 * smoothstep(0.0, 0.35, abs(sin(v_ang * 4.0)));
	float outer_lip = smoothstep(0.70, 0.90, r) * (1.0 - smoothstep(0.95, 1.0, r));
	float inner_arc = smoothstep(0.14, 0.24, r) * (1.0 - smoothstep(0.28, 0.38, r)) * 0.62;
	float body_band = smoothstep(0.38, 0.56, r) * (1.0 - smoothstep(0.82, 0.94, r)) * 0.34;
	float ink_edge = (1.0 - smoothstep(0.0, 0.16, r)) * 0.72 + smoothstep(0.88, 0.97, r) * 0.65;
	float edge_fade = 1.0 - smoothstep(0.30, 1.0, progress);
	float rim_lum = max(outer_lip, inner_arc);
	vec3 col = mix(tint.rgb * 1.18, vec3(1.55, 1.50, 1.38), outer_lip * 0.78 + heat * 0.35);
	col = mix(col, ink_colour, clamp(ink_edge * 0.72, 0.0, 0.80));
	float a = max(max(rim_lum * 0.90, body_band * 0.75), ink_edge * 0.55) * seg * edge_fade;
	float lens_fade = smoothstep(2.2, 5.2, -glyph_view.z);
	ALBEDO = col;
	ALPHA = clamp(alpha * a * lens_fade * horde_coverage(glyph_view, horde_ball_view), 0.0, 0.88);
}
"""

const _GLYPH_FLASH_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec3 ink_colour : source_color = vec3(0.08, 0.09, 0.11);
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float alpha = 1.0;
instance uniform float heat = 0.0;
instance uniform float progress = 0.0;
varying vec3 glyph_view;

void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	glyph_view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Soft Fresnel-rimmed energy halo instead of a flat opaque circle over the ball.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fres = 1.0 - facing;
	float rim = smoothstep(0.56, 0.86, fres) * (1.0 - smoothstep(0.92, 1.0, fres));
	float ink = smoothstep(0.84, 0.96, fres);
	float core_wisp = pow(facing, 2.2) * (1.0 - smoothstep(0.0, 0.55, progress)) * 0.32;
	float wash = smoothstep(0.28, 0.65, fres) * 0.18;
	vec3 col = mix(tint.rgb * 1.24, vec3(1.52, 1.50, 1.42), rim * 0.72 + heat * 0.35);
	col = mix(col, ink_colour, ink * 0.65);
	float a = max(max(rim * 0.86, core_wisp), max(wash, ink * 0.48)) * (1.0 - progress * progress);
	float lens_fade = smoothstep(2.2, 5.2, -glyph_view.z);
	ALBEDO = col;
	ALPHA = clamp(alpha * a * lens_fade * horde_coverage(glyph_view, horde_ball_view), 0.0, 0.78);
}
"""

const _GLYPH_CHEVRON_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec3 ink_colour : source_color = vec3(0.08, 0.09, 0.11);
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float alpha = 1.0;
instance uniform float heat = 0.0;
instance uniform float progress = 0.0;
varying vec3 glyph_view;

void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	glyph_view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float edge = smoothstep(0.0, 0.22, UV.x) * (1.0 - smoothstep(0.78, 1.0, UV.x));
	float tip = smoothstep(0.45, 0.96, UV.y);
	float ink = 1.0 - edge;
	float lens_fade = smoothstep(3.4, 7.2, -glyph_view.z);
	vec3 col = mix(tint.rgb * 1.15, vec3(1.52, 1.48, 1.36), tip * 0.65 + heat * 0.35);
	col = mix(col, ink_colour, ink * 0.72);
	float fade = 1.0 - smoothstep(0.35, 1.0, progress);
	ALBEDO = col;
	ALPHA = clamp(alpha * fade * lens_fade * 0.85 * horde_coverage(glyph_view, horde_ball_view), 0.0, 0.85);
}
"""


static func _make_glyph_fx_mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = GLYPH_PRIORITY
	mat.set_shader_parameter("ink_colour", Palette.CHARCOAL)
	return mat


func _build_meshes() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.88
	ring.outer_radius = 1.0
	ring.rings = 56
	ring.ring_segments = 6
	_meshes["ring"] = ring
	_meshes["wave"] = ring
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.5
	_meshes["square"] = cube
	_meshes["diamond"] = cube
	var core := SphereMesh.new()
	core.radius = 0.4
	core.height = 0.8
	core.radial_segments = 4
	core.rings = 2
	_meshes["core"] = core
	var bar := BoxMesh.new()
	bar.size = Vector3(0.12, 0.12, 1.0)
	_meshes["bar"] = bar
	_meshes["burst"] = _star_mesh(6, 0.08, 1.0)
	_meshes["star"] = _star_mesh(4, 0.12, 1.0)
	_meshes["cross"] = _star_mesh(2, 0.1, 1.0)
	var arrow := _build_chevron_mesh()
	_meshes["arrow"] = arrow
	_meshes["chevron"] = arrow
	var dot := SphereMesh.new()
	dot.radius = 0.3
	dot.height = 0.6
	dot.radial_segments = 12
	dot.rings = 6
	_meshes["flash"] = dot
	_meshes["disc"] = dot
	var bolt := BoxMesh.new()
	bolt.size = Vector3(0.14, 0.9, 0.14)
	_meshes["bolt"] = bolt
	_meshes["none"] = dot
	_meshes["arc"] = _arc_mesh()


static func _arc_mesh() -> ArrayMesh:
	const WIDTH := 0.08
	var points := [Vector3.ZERO, Vector3(0.12, 0.05, -0.33), Vector3(-0.1, -0.04, -0.66), Vector3(0.0, 0.0, -1.0)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for across in [Vector3.RIGHT * WIDTH * 0.5, Vector3.UP * WIDTH * 0.5]:
		for i in 3:
			var a: Vector3 = points[i]
			var b: Vector3 = points[i + 1]
			var v0 := float(i) / 3.0
			var v1 := float(i + 1) / 3.0
			var verts := [a - across, b - across, b + across, a - across, b + across, a + across]
			var uvs := [Vector2(0.0, v0), Vector2(0.0, v1), Vector2(1.0, v1), Vector2(0.0, v0), Vector2(1.0, v1), Vector2(1.0, v0)]
			for k in 6:
				st.set_uv(uvs[k])
				st.add_vertex(verts[k])
	return st.commit()


static func _build_chevron_mesh() -> ArrayMesh:
	# Hollow tapered chevron wings so launch/direction cues read cleanly without
	# planting a solid flat triangle slab across the ball or gate.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const THICK := 0.036
	var tip := Vector3(0.0, 0.38, 0.0)
	var notch := Vector3(0.0, 0.11, 0.0)
	for side in [-1.0, 1.0]:
		var outer_tail := Vector3(side * 0.34, -0.26, 0.0)
		var inner_tail := Vector3(side * 0.19, -0.26, 0.0)
		var v_quad := [tip, outer_tail, inner_tail, tip, inner_tail, notch]
		var u_quad := [Vector2(0.5, 1.0), Vector2(0.0, 0.0), Vector2(0.35, 0.0), Vector2(0.5, 1.0), Vector2(0.35, 0.0), Vector2(0.5, 0.65)]
		for face in [-1.0, 1.0]:
			var off := Vector3(0.0, 0.0, face * THICK * 0.5)
			for idx in 6:
				var k := idx if face > 0.0 else (5 - idx)
				st.set_uv(u_quad[k])
				st.add_vertex(v_quad[k] + off)
		for edge in [[tip, outer_tail], [outer_tail, inner_tail], [inner_tail, notch]]:
			var a: Vector3 = edge[0]
			var b: Vector3 = edge[1]
			var zf := Vector3(0.0, 0.0, THICK * 0.5)
			var zb := Vector3(0.0, 0.0, -THICK * 0.5)
			for p in [a + zf, b + zf, b + zb, a + zf, b + zb, a + zb]:
				st.set_uv(Vector2(0.05, 0.5))
				st.add_vertex(p)
	st.generate_normals()
	return st.commit()


static func _star_mesh(spokes: int, thickness: float, length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in spokes:
		var angle := PI * i / spokes
		var along := Vector3(cos(angle), sin(angle), 0.0) * length
		var across := Vector3(-sin(angle), cos(angle), 0.0) * (thickness * 1.35)
		var a := -along - across
		var b := along - across
		var c := along + across
		var d := -along + across
		var verts := [a, b, c, a, c, d]
		var uvs := [Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0)]
		for k in 6:
			st.set_uv(uvs[k])
			st.add_vertex(verts[k])
	return st.commit()


func _sync_vfx_bucket() -> void:
	var id := int(Engine.get_process_frames()) * 1000003 + int(floor(_clock * 60.0))
	if id != _vfx_bucket_id:
		_vfx_bucket_id = id
		_bucket_governed_glyphs = 0
		_bucket_mook_glyphs = 0
		_bucket_bursts = 0
		_bucket_fx = 0


func glyph(kind: String, at: Vector3, size_from: float, size_to: float, life: float, facing := Vector3.ZERO, shape := "",
		color_override := Color(0, 0, 0, 0), priority_class := "") -> Dictionary:
	if root == null or not root.is_inside_tree():
		return {}
	var resolved_class := priority_class if priority_class != "" else Density.class_of_kind(kind)
	var is_governed := resolved_class in Density.GOVERNED_CLASSES
	var root_node = ctx.get("root") if ctx != null else null
	var horde_on := root_node != null and is_instance_valid(root_node) and bool(root_node.get_meta("horde_active", false))
	var threat := in_threat_window()
	if is_governed and (threat or horde_on):
		if horde_on:
			if kind in MOOK_GLYPH_KINDS:
				if _clock - _struck_glyph_at < HORDE_GLYPH_GAP:
					return {}
			elif _clock - _shot_glyph_at < 0.025:
				return {}
		_sync_vfx_bucket()
		if kind in MOOK_GLYPH_KINDS:
			var mook_cap := HORDE_MOOK_THREAT_CAP if threat else HORDE_MOOK_GLYPH_CAP
			if _bucket_mook_glyphs >= mook_cap:
				return {}
		var gov_cap := HORDE_GOVERNED_GLYPH_THREAT_CAP if threat else HORDE_GOVERNED_GLYPH_CAP
		if _bucket_governed_glyphs >= gov_cap:
			return {}
		if horde_on:
			if kind in MOOK_GLYPH_KINDS:
				_struck_glyph_at = _clock
			else:
				_shot_glyph_at = _clock
	var governed := Density.live().apply(resolved_class, 0.9, 1.0, life)
	if threat and is_governed:
		governed = Vector3(governed.x * 0.65, governed.y * 0.78, governed.z * 0.75)
	size_from *= governed.y
	size_to *= governed.y
	var silhouette: String = shape if shape != "" else Rows.shape(kind)
	var slot: Dictionary = _glyphs[0]
	for g in _glyphs:
		if g["t"] >= 1.0:
			slot = g
			break
		if g["t"] > slot["t"]:
			slot = g
	if is_governed and (threat or horde_on) and float(slot["t"]) < 0.15:
		return {}
	if is_governed and (threat or horde_on):
		_bucket_governed_glyphs += 1
		if kind in MOOK_GLYPH_KINDS:
			_bucket_mook_glyphs += 1
	var own := OwnFx.glyph(kind, at, size_from, size_to, life)
	if not own.is_empty():
		size_from = own.from
		size_to = own.to
	var node: MeshInstance3D = slot["node"]
	var refill := kind == "field_tool" and silhouette == Rows.shape("jumped")
	slot["bank"] = player.state.air_actions if refill else 0
	var mark := refill or kind == "cause_fired" or (kind == "cause_armed" and facing == Vector3.ZERO)
	node.mesh = _mark if mark else _meshes.get(silhouette, _meshes["flash"])
	node.global_position = at
	slot["basis"] = _facing_basis("" if mark else silhouette, facing)
	if kind in ["landed", "slammed"] and shape == "ring":
		slot["basis"] = slot["basis"].scaled_local(Vector3(1.0, 0.14, 1.0))
	elif silhouette in ["ring", "wave"]:
		slot["basis"] = slot["basis"].scaled_local(Vector3(1.0, 0.18, 1.0))
	var color: Color = color_override if color_override.a > 0.0 else Rows.color(kind)
	slot["color"] = color
	slot["t"] = 0.0
	slot["life"] = maxf(0.05, governed.z)
	slot["from"] = size_from
	slot["to"] = size_to
	slot["rank"] = own.get("rank", 0)
	slot["spin"] = 3.0 if not mark and silhouette in ["star", "burst", "diamond", "square", "core"] else 0.0
	var pop: bool = not mark and (silhouette in POP_SHAPES or not _meshes.has(silhouette))
	slot["alpha"] = FlashGuard.alpha(governed.x) if pop else FlashGuard.info(governed.x)
	var ink_mode := 2 if mark else (0 if silhouette in INK_SHAPES else 1)
	if not own.is_empty():
		slot["alpha"] *= own.alpha
		slot["life"] = minf(slot["life"], OwnFx.MOMENT_S)
	slot["ink_mode"] = ink_mode
	slot["pop"] = pop
	var fx_mode := "std"
	if not mark and silhouette in ["ring", "wave"] and _ring_mat != null:
		fx_mode = "ring"
	elif not mark and silhouette in ["flash", "disc", "none"] and _flash_mat != null:
		fx_mode = "flash"
	elif not mark and silhouette in ["arrow", "chevron"] and _chevron_mat != null:
		fx_mode = "chevron"
	slot["fx_mode"] = fx_mode
	if fx_mode == "ring":
		node.material_override = _ring_mat
		node.set_instance_shader_parameter(&"tint", Color(color.r, color.g, color.b, 1.0))
		node.set_instance_shader_parameter(&"progress", 0.0)
	elif fx_mode == "flash":
		node.material_override = _flash_mat
		node.set_instance_shader_parameter(&"tint", Color(color.r, color.g, color.b, 1.0))
		node.set_instance_shader_parameter(&"progress", 0.0)
	elif fx_mode == "chevron":
		node.material_override = _chevron_mat
		node.set_instance_shader_parameter(&"tint", Color(color.r, color.g, color.b, 1.0))
		node.set_instance_shader_parameter(&"progress", 0.0)
	else:
		var mat = slot["mat"]
		node.material_override = mat
		if mat is ShaderMaterial:
			mat.set_shader_parameter("tint", Color(color.r, color.g, color.b, 1.0))
			mat.set_shader_parameter("mode", ink_mode)
			if mark:
				mat.set_shader_parameter("erosion_mask", IconShapes.shape(silhouette))
				mat.set_shader_parameter("erosion_channel", 3)
			mat.set_shader_parameter("erosion_cutoff", 0.38 if mark else 0.0)
	node.visible = true
	spawned[kind] = spawned.get(kind, 0) + 1
	_draw_glyph(slot)
	return slot


func end_glyph(slot: Dictionary, at: Vector3) -> void:
	if slot.is_empty() or slot["t"] >= 1.0 or not slot["node"].global_position.is_equal_approx(at):
		return
	slot["t"] = 1.0
	slot["node"].visible = false


func _facing_basis(silhouette: String, facing: Vector3) -> Basis:
	if facing.length_squared() < 0.0001:
		if silhouette in ["ring", "wave"]:
			return Basis.IDENTITY
		if camera != null and camera.cam != null:
			return camera.cam.global_basis
		return Basis.IDENTITY
	var dir := facing.normalized()
	if silhouette in ["ring", "wave"]:
		var right := Vector3.RIGHT if absf(dir.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		right = (right - dir * right.dot(dir)).normalized()
		return Basis(right, dir, right.cross(dir))
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	return Basis.looking_at(dir, up)


func _draw_glyph(slot: Dictionary) -> void:
	var t: float = slot["t"]
	var node: MeshInstance3D = slot["node"]
	var grow := ease(t, 0.35)
	var size: float = lerpf(slot["from"], slot["to"], grow)
	var base: Basis = slot.get("basis", Basis.IDENTITY)
	if slot["bank"] > 0:
		# Keep the spare jump under the moving cage until spent.
		if player.state.grounded or player.state.air_actions < slot["bank"]:
			slot["t"] = 1.0
			node.visible = false
			return
		base = _facing_basis("", Vector3.ZERO)
		node.global_position = player.shown_position() - base.y * 1.42
	if slot.get("spin", 0.0) > 0.0:
		base = base * Basis(Vector3.BACK, slot["spin"] * t)
	node.basis = base.scaled(Vector3.ONE * size)
	var color: Color = slot["color"]
	var alpha: float = (1.0 - t) * float(slot.get("alpha", 0.9))
	var fx_mode := String(slot.get("fx_mode", "std"))
	var hot: float = FlashGuard.whiten(0.88) * maxf(0.0, 1.0 - t / 0.65) if slot.get("pop", false) else 0.0
	if fx_mode == "ring" or fx_mode == "flash" or fx_mode == "chevron":
		node.set_instance_shader_parameter(&"alpha", alpha)
		node.set_instance_shader_parameter(&"heat", hot)
		node.set_instance_shader_parameter(&"progress", t)
		return
	var mat = slot["mat"]
	if mat is ShaderMaterial:
		if slot.ink_mode == 3:
			# Show the hot weld even when three physics steps share one film frame.
			var cool := smoothstep(slot.cool_from, 1.0, t)
			hot = FlashGuard.whiten(1.0 - cool)
			alpha = float(slot.alpha) * (1.0 - cool)
		mat.set_shader_parameter("alpha", alpha)
		mat.set_shader_parameter("heat", hot)
	elif mat is StandardMaterial3D:
		mat.albedo_color = Color(color.r, color.g, color.b, alpha)


func _on_landed(impact: float) -> void:
	if impact < 7.0 or _motion.slam > 0.0:
		return
	# Cut off a plunge at the footprint. A glancing rebound keeps its runout.
	if impact >= 10.0:
		_reset_trail()
	_motion.sample_floor(player.shown_position(), player.state)
	var normal := _motion.normal
	var behind: Vector3 = player.state.velocity.slide(normal).limit_length(16.0) * 0.018
	var at := _motion.point + normal * 0.065 - behind
	var radius := lerpf(2.46, 2.82, smoothstep(7.0, 23.0, impact)) + _motion.weight * 0.16
	var tone: Color = RollResponse.SPRAY[_motion.kind]
	glyph("landed", at, 0.95, radius, 0.27, normal, "ring", tone.lerp(Palette.LEDGER_CREAM, 0.68))


func _on_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	if strength < 0.05:
		return
	_reset_trail()
	var radius: float = player.slam_radius() if player.has_method("slam_radius") else Augments.SLAM_RADIUS
	if player.state.grounded:
		# The rigid-body event carries the centre. Keep the full shock radius
		# tangent to the floor and send the surface outwards under the shell.
		_motion.sample_floor(at, player.state)
		var tone: Color = RollResponse.SPRAY[_motion.kind]
		var foot := _motion.point + _motion.normal * 0.055
		glyph("slammed", foot, 1.05, radius, 0.32, _motion.normal, "ring", tone.lerp(Palette.LEDGER_CREAM, 0.32))
		if _roll != null and not (camera != null and camera.get("reduced_motion") == true):
			_roll.press(_motion, strength)
		return
	# A mid-air harpoon smash has no ground plane.
	glyph("slammed", at + Vector3.UP * 0.15, 1.0, radius, 0.35, player.state.contact_normal)
	play_fx("slammed", at + Vector3.UP * 0.15)
	if strength >= 0.65:
		impact_shockwave(at + Vector3.UP * 0.2, 16.0 + strength * 18.0, player.state.contact_normal, Palette.AMBER, "slam_shockwave")


func _on_mounted(at: Vector3, _banked: float) -> void:
	var normal: Vector3 = player.kit.mount_normal
	var face: Vector3 = player.kit.mount_face if player.kit.mount_face != Vector3.ZERO else at
	glyph("mounted", face + normal * 0.1, 0.8, Augments.MOUNT_REPEL_RADIUS, 0.3, normal, "ring")


func _on_dismounted(velocity: Vector3) -> void:
	if velocity.length() > 1.0:
		glyph("dismounted", player.shown_position(), 0.8, 1.6, 0.22, velocity)


func _on_shot(_weapon: String, from: Vector3, to: Vector3) -> void:
	var root_node = ctx.get("root") if ctx != null else null
	if root_node != null and is_instance_valid(root_node) and bool(root_node.get_meta("horde_active", false)):
		if _clock - _shot_glyph_at < 0.045:
			return
		_shot_glyph_at = _clock
	var dir := to - from
	glyph("shot_fired", from + dir.normalized() * 0.4, 0.5, 0.9, 0.06, dir, "", player.class_color())
	glyph("shot_fired", to, 0.5, 1.1, 0.09, Vector3.ZERO, "flash", player.class_color())


func _hot(kind: String) -> Color:
	if heat <= 0.0:
		return Color(0, 0, 0, 0)
	var c: Color = Rows.color(kind).lerp(HEAT_GLYPH, heat)
	var k := 1.0 + 0.6 * heat
	return Color(c.r * k, c.g * k, c.b * k, c.a)




## The vanes' leap arrived: the plain hit ring round that machine, unless one is still up.
func landing_ring(enemy: Node3D) -> void:
	if hit_ring == null or not is_instance_valid(enemy) or not enemy.is_inside_tree() or (enemy.has_method("is_dead") and enemy.is_dead()) or DullHit.futile(ctx, enemy):
		return
	hit_ring.reduced_motion = camera != null and camera.get("reduced_motion") == true
	hit_ring.show_on(enemy, ImpactLook.CONTACT.hit, Palette.LEDGER_CREAM, _govern_fx("enemy_struck").x)


## Two thin rings round `enemy`: the ball's own blow on the beat, or a pin streak.
func twin_ring(enemy: Node3D, tint := Palette.LEDGER_CREAM) -> void:
	if hit_ring == null or DullHit.futile(ctx, enemy):
		return
	hit_ring.reduced_motion = camera != null and camera.get("reduced_motion") == true
	hit_ring.double(enemy, ImpactLook.CONTACT.heavy, tint, _govern_fx("enemy_struck").x)


func _on_struck(enemy: Node3D, _kind: String, _force: float) -> void:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree() or hit_ring == null or DullHit.futile(ctx, enemy):
		return
	var look := ImpactLook.current(enemy)
	var beat: Dictionary = look.get("beat", ImpactLook.CONTACT.none)
	if look.get("crit", false) and beat.rank == ImpactLook.CONTACT.heavy.rank:
		beat = ImpactLook.CONTACT.wreck
	var tint := _hot("enemy_struck")
	if not look.is_empty() and look.finish.form != ImpactLook.Form.STEEL:
		tint = look.finish.color
	elif tint.a <= 0.0:
		tint = Palette.LEDGER_CREAM
	hit_ring.reduced_motion = camera != null and camera.get("reduced_motion") == true
	if hit_ring.show_on(enemy, beat, tint, _govern_fx("enemy_struck").x, look.get("at", Vector3.INF)):
		spawned["enemy_struck"] = spawned.get("enemy_struck", 0) + 1


func _make_sparkle() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	p.one_shot = true
	p.amount = 10
	p.lifetime = 0.4
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 6.5
	p.gravity = Vector3(0.0, -14.0, 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.1
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = EventKinds.color("scrap_collected")
	mesh.material = mat
	p.mesh = mesh
	root.add_child(p)
	return p


func _on_wreck(kind: String, at: Vector3, value: int) -> void:
	if value <= 0 or (camera != null and camera.get("reduced_motion") == true):
		return
	if at.distance_squared_to(player.shown_position()) > PickupFlight.LAUNCH_REACH * PickupFlight.LAUNCH_REACH:
		return
	var tags = ctx.run.get("kill_tags") if ctx != null and ctx.run != null else null
	var weight: Dictionary = tags.get("wreck", {}) if tags is Dictionary else {}
	if weight.is_empty():
		weight = ImpactLook.death(kind, tags is Dictionary and tags.get("elite", false))
	var split := 0.0 if ctx.root.get_meta("horde_active", false) else EnemyMotion.split_time(kind)
	_pickup_flight.note_wreck(at, _clock, float(weight.fx_scale), split)


func _on_cogs(amount: int, _total: int) -> void:
	if camera != null and camera.get("reduced_motion") == true:
		return
	# Cog receipts have no position. A matching scrap receipt supplies the origin.
	_pickup_flight.credit(player.shown_position(), 0, amount, bool(ctx.root.get_meta("horde_active", false)), _clock)


func _on_scrap(amount: int, at: Vector3, _total: int) -> void:
	var frame := Engine.get_process_frames()
	var root_node = ctx.get("root") if ctx != null else null
	var horde_on := root_node != null and is_instance_valid(root_node) and bool(root_node.get_meta("horde_active", false))
	var fly: bool = not (camera != null and camera.get("reduced_motion") == true) and at.distance_squared_to(player.shown_position()) <= 36.0
	if fly:
		_pickup_flight.credit(at, amount, 0, horde_on, _clock)
	if horde_on and frame - _scrap_sparkle_frame < 6:
		return
	if frame != _scrap_sparkle_frame:
		_scrap_sparkle_frame = frame
		_scrap_sparkle_in_frame = 0
	if _scrap_sparkle_in_frame >= (1 if horde_on else 2):
		return
	_scrap_sparkle_in_frame += 1
	spawned["scrap_collected"] = spawned.get("scrap_collected", 0) + 1
	if fly:
		return
	var p: CPUParticles3D = _sparkles[_sparkle_next]
	_sparkle_next = (_sparkle_next + 1) % _sparkles.size()
	p.global_position = at
	p.amount = clampi(6 + amount * 2, 6, 20)
	_restart_particles(p, "scrap", _sparkle_next)


func _restart_particles(p: CPUParticles3D, kind: String, slot: int) -> void:
	# restart() otherwise draws a fresh random seed for each burst, even in movie mode.
	if SimClock.ticks:
		p.seed = hash([ctx.run.run_seed, kind, slot, Engine.get_physics_frames()])
	p.restart(SimClock.ticks)
	p.emitting = true


static func _trail_material(priority := TRAIL_PRIORITY) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = priority
	return mat


func _build_trail() -> void:
	var tuning = ctx.get("tuning")
	if tuning != null and BallLooks.PLATED.has(tuning.option(Tuning.BALL_LOOK_KEY)):
		_glass = RollGlass.new()
		player.roll_node().get_parent().add_child(_glass)
	var juice: Node3D = player.juice_node()
	_trail = MeshInstance3D.new()
	_trail.name = "Trail"
	_trail.mesh = ImmediateMesh.new()
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	juice.add_child(_trail)
	_lines = MeshInstance3D.new()
	_lines.name = "SpeedLines"
	_lines.mesh = ImmediateMesh.new()
	_lines.top_level = true
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	juice.add_child(_lines)


# A warning within this many ball radii of the ball, on screen, hushes our own effects.
const OWN_NEAR_BALLS := 3.0
const OWN_WARNING_MARGIN := 8.0
const WARNING_SCAN_S := 0.06

var _warning_wait := 0.0
var _warnings: Array[Rect2] = []
var _horde_step_accum := 0.0
var _vfx_last_pframe := 0


func _process(delta: float) -> void:
	if player == null:
		return
	if _pickup_flight != null and _pickup_flight.visible:
		if camera != null and camera.get("reduced_motion") == true:
			_pickup_flight.clear()
		else:
			var view: Basis = camera.cam.global_basis if camera != null and camera.cam != null else Basis.IDENTITY
			_pickup_flight.step(delta, player.shown_position(), view, _govern_fx("scrap_collected"))
	_step_bands(delta)
	_step_weight(delta)
	_clock += delta
	var shown: Vector3 = player.shown_position()
	_motion.step(delta, shown, player.state)
	if _roll != null and _roll.step(delta, shown, player.state, _motion):
		spawned["fx_roll_dust"] = spawned.get("fx_roll_dust", 0) + 1
	if _track != null:
		_track.step(delta, _motion)
	if _glass != null:
		_glass.show_speed(_motion.speed(player.state), camera != null and camera.get("reduced_motion") == true, _motion, player.get("class_def"))
	_launch_boost = maxf(0.0, _launch_boost - delta)
	_step_own(delta, shown)
	if not is_instance_valid(_root_cached):
		_root_cached = ctx.get("root") if ctx != null else null
	var root_node = _root_cached
	var horde_on := root_node != null and bool(root_node.get_meta("horde_active", false))
	var step_delta := delta
	if horde_on:
		_horde_step_accum += delta
		var pframe := Engine.get_physics_frames()
		var ran_phys := pframe != _vfx_last_pframe
		_vfx_last_pframe = pframe
		if _horde_step_accum < (0.048 if ran_phys else 0.032):
			return
		step_delta = _horde_step_accum
		_horde_step_accum = 0.0
	else:
		_horde_step_accum = 0.0
	for g in _glyphs:
		if g["t"] >= 1.0:
			continue
		g["t"] = minf(1.0, g["t"] + step_delta / g["life"])
		# A stronger moment has taken the slot: the weaker one is done.
		if g.get("rank", 0) > 0 and g["rank"] < OwnFx.moment_rank():
			g["t"] = 1.0
		if g["t"] >= 1.0:
			g["node"].visible = false
		else:
			_draw_glyph(g)
	_ring_accum += step_delta
	if _ring_accum >= (0.048 if horde_on else 0.032):
		_ring_accum = 0.0
		for entry in _rings.values():
			var node: Node3D = entry["node"]
			if is_instance_valid(node):
				var age := _clock - float(entry["born"])
				var angle := 0.0 if MotionPrefs.reduced_motion else age * float(entry["speed"])
				node.basis = Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, entry["tilt"])
				var again := _clock < float(entry.get("shown_until", 0.0))
				node.visible = again or age < RING_READ + RING_SETTLE
				var mat := (node as MeshInstance3D).material_override as ShaderMaterial
				mat.set_shader_parameter("travel", angle * 0.34)
				mat.set_shader_parameter("opacity", OwnFx.alpha(FlashGuard.info(RING_ALPHA if again else ring_alpha(age))))
	_draw_pips(step_delta)
	_govern(step_delta)
	_emit_pops()
	_trail_accum += step_delta
	var trail_interval := 0.064 if horde_on else 0.016
	if trails and _trail_accum >= trail_interval:
		var step_dt := _trail_accum
		_trail_accum = 0.0
		var tier: int = player.speed_tier()
		if _launch_boost > 0.0 or _motion.diving:
			tier = SpeedTier.BLAZING
		elif _motion.vault > 0.0:
			tier = maxi(tier, SpeedTier.FAST)
		_draw_trail(tier, step_dt, shown, horde_on)


# The owner of the player's noise hears which patch of screen the ball needs and which
# danger marks are up.
func _step_own(delta: float, ball: Vector3) -> void:
	var cam: Camera3D = camera.cam if camera != null else null
	var near := Rect2()
	if cam != null and cam.is_inside_tree() and not cam.is_position_behind(ball):
		var at := cam.unproject_position(ball)
		var reach := at.distance_to(cam.unproject_position(ball + cam.global_basis.y * Tuning.RADIUS)) * OWN_NEAR_BALLS
		near = Rect2(at, Vector2.ZERO).grow(reach)
	_warning_wait -= delta
	if _warning_wait <= 0.0:
		_warning_wait = WARNING_SCAN_S
		_warnings = PlayerFx.warning_rects(get_tree(), cam, OWN_WARNING_MARGIN) if near.has_area() else ([] as Array[Rect2])
	OwnFx.step(delta, near, _warnings)


static func trail_near(point_m: float, ball_m: float) -> float:
	return smoothstep(ball_m * TRAIL_NEAR.x, ball_m * TRAIL_NEAR.y, point_m)


func _reset_trail() -> void:
	_route.clear()
	_streaks.clear()
	_trail_accum = 0.0
	if _trail != null:
		_wipe_trail()


func _wipe_trail() -> void:
	if _trail.mesh.get_surface_count() > 0:
		_trail.mesh.clear_surfaces()
	if _lines.mesh.get_surface_count() > 0:
		_lines.mesh.clear_surfaces()


func _draw_trail(tier: int, delta: float, at: Vector3, horde_on: bool) -> void:
	var mesh: ImmediateMesh = _trail.mesh
	_wipe_trail()
	if camera == null or camera.cam == null:
		return
	var eye: Vector3 = camera.cam.global_position
	var reduced: bool = camera.get("reduced_motion") == true
	var tier_color: Color = SpeedTier.COLORS[tier]
	var ball_dist := eye.distance_to(at)
	var flare := 0.0 if reduced else maxf(_motion.boost, _motion.vault)
	# Gravity takes back the launch pad's lift while the ball still races
	# through the guide rings at the same horizontal speed.
	var speed: float = player.state.planar_speed() if _launch_boost > 0.0 else player.state.speed()
	var wind := 0.0 if reduced or _motion.contact else _motion.wind
	var pts := _route.sample(delta, at, speed, tier, ball_dist, flare, wind)
	if pts.is_empty():
		_streaks.clear()
		return
	# The paired ribbons and the glints share precisely the same projected path.
	var drift := Vector3.ZERO if reduced else _motion.gust * 0.042
	for i in pts.size():
		pts[i] += TRAIL_LIFT + drift * (float(i) / float(pts.size() - 1))
	var sides := _route.flanks(pts, camera.cam.global_transform, at)
	var width: float = TRAIL_WIDTH[tier] * _route.width()
	if reduced:
		_streaks.clear()
		_emit_ribbon(mesh, pts, eye, sides, ball_dist, width * 0.45, tier_color, 0.30, 0.0, 0.0, false, _trail_fill)
		return
	width *= 1.0 + flare * 0.32 + _motion.weight * 0.13
	_draw_lines(tier, delta, pts, eye, sides, ball_dist)
	var class_col: Color = player.class_color() if player != null and player.has_method("class_color") else Palette.AMBER
	var cyan_col := _motion.enamel().lerp(class_col, 0.18)
	var warm_col := Palette.AMBER.lerp(Palette.LEDGER_CREAM, 0.40)
	if _motion.diving:
		warm_col = Palette.AMBER
		cyan_col = Palette.LEDGER_CREAM
	else:
		cyan_col = cyan_col.lerp(Palette.LEDGER_CREAM, FlashGuard.info(flare * 0.62))
		warm_col = warm_col.lerp(RollResponse.SPRAY[_motion.kind], _motion.drift * 0.60)
	var ink_border := 0.026
	var sub_w := width * 0.86
	# Frame the rolling ball with bold parallel ribbons on straights; tuck flanks tightly
	# when turning/banking across screen so neither ribbon spears upward into canyon walls.
	var cam_right: Vector3 = camera.cam.global_basis.x
	var side_dir: Vector3 = sides[0].normalized() if not sides.is_empty() and sides[0].length_squared() > 0.0001 else cam_right
	var horiz_align: float = absf(side_dir.dot(cam_right))
	var flank_damp := lerpf(0.28, 1.0, smoothstep(0.35, 0.85, horiz_align))
	var bank_tuck := 1.0 - smoothstep(0.84, 0.96, _motion.normal.y) if _motion.contact else 0.0
	var spread := (1.02 + 0.08 * _motion.weight + 0.08 * _motion.drift + 0.07 * _motion.vault) * flank_damp * lerpf(1.0, 0.45, bank_tuck)
	var off_cyan := spread
	var off_gold := -spread
	var rib_alpha := lerpf(1.0, 0.58, bank_tuck)
	width *= 1.18
	_emit_ribbon(mesh, pts, eye, sides, ball_dist, width + ink_border, Palette.CHARCOAL, FlashGuard.alpha(0.84 * rib_alpha), -0.014, off_cyan, true, _trail_ink)
	if not horde_on:
		_emit_ribbon(mesh, pts, eye, sides, ball_dist, sub_w + ink_border * 0.94, Palette.CHARCOAL, FlashGuard.alpha(0.82 * rib_alpha), -0.014, off_gold, true, _trail_ink)
	_emit_ribbon(mesh, pts, eye, sides, ball_dist, width, cyan_col, FlashGuard.alpha(0.98 * rib_alpha), 0.012, off_cyan, true, _trail_fill)
	if not horde_on:
		_emit_ribbon(mesh, pts, eye, sides, ball_dist, width * 0.36, Palette.LEDGER_CREAM, FlashGuard.alpha(0.96 * rib_alpha), 0.022, off_cyan, true, _trail_shine)
	_emit_ribbon(mesh, pts, eye, sides, ball_dist, sub_w, warm_col, FlashGuard.alpha(0.98 * rib_alpha), 0.012, off_gold, true, _trail_fill)


func _emit_ribbon(mesh: ImmediateMesh, pts: Array[Vector3], eye: Vector3, sides: Array[Vector3], ball_dist: float, width: float, color: Color, peak_alpha: float, bias_toward_eye: float, perp_offset: float, crisp: bool, material: StandardMaterial3D) -> void:
	var count := pts.size()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	for i in count - 1:
		var u0 := 1.0 - float(i) / float(maxi(count - 1, 1))
		var u1 := 1.0 - float(i + 1) / float(maxi(count - 1, 1))
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var d0 := (eye - p0).length()
		var d1 := (eye - p1).length()
		var e0 := (eye - p0) / maxf(d0, 0.001)
		var e1 := (eye - p1) / maxf(d1, 0.001)
		var n0 := trail_near(d0, ball_dist)
		var n1 := trail_near(d1, ball_dist)
		var nose0 := smoothstep(0.0, 0.16, 1.0 - u0) if crisp else 1.0
		var nose1 := smoothstep(0.0, 0.16, 1.0 - u1) if crisp else 1.0
		# Bold unbroken parallel slipstream ribbon extending cleanly into the wake.
		var tw0 := nose0 * pow(u0, 0.92) * (1.85 - 0.85 * u0) * (0.20 + 0.80 * n0)
		var tw1 := nose1 * pow(u1, 0.92) * (1.85 - 0.85 * u1) * (0.20 + 0.80 * n1)
		var h0 := sides[i] * (width * tw0)
		var h1 := sides[i + 1] * (width * tw1)
		var b0 := p0 + sides[i] * perp_offset + e0 * bias_toward_eye
		var b1 := p1 + sides[i + 1] * perp_offset + e1 * bias_toward_eye
		var f0 := peak_alpha * n0 * (smoothstep(0.0, 0.50, u0) if crisp else u0 * sqrt(u0))
		var f1 := peak_alpha * n1 * (smoothstep(0.0, 0.50, u1) if crisp else u1 * sqrt(u1))
		var c0 := Color(color.r, color.g, color.b, f0)
		var c1 := Color(color.r, color.g, color.b, f1)
		mesh.surface_set_color(c0)
		mesh.surface_add_vertex(b0 + h0)
		mesh.surface_set_color(c0)
		mesh.surface_add_vertex(b0 - h0)
		mesh.surface_set_color(c1)
		mesh.surface_add_vertex(b1 + h1)
		mesh.surface_set_color(c1)
		mesh.surface_add_vertex(b1 + h1)
		mesh.surface_set_color(c0)
		mesh.surface_add_vertex(b0 - h0)
		mesh.surface_set_color(c1)
		mesh.surface_add_vertex(b1 - h1)
	mesh.surface_end()


func _draw_lines(tier: int, delta: float, wake_pts: Array[Vector3], eye: Vector3, sides: Array[Vector3], ball_dist: float) -> void:
	var mesh: ImmediateMesh = _lines.mesh
	var wanted: int = LINES_PER_TIER[tier]
	var speed: float = player.state.velocity.length()
	var steep_bank: bool = _motion.contact and _motion.normal.y < 0.96
	var aligned := true
	if camera != null and camera.cam != null and not sides.is_empty() and sides[0].length_squared() > 0.0001:
		aligned = absf(sides[0].normalized().dot(camera.cam.global_basis.x)) >= 0.78
	var launching := _launch_boost > 0.0
	if not launching and (wanted == 0 or speed < 18.0 or _motion.drift > 0.18 or steep_bank or not _motion.contact or not aligned):
		_streaks.clear()
		return
	if wanted == 0:
		_streaks.clear()
		return
	while _streaks.size() < wanted:
		var slot_idx := _streaks.size()
		var upper := slot_idx % 2 == 0
		var perp_dist := _rng.randf_range(0.98, 1.16) * (1.0 if upper else -1.0)
		_streaks.append({"u": float(slot_idx) / float(maxi(wanted, 1)) * 0.52 + 0.08, "perp": perp_dist,
			"span": _rng.randf_range(0.11, 0.17), "width": _rng.randf_range(0.020, 0.032), "accent": upper})
	while _streaks.size() > wanted:
		_streaks.pop_back()
	var tier_color: Color = SpeedTier.COLORS[tier]
	var class_col: Color = player.class_color() if player != null and player.has_method("class_color") else Palette.AMBER
	var cyan_col := Palette.ARC.lerp(class_col, 0.22)
	var cream_col := Palette.LEDGER_CREAM.lerp(tier_color, 0.30)
	var fill_alpha := FlashGuard.alpha(0.95)
	var max_idx := wake_pts.size() - 1
	var shards: Array = []
	var surge_k := smoothstep(14.0, 30.0, speed)
	for streak in _streaks:
		streak["u"] = float(streak["u"]) + delta * (1.2 + speed * 0.026)
		if float(streak["u"]) > 0.62:
			streak["u"] = _rng.randf_range(0.02, 0.12)
		var u0 := clampf(float(streak["u"]), 0.02, 0.60)
		var u1 := clampf(u0 + float(streak["span"]) * (0.82 + 0.48 * surge_k), u0 + 0.08, 0.94)
		var p_head := _wake_point(wake_pts, u0, max_idx)
		var p_tail := _wake_point(wake_pts, u1, max_idx)
		var seg := p_head - p_tail
		var seg_len := seg.length()
		if seg_len < 0.25:
			continue
		var seg_dir := seg / seg_len
		if not launching and absf(seg_dir.y) > 0.16:
			continue
		var p_mid := p_head.lerp(p_tail, 0.26)
		var to_eye := eye - p_mid
		var eye_dist := to_eye.length()
		var near_k := trail_near(eye_dist, ball_dist)
		if near_k <= 0.15:
			continue
		var eye_dir := to_eye / maxf(eye_dist, 0.001)
		var u_mid := lerpf(u0, u1, 0.26)
		var pd := float(streak["perp"])
		var perp := _wake_point(sides, u_mid, max_idx)
		var h_pt := p_head + _wake_point(sides, u0, max_idx) * pd
		var m_pt := p_mid + perp * pd
		var t_pt := p_tail + _wake_point(sides, u1, max_idx) * pd
		var aligned_seg := h_pt - t_pt
		var aligned_dir := aligned_seg.normalized() if aligned_seg.length_squared() > 0.001 else seg_dir
		shards.append({"head": h_pt, "mid": m_pt, "tail": t_pt, "dir": aligned_dir,
			"side": perp, "eye_dir": eye_dir, "w": float(streak["width"]),
			"near_a": smoothstep(0.0, 0.26, near_k), "col": cyan_col if bool(streak["accent"]) else cream_col})
	if shards.is_empty():
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _trail_ink)
	for s in shards:
		var eye_dir: Vector3 = s["eye_dir"]
		var side_dir: Vector3 = s["side"]
		var sdir: Vector3 = s["dir"]
		var ink_w := (float(s["w"]) + 0.015) * side_dir
		var bias := -eye_dir * 0.015
		var h: Vector3 = (s["head"] as Vector3) + sdir * 0.04 + bias
		var m: Vector3 = (s["mid"] as Vector3) + bias
		var tl: Vector3 = (s["tail"] as Vector3) - sdir * 0.05 + bias
		var ic := Color(Palette.CHARCOAL.r, Palette.CHARCOAL.g, Palette.CHARCOAL.b, FlashGuard.alpha(0.78) * float(s["near_a"]))
		mesh.surface_set_color(ic)
		mesh.surface_add_vertex(h)
		mesh.surface_set_color(ic)
		mesh.surface_add_vertex(m + ink_w)
		mesh.surface_set_color(ic)
		mesh.surface_add_vertex(m - ink_w)
		mesh.surface_set_color(ic)
		mesh.surface_add_vertex(m + ink_w)
		mesh.surface_set_color(ic)
		mesh.surface_add_vertex(tl)
		mesh.surface_set_color(ic)
		mesh.surface_add_vertex(m - ink_w)
	mesh.surface_end()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _trail_fill)
	for s in shards:
		var eye_dir: Vector3 = s["eye_dir"]
		var side_dir: Vector3 = s["side"]
		var fill_w := float(s["w"]) * side_dir
		var bias := eye_dir * 0.01
		var h: Vector3 = (s["head"] as Vector3) + bias
		var m: Vector3 = (s["mid"] as Vector3) + bias
		var tl: Vector3 = (s["tail"] as Vector3) + bias
		var col: Color = s["col"]
		var fa := fill_alpha * float(s["near_a"])
		var fc := Color(col.r, col.g, col.b, fa)
		var tc := Color(col.r, col.g, col.b, fa * 0.85)
		mesh.surface_set_color(fc)
		mesh.surface_add_vertex(h)
		mesh.surface_set_color(fc)
		mesh.surface_add_vertex(m + fill_w)
		mesh.surface_set_color(fc)
		mesh.surface_add_vertex(m - fill_w)
		mesh.surface_set_color(fc)
		mesh.surface_add_vertex(m + fill_w)
		mesh.surface_set_color(tc)
		mesh.surface_add_vertex(tl)
		mesh.surface_set_color(fc)
		mesh.surface_add_vertex(m - fill_w)
	mesh.surface_end()


static func _wake_point(pts: Array[Vector3], u: float, max_idx: int) -> Vector3:
	var f := clampf(u, 0.0, 1.0) * float(max_idx)
	var i0 := int(floorf(f))
	var i1 := mini(i0 + 1, max_idx)
	return pts[i0].lerp(pts[i1], f - float(i0))


func _build_bursts() -> void:
	for kind in BURSTS:
		var spec: Dictionary = BURSTS[kind]
		var look: String = BURST_LOOKS[kind]
		var mesh := FxLibrary.look_mesh(look, spec["size"])
		if mesh is PrimitiveMesh:
			mesh.material = FxLibrary.look_material(look)
		else:
			mesh.surface_set_material(0, FxLibrary.look_material(look))
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 1.0))
		curve.add_point(Vector2(1.0, 0.0 if not spec.get("soft", false) else 0.3))
		var pool: Array = []
		for i in int(spec["pool"]):
			var p := CPUParticles3D.new()
			p.emitting = false
			p.one_shot = true
			p.amount = int(spec["max"])
			p.lifetime = spec["life"]
			p.explosiveness = 1.0
			p.direction = Vector3.UP
			p.spread = spec["spread"]
			p.initial_velocity_min = spec["speed"][0]
			p.initial_velocity_max = spec["speed"][1]
			p.gravity = Vector3(0.0, spec["gravity"], 0.0)
			p.scale_amount_min = 0.6
			p.scale_amount_max = 1.2
			p.scale_amount_curve = curve
			p.particle_flag_align_y = spec.get("align", false)
			if look == "puff":
				p.damping_min = 2.0
				p.damping_max = 4.0
			if look != "chunk":
				p.angle_min = 0.0
				p.angle_max = 360.0
			else:
				p.angular_velocity_min = -540.0
				p.angular_velocity_max = 540.0
			p.set_meta("fx_look", look)
			if look == "puff" or look == "bead":
				p.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
			p.mesh = mesh
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			p.visible = false
			p.finished.connect(func():
				if is_instance_valid(p) and not p.emitting:
					p.visible = false)
			p.name = "Burst_%s_%d" % [kind, i]
			root.add_child(p)
			pool.append(p)
		_bursts[kind] = pool
		_burst_next[kind] = 0


func burst(kind: String, at: Vector3, color: Color, count: int) -> void:
	_burst(kind, at, color, count, null)


## A burst thrown one way, for a hit that comes off, in place of the kind's own upward fan.
func burst_back(kind: String, at: Vector3, way: Vector3, color: Color, count: int) -> void:
	_burst(kind, at, color, count, null, way)


func _burst(kind: String, at: Vector3, color: Color, count: int, surface: Material, way := Vector3.ZERO) -> void:
	if not _bursts.has(kind) or count <= 0 or root == null or not root.is_inside_tree():
		return
	if not is_instance_valid(_root_cached):
		_root_cached = ctx.get("root") if ctx != null else null
	var root_node = _root_cached
	var horde_on := root_node != null and bool(root_node.get_meta("horde_active", false))
	var threat := in_threat_window()
	if threat or horde_on:
		_sync_vfx_bucket()
		var burst_cap := HORDE_BURST_THREAT_CAP if threat else HORDE_BURST_CAP
		if _bucket_bursts >= burst_cap:
			return
		_bucket_bursts += 1
	var pool: Array = _bursts[kind]
	var p: CPUParticles3D = pool[_burst_next[kind]]
	_burst_next[kind] = (_burst_next[kind] + 1) % pool.size()
	p.material_override = surface
	var governed := _govern_fx("burst_" + kind)
	var max_n := int(BURSTS[kind]["max"])
	var amount := clampi(int(round(float(mini(count, max_n)) * governed.y)), 1, max_n)
	if p.amount != amount:
		p.amount = amount
	p.lifetime = maxf(0.12, float(BURSTS[kind]["life"]) * governed.z)
	p.global_position = at
	p.direction = Vector3.UP if way == Vector3.ZERO else way
	p.spread = BURSTS[kind]["spread"] if way == Vector3.ZERO else BACK_SPREAD
	var tint := color
	tint.a *= governed.x
	p.color = tint
	FxLibrary.set_heat(p)
	if not p.visible:
		p.visible = true
	_restart_particles(p, kind, _burst_next[kind])
	spawned["burst_" + kind] = spawned.get("burst_" + kind, 0) + 1


func _build_fx(staged := false) -> void:
	for id in FxLibrary.SPECS:
		if FxLibrary.SPECS[id].get("owner", "vfx") != "vfx":
			continue
		if staged and _fx.size() % 3 == 0:
			await get_tree().process_frame
		var pool: Array = []
		for i in int(FxLibrary.SPECS[id]["pool"]):
			var p := FxLibrary.build(id)
			p.name = "%s_%d" % [p.name, i]
			root.add_child(p)
			pool.append(p)
		_fx[id] = pool
		_fx_next[id] = 0
	_roll = RollContact.new(_fx["roll_dust"][0])
	root.add_child(_roll)
	var terrain = ctx.get("terrain") if ctx != null else null
	if terrain != null and terrain.has_method("material_at"):
		_track = RollTrack.new()
		root.add_child(_track)


func contact_accent(at: Vector3, power: float, finish: Dictionary) -> void:
	if _impact_spray == null or not _impact_spray.is_inside_tree() or (camera != null and camera.get("reduced_motion") == true):
		return
	_impact_spray.fire(at, Vector3.FORWARD, power, finish.color, _govern_fx("enemy_struck"), finish, true)


func impact_spray(at: Vector3, direction: Vector3, power: float, finish := {}) -> void:
	if _impact_spray == null or not _impact_spray.is_inside_tree() or (camera != null and camera.get("reduced_motion") == true):
		return
	_impact_spray.fire(at, direction, power, kill_tint(), _govern_fx("enemy_struck"), finish)
	spawned["impact_spray"] = spawned.get("impact_spray", 0) + 1


func play_fx(kind: String, at: Vector3, tint := Color.TRANSPARENT, variant := "", toward := Vector3.ZERO) -> void:
	if root == null or not root.is_inside_tree():
		return
	if not is_instance_valid(_root_cached):
		_root_cached = ctx.get("root") if ctx != null else null
	var root_node = _root_cached
	var horde_on := root_node != null and bool(root_node.get_meta("horde_active", false))
	var threat := in_threat_window()
	if threat or horde_on:
		_sync_vfx_bucket()
		var fx_cap := HORDE_FX_THREAT_CAP if threat else HORDE_FX_CAP
		if _bucket_fx >= fx_cap:
			return
		_bucket_fx += 1
	var effects := FxLibrary.effects(kind, variant)
	var governed := _govern_fx(kind)
	for id in effects:
		if not _fx.has(id) or FxLibrary.SPECS[id]["attach"] == "ball":
			continue
		var scaled := maxi(1, int(round(float(effects[id]) * governed.y)))
		_fire_fx(id, kind, scaled, at, tint, toward, governed)


func _fire_fx(id: String, kind: String, count: int, at: Vector3, tint := Color.TRANSPARENT, toward := Vector3.ZERO, governed := Vector3.ONE) -> void:
	var pool: Array = _fx[id]
	var p: GPUParticles3D = pool[_fx_next[id]]
	_fx_next[id] = (_fx_next[id] + 1) % pool.size()
	p.lifetime = maxf(0.08, float(FxLibrary.spec(id).get("life", 0.5)) * governed.z)
	var eff_tint := tint if tint.a > 0.0 else FxLibrary.colour(id, kind)
	eff_tint.a *= governed.x
	FxLibrary.fire(p, id, kind, count, at, eff_tint, toward)
	spawned["fx_" + id] = spawned.get("fx_" + id, 0) + 1


func _on_world_fact_fx(kind: String, at: Vector3) -> void:
	if kind in ["call_met", "hook_taken"]:
		contact_accent(at, 1.35, ImpactLook.FINISH["break"])
	if not FxLibrary.effects(kind).is_empty() and kind != "breach_opened":
		play_fx(kind, at)
	if kind in ["wall_crumbled", "piece_shattered"]:
		impact_shockwave(at, 26.0, Vector3.UP, Palette.COPPER, BREAK_RING)


func stop_embers() -> void:
	for id in ["cache_ember", "cache_wisp"]:
		for p: GPUParticles3D in _fx[id]:
			p.emitting = false


func kill_pop(at: Vector3) -> void:
	var governor := Density.live()
	pops.add(_clock, at, governor.coalesce_metres())
	_emit_pops()


func _emit_pops() -> void:
	if pops.pending.is_empty():
		return
	for cluster in pops.ready(_clock, Density.live().coalesce_seconds()):
		kill_look(cluster["at"], cluster["scale"])


func kill_look(at: Vector3, scale: float, pilot := Color.TRANSPARENT) -> void:
	var row := EventKinds.juice("enemy_killed")
	scale *= 1.0 + MIGHT_GLYPH * might
	if root == null or not root.is_inside_tree():
		return
	var tint := (pilot if pilot.a > 0.0 else kill_tint()).lerp(HEAT_GLYPH, heat)
	var cap := float(maxi(1, int(row.get("chain_cap", 7))))
	var punch := clampf(float(_chain_rung) / cap, 0.0, 1.0)
	kill_mark.reduced_motion = camera != null and camera.get("reduced_motion") == true
	var size := KILL_MARK_M * scale
	if not OwnFx.claim(1, at):
		size = minf(size, OwnFx.SPARK_M)
	if hit_ring != null:
		hit_ring.release(at, size)
	kill_mark.fire(at, size, tint,
		Density.live().apply(Density.class_of_kind("enemy_killed"), 1.0, 1.0, 1.0), punch)
	var fx := FxLibrary.effects("enemy_killed")
	var threat := in_threat_window()
	var root_node = ctx.get("root") if ctx != null else null
	var horde_on := root_node != null and is_instance_valid(root_node) and bool(root_node.get_meta("horde_active", false))
	if threat or horde_on:
		_sync_vfx_bucket()
	var fx_cap := HORDE_FX_THREAT_CAP if threat else HORDE_FX_CAP
	if (not threat and not horde_on) or _bucket_fx < fx_cap:
		if threat or horde_on:
			_bucket_fx += 1
		for id in fx:
			_fire_fx(id, "enemy_killed", int(ceil(float(fx[id]) * scale)), at + Vector3.UP * 0.6, tint)
	burst("debris", at + Vector3.UP * 0.5, Palette.CHARCOAL, int(ceil(float(row["debris"]) * scale)))
	spawned["enemy_killed"] = spawned.get("enemy_killed", 0) + 1


func shift_over_kill(at: Vector3, scale := 1.0, pilot := Color.TRANSPARENT) -> void:
	var row := EventKinds.juice("enemy_killed")
	scale *= 1.0 + MIGHT_GLYPH * might
	if root == null or not root.is_inside_tree():
		return
	var tint := (pilot if pilot.a > 0.0 else kill_tint()).lerp(HEAT_GLYPH, heat)
	kill_mark.reduced_motion = camera != null and camera.get("reduced_motion") == true
	kill_mark.shift_over(at + Vector3.UP * 0.85, KILL_MARK_M * scale, tint,
		Density.live().apply(Density.class_of_kind("enemy_killed"), 1.0, 1.0, 1.0))
	var fx := FxLibrary.effects("enemy_killed")
	for id in fx:
		_fire_fx(id, "enemy_killed", int(ceil(float(fx[id]) * scale)), at + Vector3.UP * 0.6, tint)
	burst("debris", at + Vector3.UP * 0.5, Palette.CHARCOAL, int(ceil(float(row["debris"]) * scale)))
	spawned["shift_over"] = int(spawned.get("shift_over", 0)) + 1
	spawned["enemy_killed"] = spawned.get("enemy_killed", 0) + 1


func kill_tint() -> Color:
	return player.class_color() if player != null and player.has_method("class_color") else EventKinds.color("enemy_killed")


func in_threat_window() -> bool:
	return _clock < _threat_duck_until


func last_burst_state(kind: String) -> Dictionary:
	var pool: Array = _bursts.get(kind, [])
	if pool.is_empty():
		return {}
	var idx: int = (_burst_next.get(kind, 0) - 1 + pool.size()) % pool.size()
	var p: CPUParticles3D = pool[idx]
	return {"amount": p.amount, "alpha": p.color.a, "lifetime": p.lifetime}


func last_fx_state(id: String) -> Dictionary:
	var pool: Array = _fx.get(id, [])
	if pool.is_empty():
		return {}
	var idx: int = (_fx_next.get(id, 0) - 1 + pool.size()) % pool.size()
	var p: GPUParticles3D = pool[idx]
	return {"amount_ratio": p.amount_ratio, "lifetime": p.lifetime}


func last_glyph_state() -> Dictionary:
	for i in range(_glyphs.size() - 1, -1, -1):
		var g: Dictionary = _glyphs[i]
		if g["t"] == 0.0:
			return {"alpha": float(g["alpha"]), "from": float(g["from"]), "to": float(g["to"]), "life": float(g["life"])}
	return {}


func trigger_threat_duck(hold_s := THREAT_DUCK_SECONDS) -> void:
	_threat_duck_until = maxf(_threat_duck_until, _clock + hold_s)
	var gov := Density.live()
	if not gov.hold:
		gov.value = maxf(gov.value, THREAT_DUCK_BOOST)
		gov.update(0.0, gov.value)
	_publish_fill_scale(Density.fill_scale(gov.value))


func _govern_fx(kind: String) -> Vector3:
	var cls := Density.class_of_kind(kind)
	var governed := Density.live().apply(cls, 1.0, 1.0, 1.0)
	if in_threat_window() and cls in Density.GOVERNED_CLASSES:
		governed = Vector3(governed.x * 0.65, governed.y * 0.78, governed.z * 0.75)
	return governed


func _on_boss_telegraph_duck(_attack_id: String, _seconds_until: float) -> void:
	trigger_threat_duck()


func _on_attack_cued_duck(_fight_id: String, _attack_id: String, _seconds_until: float) -> void:
	trigger_threat_duck()


func _on_enemy_spawned_duck(enemy: Node3D, _kind: String) -> void:
	if enemy != null and enemy.has_signal("attack_phase") and not enemy.is_connected("attack_phase", _on_enemy_attack_phase_duck):
		enemy.attack_phase.connect(_on_enemy_attack_phase_duck)


func _on_node_added_duck(node: Node) -> void:
	if not (node is Node3D) or node is MeshInstance3D or node is MultiMeshInstance3D or node is CPUParticles3D or node is GPUParticles3D or node is CollisionShape3D:
		return
	if node.has_signal("attack_phase") and not node.is_connected("attack_phase", _on_enemy_attack_phase_duck):
		node.attack_phase.connect(_on_enemy_attack_phase_duck)


func _on_enemy_attack_phase_duck(facts: Dictionary) -> void:
	if String(facts.get("phase", "")) == "windup":
		trigger_threat_duck()


func _exit_tree() -> void:
	if _threat_node_wired and is_inside_tree():
		var tree := get_tree()
		if tree != null and tree.node_added.is_connected(_on_node_added_duck):
			tree.node_added.disconnect(_on_node_added_duck)
	_threat_node_wired = false


func _govern(delta: float) -> void:
	_density_wait -= delta
	if _density_wait <= 0.0:
		_density_wait = 1.0 / Density.SAMPLE_HZ
		_density_target = _count_density()
	var target := maxf(_density_target, THREAT_DUCK_BOOST) if in_threat_window() else _density_target
	_publish_fill_scale(Density.fill_scale(Density.live().update(delta, target)))


func _count_density() -> float:
	var cam: Camera3D = camera.cam if camera != null and camera.get("cam") is Camera3D else null
	var alive := 0
	for g in _glyphs:
		if g["t"] < 1.0:
			alive += 1
	var tree := get_tree()
	return Density.raw(Density.count_in_view(cam, tree.get_nodes_in_group(Threat.GROUP)), alive,
		Density.count_in_view(cam, tree.get_nodes_in_group("enemy")))


func _publish_fill_scale(value: float) -> void:
	if value != _fill_scale:
		_fill_scale = value
		Density.publish_fill_scale(value)


static func burst_ceiling() -> int:
	var total := 0
	for kind in BURSTS:
		total += int(BURSTS[kind]["pool"]) * int(BURSTS[kind]["max"])
	return total


static func warm_views() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var glass := RollGlass.new()
	glass.show_speed(12.0, false)
	out.append(glass)
	out.append_array(RollContact.warm_views())
	for kind in BURSTS:
		var spec: Dictionary = BURSTS[kind]
		var look: String = BURST_LOOKS[kind]
		var mesh := FxLibrary.look_mesh(look, spec["size"])
		if mesh is PrimitiveMesh:
			mesh.material = FxLibrary.look_material(look)
		else:
			mesh.surface_set_material(0, FxLibrary.look_material(look))
		var p := CPUParticles3D.new()
		p.one_shot = false
		p.amount = 1
		p.lifetime = float(spec["life"])
		p.explosiveness = 1.0
		p.mesh = mesh
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.set_meta("no_shadow", true)
		p.visible = true
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.emitting = true
		out.append(p)
	var pip_mesh := BoxMesh.new()
	pip_mesh.size = Vector3(0.22, 0.22, 0.22)
	var pip_mat := ShaderMaterial.new()
	pip_mat.shader = GLYPH_SHADER
	pip_mat.render_priority = GLYPH_PRIORITY
	pip_mat.set_shader_parameter("ink_colour", Palette.CHARCOAL)
	pip_mat.set_shader_parameter("tint", EventKinds.color("enemy_killed"))
	pip_mat.set_shader_parameter("alpha", 0.96)
	pip_mat.set_shader_parameter("heat", 0.0)
	pip_mat.set_shader_parameter("mode", 1)
	pip_mesh.material = pip_mat
	var pip := MeshInstance3D.new()
	pip.mesh = pip_mesh
	pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pip.set_meta("no_shadow", true)
	out.append(pip)
	var trail_mesh := ImmediateMesh.new()
	trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	trail_mesh.surface_set_color(Color.WHITE)
	trail_mesh.surface_add_vertex(Vector3.ZERO)
	trail_mesh.surface_set_color(Color.WHITE)
	trail_mesh.surface_add_vertex(Vector3(0.05, 0.0, 0.0))
	trail_mesh.surface_set_color(Color.WHITE)
	trail_mesh.surface_add_vertex(Vector3(0.0, 0.05, 0.0))
	trail_mesh.surface_end()
	var trail := MeshInstance3D.new()
	trail.mesh = trail_mesh
	trail.material_override = _trail_material()
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.set_meta("no_shadow", true)
	out.append(trail)
	var lines_mesh := ImmediateMesh.new()
	lines_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	lines_mesh.surface_set_color(Color.WHITE)
	lines_mesh.surface_add_vertex(Vector3.ZERO)
	lines_mesh.surface_set_color(Color.WHITE)
	lines_mesh.surface_add_vertex(Vector3(0.0, 0.0, -0.5))
	lines_mesh.surface_end()
	var lines := MeshInstance3D.new()
	lines.mesh = lines_mesh
	lines.material_override = _trail_material()
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lines.set_meta("no_shadow", true)
	out.append(lines)
	return out


static func _build_chain_pip_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 6
	const R_MID := 0.145
	const R_BEVEL := 0.105
	const H_TOP := 0.175
	const H_BAND := 0.032
	const H_BOT := -0.155
	var top := Vector3(0.0, H_TOP, 0.0)
	var bot := Vector3(0.0, H_BOT, 0.0)
	var col_core := Color(1.0, 1.0, 1.0)
	var col_bevel := Color(0.82, 0.78, 0.72)
	var col_rim := Color(0.28, 0.26, 0.25)
	for i in SIDES:
		var a0 := TAU * float(i) / float(SIDES)
		var a1 := TAU * float(i + 1) / float(SIDES)
		var c0 := Vector3(cos(a0), 0.0, sin(a0))
		var c1 := Vector3(cos(a1), 0.0, sin(a1))
		var t0 := c0 * R_BEVEL + Vector3(0.0, H_BAND, 0.0)
		var t1 := c1 * R_BEVEL + Vector3(0.0, H_BAND, 0.0)
		var m0u := c0 * R_MID + Vector3(0.0, H_BAND, 0.0)
		var m1u := c1 * R_MID + Vector3(0.0, H_BAND, 0.0)
		var m0d := c0 * R_MID + Vector3(0.0, -H_BAND, 0.0)
		var m1d := c1 * R_MID + Vector3(0.0, -H_BAND, 0.0)
		var b0 := c0 * R_BEVEL + Vector3(0.0, -H_BAND, 0.0)
		var b1 := c1 * R_BEVEL + Vector3(0.0, -H_BAND, 0.0)
		# Upper crystal crown
		for v in [top, t1, t0]:
			st.set_color(col_core)
			st.add_vertex(v)
		# Upper metallic bezel shoulder
		for v in [t0, t1, m1u, t0, m1u, m0u]:
			st.set_color(col_bevel)
			st.add_vertex(v)
		# Dark bronze collar band
		for v in [m0u, m1u, m1d, m0u, m1d, m0d]:
			st.set_color(col_rim)
			st.add_vertex(v)
		# Lower metallic bezel shoulder
		for v in [m0d, m1d, b1, m0d, b1, b0]:
			st.set_color(col_bevel)
			st.add_vertex(v)
		# Lower crystal tip
		for v in [bot, b0, b1]:
			st.set_color(col_core)
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


const _PIP_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.72, 0.24, 1.0);
uniform float charge = 0.0;
varying float v_role;
varying vec3 v_nrm;
void vertex() {
	v_role = COLOR.r;
	v_nrm = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float fres = 1.0 - max(dot(normalize(v_nrm), VIEW), 0.0);
	float rim = smoothstep(0.45, 0.88, fres);
	vec3 bezel = vec3(0.08, 0.11, 0.16);
	vec3 core = mix(tint.rgb * 1.18, vec3(1.55, 1.72, 1.85), (0.28 + 0.42 * charge) * (1.0 - fres));
	if (v_role < 0.45) {
		ALBEDO = mix(bezel, tint.rgb * 0.45, fres * 0.4);
	} else if (v_role < 0.90) {
		ALBEDO = mix(bezel * 1.35, core * 0.92, 0.55 - rim * 0.35);
	} else {
		ALBEDO = mix(core, bezel, smoothstep(0.72, 0.96, fres));
	}
}
"""


func _build_pips() -> void:
	var mesh := _build_chain_pip_mesh()
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = _PIP_SHADER
	mat.shader = sh
	mat.set_shader_parameter("tint", Palette.AMBER)
	mat.set_shader_parameter("charge", 0.0)
	mat.render_priority = GLYPH_PRIORITY
	_pip_mat = mat
	mesh.surface_set_material(0, _pip_mat)
	for i in PIPS:
		var pip := MeshInstance3D.new()
		pip.mesh = mesh
		pip.name = "ChainPip%d" % i
		pip.top_level = true
		pip.visible = false
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pip)
		_pips.append(pip)


func set_chain(length: int, rung: int) -> void:
	var shown := mini(length, PIPS) if length >= 2 else 0
	if shown > chain_pips():
		_pip_pop = 1.0
	_chain = shown
	_chain_rung = rung


func chain_pips() -> int:
	return _chain


func _draw_pips(delta: float) -> void:
	if _chain == 0 and _pip_pop <= 0.0:
		if not _pips_hidden:
			for pip: MeshInstance3D in _pips:
				pip.visible = false
			_pips_hidden = true
		return
	_pips_hidden = false
	_pip_pop = maxf(0.0, _pip_pop - delta * 5.0)
	var top := float(EventKinds.juice("enemy_killed").get("chain_cap", 7))
	var charge := clampf(_chain_rung / top, 0.0, 1.0)
	var pip_tint := Palette.COPPER.lerp(Palette.AMBER, minf(charge * 1.4, 1.0)).lerp(Palette.COBALT.lerp(Palette.ARC, 0.65), maxf(0.0, charge - 0.52) * 1.75)
	if pip_tint != _last_pip_tint:
		_last_pip_tint = pip_tint
		if _pip_mat is ShaderMaterial:
			var sm := _pip_mat as ShaderMaterial
			sm.set_shader_parameter("tint", pip_tint)
			sm.set_shader_parameter("charge", charge)
		elif _pip_mat is StandardMaterial3D:
			var sm := _pip_mat as StandardMaterial3D
			sm.albedo_color = pip_tint
			sm.emission = pip_tint
			sm.emission_energy_multiplier = FlashGuard.emit(0.36 + 0.38 * charge)
	var centre: Vector3 = player.shown_position() + Vector3.UP * PIP_HEIGHT
	var spin_rate := 2.0 + 1.2 * charge
	var orbit_r := PIP_RADIUS + 0.10 * _pip_pop + 0.06 * charge
	var beat := 0.06 * charge * sin(_clock * (6.0 + 4.0 * charge)) if _chain_rung >= 3 else 0.0
	for i in PIPS:
		var pip: MeshInstance3D = _pips[i]
		pip.visible = i < _chain
		if not pip.visible:
			continue
		var angle := _clock * spin_rate + TAU * float(i) / maxf(1.0, _chain)
		var bob := 0.06 * sin(_clock * 3.8 + float(i) * 1.3)
		var size := 0.92 + (0.48 * _pip_pop if i == _chain - 1 else 0.0) + 0.16 * charge + beat
		pip.global_transform = Transform3D(Basis(Vector3.UP, angle * 2.4).rotated(Vector3.RIGHT, 0.18).scaled(Vector3.ONE * size),
			centre + Vector3(cos(angle) * orbit_r, bob, sin(angle) * orbit_r))


# On the ball, toward where a blow came from. True when this blow is the one shown.
func hit_scrape(way: Vector3, amount: float, big: bool, level: int) -> bool:
	if scrape == null or not scrape.strike(way, amount, big, level):
		return false
	spawned["hit_scrape"] = spawned.get("hit_scrape", 0) + 1
	return true
