# smoke: fixed-fps=60 timeout=60s
extends SceneTree
# guards: src/world/overtime.gd takes_rings pays at_stake ring cash _elite_fell _on_player_blow _spill _step_touches _step_elites _dye _lay_prizes _keep_promise _drop_hoop _tie_cords _top_of _heavy_place _land_wave _build_props _find_room looks_for_room _wants_room _search_on _weigh _stuck _over_elite _oval _posts_by _walks _edge_round _along _moved
# guards: src/combat/elite_affixes.gd hide_mark
# guards: src/presentation/audio.gd _set_world_fact

# The bell's stake, on flat ground with stand-ins for the ball and the machines:
#   (a) a ring fills nothing, an elite's fall fills the pot by one, and the pot stays shut while an elite stands;
#   (b) the bell takes another ring only while an elite stands, and by ramming only once the ball has been away;
#   (c) one ring is safe; from the second on a hit that lands spills it all, until the last elite has fallen
#       or left. The ball's own harm spills nothing;
#   (d) a hoop that a hit can cost is red and tipped, a safe one brass and level;
#   (e) the music counts the rings, and a spill ends its count;
#   (f) each hoop carries what its ring adds, to its elite and on to the pot. When an elite leaves, the first prizes are
#       the ones in play again. A spill throws them out in their hoops, and after a while they are gone. A third prize in
#       one hoop is as large as the first and has a dark edge; the two share the hoop, clear of each other and of the neighbours;
#   (g) a cord ties each hoop that was rung to the pot, never red as an attack is, until the pot is spilled or paid;
#   (h) a prize without a shape leaves its hoop empty and the bell as good as ever;
#   (i) an elite's hoop hangs over all that is seen of it, in the place of the mark that elites wear, which is hidden;
#   (j) the elites of one yard land well apart, and every wave lands on the same spots as the first;
#   (k) each cord has a dark edge, wider than the cord and behind it;
#   (l) once the pot would pay something else, the hoops show that within half a second, each ring's in its own hoop, on
#       the bell, over an elite and over the pot. A change just before the payment is shown before it is paid. A third
#       prize that comes or goes so moves the first aside or back and the row with it, its edge as wide on any mesh;
#   (o) no hoop and nothing in it hangs in a slope, in a rock or in another elite: the row moves, and comes back once there
#       is room again. At the edge of a rock, or with no room anywhere, it hangs still, and it searches a hoop a tick, once for each move of the player. A wide hoop is no deeper than a round one;
#   (p) nor in a mast that is drawn without a body, and the row moves aside where such a post would hide more than one of its prizes.
#       It comes back without them, and neither a machine that walks by nor the player's cable is a post;
#   (m) each prize, whatever its shape, points its thinnest way at the player, and seen from where the player can be, no
#       prize over the bell or over the pot covers another, nor does the near rim of its hoop cross one;
#   (n) a pair that comes while its hoop rides tipped over an elite stands within that hoop and clear of the head, wherever
#       its mesh has its origin, and the wide hoop's low side hangs no lower than a narrow one's.

const ActiveOffers := preload("res://src/combat/actives/active_offers.gd")
const AceSequencer := preload("res://src/presentation/ace_sequencer.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Context := preload("res://src/core/context.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Overtime := preload("res://src/world/overtime.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const LOCK := {"overtime": {"flow": [0.0, 0.0, 1.0]}, "radius_m": 26.0, "waves": [["chaser"]]}
const FULL_LOCK := {"overtime": {"flow": [0.0, 0.0, 1.0]}, "radius_m": 26.0, "waves": [["chaser", "chaser", "lobber", "lobber"]]}
# Two neighbours in a row are a little farther from each other.
const ELITES_APART_M := 7.0
# So many ticks and a hoop hangs where it belongs.
const SETTLES := 90
# So many and it follows the player or finds room.
const MOVES := 60
# A prize is turned at most so far from the player, as a cosine.
const BROAD := 0.92
# Half a second.
const SHOWN_SOON := 30
const FAR := Vector3(0.0, 1.0, -60.0)


class Ground:
	var stage := 1

	func drop_point(x: float, z: float, up: float) -> Vector3:
		return Vector3(x, up, z)

	# A slope that starts so far out on one side, straight up to this height within ten metres.
	var slope_from := INF
	var slope_m := 0.0

	func height(x: float, _z: float) -> float:
		return clampf((absf(x) - slope_from) / 10.0, 0.0, 1.0) * slope_m


class Ball:
	var tuning := Tuning.new()
	var at := FAR

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3.RIGHT * tuning.tier_cruise() * 1.3


class Foe:
	extends EnemyBase
	var down := false

	func _ready() -> void:
		pass

	func _physics_process(_delta: float) -> void:
		pass

	func is_dead() -> bool:
		return down

	func fall() -> void:
		down = true
		died.emit(global_position, 0)

	# A low body, a crown well over it and the mark of an elite on top.
	func dress() -> void:
		collision_layer = 4
		var hull := CollisionShape3D.new()
		hull.shape = BoxShape3D.new()
		add_child(hull)
		_wear("Crown", 3.0)
		_wear("EliteMark", 6.0)

	func _wear(called: String, up: float) -> void:
		var part := MeshInstance3D.new()
		part.name = called
		part.mesh = BoxMesh.new()
		part.position.y = up
		add_child(part)


class Spawner:
	extends Node3D
	var elites: Array[Foe] = []
	# Where each machine came down, in order.
	var landed: Array[Vector3] = []

	func spawn_enemy(kind: String, at: Vector3) -> Node3D:
		var foe := Foe.new()
		add_child(foe)
		foe.global_position = at
		landed.append(at)
		if kind == Overtime.ELITE_KIND:
			foe.dress()
			elites.append(foe)
		return foe


class Run:
	var stage := 1
	var run_seed := 1
	var loop_tally := {}


class Build:
	var paid: Array[int] = []
	var bare := false
	var with_active := false

	func overtime_shapes() -> Array[Array]:
		var third: Array[Mesh] = [_shape("three"), _shape("core")]
		if with_active:
			third.append(_shape("active"))
		return [[null if bare else _shape("one")], [_shape("two")], third]

	func _shape(called: String) -> Mesh:
		var mesh := BoxMesh.new()
		mesh.resource_name = called
		return mesh

	func overtime_paid(_at: Vector3, count: int) -> void:
		paid.append(count)


# Prizes of every build: each way in turn the long and the thin one, a cube, and the real active items.
class Shaped:
	extends Build
	const SIZES: Array[Vector3] = [Vector3(3.0, 2.0, 1.0), Vector3(3.0, 1.0, 2.0), Vector3(2.0, 3.0, 1.0), Vector3(1.0, 3.0, 2.0),
		Vector3(2.0, 1.0, 3.0), Vector3(1.0, 2.0, 3.0), Vector3(2.0, 2.0, 2.0), Vector3(0.2, 0.2, 6.0)]
	var nth := 0

	func overtime_shapes() -> Array[Array]:
		var actives := ActiveOffers.SHAPES.keys()
		var active := ActiveOffers.shape_of(actives[roundi(nth * 0.5) % actives.size()]) if nth % 2 == 0 else _sized(4)
		return [[_sized(0)], [_sized(1)], [_sized(2), _sized(3), active]]

	func _sized(more: int) -> Mesh:
		var mesh := BoxMesh.new()
		mesh.size = SIZES[(nth + more * 3) % SIZES.size()]
		return mesh


# One whose prizes can change after the offer.
class Changing:
	extends Build
	# What the prizes are called from now on, until it has been told.
	var change := ""
	# How large the mesh of a third prize is then, 0 for none.
	var active_m := 0.0
	var look := Callable()
	var seen_at_payment := {}

	func overtime_changed() -> Array[Array]:
		if change == "":
			return []
		var called := change
		change = ""
		var third: Array[Mesh] = [_shape("%s three" % called)]
		if active_m > 0.0:
			var box := BoxMesh.new()
			box.size = Vector3.ONE * active_m
			# Its origin is outside of it.
			var tool := SurfaceTool.new()
			tool.append_from(box, 0, Transform3D(Basis.IDENTITY, -box.size))
			var active := tool.commit()
			active.resource_name = "active"
			third.append_array([_shape("core"), active])
		return [[_shape("%s one" % called)], [_shape("%s two" % called)], third]

	func overtime_paid(at: Vector3, count: int) -> void:
		super(at, count)
		seen_at_payment = look.call()


class Ctx:
	var terrain := Ground.new()
	var player := Ball.new()
	var events := GameEvents.new()
	var spawner := Spawner.new()
	var run := Run.new()
	var build := Build.new()

	func can_spawn() -> bool:
		return true


var _t := T.new("overtime_spill_test")
var _ctx: Ctx
var _bell: Overtime
var _facts: Array[String] = []


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


@warning_ignore_start("return_value_discarded")
func _run() -> void:
	_ctx = Ctx.new()
	_ctx.player.tuning.apply_args(PackedStringArray(["--overtime=on"]))
	root.add_child(_ctx.events)
	root.add_child(_ctx.spawner)
	_bell = Overtime.new()
	root.add_child(_bell)
	_bell.setup(_ctx)
	_ctx.events.world_fact.connect(func(kind: String, _at: Vector3) -> void: _facts.append(kind))
	_one_ring()
	_spill()
	_last_fall()
	await _all_gone()
	await _hoops()
	await _prizes()
	await _third_prize()
	await _prizes_after_one_left()
	await _thrown()
	await _cords()
	await _no_shape()
	await _over_its_head()
	_apart()
	_edges()
	await _changed()
	await _pair_changed()
	await _outlines()
	await _pair_over_a_head()
	await _room()
	await _posts()
	await _still()
	await _ram()
	_music()
	quit(_t.verdict())


func _offer(lock := LOCK) -> void:
	_ctx.spawner.elites.clear()
	_ctx.spawner.landed.clear()
	_ctx.build.paid.clear()
	_facts.clear()
	_ctx.player.at = FAR
	_bell.offer(Vector3.ZERO, 0.0, lock)


func _hit(lost: float, source := "ram") -> void:
	_ctx.events.player_blow.emit({"amount": 5.0, "lost": lost, "hull": lost, "armoured": 0.0, "source": source, "from": FAR, "side": FAR,
		"attack": "", "by": null, "marked": false, "shove": Vector3.ZERO, "frame": Engine.get_physics_frames()})


func _pot() -> Array:
	return [_bell.state, _bell.rings, _bell.filled]


func _one_ring() -> void:
	_offer()
	_t.check("the bell takes a first ring", _bell.ring() and _ctx.spawner.elites.size() == 1)
	_t.eq("(a) a ring fills nothing", _pot(), ["offered", 1, 0])
	_hit(5.0)
	_t.eq("(c) a hit after one ring spills nothing", _pot(), ["offered", 1, 0])
	_ctx.spawner.elites[0].fall()
	_t.eq("(a) the elite's fall fills the pot by one", _pot(), ["offered", 1, 1])
	_t.check("(b) no ring once no elite stands", not _bell.ring() and _bell.rings == 1)
	_t.check("(a) then the pot pays what fell", _bell.cash() and _ctx.build.paid == [1], str(_ctx.build.paid))


func _spill() -> void:
	_offer()
	_t.check("(b) the bell takes a second ring while an elite stands", _bell.ring() and _bell.ring())
	_ctx.spawner.elites[0].fall()
	_t.check("(a) the pot is shut while an elite stands", not _bell.cash() and _ctx.build.paid.is_empty(), str(_pot()))
	_hit(0.0)
	_t.eq("(c) a deflected hit spills nothing", _pot(), ["offered", 2, 1])
	for source: String in DamageRule.ITS_OWN:
		_hit(5.0, source)
		_t.eq("(c) the ball's own %s spills nothing" % source, _pot(), ["offered", 2, 1])
	_hit(5.0)
	_t.eq("(c) a hit from the second ring on spills it all", [_bell.state, _bell.filled], ["spent", 0])
	_hit(5.0)
	_t.eq("(c) and says so once", _facts.count("overtime_spilled"), 1)
	_ctx.spawner.elites[1].fall()
	_t.check("(c) a spilled pot fills and pays no more", not _bell.cash() and _bell.filled == 0 and not _bell.ring())


func _last_fall() -> void:
	_offer()
	_t.check("the bell takes three rings", _bell.ring() and _bell.ring() and _bell.ring() and not _bell.ring())
	for elite in _ctx.spawner.elites:
		elite.fall()
	_hit(5.0)
	_t.eq("(c) after the last fall a hit spills nothing", _pot(), ["offered", 3, 3])
	_t.check("(a) and the pot pays all three", _bell.cash() and _ctx.build.paid == [3], str(_ctx.build.paid))


func _all_gone() -> void:
	_offer()
	_t.check("two rings before both elites leave", _bell.ring() and _bell.ring())
	for elite in _ctx.spawner.elites:
		elite.free()
	_ctx.spawner.elites.clear()
	await _ticks(2)
	_t.eq("elites that left give their rings back", _pot(), ["offered", 0, 0])
	_t.check("and the bell takes a ring again", _bell.ring())
	_hit(5.0)
	_t.eq("(c) a hit after that single ring spills nothing", _pot(), ["offered", 1, 0])


func _hoops() -> void:
	_offer()
	await _ticks(2)
	_t.eq("(d) before a ring every hoop is safe", _looks(), ["safe", "safe", "safe"])
	_bell.ring()
	await _ticks(10)
	_t.eq("(d) after one ring those on the bell are at stake", _looks(), ["at stake", "at stake", "safe"])
	_bell.ring()
	await _ticks(10)
	_t.eq("(d) after two every hoop is", _looks(), ["at stake", "at stake", "at stake"])
	for elite in _ctx.spawner.elites:
		elite.fall()
	await _ticks(10)
	_t.eq("(d) round a pot that pays they are safe", _looks().slice(1), ["safe", "safe"])


func _looks() -> Array[String]:
	var looks: Array[String] = []
	for node in _bell.find_children("OvertimeHoop*", "MeshInstance3D", true, false):
		var hoop := node as MeshInstance3D
		var mat := hoop.material_override as StandardMaterial3D
		var tipped := not is_zero_approx(hoop.rotation.z)
		if mat.albedo_color.is_equal_approx(Palette.HAZARD) and tipped:
			looks.append("at stake")
		elif mat.albedo_color.is_equal_approx(Palette.BRASS) and not tipped:
			looks.append("safe")
		else:
			looks.append("%s, turned %s" % [mat.albedo_color, hoop.rotation])
	return looks


func _prizes() -> void:
	_offer()
	await _ticks(2)
	_t.eq("(f) the bell holds a prize a ring", _carried(), {"bell": ["core three", "one", "two"]})
	_ring_to(Vector3(40.0, 0.0, 0.0))
	_ring_to(Vector3(-40.0, 0.0, 0.0))
	await _ticks(SETTLES)
	_t.eq("(f) each elite takes its ring's", _carried(), {"bell": ["core three"], "elite 1": ["one"], "elite 2": ["two"]})
	_ctx.spawner.elites[1].fall()
	await _ticks(SETTLES)
	_t.eq("(f) and it goes to the pot as that one falls", _carried(), {"bell": ["core three"], "elite 1": ["one"], "pot": ["two"]})
	_ctx.spawner.elites[0].fall()
	await _ticks(SETTLES)
	_t.eq("(f) both are in the pot that pays", _carried(), {"pot": ["one", "two"]})


func _third_prize() -> void:
	_ctx.build.with_active = true
	_offer()
	_ctx.build.with_active = false
	await _ticks(SETTLES)
	var places := {}
	var edge: ShaderMaterial = null
	for hoop in _seen():
		for prize: MeshInstance3D in hoop.get_children():
			places[prize.mesh.resource_name] = prize.transform * prize.mesh.get_aabb()
			if prize.mesh.resource_name == "active":
				edge = _edge_of(prize)
	_t.check("(f) a hoop holds three prizes", places.has_all(["three", "core", "active"]), str(places.keys()))
	var first: AABB = places.get("three", AABB())
	var second: AABB = places.get("core", AABB())
	var third: AABB = places.get("active", AABB())
	_t.check("(f) the third is as large as the first", third.has_volume() and third.size.is_equal_approx(first.size), "%s, %s" % [third, first])
	_t.check("(f) and clear of both", not third.intersects(second) and not third.intersects(first), "%s, %s, %s" % [third, second, first])
	_t.check("(f) the two share the middle of the hoop", is_zero_approx(third.get_center().x + first.get_center().x), "%s, %s" % [third, first])
	_t.check("(f) it has a dark edge", edge != null and edge.get_shader_parameter("tint") == Palette.CHARCOAL and edge.get_shader_parameter("wide") > 0.0 and edge.get_shader_parameter("behind") > 0.0)
	_clear_row("at the bell")
	# The third ring's hoop comes to lie between the other two.
	for i in Overtime.MAX_RINGS:
		_ring_to(Vector3(40.0, 0.0, 0.0))
	for nth: int in [0, 2, 1]:
		_ctx.spawner.elites[nth].fall()
	await _ticks(SETTLES)
	_clear_row("in the pot")


# No prize of one hoop reaches into a prize of another, seen along the row.
func _clear_row(where: String) -> void:
	var spans: Array[Vector2] = []
	for hoop in _seen():
		var span := Vector2(INF, -INF)
		for prize: MeshInstance3D in hoop.get_children():
			var box := prize.transform * prize.mesh.get_aabb()
			span.x = minf(span.x, box.position.x)
			span.y = maxf(span.y, box.end.x)
		spans.append(span * hoop.global_basis.get_scale().x + Vector2.ONE * hoop.global_position.dot(_along()))
	spans.sort()
	_t.eq("(f) three hoops hang %s" % where, spans.size(), Overtime.MAX_RINGS)
	for i in range(1, spans.size()):
		_t.check("(f) %s hoop %d is clear of its neighbour" % [where, i + 1], spans[i].x > spans[i - 1].y, str(spans))


func _along() -> Vector3:
	var eye := root.get_camera_3d()
	var along := eye.global_basis.x if eye != null else Vector3.RIGHT
	return Vector3(along.x, 0.0, along.z).normalized()


func _prizes_after_one_left() -> void:
	_offer()
	_ring_to(Vector3(40.0, 0.0, 0.0))
	_ring_to(Vector3(-40.0, 0.0, 0.0))
	_ctx.spawner.elites[0].free()
	_ctx.spawner.elites.remove_at(0)
	await _ticks(SETTLES)
	_t.eq("(f) the one that stays carries the first prize", _carried(), {"bell": ["core three", "two"], "elite 1": ["one"]})
	_ring_to(Vector3(40.0, 0.0, 0.0))
	await _ticks(SETTLES)
	_t.eq("(f) and the next ring sends the second", _carried(), {"bell": ["core three"], "elite 1": ["one"], "elite 2": ["two"]})
	_ctx.spawner.elites[1].fall()
	_ctx.spawner.elites[0].free()
	_ctx.spawner.elites.clear()
	await _ticks(SETTLES)
	_t.eq("(f) a pot that pays one holds the first", [_carried(), _bell.pays()], [{"pot": ["one"]}, true])


func _thrown() -> void:
	_offer()
	_ring_to(Vector3(40.0, 0.0, 0.0))
	_ring_to(Vector3(-40.0, 0.0, 0.0))
	_ctx.spawner.elites[0].fall()
	await _ticks(SETTLES)
	_hit(5.0)
	await _ticks(roundi(Overtime.SPILL_LIES_S * Engine.physics_ticks_per_second))
	var lie := _seen()
	_t.check("(f) a spill leaves the prizes on the ground in their hoops", lie.size() == 2 and lie.all(func(hoop: MeshInstance3D) -> bool:
		return hoop.global_position.y < 1.0), str(lie.map(func(hoop: MeshInstance3D) -> Vector3: return hoop.global_position)))
	_t.eq("(f) both of them", lie.map(_prize_in), ["two", "one"])
	await _ticks(6 * Engine.physics_ticks_per_second)
	_t.eq("(f) and later they are gone", _seen().size(), 0)


func _cords() -> void:
	_offer()
	await _ticks(2)
	_t.eq("(g) no cord before a ring", _tied(), {})
	_ring_to(Vector3(40.0, 0.0, 0.0))
	await _ticks(SETTLES)
	_t.eq("(g) one ring ties its hoop alone", _tied(), {"one": "brass"})
	_ring_to(Vector3(-40.0, 0.0, 0.0))
	await _ticks(SETTLES)
	_t.eq("(g) the second ties both, and neither is red", _tied(), {"one": "brass", "two": "brass"})
	_ctx.spawner.elites[0].fall()
	await _ticks(SETTLES)
	_t.eq("(g) also the one of an elite that fell", _tied(), {"one": "brass", "two": "brass"})
	_ctx.spawner.elites[1].fall()
	await _ticks(SETTLES)
	_t.eq("(g) and in a pot that pays", _tied(), {"one": "brass", "two": "brass"})
	_t.check("the pot pays", _bell.cash())
	await _ticks(2)
	_t.eq("(g) no cord after the payment", _tied(), {})
	_offer()
	_ring_to(Vector3(40.0, 0.0, 0.0))
	_ring_to(Vector3(-40.0, 0.0, 0.0))
	await _ticks(SETTLES)
	_t.eq("(g) all three rings can be tied", [_bell.ring(), await _tied_soon()], [true, ["core three", "one", "two"]])
	_hit(5.0)
	await _ticks(2)
	_t.eq("(g) no cord after a spill", _tied(), {})


func _no_shape() -> void:
	_ctx.build.bare = true
	_offer()
	_ctx.build.bare = false
	await _ticks(2)
	_t.eq("(h) only the hoop without a shape is empty", _carried(), {"bell": ["", "core three", "two"]})
	_t.check("(h) the bell, the pot and the sluice stand", ["bell", "pot", "sluice"].all(func(id: String) -> bool: return _bell.prop_at(id) != Vector3.INF))
	_t.check("(h) and it rings", _bell.ring() and _bell.rings == 1)


func _over_its_head() -> void:
	_offer()
	_ring_to(Vector3(40.0, 0.0, 0.0))
	await _ticks(SETTLES)
	var elite := _ctx.spawner.elites[0]
	var crown := elite.get_node("Crown") as MeshInstance3D
	var mark := elite.get_node("EliteMark") as MeshInstance3D
	var hoops: Array[MeshInstance3D] = _seen().filter(func(seen: MeshInstance3D) -> bool: return _prize_in(seen) == "one")
	_t.eq("(i) one hoop rides over the elite", hoops.size(), 1)
	var hoop: AABB = hoops[0].global_transform * hoops[0].mesh.get_aabb()
	var head := (crown.global_transform * crown.mesh.get_aabb()).end.y
	_t.check("(i) it hangs clear of what the elite wears", hoop.position.y > head, "hoop from %.2f, head to %.2f" % [hoop.position.y, head])
	_t.check("(i) and the elite's own mark is hidden", not mark.is_visible_in_tree())
	_t.check("(i) so the hoop takes its place, not one above it", hoop.position.y < mark.global_position.y, "hoop from %.2f, mark at %.2f" % [hoop.position.y, mark.global_position.y])


func _apart() -> void:
	_offer(FULL_LOCK)
	var waves: Array[Array] = []
	var came: Array[Vector3] = []
	for i in Overtime.MAX_RINGS:
		_ctx.spawner.landed.clear()
		_t.check("(j) the bell rings for a full crew", _bell.ring())
		var spots := _ctx.spawner.landed.duplicate()
		spots.sort()
		waves.append(spots)
		came.append(_ctx.spawner.elites[-1].global_position)
	_t.eq("(j) a wave is its crew and the elite", waves[0].size(), 5)
	for i in range(1, waves.size()):
		var same := waves[i].size() == waves[0].size()
		for k in mini(waves[i].size(), waves[0].size()):
			var spot: Vector3 = waves[i][k]
			same = same and spot.distance_to(waves[0][k]) < 0.01
		_t.check("(j) wave %d lands on the spots of the first" % (i + 1), same, "%s, first %s" % [waves[i], waves[0]])
	for pair: Array in [[0, 1], [0, 2], [1, 2]]:
		var far := came[pair[0]].distance_to(came[pair[1]])
		_t.check("(j) elites %d and %d land apart" % [pair[0] + 1, pair[1] + 1], far >= ELITES_APART_M, "%.1f m" % far)


func _changed() -> void:
	var usual := _ctx.build
	var build := Changing.new()
	build.look = _carried
	_ctx.build = build
	_offer()
	await _ticks(2)
	build.change = "new"
	await _ticks(SHOWN_SOON)
	_t.eq("(l) the bell shows what changed", _carried(), {"bell": ["new one", "new three", "new two"]})
	_ring_to(Vector3(40.0, 0.0, 0.0))
	_ring_to(Vector3(-40.0, 0.0, 0.0))
	_ctx.spawner.elites[0].fall()
	await _ticks(SETTLES)
	build.change = "newer"
	await _ticks(SHOWN_SOON)
	_t.eq("(l) so do the pot, an elite and the bell, each its own", _carried(), {"pot": ["newer one"], "elite 2": ["newer two"], "bell": ["newer three"]})
	_ctx.spawner.elites[1].fall()
	await _ticks(SETTLES)
	build.change = "last"
	_t.check("(l) the pot pays right after a change", _bell.cash() and build.paid == [2], str(build.paid))
	_t.eq("(l) and its hoops showed that first", build.seen_at_payment, {"pot": ["last one", "last two"]})
	_offer()
	_ring_to(Vector3(40.0, 0.0, 0.0))
	_ring_to(Vector3(-40.0, 0.0, 0.0))
	_ctx.spawner.elites[1].fall()
	build.change = "late"
	await _ticks(SETTLES)
	_t.eq("(l) no prize trades hoops when the second elite falls first", _carried(), {"pot": ["late two"], "elite 1": ["late one"], "bell": ["late three"]})
	_ctx.build = usual


func _edges() -> void:
	_offer()
	var cords := _bell.find_children("OvertimeCord*", "MeshInstance3D", true, false).filter(func(cord: Node) -> bool:
		return not cord.get_parent().is_queued_for_deletion())
	_t.eq("(k) a cord a ring", cords.size(), Overtime.MAX_RINGS)
	for cord: MeshInstance3D in cords:
		_t.check("(k) %s has a dark edge" % cord.name, cord.get_children().any(_edges_it.bind(cord.mesh.get_aabb().size)))


# Only its far sides are drawn: a whole dark box would hide the cord.
func _edges_it(node: Node, cord: Vector3) -> bool:
	var edge := node as MeshInstance3D
	if edge == null or not edge.visible:
		return false
	var mat := edge.material_override as StandardMaterial3D
	var wide := edge.transform * edge.mesh.get_aabb()
	return mat != null and mat.albedo_color.is_equal_approx(Palette.CHARCOAL) and mat.cull_mode == BaseMaterial3D.CULL_FRONT \
		and wide.size.x > cord.x and wide.size.y > cord.y


func _tied_soon() -> Array:
	await _ticks(SETTLES)
	var prizes := _tied().keys()
	prizes.sort()
	return prizes


# The cords in sight, by the prize in the hoop at one end. The other end has to be at the pot.
func _tied() -> Dictionary:
	var tied := {}
	var pot := _bell.prop_at("pot")
	for node in _bell.find_children("OvertimeCord*", "MeshInstance3D", true, false):
		var cord := node as MeshInstance3D
		if not cord.is_visible_in_tree():
			continue
		var half := cord.global_basis.z * 0.5
		var ends: Array[Vector3] = [cord.global_position - half, cord.global_position + half]
		var prize := "no hoop"
		for hoop in _seen():
			for i in 2:
				var mouth := ends[1 - i]
				if ends[i].distance_to(hoop.global_position) < 0.1 and Vector2(mouth.x - pot.x, mouth.z - pot.z).length() < 0.1:
					prize = _prize_in(hoop)
		var mat := cord.material_override as StandardMaterial3D
		tied[prize] = "brass" if mat.albedo_color.is_equal_approx(Palette.BRASS) else str(mat.albedo_color)
	return tied


# Rings, and has the new elite stand there.
func _ring_to(at: Vector3) -> void:
	_t.check("the bell rings", _bell.ring())
	_ctx.spawner.elites[-1].global_position = at


func _seen() -> Array[MeshInstance3D]:
	var seen: Array[MeshInstance3D] = []
	for node in _bell.find_children("OvertimeHoop*", "MeshInstance3D", true, false):
		var hoop := node as MeshInstance3D
		if hoop.is_visible_in_tree():
			seen.append(hoop)
	return seen


func _prize_in(hoop: MeshInstance3D) -> String:
	var names: Array[String] = []
	for prize: MeshInstance3D in hoop.get_children():
		names.append(prize.mesh.resource_name)
	names.sort()
	return " ".join(names)


# The prizes in sight, by what their hoop hangs over.
func _carried() -> Dictionary:
	var places := {"bell": _bell.prop_at("bell"), "pot": _bell.prop_at("pot")}
	for i in _ctx.spawner.elites.size():
		places["elite %d" % (i + 1)] = _ctx.spawner.elites[i].global_position
	var carried := {}
	for hoop in _seen():
		var nearest := ""
		var least := INF
		for place: String in places:
			var spot: Vector3 = places[place]
			var far := Vector2(spot.x - hoop.global_position.x, spot.z - hoop.global_position.z).length()
			if far < least:
				least = far
				nearest = place
		var there: Array = carried.get_or_add(nearest, [])
		there.append(_prize_in(hoop))
		there.sort()
	return carried


func _music() -> void:
	var ctx := Context.new()
	ctx.events = _ctx.events
	var audio := Audio.new()
	root.add_child(audio)
	audio.setup(ctx)
	audio.ace = AceSequencer.new("")
	_offer()
	_t.check("two rings for the music", _bell.ring() and _bell.ring())
	_t.eq("(e) the music counts the rings", audio.set_room(0)["overtime_ring"], 2)
	_hit(5.0)
	_t.eq("(e) a spill ends its count", audio.set_room(0)["overtime_ring"], 0)


func _pair_changed() -> void:
	var usual := _ctx.build
	var build := Changing.new()
	_ctx.build = build
	_offer()
	await _ticks(SETTLES)
	var alone := _row_m()
	for mesh_m: float in [0.2, 5.0, 0.0]:
		build.active_m = mesh_m
		build.change = "new"
		await _ticks(SHOWN_SOON + SETTLES)
		var aside := 0.0
		var edge_m := 0.0
		for hoop in _seen():
			for prize: MeshInstance3D in hoop.get_children():
				if prize.mesh.resource_name == "new three":
					aside = prize.position.x
				elif prize.mesh.resource_name == "active":
					edge_m = _edge_of(prize).get_shader_parameter("wide") * prize.scale.x
		var pair := mesh_m > 0.0
		_t.check("(l) the first hangs %s" % ("aside of a third of %.1f m" % mesh_m if pair else "in the middle again"), aside > 0.8 if pair else is_zero_approx(aside), str(aside))
		_t.check("(l) and the row is %s" % ("wider" if pair else "as it was"), _row_m() > alone + 0.5 if pair else absf(_row_m() - alone) < 0.01, "%.2f m, alone %.2f m" % [_row_m(), alone])
		if pair:
			_t.check("(l) and the edge is as wide as ever", is_equal_approx(edge_m, Overtime.PRIZE_EDGE_M), "%.3f m" % edge_m)
			_clear_row("after a change")
	_ctx.build = usual


func _pair_over_a_head() -> void:
	var usual := _ctx.build
	var build := Changing.new()
	_ctx.build = build
	_offer()
	for at: Vector3 in [Vector3(40.0, 0.0, 0.0), Vector3(-40.0, 0.0, 0.0), Vector3(0.0, 0.0, 40.0)]:
		_ring_to(at)
	await _ticks(SETTLES)
	build.active_m = 1.0
	build.change = "new"
	await _ticks(SHOWN_SOON)
	var crown := _ctx.spawner.elites[2].get_node("Crown") as MeshInstance3D
	var head := (crown.global_transform * crown.mesh.get_aabb()).end.y
	var low := {}
	for hoop in _seen():
		var outer := hoop.mesh.get_aabb().end.x
		low[_prize_in(hoop)] = (hoop.global_transform * (Vector3.LEFT * outer)).y
		if hoop.get_child_count() < 3:
			continue
		for prize: MeshInstance3D in hoop.get_children():
			var box := prize.mesh.get_aabb()
			var within := prize.transform * box
			_t.check("(n) the hoop is as wide as %s" % prize.name, maxf(-within.position.x, within.end.x) <= outer, "%s in %.2f m" % [within, outer])
			var foot := (prize.global_transform * box).position.y
			_t.check("(n) %s is clear of the head" % prize.name, foot > head, "from %.2f, head to %.2f" % [foot, head])
	var pair: float = low.get("active core new three", -INF)
	_t.check("(n) a wide hoop hangs no lower than a narrow one", pair > low.get("new one", INF) - 0.01, str(low))
	_ctx.build = usual


# What draws the dark edge of a prize: whole copies of the same shape all round it.
func _edge_of(prize: MeshInstance3D) -> ShaderMaterial:
	var edge := prize.get_node_or_null("Edge") as MultiMeshInstance3D
	if edge == null or edge.multimesh.mesh != prize.mesh or edge.multimesh.instance_count < 8:
		return null
	return edge.material_override as ShaderMaterial


func _room() -> void:
	var usual := _ctx.build
	var build := Shaped.new()
	build.nth = 1
	_ctx.build = build
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.make_current()
	_offer()
	var places := {"bell": _bell.prop_at("bell"), "pot": _bell.prop_at("pot")}
	await _clear_from_all_sides(eye, "the bell on flat ground", places["bell"])
	var level := _lowest()
	# Behind both props the ground goes up past the row.
	_ctx.terrain.slope_from = absf(places["bell"].x) + 1.0
	_ctx.terrain.slope_m = 9.0
	await _clear_from_all_sides(eye, "the bell at a slope", places["bell"])
	_ctx.terrain.slope_from = INF
	await _ticks(SETTLES)
	_t.check("(o) the row comes down again", absf(_lowest() - level) < 0.1, "%.2f m, before %.2f m" % [_lowest(), level])
	# The rest of the row is tipped now, and so is the hoop of an elite between a rock and a slope.
	var cliff := _rock(places["bell"] + Vector3(0.0, 0.0, 8.0))
	_ring_to(places["bell"] + Vector3(0.0, 0.0, 100.0))
	var crag := _rock(places["bell"] + Vector3(-5.0, 0.0, 100.0))
	_ctx.terrain.slope_from = absf(places["bell"].x) + 1.0
	await _clear_from_all_sides(eye, "the tipped bell and an elite", places["bell"])
	_ring_to(places["bell"] + Vector3(0.0, 0.0, 60.0))
	_ring_to(places["bell"] + Vector3(0.0, 0.0, 30.0))
	await _clear_from_all_sides(eye, "three tipped hoops over elites", places["bell"] + Vector3(0.0, 0.0, 60.0))
	_ctx.terrain.slope_from = INF
	cliff.free()
	crag.free()
	await _leaning(eye)
	_offer()
	for i in Overtime.MAX_RINGS:
		_ring_to(Vector3(0.0, 0.0, 200.0 + 30.0 * i))
	for i in Overtime.MAX_RINGS:
		_ctx.spawner.elites[i].fall()
	await _ticks(SETTLES)
	var rock := _rock(places["pot"] + Vector3(0.0, 0.0, 7.0))
	await _clear_from_all_sides(eye, "the pot at a rock", places["pot"])
	_ctx.terrain.slope_from = absf(places["pot"].x) + 1.0
	await _clear_from_all_sides(eye, "the pot between a rock and a slope", places["pot"])
	_ctx.terrain.slope_from = INF
	rock.free()
	_offer()
	_ring_to(Vector3(0.0, 0.0, 40.0))
	await _ticks(SETTLES)
	var hoop: MeshInstance3D = _seen().filter(func(one: MeshInstance3D) -> bool: return one.global_position.z > 30.0)[0]
	_ring_to(hoop.global_position)
	await _ticks(SETTLES)
	var other := AABB(_ctx.spawner.elites[1].global_position, Vector3.ZERO).grow(1.0)
	_t.check("(o) no hoop hangs in another elite", not _boxes(hoop).any(other.intersects), "%s, elite %s" % [_boxes(hoop), other])
	eye.free()
	_ctx.build = usual


# How far the hoops go to and fro in six seconds, once they have settled. One move to a better place is none.
func _travel() -> float:
	await _ticks(SETTLES)
	var hoops := _seen()
	var before := hoops.map(func(hoop: MeshInstance3D) -> Vector3: return hoop.global_position)
	var start := before.duplicate()
	var far := 0.0
	for tick in 360:
		await _ticks(1)
		for i in hoops.size():
			far += hoops[i].global_position.distance_to(before[i])
			before[i] = hoops[i].global_position
	for i in hoops.size():
		far -= hoops[i].global_position.distance_to(start[i])
	return far


# A mast as it stands in a yard: drawn, but without a body.
func _mast(at: Vector3, wide: float, on: Node = root) -> MeshInstance3D:
	var mast := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(wide, 22.0, wide)
	mast.mesh = box
	# Without a screen the renderer knows no size of a mesh.
	mast.custom_aabb = box.get_aabb()
	on.add_child(mast)
	mast.global_position = at
	return mast


func _posts() -> void:
	var usual := _ctx.build
	_ctx.build = Shaped.new()
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.make_current()
	_offer()
	var place := _bell.prop_at("bell")
	for turn in 8:
		var way := Vector3(sin(TAU * turn / 8.0), 0.0, cos(TAU * turn / 8.0))
		eye.position = place + way * 20.0 + Vector3.UP * 3.5
		await _ticks(SETTLES)
		var usual_at := _seen()[0].global_position
		var inside := _mast(place + Vector3(-6.4, 0.0, 2.9), 5.4)
		await _ticks(SETTLES)
		var box := inside.global_transform * inside.mesh.get_aabb()
		var stuck := _seen().filter(func(hoop: MeshInstance3D) -> bool: return _boxes(hoop).any(box.intersects))
		_t.check("(p) no hoop hangs in a mast without a body, seen from side %d" % turn, stuck.is_empty(), str(stuck))
		inside.free()
		var post := _mast(place + way * 6.0, 2.3)
		await _ticks(SETTLES)
		box = post.global_transform * post.mesh.get_aabb()
		var moved := _seen()[0].global_position - usual_at
		var hidden := 0
		for hoop in _seen():
			for thing: AABB in _boxes(hoop).slice(1):
				hidden += int(box.intersects_segment(eye.position, thing.get_center()) != null)
		_t.check("(p) a post hides one prize of the row at the most, seen from side %d" % turn, hidden <= 1, "%d, moved %s" % [hidden, moved])
		_t.check("(p) and the row is still by its bell", moved.length() < 6.5, str(moved))
		post.free()
		await _ticks(SETTLES)
		_t.check("(p) without them the row hangs as usual", _seen()[0].global_position.distance_to(usual_at) < 0.1, "%s, %s" % [_seen()[0].global_position, usual_at])
		var giant := CharacterBody3D.new()
		giant.collision_layer = 0
		root.add_child(giant)
		_mast(place + way * 6.0, 2.3, giant)
		await _ticks(MOVES)
		_t.check("(p) what walks by is no post", _seen()[0].global_position.distance_to(usual_at) < 0.1, str(_seen()[0].global_position))
		giant.free()
		var cable := _mast(place + way * 6.0, 2.3)
		var line := ImmediateMesh.new()
		line.surface_begin(Mesh.PRIMITIVE_LINES)
		line.surface_add_vertex(Vector3(-1.0, -11.0, 0.0))
		line.surface_add_vertex(Vector3(1.0, 11.0, 1.0))
		line.surface_end()
		cable.mesh = line
		await _ticks(MOVES)
		_t.check("(p) nor is the player's own cable", _seen()[0].global_position.distance_to(usual_at) < 0.1, str(_seen()[0].global_position))
		cable.free()
	await _by_two_posts(eye)
	eye.free()
	_ctx.build = usual


# A tower and a pier close together, as they stand at the pot of the first park's yard. From no side do they hide a prize.
func _by_two_posts(eye: Camera3D) -> void:
	var place := _bell.prop_at("bell")
	var tower := _mast(place + Vector3(-3.7, 0.0, 5.6), 5.4)
	var pier := _mast(place + Vector3(-3.7, 0.0, 2.6), 2.3)
	for turn in 8:
		eye.position = place + Vector3(sin(TAU * turn / 8.0), 0.0, cos(TAU * turn / 8.0)) * 18.0 + Vector3.UP * 3.5
		await _ticks(2 * SETTLES)
		var hidden: Array[String] = []
		for hoop in _seen():
			for thing: AABB in _boxes(hoop).slice(1):
				for post: MeshInstance3D in [tower, pier]:
					if (post.global_transform * post.mesh.get_aabb()).intersects_segment(eye.position, thing.get_center()) != null:
						hidden.append(hoop.name)
		_t.check("(p) a tower and a pier hide no prize, seen from side %d" % turn, hidden.is_empty(), str(hidden))
		_t.check("(p) and no hoop comes into its neighbour, seen from side %d" % turn, _least_gap() > 0.0, "%.2f m" % _least_gap())
	# A ring takes one hoop away. The others stay clear while they find their new places.
	var astray := 0.0
	for turn in 8:
		_offer()
		eye.position = place + Vector3(sin(TAU * turn / 8.0), 0.0, cos(TAU * turn / 8.0)) * 18.0 + Vector3.UP * 3.5
		await _ticks(2 * SETTLES)
		var still := _seen().slice(0, -1)
		_ring_to(Vector3(0.0, 0.0, 200.0))
		var start := PackedVector3Array(still.map(func(hoop: MeshInstance3D) -> Vector3: return hoop.global_position))
		var before := start.duplicate()
		var far: Array[float] = [0.0, 0.0]
		for tick in SETTLES:
			await _ticks(1)
			for i in still.size():
				var now: Vector3 = still[i].global_position
				far[i] += now.distance_to(before[i])
				before[i] = now
		for i in still.size():
			astray = maxf(astray, far[i] - before[i].distance_to(start[i]))
		# The elite leaves, and its hoop comes back to a row that hangs aside.
		_ctx.spawner.elites[0].free()
		_ctx.spawner.elites.clear()
		await _ticks(2 * SETTLES)
		_t.check("(p) a hoop that comes back stays clear of its neighbour, seen from side %d" % turn, _seen().size() == 3 and _least_gap() > 0.0, "%d hoops, %.2f m" % [_seen().size(), _least_gap()])
	# The row closing up may cost a little way, a swing back to the usual places and out again costs 8 m.
	_t.check("(p) after a ring the hoops that stay do not swing back first", astray < 4.0, "%.2f m astray" % astray)
	tower.free()
	pier.free()


# Between two hoops of the one row in sight.
func _least_gap() -> float:
	var apart := _seen()
	var least := INF
	for i in apart.size() - 1:
		var one := apart[i]
		var next := apart[i + 1]
		least = minf(least, (next.global_position - one.global_position).length() - (one.mesh.get_aabb().end.x + next.mesh.get_aabb().end.x) * one.global_basis.x.length())
	return least


# For how many of so many ticks it looks for room.
func _searches(ticks: int) -> int:
	var busy := 0
	for tick in ticks:
		await _ticks(1)
		busy += int(_bell.looks_for_room())
	return busy


func _still() -> void:
	var usual := _ctx.build
	_ctx.build = Shaped.new()
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.make_current()
	_offer()
	var place := _bell.prop_at("bell")
	eye.position = place + Vector3(0.0, 3.5, 16.0)
	await _ticks(SETTLES)
	for hoop in _seen():
		var ring := hoop.mesh.get_aabb().size
		_t.check("(o) %s is no deeper than a round one" % hoop.name, ring.z < 2.0 * Overtime.HOOP_OUTER_M + 0.01, str(ring))
	var rock := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 14.0, 6.0)
	shape.shape = box
	rock.add_child(shape)
	root.add_child(rock)
	var restless: Array[String] = []
	for turned: float in [0.0, 0.2]:
		rock.rotation.y = turned
		for step in 8:
			rock.position = place + Vector3.UP * 2.0 - rock.basis.z * (4.5 + 0.2 * step)
			var far: float = await _travel()
			if far > 0.1:
				restless.append("turned %.1f, %.1f m: %.1f m" % [turned, 4.5 + 0.2 * step, far])
	_t.check("(o) a row at the edge of a rock hangs still", restless.is_empty(), str(restless))
	box.size = Vector3.ONE * 80.0
	rock.position = place
	var lost: float = await _travel()
	_t.check("(o) and so does one without room anywhere", lost < 0.1, "%.2f m" % lost)
	_t.check("(o) and does not search again and again", await _searches(120) == 0)
	eye.position += Vector3.RIGHT * 2.0
	# Six heights, a hoop a tick.
	var ticks: int = await _searches(60)
	_t.check("(o) but once when the player has moved, a hoop a tick", ticks >= 6 * _seen().size() - 1 and ticks <= 6 * _seen().size(), "%d ticks for %d hoops" % [ticks, _seen().size()])
	rock.free()
	eye.free()
	_ctx.build = usual


# A wall just beside a tipped hoop, where the prizes lean to.
func _leaning(eye: Camera3D) -> void:
	_offer()
	_ring_to(Vector3(0.0, 0.0, 200.0))
	_ring_to(Vector3(0.0, 0.0, 60.0))
	eye.position = Vector3(0.0, 3.5, 80.0)
	await _ticks(SETTLES)
	var hoop: MeshInstance3D = _seen().filter(func(one: MeshInstance3D) -> bool: return absf(one.global_position.z - 60.0) < 20.0)[0]
	var beside := hoop.mesh.get_aabb().end.x * Overtime.HOOP_ON_ELITE + 0.3
	var wall := _rock(hoop.global_position + Vector3.LEFT * beside, Vector3(0.2, 30.0, 14.0))
	await _ticks(SETTLES)
	_t.check("(o) no prize of a tipped hoop leans into a wall", not hoop.get_children().any(_in_something) and not _in_something(hoop), str(hoop.global_position))
	wall.free()


func _rock(at: Vector3, size := Vector3(6.0, 14.0, 6.0)) -> StaticBody3D:
	var rock := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	rock.add_child(shape)
	root.add_child(rock)
	rock.position = at
	return rock


func _clear_from_all_sides(eye: Camera3D, where: String, place: Vector3) -> void:
	for turn in 8:
		eye.position = place + Vector3(sin(TAU * turn / 8.0), 0.0, cos(TAU * turn / 8.0)) * 16.0 + Vector3.UP * 3.5
		await _ticks(SETTLES if turn == 0 else MOVES)
		var stuck: Array[String] = []
		for hoop in _seen():
			for part: MeshInstance3D in [hoop] + hoop.get_children():
				if _in_something(part):
					stuck.append("%s of %s" % [part.name, hoop.name])
		_t.check("(o) %s, seen from side %d: every hoop and prize is clear" % [where, turn], stuck.is_empty(), str(stuck))


func _in_something(part: MeshInstance3D) -> bool:
	var box := part.mesh.get_aabb()
	for i in 8:
		var corner := part.global_transform * box.get_endpoint(i)
		if corner.y < _ctx.terrain.height(corner.x, corner.z):
			return true
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = box.size * part.global_basis.get_scale()
	query.shape = shape
	query.transform = Transform3D(part.global_basis.orthonormalized(), part.global_transform * box.get_center())
	return not root.world_3d.direct_space_state.intersect_shape(query, 1).is_empty()


func _boxes(hoop: MeshInstance3D) -> Array[AABB]:
	var boxes: Array[AABB] = [hoop.global_transform * hoop.mesh.get_aabb()]
	for prize: MeshInstance3D in hoop.get_children():
		boxes.append(prize.global_transform * prize.mesh.get_aabb())
	return boxes


func _lowest() -> float:
	return _seen().map(func(hoop: MeshInstance3D) -> float: return hoop.global_position.y).min()


# From the middle of the first hoop in sight to that of the last.
func _row_m() -> float:
	var spots := _seen().map(func(hoop: MeshInstance3D) -> float: return hoop.global_position.dot(_along()))
	return spots.max() - spots.min()


func _outlines() -> void:
	var usual := _ctx.build
	var build := Shaped.new()
	_ctx.build = build
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.make_current()
	for nth in 2 * ActiveOffers.SHAPES.size():
		build.nth = nth
		_offer()
		await _seen_from_all_sides(eye, "bell", 5)
		_ring_to(Vector3(40.0, 0.0, 200.0))
		# Now the two that are left are tipped.
		await _seen_from_all_sides(eye, "bell", 4)
		for i in Overtime.MAX_RINGS - 1:
			_ring_to(Vector3(40.0, 0.0, 200.0))
		for of: int in [0, 2, 1]:
			_ctx.spawner.elites[of].fall()
		await _seen_from_all_sides(eye, "pot", 5)
	eye.free()
	_ctx.build = usual


# From a ball's camera, before and behind the row and aslant, near and far, looking straight at it or past it.
func _seen_from_all_sides(eye: Camera3D, thing: String, prizes: int) -> void:
	for view: Vector3 in [Vector3(0.0, 12.0, 0.4), Vector3(0.8, 16.0, -0.4), Vector3(PI, 25.0, 0.0)]:
		eye.position = _bell.prop_at(thing) + Vector3(sin(view.x), 0.0, cos(view.x)) * view.y + Vector3.UP * 3.5
		eye.look_at(_bell.prop_at(thing) + Vector3.UP * 4.0)
		eye.global_rotate(Vector3.UP, view.z)
		await _ticks(MOVES)
		var wrong: Array[String] = []
		# At four moments of one sway.
		for moment in 4:
			await _ticks(roundi(TAU / Overtime.HOOP_SWAYS * Engine.physics_ticks_per_second / 4.0))
			wrong.append_array(_badly_seen(eye, thing, prizes))
		_t.check("(m) shapes %d, %d over the %s, from %.0f m at %.1f: all broad side on, none covers another" % [(_ctx.build as Shaped).nth, prizes, thing, view.y, view.x],
			wrong.is_empty(), str(wrong))


func _badly_seen(eye: Camera3D, thing: String, prizes: int) -> Array[String]:
	var wrong: Array[String] = []
	var names: Array[String] = []
	var hulls: Array[PackedVector2Array] = []
	for hoop in _seen():
		# An elite's hoop is not in the row.
		if hoop.global_position.distance_to(_bell.prop_at(thing)) > 30.0:
			continue
		for prize: MeshInstance3D in hoop.get_children():
			var box := prize.mesh.get_aabb()
			var corners := PackedVector2Array()
			for i in 8:
				corners.append(eye.unproject_position(prize.global_transform * box.get_endpoint(i)))
			names.append("%s of %s" % [prize.name, hoop.name])
			hulls.append(Geometry2D.convex_hull(corners))
			var thin := Vector3.ZERO
			thin[box.size.min_axis_index()] = 1.0
			var way := (eye.global_position - prize.global_position) * Vector3(1.0, 0.0, 1.0)
			if absf((prize.global_basis * thin).normalized().dot(way.normalized())) < BROAD:
				wrong.append("%s is narrow" % names[-1])
			for i in 8:
				var near := hoop.global_transform.affine_inverse() * prize.global_transform * box.get_endpoint(i)
				near = Vector3(near.x, 0.0, hoop.mesh.get_aabb().end.z)
				if corners[i].y > eye.unproject_position(hoop.global_transform * near).y:
					wrong.append("the rim crosses %s" % names[-1])
					break
			for other in hulls.size() - 1:
				if not Geometry2D.intersect_polygons(hulls[-1], hulls[other]).is_empty():
					wrong.append("%s and %s" % [names[-1], names[other]])
	if hulls.size() != prizes:
		wrong.append("%d prizes" % hulls.size())
	return wrong


func _ram() -> void:
	_offer()
	var at := _bell.prop_at("bell")
	# Away from the pot and the sluice.
	var out := Vector3(at.x, 0.0, at.z).normalized()
	await _roll(at)
	_t.eq("(b) a ram rings the bell", _bell.rings, 1)
	await _roll(at + out * (Overtime.BELL_CLEAR_M - 1.0))
	await _roll(at)
	_t.eq("(b) a bounce off it does not ring again", _bell.rings, 1)
	await _roll(at + out * (Overtime.BELL_CLEAR_M + 1.0))
	await _roll(at)
	_t.eq("(b) a ram from farther off does", _bell.rings, 2)


# The ball is there for longer than the bell's own pause between two touches.
func _roll(to: Vector3) -> void:
	_ctx.player.at = to
	await _ticks(ceili((Overtime.TOUCH_GAP_S + 0.1) * Engine.physics_ticks_per_second))


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
