extends Node3D

# The lamps count from the gallery down to the last shift on the floor.
const DamageRule := preload("res://src/core/damage_rule.gd")
const Deck := preload("res://src/combat/caisson_deck.gd")
const Paint := preload("res://src/core/craft_prop_meshes.gd")
const LOW := preload("res://assets/models/world_two/bc_run_lamp_low.glb")
const TALL := preload("res://assets/models/world_two/bc_run_lamp_tall.glb")
const BEAM := preload("res://assets/models/world_two/bc_warning_beam.glb")
const Palette := preload("res://src/core/palette.gd")
const Pool := preload("res://src/combat/caisson_pool.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")
# Each mouth's hood is wide and nearly flat on top, and a ball that came down there stayed. A
# pitched roof this steep lies over it, so a ball rolls off.
const ROOF_DEG := 35.0
const WARN := 1.2
const DANGER := 8.0
const WARM := Color(1.0, 0.52, 0.12)
const LINE_M := 6.0
const LINE_SLACK_M := 1.5
# What clear_view() hid is given back when nobody has asked for it this long, however the fight ended.
const UNASKED_S := 0.1
# Warm lamps round the plate say "here" for as long as it waits to be knocked.
const PLATE_LAMPS := 8
const PLATE_RING := 9.6
# Lamps up each side of the high mouth, from its floor to the way out.
const CLIMB_LAMPS := 7
const TUBE_OUT_S := 0.55
const LAMP_OUT_S := 0.4
const CAGE_OUT_S := 0.4
# The frame over each mouth, metres from the middle of the trough and above its floor. Its shape
# names the way before any lamp does: round goes in, pointed goes high.
const ROUND_CROWN: Array[Vector2] = [Vector2(15, 9), Vector2(13.9, 12.4), Vector2(10.6, 15.4), Vector2(5.7, 17.3), Vector2(0, 18)]
const POINTED_CROWN: Array[Vector2] = [Vector2(15, 9), Vector2(11.25, 13.5), Vector2(7.5, 18), Vector2(3.75, 22.5), Vector2(0, 27)]
# How far up the bowl the water reaches at the start, in metres over its middle. The water itself is only a film.
const POOL_DEEP := 0.9
# It stands round the plate and leaves it bare.
const PLATE_M := 8.7

# A row of dark iron bars lies in the floor from the plate to each mouth, a glass arrow on every one. A
# blow on the plate runs along it: bar after bar jumps and its arrow lights, up to the mouth.
const SEAM_FROM := 10.5
const SEAM_STEP := 2.7
const TRAVEL_S := 0.6
const HOP_S := 0.24
const HOP_M := 1.3
const SWELL_S := 0.4

# Torn strips of canvas hang in the frame of every mouth that gives no answer now: out of use, but nothing a ball need
# brake for. They are only drawn. They are drawn aside when the mouth is lit, and in front of a ball that comes anyway.
const STRIPS := 6
const STRIP_WIDE := 2.1
const STRIP_COLOR := Color(0.36, 0.33, 0.29)
# From the floor to the ragged ends, the longest and the shortest strip.
const STRIP_ENDS := Vector2(0.6, 3.4)
const PART_S := 0.25
const HANG_S := 0.6
# What is left of the curtain's width when it is drawn aside.
const ASIDE := 0.08
# How far outside its mouth and inside it a ball keeps the strips apart. Inside, the lens is still to come after the ball.
const PARTS_NEAR := Vector2(14.0, 26.0)
# From the last blow until he lies still and his lamps are out. So long no card may cover him.
const FALLS_S := 2.0
# Beaten, he is driven on ahead of the ball and comes to lie beside its way, so that whoever broke him sees him go and crash:
# about as far on as the ball gets in this time, and so far beside its line. A blow that no flight gave drives him the least of it.
const LIES_AHEAD_S := 1.3
const LIES_AHEAD := Vector2(16.0, 54.0)
const LIES_ASIDE := 14.0
# Too near counts more than too far: the ball would be past him while he still falls.
const LIES_SHORT_COUNTS := 2.0
# A place is this far from where he was struck. All round the plate they are looked at this far out and this far apart.
const LIES_AWAY_M := Vector2(8.0, 54.0)
const LIES_REACH_M := 72.0
const LIES_STEP_M := 4.0
const LIES_LOOKS := 8
# He keeps this far from the middle of the plate and has this much room round him. No ledge is his floor.
const LIES_FROM_PLATE_M := 15.0
const LIES_ROOM_M := 6.5
const LIES_OVER_PLATE_M := 7.0
# A ball slower than this, or farther from him than that, did not break him by flying into him.
const FLIES_MPS := 6.0
const FLIES_NEAR_M := 12.0
const BALL_ROOM_M := 1.5

var water := Pool.new()
var lamps := []
var lantern: Node3D
var strings := []
var beckons := []
var arches := []
var spills := []
# The solid of the roof over each mouth's hood, in the tubes' order.
var roofs: Array[StaticBody3D] = []
# Per mouth its two half curtains, and how far they hang closed: 1 across the mouth, 0 aside.
var curtains: Array = []
var curtained: Array[float] = []
# False leaves every mouth open, for the proof that the curtains are looked for.
var hangs_curtains := true
# How high the floor that closes the bowl stands, once it rises.
var surface := -INF
# The ball at the last blow, and the way it flew on: nothing of him comes to lie on that.
var _ball_from := Vector3.ZERO
var _ball_way := Vector3.ZERO
# Where there is room for him, and how many places have been looked at.
var _places := PackedVector3Array()
var _looked_at := 0
# INF holds the cards back for good, for the proof that this is noticed.
var falls_s := FALLS_S
var _terrain
var puffs := []
var kicks := []
# Per tube: the bars, their arrows, where each rests, and the seconds since the blow set out (below
# zero while none has).
var seams := []
var _dust := QuadMesh.new()
var _spray := QuadMesh.new()
var deck := Deck.new()
var flash := 0.0
var level := 0.0
var full := 0.0
var dark := -1.0
var falls := []
# The parts clear_view() last looked at, and since when nobody has asked for it.
var _looked: Array = []
var _unasked := 0.0
var _box := BoxMesh.new()
var _glow: StandardMaterial3D
var _iron: StandardMaterial3D
var _globe := SphereMesh.new()


func build(centre: Vector3, ways: Array, terrain, bowl: Vector2) -> void:
	top_level = true
	_terrain = terrain
	global_position = centre
	_glow = Paint.weathered_material(WARM, 0.55, 0.1, 1.0).duplicate()
	Palette.fade_scenery(_glow)
	_glow.distance_fade_min_distance = 6.0
	_glow.distance_fade_max_distance = 11.0
	_iron = Paint.weathered_material(Color(0.28, 0.25, 0.23), 0.7, 0.4).duplicate()
	Palette.fade_scenery(_iron)
	_globe.radius = 0.6
	_globe.height = 1.2
	add_to_group("world_telegraphs")
	add_to_group(ScreenCards.FALLING)
	var bar := BoxMesh.new()
	bar.size = Vector3(4.4, 0.24, SEAM_STEP - 0.35)
	bar.material = _iron
	var arrow := _arrow()
	_make_dust()
	deck.name = "CaissonDeck"
	get_parent().add_child(deck)
	deck.build(centre, bowl.x)
	water.name = "Pool"
	add_child(water)
	full = minf(bowl.y - 0.4, POOL_DEEP)
	water.lay(func(x: float, z: float) -> float: return maxf(terrain.height(x, z), centre.y), PLATE_M, bowl.x - 0.5 - PLATE_M, full)
	level = full
	for i in 7:
		var p := centre + Vector3(0, 0, (36.0 - 5.0 * i) * bowl.x / 40.0)
		p.y = terrain.height(p.x, p.z) + 1.5
		lamps.append(_lamp(p, true, "LastLamp"))
	_last_light()
	for i in PLATE_LAMPS:
		var spot := centre + Vector3.BACK.rotated(Vector3.UP, TAU * (i + 0.5) / PLATE_LAMPS) * PLATE_RING
		spot.y = maxf(terrain.height(spot.x, spot.z), centre.y) + 1.6
		var bulb := _lamp(spot, false, "PlateLamp")
		bulb.visible = false
		beckons.append(bulb)
	for way in ways:
		var lip: Transform3D = way.frame(-way.mouth_m)
		spills.append(_spill(lip, terrain))
		arches.append(_arch(way, terrain, arches.size() == 2))
		curtains.append(_curtain(way, terrain, curtains.size() == 2))
		curtained.append(1.0)
		roofs.append(_roof(way))
		seams.append(_seam(lip.origin, terrain, bar, arrow))
		kicks.append(1.0)
		var puff := []
		for k in 18:
			var foot := lip.origin + lip.basis.x * (k - 8.5) * 1.25 - lip.basis.z * (k % 4)
			foot.y = terrain.height(foot.x, foot.z) + 0.3
			var mote := _mote(self, foot)
			mote.visible = false
			puff.append([mote, foot.y])
		puffs.append(puff)
		var radius := ((lip.origin - centre) * Vector3(1, 0, 1)).length()
		var chain := []
		for j in 12:
			var s: float = -way.mouth_m - 25.0 + j * 5.0
			var f: Transform3D = way.frame(s)
			var pair := []
			for side in [-1.0, 1.0]:
				var p: Vector3 = f.origin + f.basis.x * side * (way.half(s).x - 0.5)
				if s < -way.mouth_m:
					p = centre + way.first.z * (radius - 25.0 + j * 5.0) + f.basis.x * side * (3.5 + j * 1.6)
					p.y = terrain.height(p.x, p.z) + 0.8
				var bulb := _lamp(p, j == 5, "RunLamp")
				bulb.visible = false
				pair.append(bulb)
			chain.append(pair)
		# The high answer's string does not stop at the mouth: it runs on up to the way out.
		if strings.size() == 2:
			chain.append_array(_climb(way, terrain))
		strings.append(chain)


# Two glass bars that meet at the front, so the way on is told by shape.
func _arrow() -> Mesh:
	var glass := _glow.duplicate() as StandardMaterial3D
	Palette.fade_scenery(glass)
	var limb := BoxMesh.new()
	limb.size = Vector3(0.62, 0.36, 2.4)
	var st := SurfaceTool.new()
	for side: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, side * PI / 4.0)
		st.append_from(limb, 0, Transform3D(turn, Vector3(side * 0.75, 0.0, 0.0)))
	st.set_material(glass)
	return st.commit()


func _seam(lip: Vector3, terrain, bar: Mesh, arrow: Mesh) -> Dictionary:
	var line := (lip - global_position) * Vector3(1, 0, 1)
	var on := line.normalized()
	var count := int((line.length() - SEAM_FROM) / SEAM_STEP)
	var rests: Array[Transform3D] = []
	for k in count:
		var ends := []
		for shift: float in [-0.5, 0.5]:
			var p := global_position + on * (SEAM_FROM + (k + 0.5 + shift) * SEAM_STEP)
			p.y = maxf(terrain.height(p.x, p.z), global_position.y)
			ends.append(p)
		# Forward is -Z, and the arrow's point with it.
		rests.append(Transform3D(Basis.looking_at(ends[1] - ends[0], Vector3.UP), (ends[0] + ends[1]) * 0.5))
	var seam := {"rests": rests, "age": -1.0, "bars": _row(bar, count), "arrows": _row(arrow, count)}
	_lay(seam, false)
	return seam


func _row(mesh: Mesh, count: int) -> MultiMesh:
	var row := MultiMesh.new()
	row.transform_format = MultiMesh.TRANSFORM_3D
	row.mesh = mesh
	row.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.name = "FloorSeam"
	node.multimesh = row
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node, true)
	return row


# The blow sets out from the plate for this mouth.
func send(index: int) -> void:
	seams[index].age = 0.0


# Whether the seventh lamp's cage is drawn, and lit.
func cage_shown() -> bool:
	return lantern.is_visible_in_tree()


func cage_lit() -> bool:
	return cage_shown() and lantern.get_child(0).material_override == _glow


# How far the blow has come along the seam: 0 at the plate, 1 at the mouth, below 0 while none runs.
func travelled(index: int) -> float:
	return minf(1.0, seams[index].age / TRAVEL_S) if seams[index].age >= 0.0 else -1.0


func on_seam(index: int, share: float) -> Vector3:
	var rests: Array = seams[index].rests
	return rests[roundi(share * (rests.size() - 1))].origin


func _lay(seam: Dictionary, lit: bool) -> void:
	var count: int = seam.rests.size()
	for k in count:
		var rest: Transform3D = seam.rests[k]
		var since: float = seam.age - TRAVEL_S * k / count if seam.age >= 0.0 else -1.0
		var hop := 0.0
		if since > 0.0 and since < HOP_S and not MotionPrefs.reduced_motion:
			hop = HOP_M * sin(PI * since / HOP_S)
		var up := rest.basis.y
		seam.bars.set_instance_transform(k, global_transform.affine_inverse() * rest.translated(up * hop))
		var swell := 0.0
		if lit and since >= 0.0:
			swell = 1.0 + 0.7 * (1.0 - minf(1.0, since / SWELL_S))
		var arrow := Transform3D(rest.basis.scaled_local(Vector3.ONE * maxf(swell, 0.0001)), rest.origin + up * (hop + 0.12))
		seam.arrows.set_instance_transform(k, global_transform.affine_inverse() * arrow)


# The seventh lamp stays at the foot of a turning diamond cage. Two
# crossed outlines keep it legible even when seen edge-on from a bank.
func _last_light() -> void:
	lantern = Node3D.new()
	lantern.name = "SeventhLantern"
	add_child(lantern)
	lantern.global_position = lamps.back().global_position + Vector3.UP * 2.4
	for plane in 2:
		for i in 4:
			var rib := MeshInstance3D.new()
			rib.name = "Bow%d" % (plane * 4 + i)
			rib.mesh = _box
			rib.material_override = _glow
			lantern.add_child(rib)
			var angle := TAU * i / 4.0 + PI / 4.0
			var face := Basis(Vector3.UP, plane * PI / 2.0) * Basis(Vector3.BACK, angle)
			rib.position = face.y * (2.4 / sqrt(2.0))
			rib.basis = face
			rib.scale = Vector3(2.4 * sqrt(2.0) + 0.16, 0.28, 0.28)
	lantern.visible = false


# An iron frame stands over the mouth, its lamps dark until this mouth is the answer.
func _roof(way) -> StaticBody3D:
	var rock = way.hood_roof(ROOF_DEG)
	var body: StaticBody3D = rock.body()
	body.name = "MouthRoof%d" % (roofs.size() + 1)
	body.add_child(rock.view("Stone", [rock.arrays()]))
	add_child(body)
	body.top_level = true
	body.global_position = Vector3.ZERO
	return body


func _arch(way, terrain, pointed: bool) -> Array:
	var holder := Node3D.new()
	holder.name = "MouthArch%d" % (arches.size() + 1)
	add_child(holder)
	var lip: Transform3D = way.frame(-way.mouth_m)
	var floor_y: float = way.ring(-way.mouth_m)[0].y
	var crown := POINTED_CROWN if pointed else ROUND_CROWN
	var points := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		var half_way := PackedVector3Array()
		var foot := lip.origin + lip.basis.x * side * crown[0].x
		foot.y = terrain.height(foot.x, foot.z) - 0.5
		half_way.append(foot)
		for at: Vector2 in crown:
			var p := lip.origin + lip.basis.x * side * at.x
			p.y = floor_y + at.y
			half_way.append(p)
		if side > 0.0:
			half_way.reverse()
			half_way = half_way.slice(1)
		points.append_array(half_way)
	var bulbs := []
	for i in points.size():
		if i > 0:
			_beam(holder, points[i - 1], points[i])
		# A lamp at every joint, and one half up each leg.
		if i == 0 or i == points.size() - 1:
			continue
		bulbs.append(_bulb(holder, points[i]))
	for end: int in [0, points.size() - 2]:
		bulbs.append(_bulb(holder, (points[end] + points[end + 1]) * 0.5))
	return bulbs


func _curtain(way, terrain, pointed: bool) -> Array:
	var lip: Transform3D = way.frame(-way.mouth_m)
	var floor_y: float = way.ring(-way.mouth_m)[0].y
	var crown := POINTED_CROWN if pointed else ROUND_CROWN
	var cloth := Paint.weathered_material(STRIP_COLOR, 0.95, 0.0).duplicate() as StandardMaterial3D
	Palette.fade_scenery(cloth)
	var facing := lip.basis.orthonormalized()
	var wide := crown[0].x
	var halves := []
	for side: float in [-1.0, 1.0]:
		# It hangs from the leg, so that its own X is the way it is drawn.
		var half := MeshInstance3D.new()
		half.name = "MouthCurtain%d" % (curtains.size() * 2 + halves.size() + 1)
		half.material_override = cloth
		half.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(half)
		half.global_transform = Transform3D(facing, lip.origin + lip.basis.x * side * wide)
		var back := half.global_transform.affine_inverse()
		var st := SurfaceTool.new()
		for k in STRIPS:
			var out := wide * (k + 0.5) / STRIPS
			var foot := lip.origin + lip.basis.x * side * out
			var low := maxf(terrain.height(foot.x, foot.z), floor_y) + lerpf(STRIP_ENDS.x, STRIP_ENDS.y, fposmod((k + 1) * 0.618 + side * 0.21, 1.0))
			var high := floor_y + _crown_at(crown, out)
			foot.y = (low + high) * 0.5
			var lean := Basis(Vector3.BACK, 0.05 * sin(k * 2.4 + side))
			st.append_from(_box, 0, back * Transform3D(facing * lean * Basis.from_scale(Vector3(STRIP_WIDE, high - low, 0.12)), foot))
		half.mesh = st.commit()
		halves.append(half)
	return halves


# How high the frame stands so far from its middle.
static func _crown_at(crown: Array[Vector2], out: float) -> float:
	for i in range(1, crown.size()):
		if out >= crown[i].x:
			return lerpf(crown[i].y, crown[i - 1].y, (out - crown[i].x) / (crown[i - 1].x - crown[i].x))
	return crown.back().y


# `ball` keeps the curtain of a mouth it is at out of its way and out of the picture.
func hang(delta: float, ways: Array, lit: int, alternate: int, ball: Vector3) -> void:
	for i in curtains.size():
		_draw_curtain(i, hangs_curtains and dark < 0.0 and i != lit and i != alternate and not _at_mouth(ways[i], ball), delta)


func _draw_curtain(i: int, closed: bool, delta: float) -> void:
	curtained[i] = move_toward(curtained[i], 1.0 if closed else 0.0, delta / (HANG_S if closed else PART_S))
	for half: MeshInstance3D in curtains[i]:
		half.basis = half.basis.orthonormalized().scaled_local(Vector3(lerpf(ASIDE, 1.0, curtained[i]), 1.0, 1.0))


# The screen keeps its cards back while this is so.
func falling() -> bool:
	return dark >= 0.0 and dark < falls_s


# Where he could come to lie, the best for a player who looks along the ball's way first. Each has room for him, and nothing of
# it lies on that way.
func resting_places(struck_at: Vector3, ball: Vector3, velocity: Vector3) -> PackedVector3Array:
	_look_round(LIES_REACH_M * LIES_REACH_M)
	var flight := velocity.slide(Vector3.UP)
	var off := (struck_at - ball).slide(Vector3.UP)
	_ball_from = ball
	_ball_way = flight.normalized() if flight.length() > FLIES_MPS else Vector3.ZERO
	var rammed := _ball_way != Vector3.ZERO and off.length() < FLIES_NEAR_M
	var way := _ball_way if rammed else off.normalized()
	if way == Vector3.ZERO:
		way = Vector3.RIGHT
	var ahead := clampf(flight.length() * LIES_AHEAD_S, LIES_AHEAD.x, LIES_AHEAD.y) if rammed else LIES_AHEAD.x
	var found := []
	for i in _places.size():
		var at := _places[i]
		var far := (at - struck_at).slide(Vector3.UP)
		if far.length_squared() < LIES_AWAY_M.x * LIES_AWAY_M.x or far.length_squared() > LIES_AWAY_M.y * LIES_AWAY_M.y or _on_ball_way(at, LIES_ROOM_M):
			continue
		var short := ahead - far.dot(way)
		found.append([maxf(short * LIES_SHORT_COUNTS, -short) + absf((far + off).slide(way).length() - LIES_ASIDE), i])
	found.sort()
	var out := PackedVector3Array()
	for each: Array in found:
		var at := _places[each[1]]
		out.append(Vector3(at.x, floor_at(at.x, at.z), at.z))
	return out


# The ground does not change, so it is looked at a little each step while he still hangs there, and the last blow waits for nothing.
func _look_round(count: int) -> void:
	var wide := ceili(LIES_REACH_M * 2.0 / LIES_STEP_M)
	while count > 0 and _looked_at < wide * wide:
		var out := Vector3(_looked_at % wide, 0.0, _looked_at / wide) * LIES_STEP_M - Vector3(LIES_REACH_M, 0.0, LIES_REACH_M)
		_looked_at += 1
		count -= 1
		if out.length() < LIES_FROM_PLATE_M or out.length() > LIES_REACH_M:
			continue
		var at := global_position + out
		if floor_at(at.x, at.z) <= global_position.y + LIES_OVER_PLATE_M and not _before_gates(at) and _free_at(at, LIES_ROOM_M):
			_places.append(at)


func floor_at(x: float, z: float) -> float:
	return maxf(_terrain.height(x, z), surface)


# Nothing solid stands within `room` of this place, and the way the ball had at the last blow does not lead over it.
func clear_at(at: Vector3, room: float) -> bool:
	return not _on_ball_way(at, room) and _free_at(at, room)


func _on_ball_way(at: Vector3, room: float) -> bool:
	var off := (at - _ball_from).slide(Vector3.UP)
	return _ball_way != Vector3.ZERO and off.dot(_ball_way) > 0.0 and off.slide(_ball_way).length() < room + BALL_ROOM_M


func _free_at(at: Vector3, room: float) -> bool:
	var shape := CylinderShape3D.new()
	shape.radius = room
	shape.height = 3.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	# So far over the floor that its own slope is not taken for a wall.
	query.transform.origin = Vector3(at.x, floor_at(at.x, at.z) + 1.7 + room * 0.2, at.z)
	return not get_world_3d().direct_space_state.intersect_shape(query).any(func(hit: Dictionary) -> bool: return hit.collider is StaticBody3D)


# Whether he would stand between the plate and a gate.
func _before_gates(at: Vector3) -> bool:
	var map = _terrain.map() if _terrain.has_method("map") else null
	if map == null or not "gate_slots" in map:
		return false
	var plate := Vector2(global_position.x, global_position.z)
	var here := Vector2(at.x, at.z)
	return map.gate_slots.any(func(slot: Dictionary) -> bool: return Geometry2D.get_closest_point_to_segment(here, plate, slot["at"]).distance_to(here) < LIES_ROOM_M)


static func _at_mouth(way, ball: Vector3) -> bool:
	var at: Vector3 = way.frame(-way.mouth_m).affine_inverse() * ball
	return at.z > -PARTS_NEAR.x and at.z < PARTS_NEAR.y and absf(at.x) < ROUND_CROWN[0].x + 3.0 and absf(at.y) < POINTED_CROWN.back().y


# Two rails from the floor of a mouth to the lip of its way out, with a lamp at each step. The pairs
# light after the run lamps, so the light travels on upwards.
func _climb(way, terrain) -> Array:
	var holder := Node3D.new()
	holder.name = "MouthClimb"
	add_child(holder)
	var lip: Transform3D = way.frame(-way.mouth_m)
	var top: Transform3D = way.frame(way.total)
	var pairs := []
	for k in CLIMB_LAMPS:
		pairs.append([])
	for side: float in [-1.0, 1.0]:
		var foot: Vector3 = lip.origin + lip.basis.x * side * (way.half(-way.mouth_m).x - 0.5)
		foot.y = terrain.height(foot.x, foot.z) + 0.8
		var head: Vector3 = top.origin + lip.basis.x * side * (way.half(way.total).x - 0.5)
		var last := foot
		for k in CLIMB_LAMPS:
			var at := foot.lerp(head, float(k + 1) / CLIMB_LAMPS)
			_beam(holder, last, at)
			var bulb := _bulb(holder, at)
			bulb.name = "ClimbLamp"
			pairs[k].append(bulb)
			last = at
	return pairs


func _beam(holder: Node3D, from: Vector3, to: Vector3) -> void:
	var beam := MeshInstance3D.new()
	beam.mesh = _box
	beam.material_override = _iron
	holder.add_child(beam)
	var along := to - from
	var up := Vector3.UP if absf(along.normalized().y) < 0.99 else Vector3.RIGHT
	beam.global_transform = Transform3D(Basis.looking_at(along, up).scaled_local(Vector3(0.7, 0.7, along.length() + 0.5)), (from + to) * 0.5)


func _bulb(holder: Node3D, at: Vector3) -> MeshInstance3D:
	var bulb := MeshInstance3D.new()
	bulb.name = "ArchLamp"
	bulb.mesh = _globe
	bulb.material_override = _glow
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulb.visible = false
	holder.add_child(bulb, true)
	bulb.global_position = at
	return bulb


# Project the glow down the curved bank. The bright end is just inside the mouth.
func _spill(lip: Transform3D, terrain) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 11:
		for col in 11:
			var across := (col - 5.0) / 5.0
			var down := float(row) / 10.0
			var at := lip * Vector3(across * 12.0, 0, 2.0 - down * 20.0)
			at.y = terrain.height(at.x, at.z) + 0.11
			var strength := (1.0 - across * across) * (1.0 - down)
			st.set_color(Color(1, 1, 1, strength * strength))
			st.add_vertex(at - global_position)
			if row > 0 and col > 0:
				var corner := row * 11 + col
				for offset in [0, 1, 11, 11, 1, 12]:
					st.add_index(corner - offset)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The bank's wear shows through the light, so it lies on the ground.
	mat.albedo_texture = Palette.look_texture("rusted-salvaged-plate-worn", true)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / 6.0
	mat.albedo_color = WARM * 1.5
	var node := MeshInstance3D.new()
	node.name = "MouthSpill%d" % (spills.size() + 1)
	node.mesh = st.commit()
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node


func _make_dust() -> void:
	var haze := GradientTexture2D.new()
	haze.fill = GradientTexture2D.FILL_RADIAL
	haze.fill_from = Vector2(0.5, 0.5)
	haze.fill_to = Vector2(1.0, 0.5)
	haze.gradient = Gradient.new()
	haze.gradient.colors = PackedColorArray([Color(0.64, 0.52, 0.42, 0.72), Color(0.46, 0.39, 0.33, 0.0)])
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 6.0
	mat.distance_fade_max_distance = 9.0
	mat.albedo_texture = haze
	_dust.material = mat
	_dust.size = Vector2(0.85, 0.85)
	var spray := mat.duplicate() as StandardMaterial3D
	spray.albedo_texture = haze.duplicate()
	spray.albedo_texture.gradient = Gradient.new()
	spray.albedo_texture.gradient.colors = PackedColorArray([Color(0.58, 0.92, 1.0, 0.92), Color(0.28, 0.8, 0.97, 0.0)])
	_spray.material = spray
	_spray.size = Vector2(1.0, 2.4)


func _mote(holder: Node3D, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _dust
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(node)
	node.global_position = at
	return node


func answer_below(index: int) -> void:
	kick(index)
	for lamp in lamps:
		lamp.visible = true


func kick(index: int) -> void:
	kicks[index] = 0.0


# Only the glass lights up. Keep the stake in the bank between answers.
func _lamp(at: Vector3, tall: bool, label: String) -> MeshInstance3D:
	var post := (TALL if tall else LOW).instantiate() as Node3D
	post.name = label + str(get_child_count())
	add_child(post)
	Paint.apply_paint(post)
	# The lens passes close by the posts, and a hat there would hide the ball.
	Deck.fade_at_lens(post)
	var glass := post.find_child("Lamp", true, false) as MeshInstance3D
	post.global_position = at - glass.position
	glass.material_override = _glow
	glass.scale *= 2.8
	return glass


func drain(left: int) -> void:
	deck.set_stage(left)
	lantern.visible = left <= 1
	lantern.scale = Vector3.ONE
	for rib: MeshInstance3D in lantern.get_children():
		rib.material_override = _glow if left > 0 else _iron
	level = 0.0 if left <= 1 else (left - 1) * full / 3.0
	if left == 1:
		for i in lamps.size() - 1:
			lamps[i].visible = false
	# A rig drained to an earlier phase is a fight again: nothing of the ending runs on.
	dark = 0.0 if left == 0 else -1.0
	if left == 0:
		call_off()


# What was still to fall or to spout does not come, and its mark is gone.
func call_off() -> void:
	for fall in falls:
		fall.holder.queue_free()
	falls.clear()


# The last break: every light that was on goes out, one after another, tube by tube and then
# down the line of lamps, and the seventh stays. Its cage says where the fight goes on, so with the last blow it is dark and
# folds away, clear of the gates. It runs on its own, the fight being over.
func _process(delta: float) -> void:
	_unasked += delta
	if _unasked > UNASKED_S:
		leave_view()
	if dark < 0.0:
		return
	dark += delta
	for i in curtains.size():
		_draw_curtain(i, false, delta)
	for seam in seams:
		_lay(seam, dark < TUBE_OUT_S)
	lantern.visible = dark < CAGE_OUT_S
	lantern.scale = Vector3.ONE * maxf(0.01, 1.0 - dark / CAGE_OUT_S)
	for i in strings.size():
		var on := dark < TUBE_OUT_S * (i + 1)
		spills[i].visible = on
		for bulb in arches[i]:
			bulb.visible = on
		for pair in strings[i]:
			for bulb in pair:
				bulb.visible = on
		for dust in puffs[i]:
			dust[0].visible = false
	for i in lamps.size() - 1:
		lamps[i].visible = dark < TUBE_OUT_S * strings.size() + LAMP_OUT_S * (i + 1)


# Nothing of the Warden stands in the player's view of the ball: a part within LINE_M of the line
# from the lens to the ball is not drawn, and comes back once it is well clear of it. Only its layers
# change, so whatever the Warden itself shows or hides stays its own.
func clear_view(body: Node3D, ball: Vector3) -> void:
	_unasked = 0.0
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var lens := camera.global_position
	# The reach around the line ends at the ball, so what stands behind the ball stays whole.
	var end := ball.move_toward(lens, LINE_M)
	_looked = body.find_children("*", "GeometryInstance3D", true, false)
	for part: GeometryInstance3D in _looked:
		var gone := part.has_meta("clear_layers")
		var reach := LINE_M + (LINE_SLACK_M if gone else 0.0)
		var box := (part.global_transform * part.get_aabb()).grow(reach)
		var hides := box.has_point(lens) or box.intersects_segment(lens, end) != null
		if hides and not gone:
			part.set_meta("clear_layers", part.layers)
			part.layers = 0
		elif gone and not hides:
			part.layers = part.get_meta("clear_layers")
			part.remove_meta("clear_layers")


func beckon(on: bool) -> void:
	for bulb in beckons:
		bulb.visible = on


# He is beaten, left or set aside: what clear_view() took off its layers gets them back, and nothing else. Whoever gave a
# part other layers since wants it so.
func leave_view() -> void:
	for part: Variant in _looked:
		if is_instance_valid(part) and part.has_meta("clear_layers"):
			if part.layers == 0:
				part.layers = part.get_meta("clear_layers")
			part.remove_meta("clear_layers")
	_looked = []


func _exit_tree() -> void:
	leave_view()


# The pool closes over the floor once the fight is won. The lamps ride up with it.
func float_on(at_y: float) -> void:
	surface = at_y
	for lamp in lamps:
		var post: Node3D = lamp
		while post.get_parent() != self:
			post = post.get_parent()
		post.global_position.y += maxf(0.0, at_y + 1.5 - lamp.global_position.y)
	lantern.global_position.y = lamps.back().global_position.y + 2.4

func pose(delta: float, lit: int, age: float, alternate := -1) -> void:
	if lantern.visible and dark < 0.0:
		lantern.rotate_y(delta * 0.85)
	water.stand(move_toward(water.level, level, delta * 5.0))
	flash = maxf(0.0, flash - delta)
	deck.light(_glow if flash > 0.0 else null)
	if dark >= 0.0:
		return
	_look_round(LIES_LOOKS)
	for i in strings.size():
		var on := i == lit or i == alternate
		var pulse := minf(1.0, kicks[i] + delta / 0.65)
		kicks[i] = pulse
		var seam: Dictionary = seams[i]
		# Once it is through and the last arrow has settled, an answered seam only stays lit.
		if seam.age >= 0.0 and not (on and seam.age > TRAVEL_S + SWELL_S):
			seam.age += delta
			# A blow that is not answered goes out once it is through.
			if not on and seam.age > TRAVEL_S + SWELL_S:
				seam.age = -1.0
			_lay(seam, true)
		spills[i].visible = on
		for bulb in arches[i]:
			bulb.visible = on
		spills[i].material_override.albedo_color.a = 0.43 + 0.47 * (1.0 - pulse)
		for k in puffs[i].size():
			var dust: Array = puffs[i][k]
			dust[0].visible = pulse < 1.0
			if pulse < 1.0:
				dust[0].global_position.y = dust[1] + (2.0 + k % 3) * sin(pulse * PI)
		for j in strings[i].size():
			for bulb in strings[i][j]:
				# The posts beside the seam light as the blow passes them.
				bulb.visible = (on and age >= j * 0.065) or (j < 5 and travelled(i) * 5.0 >= j + 0.5)


# The marks on the floor, for whoever asks what the player was warned of.
func telegraphs(ball: Vector3) -> Array:
	return falls.map(func(fall): return {"id": fall.ring.get_instance_id(),
		"cause": "caisson_jet" if fall.stone == null else "warden", "covers": fall.ring.contains(ball)})


func loosen(terrain, at: Vector3, vent := false) -> bool:
	if falls.size() >= 2:
		return false
	for fall in falls:
		if ((at - fall.ring.center) * Vector3(1, 0, 1)).length() <= DANGER * 2.0 + 1.0:
			return false
	var holder := Node3D.new()
	holder.name = "RoofFall"
	add_child(holder, true)
	var ring := Telegraph.ring(holder, terrain, Threat.Type.INSTANT, at, DANGER, 2.1)
	var stone: Node3D
	if not vent:
		stone = BEAM.instantiate() as Node3D
		holder.add_child(stone)
		Paint.apply_paint(stone)
		Deck.fade_at_lens(stone)
		stone.global_position = ring.center + Vector3.UP * 22.0
	var dust := []
	for i in 18:
		var p: Vector3 = ring.center + Vector3.BACK.rotated(Vector3.UP, TAU * i / 18) * DANGER
		p.y = terrain.height(p.x, p.z)
		var grit := _mote(holder, p)
		if vent:
			grit.mesh = _spray
		dust.append([grit, p.y])
	falls.append({"holder": holder, "ring": ring, "stone": stone, "dust": dust, "age": 0.0})
	return true


func drop(delta: float, warden, brood) -> void:
	for fall in falls.duplicate():
		fall.age += delta
		var share := minf(1.0, fall.age / WARN)
		fall.ring.set_progress(share)
		for i in fall.dust.size():
			var grit: Array = fall.dust[i]
			if fall.stone == null:
				grit[0].global_position.y = grit[1] + 4.0 * share * fposmod(i * 0.37 + share * 2.5, 1.0)
			else:
				grit[0].global_position.y = grit[1] + 6.0 * fposmod(i * 0.37 - share * 2.5, 1.0)
		if fall.stone != null:
			fall.stone.global_position.y = fall.ring.center.y + 22.0 * (1.0 - pow(share, 4))
		if share < 1.0:
			continue
		var ball: Vector3 = warden.target.shown_position()
		if fall.stone == null:
			_erupt(warden, fall, ball)
		elif fall.ring.contains(ball):
			var away: Vector3 = (ball - fall.ring.center) * Vector3(1, 0, 1)
			if away.is_zero_approx():
				away = Vector3.BACK
			warden.deal_big_hit(away.normalized() * 4.0)
		if brood != null:
			for drone in brood.alive():
				if fall.ring.contains(drone.global_position):
					warden.fleet.combat.strike(drone, "slam", 1000.0)
		if fall.stone != null:
			warden.fleet.events().world_fact.emit("hoist_ore", fall.ring.center)
		fall.holder.queue_free()
		falls.erase(fall)


func _erupt(warden, fall: Dictionary, ball: Vector3) -> void:
	var at: Vector3 = fall.ring.center
	warden.fleet.events().world_fact.emit("pool_swell", at)
	var plume := Node3D.new()
	add_child(plume)
	var tween := plume.create_tween().set_parallel()
	for i in 12:
		var foot := at + Vector3.BACK.rotated(Vector3.UP, TAU * i / 12) * (1 + i % 5)
		foot.y = warden.terrain.height(foot.x, foot.z)
		var spray := _mote(plume, foot)
		spray.mesh = _spray
		spray.scale = Vector3.ONE * 2.0
		tween.tween_property(spray, "global_position:y", foot.y + 5.0 + i % 4, 0.32)
		tween.tween_property(spray, "scale", Vector3.ZERO, 0.32)
	tween.chain().tween_callback(plume.queue_free)
	if fall.ring.contains(ball) and warden.fleet.ctx.run.big_hit("caisson_jet"):
		var lift := DamageRule.shove(warden.target.state.velocity, Vector3.UP * 4.0)
		warden.target.crowd_control("knock", lift / get_physics_process_delta_time())
