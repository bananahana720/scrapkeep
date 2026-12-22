extends SceneTree

const T := preload("res://tests/support/t.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Bowl := preload("res://src/boss/arena.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Waking := preload("res://src/boss/waking.gd")
const Mind := preload("res://src/boss/mind.gd")
const Chase := preload("res://src/movement/chase_camera.gd")
const Warden := preload("res://src/combat/warden.gd")
const DamVent := preload("res://src/combat/dam_vent.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Palette := preload("res://src/core/palette.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

# PLANT --plant-bank-sheet -> [slag_ring_bank follows the floor below the lens]
var _t := T.new("boss_ground_marks_test")
var _world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Threat.reset_for_tests()
	Threat.set_look("tape")
	root.add_child(_world)
	var camera := Camera3D.new()
	_world.add_child(camera)
	camera.make_current()
	_brindle()
	_other_bosses()
	_wardens()
	_world.free()
	SimClock.ticks = false
	Threat.reset_for_tests()
	quit(_t.verdict())


func _brindle() -> void:
	var arena := Bowl.new()
	_world.add_child(arena)
	var bank := Hazard.new()
	Works.heat_bank(bank, arena, arena.point_at(0.0, 51.0), Vector3.ZERO)
	_audit(bank, arena.ground)
	for band in [Bowl.RING_A, Vector2(Bowl.RING_B.x - 3.0, Bowl.FLOOR_R), Rules.FURNACE_CLOSE_BAND]:
		var ring := Hazard.new()
		ring.commit_annulus("slag %s" % band, Threat.Type.INSTANT, Vector3.ZERO, band, Rules.SLAG_REACH, 2.5, 6.0)
		_audit(ring, arena.ground)
	for radius in [2.5, Rules.SCOOTER_LANDING]:
		var pad := Hazard.new()
		pad.color = Palette.SAND
		pad.commit_annulus("landing %s" % radius, Threat.Type.INSTANT, arena.point_at(0.0, Rules.SCOOTER_RING),
			Vector2(0, radius), 0.0, 2.5, 0.3)
		_audit(pad, arena.ground)
	for side in [-1.0, 1.0]:
		var sweep := Hazard.new()
		sweep.fine_lines = true
		sweep.commit_sector("crane %s" % side, Threat.Type.WAVE, Vector3.RIGHT * 19, Works.sweep_band(33.0),
			0.0, side * Rules.CRANE_SPAN, Rules.CRANE_REACH, Rules.CRANE_WARN, Rules.CRANE_SWEEP)
		_audit(sweep, arena.ground)
	for z in [0.0, 48.0]:
		var bow := Hazard.new()
		bow.commit_lane("hull %s" % z, Threat.Type.LANE, Vector3(-32, 0, z), Vector3.RIGHT, 7.0, 94.0, 5.5, 5.0, 2.0, 1.0)
		_audit(bow, arena.ground)
	arena.free()


func _other_bosses() -> void:
	for boss in [Waking.new(), Mind.new()]:
		_world.add_child(boss)
		boss.pad = StaticBody3D.new()
		boss.add_child(boss.pad)
		for phase in range(1, 5):
			var at := Vector3(32, 0, 0)
			if boss is Waking:
				_sorter_marks(boss)
			else:
				for family in Mind.MindAttacks.FAMILIES:
					for desc in Mind.MindAttacks.commit(family, 17, at, Vector3.ZERO, phase, boss.PAD_RADIUS):
						_audit(Mind.MindAttacks.build(desc), boss.ground_height_at)
			var preview := FightPhases.preview_descriptor(boss.BOSS_ID, phase, Vector3.ZERO)
			if not preview.is_empty():
				var h := Hazard.new()
				h.color = Palette.SAND
				if preview.shape == "lane":
					h.commit_lane(preview.id, Threat.Type.LANE, preview.from, preview.dir, preview.behind, preview.ahead, preview.half, 0, 1, 1)
				else:
					h.commit_annulus(preview.id, Threat.Type.INSTANT, preview.at, preview.band, 0, 1, 1)
				_audit(h, boss.ground_height_at)
		boss.free()


# Every mark the sorter lays: the bite's and the slab's disc as far out as they are aimed,
# the row of teeth from rail to rail, and one strip of the broom.
func _sorter_marks(boss) -> void:
	var floors := Waking.WakingFloors
	for reach: float in [floors.BITE_REACH, floors.CLIMB_REACH]:
		var disc := Hazard.new()
		disc.commit_annulus("waking disc %s" % reach, Threat.Type.INSTANT, Vector3(28, 0, 0), Vector2(0, reach), 2.2, 1, 1)
		_audit(disc, boss.ground_height_at)
	var row := Hazard.new()
	row.commit_lane("waking row", Threat.Type.INSTANT, Vector3.RIGHT * floors.LANE_FROM, Vector3.LEFT, 0, floors.LANE_FROM * 2.0, floors.LANE_HALF, 2.2, 1, 1)
	_audit(row, boss.ground_height_at)
	var strip := Hazard.new()
	strip.fine_lines = true
	strip.commit_sector("waking strip", Threat.Type.WAVE, Vector3.ZERO, Vector2(floors.BROOM_IN, floors.BROOM_OUT), 0, floors.ARC, 0.0, 1, 1)
	_audit(strip, boss.ground_height_at)


func _wardens() -> void:
	SimClock.ticks = true
	var terrain := Terrain.new(Parks)
	terrain.build(_world)
	for row in Parks.DEFS:
		terrain.use(row.stage)
		var at := terrain.landmark_point(row.stage)
		var ground := func(point: Vector3): return terrain.height(point.x, point.z)
		var family := String(row.warden_family)
		var bonus: float = {"meltdown": 2.0, "brood": 1.0, "choir": 1.5}.get(row.warden_variant, 0.0)
		var radii := [Warden.DEFAULT_REACH, Warden.CORE_RADIUS, Warden.CORE_RADIUS + bonus, Warden.CORE_RADIUS + bonus + 0.75, Warden.CORE_RADIUS + bonus + 1.5]
		if family == "reactor":
			radii.append(DamVent.RADIUS)
			var jet := Telegraph.lane(_world, terrain, Threat.Type.LANE, at, Vector3.RIGHT, Warden.SLAG_LENGTH, Warden.SLAG_WIDTH)
			_read("%s slag lane" % row.map, jet.painter(), ground)
			jet.free()
		for radius in radii:
			var tone := Palette.SAND if radius == Warden.DEFAULT_REACH else Palette.HAZARD
			var ring := Telegraph.ring(_world, terrain, Threat.Type.INSTANT, at, radius, Warden.LIFT_REACH_UP, tone)
			_read("%s ring %s" % [row.map, radius], ring.painter(), ground)
			ring.free()


func _audit(h, ground: Callable) -> void:
	h.ground = ground
	_world.add_child(h)
	var painter = h.painter()
	if h.shape == Hazard.Shape.SECTOR:
		# The vertical reach gauge shares a layer with the floor on a moving sweep.
		# Paint just the ground primitives from that same descriptor.
		var marks := Threat.all_marks(h.descriptor()).filter(func(m): return not m.has("height"))
		painter.paint(marks, Threat.MOTION_LAYERS)
	if h.attack_id == "slag_ring_bank" and T.plant_active("--plant-bank-sheet"):
		# f12929753 sampled only the two rims. Recreate exactly its chord.
		var marks := Threat.static_marks(h.descriptor())
		for m in marks:
			if m.role == "area":
				var strip: PackedVector3Array = m.tris
				for i in strip.size():
					strip[i].y = ground.call(strip[i]) + Hazard.DRAW_LIFT
				m.abs = true
		painter.paint(marks, Threat.STATIC_LAYERS)
	_read(h.attack_id, painter, ground)
	h.free()


func _read(label: String, painter, ground: Callable) -> void:
	var layers: Dictionary = painter.drawn_layers()
	var worst := -INF
	var total := 0
	var largest := 0
	var lens_gap := INF
	for layer in layers:
		if layer == "fence":
			continue
		var vertices: PackedVector3Array = layers[layer].vertices
		largest = maxi(largest, vertices.size() / 3)
		for i in range(0, vertices.size(), 3):
			var a := vertices[i]
			var b := vertices[i + 1]
			var c := vertices[i + 2]
			total += 1
			for p in [a, b, c, (a+b)/2, (b+c)/2, (c+a)/2, (a+b+c)/3]:
				var floor_y: float = ground.call(p)
				worst = maxf(worst, p.y - floor_y)
				# Put the lowest legal lens directly over each sample. This
				# covers camera footings on either side of the ball as well
				# as a retracted arm directly over the footprint.
				lens_gap = minf(lens_gap, floor_y + Chase.CAM_FLOOR_CLEARANCE - p.y)
	_t.check("%s follows the floor below the lens" % label, total > 0 and worst <= 0.35 and lens_gap > 0.0,
		"%d tris, largest layer %d, highest %.3f m, lens gap %.3f m" % [total, largest, worst, lens_gap])
