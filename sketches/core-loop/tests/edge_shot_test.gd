extends SceneTree

const Game := preload("res://src/game.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const Sticky := preload("res://src/combat/sticky.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const Roster := preload("res://src/combat/roster.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Flipper := preload("res://src/combat/ramp_flipper.gd")
const T := preload("res://tests/support/t.gd")

# What the crosshair touches is what the shot hits. The aim ray meets a machine's whole solid body, so a bolt sent at
# the outer edge of its low parts lands there too, from the front, the side and behind, at 60, 90 and 120 Hz, once and
# on the part. A bolt past the edge misses. A weak point the bolt would reach behind a part still gets it. Bombs
# touch the same parts. The deflector's shield is not one of them.
# The parts only add: what the round body and the weak points caught before is still a hit, however far the drawn body
# has turned away from its solid parts.
# Planted faults: --plant-small-body shrinks the round body, --plant-no-parts forgets the parts, --plant-wide-parts makes every part wider than it is drawn.

const RATES := [60, 90, 120]
const HIGH := 400.0
const INSIDE := 0.06
const OUTSIDE := 0.3
const AWAY := 9.0
const THIN := {"speed": 190.0, "radius": 0.25}
const FAT := {"speed": 110.0, "radius": 0.55}
const SIDES := {"front": Vector3.BACK, "behind": Vector3.FORWARD, "side": Vector3.RIGHT}

# Solid parts a machine mounts by itself, in the same rows as Footprint.PARTS.
const OWN_PARTS := {"ramp_flipper": [[Flipper.FLAP_CENTER, Flipper.FLAP_SIZE], [Flipper.FLAP_FRONT_CENTER, Flipper.FLAP_FRONT_SIZE]]}

const TURNED := ["plated_brute", "ballast_heavy", "prop_crew", "drill_crew"]

var _game
var _t: T
var _bolts
var _hits: Array = []
var _hash := SpatialHash.new()


func _initialize() -> void:
	_t = T.new("edge_shot_test")
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_game.ctx.calm = true
	_bolts = Bolts.new()
	root.add_child(_bolts)
	_bolts.setup()
	_bolts.set_physics_process(false)
	_bolts.on_hit = func(_bolt: Dictionary, enemy: Node3D, point: Vector3, part: String) -> void: _hits.append([enemy, point, part])
	for kind: String in Footprint.PARTS:
		if kind in Rogue.ROWS:
			for factor: float in [Rogue.SCALE_MIN, Rogue.SCALE_MAX]:
				var rogue = _game.ctx.spawner.spawn_enemy(kind, Vector3.UP * HIGH)
				rogue.fit_site(Rogue.SITE_FULL_M * factor)
				await _edges("%s x%.2f" % [kind, factor], rogue)
		elif PackMuster.governs(kind) and Roster.is_world_kind(kind):
			for lead in [false, true]:
				var rank := PackMuster.ranks([kind])[0] if lead else PackMuster.recruit(kind)
				await _edges(kind + (" leader" if lead else " crew"), _game.ctx.spawner.muster(rank, Vector3.UP * HIGH))
		else:
			await _edges(kind, _game.ctx.spawner.spawn_enemy(kind, Vector3.UP * HIGH))
	await _grown_in_the_list()
	await _weak_point_first()
	for kind: String in TURNED:
		for degrees: int in [0, 110, 180]:
			await _nothing_lost(kind, degrees)
	await _bomb_on_a_corner()
	await _flap_laid_down()
	var dish = _game.ctx.spawner.spawn_enemy("deflector", Vector3.UP * HIGH)
	_t.check("the deflector's shield is no low part", dish.part_boxes.is_empty() and dish.body_reach == 0.0, "")
	dish.free()
	_bolts.free()
	_game.free()
	quit(_t.verdict())


func _stand(machine: Node3D) -> void:
	machine.set_physics_process(false)
	machine.set_process(false)
	machine.global_transform = Transform3D(Basis(Vector3.UP, 0.7).scaled(machine.scale), Vector3(0.0, HIGH, 0.0))
	if T.plant_active("--plant-no-parts"):
		machine.set_parts([] as Array[AABB], [] as Array[bool], 0.0)
	if T.plant_active("--plant-wide-parts"):
		machine.set_parts(_wider(machine.part_boxes), machine.part_drums, machine.body_reach + 1.0)
	_hash.clear()
	_hash.insert(machine)
	await physics_frame
	await physics_frame


func _wider(boxes: Array[AABB]) -> Array[AABB]:
	var out: Array[AABB] = []
	for box in boxes:
		out.append(box.grow(0.6))
	return out


# The outermost place of the low parts to one side as seen along `look`, with the half width of what is drawn there.
# All in the machine's own space.
func _outer(kind: String, half_height: float, factor: float, across: Vector3) -> Dictionary:
	var best := {"far": -INF}
	for part in Footprint.PARTS[kind] + OWN_PARTS.get(kind, []):
		var half: Vector3 = Vector3(part[1].x, part[1].y * 0.5, part[1].x) if part[1] is Vector2 else part[1] * 0.5
		var at: Vector3 = part[0] * factor - Vector3.UP * half_height
		var far: float = at.dot(across) + (half * factor).dot(across.abs())
		if far > best["far"]:
			best = {"far": far, "at": at}
	return best


func _edges(label: String, machine: Node3D) -> void:
	await _stand(machine)
	var space := machine.get_world_3d().direct_space_state
	var kind: String = machine.kind
	var factor: float = machine.site_scale if kind in Rogue.ROWS else 1.0
	var own: float = machine.half_height / machine.body_size
	var size: float = machine.scale.x
	var reach: float = machine.body_reach
	var tip := machine.global_position + Vector3.RIGHT * (reach + 0.05)
	_t.check(label + ": the candidate list reaches its furthest corner", machine in _hash.query_line(tip, tip, 0.1), "%.2f m" % reach)
	for side: String in SIDES:
		var look: Vector3 = -SIDES[side]
		for hand: float in [1.0, -1.0]:
			var across := look.cross(Vector3.UP).normalized() * hand
			var edge := _outer(kind, own, factor, across)
			var middle: Vector3 = (edge["at"] as Vector3) - across * (edge["at"] as Vector3).dot(across) - look * (edge["at"] as Vector3).dot(look)
			var on: Vector3 = middle + across * (float(edge["far"]) - INSIDE / size)
			var past: float = maxf(float(edge["far"]) * size, machine.radius + float(FAT["radius"])) + OUTSIDE
			var off: Vector3 = middle + across * past / size
			var frame := machine.global_transform
			var way := (frame.basis * look).normalized()
			var ray := space.intersect_ray(PhysicsRayQueryParameters3D.create(frame * on - way * AWAY, frame * on + way * AWAY))
			var seen: bool = not ray.is_empty() and ray["collider"] == machine
			var on_part: bool = seen and machine.part_boxes.any(func(box): return box.get_center().is_equal_approx(machine.shape_owner_get_transform(machine.shape_find_owner(ray["shape"])).origin))
			var landed := PackedStringArray()
			var good := true
			var clean := true
			for rate: int in RATES:
				for gun: Dictionary in [THIN, FAT]:
					var hits := _shoot(frame * on - way * AWAY, way, gun, rate, space)
					var once: bool = hits.size() == 1 and hits[0][0] == machine and seen
					var gap := (hits[0][1] as Vector3).distance_to(ray["position"]) if once else INF
					# The round body and a weak point keep their own rule for where a bolt lands.
					good = good and once and (not on_part or hits[0][2] != "" or gap < float(gun["radius"]) + Bolts.PART_EDGE + 0.35)
					landed.append("%d at %.2f m%s" % [hits.size(), gap, "" if not once or hits[0][2] == "" else " " + hits[0][2]])
					clean = clean and (_shoot(frame * off - way * AWAY, way, gun, rate, space)).all(func(hit): return hit[2] != "")
			var name := "%s, %s, %s edge" % [label, side, "right" if hand > 0.0 else "left"]
			_t.check(name + ": the aim ray touches it", seen, "%.2f m out" % (float(edge["far"]) * size))
			_t.check(name + ": every bolt lands there once", good, ("a low part, " if on_part else "the round body, ") + ", ".join(landed))
			_t.check(name + ": a bolt beside it misses", clean, "%.2f m out" % past)
	machine.free()


func _shoot(from: Vector3, way: Vector3, gun: Dictionary, rate: int, space: PhysicsDirectSpaceState3D) -> Array:
	_hits.clear()
	_bolts.clear()
	_bolts.fire({"origin": from, "fired_from": from, "dir": way, "speed": gun["speed"], "max_dist": AWAY * 2.0, "damage": 1.0,
		"kind": "arc", "weapon_id": "arc_caster", "radius": gun["radius"], "knock": 0.0, "chain_jumps": 0, "chain_range": 0.0,
		"chain_falloff": 0.0, "color": Color.WHITE, "wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0, "source": "weapon", "bits": 0, "pierce": 1})
	for i in ceili(AWAY * 2.0 / float(gun["speed"]) * rate) + 1:
		_bolts.step(1.0 / rate, space, _hash)
	return _hits.duplicate()


# A machine enters the game's list first and gets its size after. The list still finds it by its boom.
func _grown_in_the_list() -> void:
	var tender = _game.ctx.spawner.spawn_enemy("rogue_tender", Vector3.UP * HIGH)
	var live = _game.combat.spatial_hash
	for factor: float in [Rogue.SCALE_MIN, Rogue.SCALE_MAX]:
		tender.fit_site(Rogue.SITE_FULL_M * factor)
		live.insert(tender)
		tender.track_movement(live)
		var tip: Vector3 = tender.global_position + Vector3.FORWARD * (tender.body_reach + 0.05)
		_t.check("a tender sized x%.2f in the game's own list is found by its boom" % factor, tender in live.query_line(tip, tip, 0.1), "%.2f m" % tender.body_reach)
	tender.free()


# The linker's cable hangs behind its low parts: a bolt whose line reaches the cable cuts it, box in the way or not.
func _weak_point_first() -> void:
	var linker = _game.ctx.spawner.spawn_enemy("linker", Vector3.UP * HIGH)
	await _stand(linker)
	var space: PhysicsDirectSpaceState3D = linker.get_world_3d().direct_space_state
	var weak: Dictionary = linker.weak_points()[0]
	var through := 0
	var kept := true
	for turn in 72:
		for tilt: float in [-0.35, 0.0, 0.35]:
			var way := Vector3(cos(tilt) * cos(TAU * turn / 72.0), sin(tilt), cos(tilt) * sin(TAU * turn / 72.0))
			var from: Vector3 = (weak["at"] as Vector3) - way * 8.0
			if not Footprint.line_hit(linker, from, weak["at"], Bolts.PART_EDGE).is_finite():
				continue
			for rate: int in RATES:
				_bolts_without_parts(linker, true)
				var before := (_shoot(from, way, THIN, rate, space)).map(func(hit): return hit[2])
				_bolts_without_parts(linker, false)
				var after := (_shoot(from, way, THIN, rate, space)).map(func(hit): return hit[2])
				if before == ["cable"]:
					through += 1
					kept = kept and after == ["cable"]
	_t.check("a bolt that reaches the linker's cable through a low part still cuts it", through > 0 and kept, "%d lines through a part" % through)
	linker.free()


# A walking crew turns only its drawn body to the ball. Shots from eight sides over the whole round body and past it.
func _nothing_lost(kind: String, degrees: int) -> void:
	var machine = _game.ctx.spawner.muster(PackMuster.recruit(kind), Vector3.UP * HIGH)
	await _stand(machine)
	machine.reaction_pivot.rotation.y = deg_to_rad(degrees)
	var space: PhysicsDirectSpaceState3D = machine.get_world_3d().direct_space_state
	var middle: Vector3 = machine.global_position
	var radius: float = machine.radius
	var inner := maxf(0.0, machine.half_height - radius)
	var weak: Array = machine.weak_points()
	if T.plant_active("--plant-small-body"):
		machine.radius *= 0.6
	var before := 0
	var lost := 0
	var added := 0
	for side in 8:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * side / 8.0)
		var across := way.cross(Vector3.UP)
		for gun: Dictionary in [THIN, FAT]:
			var reach: float = radius + float(gun["radius"])
			for step in 11:
				for level: float in [-0.7, 0.0, 0.7]:
					var from: Vector3 = middle - way * AWAY + across * reach * (step - 5) * 0.28 + Vector3.UP * machine.half_height * level
					var to: Vector3 = from + way * AWAY * 2.0
					var near := Geometry3D.get_closest_points_between_segments(from, to, middle - Vector3.UP * inner, middle + Vector3.UP * inner)
					var old: bool = near[0].distance_to(near[1]) <= reach - 0.001 or weak.any(func(w): return Geometry3D.get_closest_point_to_segment(w["at"], from, to).distance_to(w["at"]) <= float(w["radius"]) + float(gun["radius"]) - 0.001)
					for rate: int in RATES:
						var hit := not _shoot(from, way, gun, rate, space).is_empty()
						before += 1 if old else 0
						lost += 1 if old and not hit else 0
						added += 1 if hit and not old else 0
	_t.check("%s with its drawn body turned %d degrees: no shot that hit before misses now" % [kind, degrees], before > 0 and lost == 0, "%d hit before, %d of them lost, %d added" % [before, lost, added])
	machine.free()


var _kept: Array[AABB] = []


func _bolts_without_parts(machine: Node3D, off: bool) -> void:
	if off:
		_kept = machine.part_boxes
		machine.part_boxes = [] as Array[AABB]
	else:
		machine.part_boxes = _kept


# The flipper's flap lies on the ground during its strike. A shot at the place where it carried it flies on, and lands again
# once it is back.
func _flap_laid_down() -> void:
	var flipper = _game.ctx.spawner.muster(PackMuster.recruit("ramp_flipper"), Vector3.UP * HIGH)
	await _stand(flipper)
	var space: PhysicsDirectSpaceState3D = flipper.get_world_3d().direct_space_state
	var frame: Transform3D = flipper.global_transform
	var way: Vector3 = (frame.basis * Vector3.FORWARD).normalized()
	var corner: Vector3 = Flipper.FLAP_FRONT_CENTER + Vector3(Flipper.FLAP_FRONT_SIZE.x * 0.5 - INSIDE, 0.0, 0.0) - Vector3.UP * (flipper.half_height / flipper.body_size)
	var landed := []
	for carried: bool in [true, false, true]:
		flipper.carry_flap(carried)
		landed.append(_shoot(frame * corner - way * AWAY, way, THIN, 60, space).size())
	_t.eq("shots at the flap while the flipper carries it, has laid it down, carries it again", landed, [1, 0, 1])
	flipper.free()


# A charge lying against a corner of the prop crew's hull, far outside its round body, goes off on touch.
func _bomb_on_a_corner() -> void:
	var crew = _game.ctx.spawner.muster(PackMuster.ranks(["prop_crew"])[0], Vector3.UP * HIGH)
	await _stand(crew)
	var hull: Array = Footprint.PARTS["prop_crew"][0]
	var corner: Vector3 = hull[0] - Vector3(hull[1].x, 0.0, hull[1].z) * 0.5 - Vector3.UP * (crew.half_height / crew.body_size)
	var away := Vector3(-1.0, 0.0, -1.0).normalized()
	var by: Vector3 = crew.global_transform * (corner + away * 0.24)
	var clear: Vector3 = crew.global_transform * (corner + away * 1.34)
	_t.check("the corner of a prop crew lies outside its round body", by.distance_to(crew.global_position) - crew.radius > Sticky.CONTACT_REACH, "%.2f m" % (by.distance_to(crew.global_position) - crew.radius))
	var sticky = Sticky.new()
	root.add_child(sticky)
	for row in [["against", by, 1], ["well beside", clear, 0]]:
		sticky.clear()
		sticky.drop(row[1], 1.0, 3.0, 5.0, 0.0)
		var gone: Array = sticky.step(1.0 / Engine.physics_ticks_per_second, null, [crew])
		_t.eq("a bomb %s the corner of a prop crew: charges that go off" % row[0], gone.size(), row[2])
	sticky.free()
	crew.free()
