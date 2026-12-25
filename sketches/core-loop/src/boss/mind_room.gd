extends Node3D

# The dispatch room under the clock: a floor that is a dial, a rim you can ride up, cabinets of time cards that burst,
# ramps that rise out of the floor and the clock's weights on their chains. It reads the ball and never writes to it.

const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Weight := preload("res://src/boss/mind_weight.gd")
const GivesWay := preload("res://src/boss/mind_gives_way.gd")

const FLOOR_R := 36.0
const BANK := 8.0
# The top stands upright, so a ball that leaves it comes down on the bank again.
const BANK_TURN := deg_to_rad(90.0)
const BANK_STEPS := 12
const BANK_SIDES := 96
const RINGS := [6.5, 13.5, 22.0, 30.0]
const RING_WIDE := 0.62
const CABINETS := 6
const CABINET_R := 31.0
# Dark wood: orange in this hall is only ever the lane that hurts.
const CABINET_WOOD := Color("4b3629")
# What is left of the wood and of the cards when the hall's light is gone.
const CABINET_DARK := [0.45, 0.3]
const CABINET_REACH := 2.3
const CABINET_UP := 4.2
const CABINET_TOP := 3.78
const CABINET_SCRAP := 8
const CARD_AHEAD := 1.3
const CARD_DRAG := 0.25
const CARD_SECONDS := 1.2
const CARD_OUT := 8.0
const KICKERS := 4
const KICK_OUT := 21.0
const KICK_IN := 13.0
const KICK_UP := 2.8
const KICK_HALF := 3.2
const KICK_SECONDS := 1.6
const WEIGHT_R := 17.0
const WEIGHT_REST := 9.0
# Within this much of the machine's middle the line of sight to a weight is blocked.
const HIDES_R := 4.0
const HIDDEN_COST := 200.0
# The weight already pointed at keeps the mark until another is this much nearer or clearer, so the mark does not jump.
const KEEPS_NEAR := 5.0
const KEEPS_CLEAR := 1.0

const AXLE_R := 2.5
const AXLE_UP := 9.0

signal cabinet_burst(at)
signal weight_fell(at)

var weights: Array[Weight] = []

var _fallen: Weight
var _pointed: Weight
var _weight_rest := 0.0
var _rings: Array[MeshInstance3D] = []
var _ring_mats: Array[StandardMaterial3D] = []
var _cabinets: Array[Node3D] = []
var _kickers: Array[StaticBody3D] = []
var _gives: Array[GivesWay] = []
var _kick := 0.0
var _kick_want := 0.0
var _cards: Array[Dictionary] = []
var _loose_looks: Array[StandardMaterial3D] = [see_past(Palette.solid(Palette.LEDGER_CREAM)), see_past(Palette.solid(CABINET_WOOD))]
var _box_looks: Array[StandardMaterial3D] = [see_past(PropMeshes.weathered_material(CABINET_WOOD, 0.85, 0.0, 0.0, "", false)), see_past(Palette.solid(Palette.LEDGER_CREAM))]
var _axle: StaticBody3D
var _wreck: StaticBody3D
var _wrecked := false


static func rim_r() -> float:
	return FLOOR_R + BANK * sin(BANK_TURN)


static func rim_up() -> float:
	return BANK * (1.0 - cos(BANK_TURN))


# Height of the bare room above the floor, `r` metres out.
static func bank_at(r: float) -> float:
	if r <= FLOOR_R:
		return 0.0
	var in_bank := minf(r, rim_r()) - FLOOR_R
	return BANK - sqrt(BANK * BANK - in_bank * in_bank)


static func kick_at(r: float) -> float:
	if r < KICK_IN or r > KICK_OUT:
		return 0.0
	var t := (KICK_OUT - r) / (KICK_OUT - KICK_IN)
	return KICK_UP * t * t * (1.6 - 0.6 * t)


func _init() -> void:
	name = "MindRoom"


func build() -> void:
	_build_bank()
	_build_rings()
	for k in CABINETS:
		_cabinets.append(_cabinet(TAU * k / CABINETS))
	for k in KICKERS:
		_kickers.append(_kicker(TAU * (k + 0.5) / KICKERS))
		_gives.append(GivesWay.new())
	_pose_kickers()
	_axle = _post("Axle")
	_wreck = _post("Wreck")


func _post(label: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = 0
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var post := CylinderShape3D.new()
	post.radius = AXLE_R
	post.height = AXLE_UP
	shape.shape = post
	shape.position.y = AXLE_UP * 0.5
	body.add_child(shape)
	add_child(body)
	return body


# The post the machine leaves behind is solid once the machine is off it and the ball is clear.
func stand_axle(bare: bool, ball: Vector3) -> void:
	_stand(_axle, bare, ball)


static func _stand(post: StaticBody3D, up: bool, ball: Vector3) -> void:
	if not up:
		post.collision_layer = 0
	elif Vector2(ball.x - post.global_position.x, ball.z - post.global_position.z).length() > AXLE_R + 1.5:
		post.collision_layer = 1


# The machine stays where it stopped.
func leave_wreck(at: Vector3) -> void:
	_wreck.global_position = Vector3(at.x, global_position.y, at.z)
	_wrecked = true


func wreck_at() -> Vector3:
	return _wreck.global_position


# Seen from the floor only. A ball thrown up the bank takes the camera behind it, and from there it must not be in the way.
func _build_bank() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for i in BANK_SIDES:
		var a := TAU * i / BANK_SIDES
		var b := TAU * (i + 1) / BANK_SIDES
		for j in BANK_STEPS:
			var quad := [_bank_point(a, j), _bank_point(b, j), _bank_point(b, j + 1), _bank_point(a, j + 1)]
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_uv(Vector2(TAU * FLOOR_R * (i + (1 if k in [1, 2] else 0)) / BANK_SIDES, BANK * BANK_TURN * (j + (1 if k >= 2 else 0)) / BANK_STEPS) / 3.2)
				st.set_smooth_group(0)
				st.add_vertex(quad[k])
				faces.append(quad[k])
	st.generate_normals()
	st.generate_tangents()
	var view := MeshInstance3D.new()
	view.name = "Bank"
	view.mesh = st.commit()
	var plate := PropMeshes.weathered_material(Palette.STEEL, 0.78, 0.12, 0.0, "", true, 6.0).duplicate() as StandardMaterial3D
	Palette.fade_scenery(plate)
	view.material_override = plate
	add_child(view)
	var body := StaticBody3D.new()
	body.name = "BankBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var solid := ConcavePolygonShape3D.new()
	solid.backface_collision = true
	solid.set_faces(faces)
	shape.shape = solid
	body.add_child(shape)
	add_child(body)


static func _bank_point(angle: float, step: int) -> Vector3:
	var turn := BANK_TURN * step / BANK_STEPS
	var r := FLOOR_R + BANK * sin(turn)
	return Vector3(cos(angle) * r, BANK * (1.0 - cos(turn)), sin(angle) * r)


func _build_rings() -> void:
	for r: float in RINGS:
		var ring := MeshInstance3D.new()
		ring.name = "BeatRing%d" % _rings.size()
		ring.mesh = PropMeshes.cached_mesh("mind_beat_ring_%d" % int(r), _flat_ring.bind(r))
		var mat := Palette.unshaded(Palette.SAND)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override = mat
		ring.position.y = 0.055
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_rings.append(ring)
		_ring_mats.append(mat)


static func _flat_ring(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 72
	for i in sides:
		var a := Vector3.RIGHT.rotated(Vector3.UP, -TAU * i / sides)
		var b := Vector3.RIGHT.rotated(Vector3.UP, -TAU * (i + 1) / sides)
		for p in [a * r, a * (r + RING_WIDE), b * (r + RING_WIDE), a * r, b * (r + RING_WIDE), b * r]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	return st.commit()


# The warm light that comes up through the dial, one share to a ring. It lies over whatever the rings show.
func show_below(lit: Array) -> void:
	for k in _rings.size():
		if lit[k] > 0.01:
			_rings[k].visible = true
			_ring_mats[k].albedo_color = Color(Palette.AMBER, FlashGuard.alpha(clampf(lit[k], 0.0, 1.0)))
			_rings[k].scale = Vector3.ONE


# The dial on the floor. The rings light outward one to a count while the clock winds, then all at once on the blow, and
# go out again from the rim inward while the guard is open.
func show_beat(lit: Array, open: bool, fresh: float) -> void:
	for k in _rings.size():
		var share: float = lit[k] if k < lit.size() else 0.0
		_rings[k].visible = share > 0.01
		var tone := Palette.ANCIENT if open else Palette.SAND
		_ring_mats[k].albedo_color = Color(tone, FlashGuard.alpha(clampf(share * (0.55 + 0.35 * fresh), 0.0, 1.0)))
		_rings[k].scale = Vector3.ONE * (1.0 + 0.02 * fresh)


func _cabinet(angle: float) -> Node3D:
	var box := Node3D.new()
	box.name = "TimeCards%d" % _cabinets.size()
	box.position = Vector3(cos(angle), 0.0, sin(angle)) * CABINET_R
	box.rotation.y = -angle - PI * 0.5
	var body := MeshInstance3D.new()
	body.mesh = PropMeshes.cached_mesh("mind_time_cabinet", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		PropMeshes.bevel_box(st, Vector3(0.0, 1.7, 0.0), Vector3(3.2, 3.4, 1.2), 0.1)
		PropMeshes.bevel_box(st, Vector3(0.0, 3.6, 0.0), Vector3(3.6, 0.35, 1.5), 0.08)
		PropMeshes.bevel_box(st, Vector3(0.0, 0.15, 0.0), Vector3(3.5, 0.3, 1.4), 0.06)
		st.generate_normals()
		return st.commit())
	body.material_override = _box_looks[0]
	box.add_child(body)
	var cards := MeshInstance3D.new()
	cards.mesh = PropMeshes.cached_mesh("mind_time_cards", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side in [-1.0, 1.0]:
			for row in 4:
				for column in 5:
					PropMeshes.bevel_box(st, Vector3(-1.2 + 0.6 * column, 0.75 + 0.68 * row, side * 0.63), Vector3(0.42, 0.5, 0.1), 0.02)
		st.generate_normals()
		return st.commit())
	cards.material_override = _box_looks[1]
	box.add_child(cards)
	add_child(box)
	return box


# The cards are the brightest things in the room. When its light goes they and their cabinets go with it: `lit` 1 to 0.
func dim(lit: float) -> void:
	for looks in [_box_looks, [_loose_looks[1], _loose_looks[0]]]:
		for k in 2:
			looks[k].albedo_color = Color((CABINET_WOOD if k == 0 else Palette.LEDGER_CREAM) * lerpf(CABINET_DARK[k], 1.0, lit), 1.0)


# How bright the cabinets are, against how they were in the fight.
func lit() -> float:
	return _box_looks[1].albedo_color.get_luminance() / Palette.LEDGER_CREAM.get_luminance()


# For what the camera passes through or over. It thins out before it can hide the ball.
static func see_past(look: StandardMaterial3D) -> StandardMaterial3D:
	var mat := look.duplicate() as StandardMaterial3D
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	mat.distance_fade_min_distance = 5.0
	mat.distance_fade_max_distance = 10.0
	if mat.next_pass is StandardMaterial3D:
		mat.next_pass = see_past(mat.next_pass)
	return mat


# The cabinets the ball has reached this tick. They burst ahead of it, so nothing slows it.
func burst_near(ball: Vector3, velocity: Vector3) -> int:
	var burst := 0
	for box in _cabinets.duplicate():
		var gap: Vector3 = ball - box.global_position
		if gap.y < CABINET_UP and gap.y > -1.0 and Vector2(gap.x, gap.z).length() <= CABINET_REACH:
			_burst(box, velocity)
			burst += 1
	return burst


# The clock's hand breaks what it lands on.
func burst_under(hand) -> void:
	for box in _cabinets.duplicate():
		if hand.over(box.global_position, 1.0):
			_burst(box, Vector3.UP * 6.0)


func _burst(box: Node3D, velocity: Vector3) -> void:
	_cabinets.erase(box)
	var at := box.global_position + Vector3.UP * 1.5
	for k in 14:
		var card := MeshInstance3D.new()
		card.mesh = PropMeshes.cached_mesh("mind_loose_card", func() -> ArrayMesh:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.42, 0.05, 0.6), 0.01)
			st.generate_normals()
			return st.commit())
		card.material_override = _loose_looks[0 if k % 3 != 0 else 1]
		add_child(card)
		card.global_position = at + Vector3(sin(k * 2.4), 0.5 * cos(k * 1.7), cos(k * 2.4))
		_cards.append({"node": card, "velocity": _flung(k, velocity), "left": CARD_SECONDS})
	box.queue_free()
	cabinet_burst.emit(at)


# Faster than the ball for as long as they live, and to its sides, so none hangs between it and the camera.
static func _flung(k: int, velocity: Vector3) -> Vector3:
	var ahead := Vector3(velocity.x, 0.0, velocity.z)
	var out := Vector3(sin(k * 2.4), 0.0, cos(k * 2.4)) * CARD_OUT
	if ahead.length() > 1.0:
		out -= ahead.normalized() * minf(0.0, out.dot(ahead.normalized()))
	return velocity * CARD_AHEAD + out + Vector3.UP * (7.0 + k % 5)


# Where the cabinets still stand, from the middle of the room.
func cabinets_at() -> Array:
	return _cabinets.map(func(box: Node3D): return box.position)


# Where something can stand on top of each cabinet.
func cabinet_tops() -> Array:
	return _cabinets.map(func(box: Node3D): return {"box": box, "up": CABINET_TOP})


func cabinets_left() -> int:
	return _cabinets.size()


func _kicker(angle: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Kicker%d" % _kickers.size()
	body.collision_layer = 0
	body.collision_mask = 0
	body.rotation.y = -angle
	var faces := PackedVector3Array()
	var rows := []
	for i in 9:
		var r := lerpf(KICK_OUT, KICK_IN, i / 8.0)
		var up := kick_at(r)
		rows.append([Vector3(r, -0.05, KICK_HALF + up), Vector3(r, up, KICK_HALF), Vector3(r, up, -KICK_HALF), Vector3(r, -0.05, -KICK_HALF - up)])
	for i in 8:
		for k in 3:
			for p in [rows[i][k], rows[i + 1][k], rows[i + 1][k + 1], rows[i][k], rows[i + 1][k + 1], rows[i][k + 1]]:
				faces.append(p)
	for p in [rows[8][0], rows[8][2], rows[8][1], rows[8][0], rows[8][3], rows[8][2]]:
		faces.append(p)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for p in faces:
		st.set_uv(Vector2(p.x, p.z) / 3.2)
		st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	var view := MeshInstance3D.new()
	view.mesh = st.commit()
	view.material_override = see_past(PropMeshes.weathered_material(Palette.OLD_VERDIGRIS, 0.7, 0.2))
	body.add_child(view)
	var arrows := MeshInstance3D.new()
	arrows.mesh = PropMeshes.cached_mesh("mind_kicker_arrows", _arrows)
	arrows.material_override = see_past(Palette.solid(Palette.SAND, 0.9, false))
	body.add_child(arrows)
	var shape := CollisionShape3D.new()
	var solid := ConcavePolygonShape3D.new()
	solid.backface_collision = true
	solid.set_faces(faces)
	shape.shape = solid
	body.add_child(shape)
	add_child(body)
	return body


static func _arrows() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var r := KICK_OUT - 1.6 - 2.2 * k
		for side in [-1.0, 1.0]:
			var a := Vector3(r, kick_at(r) + 0.07, side * 2.3)
			var b := Vector3(r - 1.5, kick_at(r - 1.5) + 0.07, 0.0)
			var c := Vector3(r - 2.2, kick_at(r - 2.2) + 0.07, 0.0)
			var d := Vector3(r - 0.7, kick_at(r - 0.7) + 0.07, side * 2.3)
			for p in ([a, b, c, a, c, d] if side < 0.0 else [a, c, b, a, d, c]):
				st.set_normal(Vector3.UP)
				st.add_vertex(p)
	return st.commit()


func raise_kickers(up: bool) -> void:
	_kick_want = 1.0 if up else 0.0


# The flat ways out from the middle to the ramps, once they stand.
func ramps() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if _kick >= 1.0:
		for body in _kickers:
			out.append(Vector2(body.transform.basis.x.x, body.transform.basis.x.z))
	return out


func kickers_up() -> bool:
	return _kick_want > 0.0


func _pose_kickers() -> void:
	for k in _kickers.size():
		var up := _kick * (1.0 - _gives[k].down)
		_kickers[k].position.y = -(KICK_UP + 0.3) * (1.0 - up)
		_kickers[k].visible = up > 0.0


# Height of a ramp above the floor at a point seen from the ramp itself, and nothing beside it.
static func ramp_height(at: Vector3) -> float:
	return maxf(0.0, minf(kick_at(at.x), KICK_HALF + kick_at(at.x) - absf(at.z)))


func hang_weights(up: bool) -> void:
	if up and weights.is_empty():
		for k in 2:
			var weight := Weight.new()
			add_child(weight)
			weight.hang(global_position + Vector3.RIGHT.rotated(Vector3.UP, PI * k + PI * 0.25) * WEIGHT_R + Vector3.UP * Weight.HANG_UP)
			weight.fell.connect(_on_weight_fell)
			weights.append(weight)
			weight.come_down()
	elif not up:
		_fallen = null
		for weight in weights:
			weight.let_go()


# The two hang on one chain: when one falls it draws the other up, and after a rest both hang again.
func _on_weight_fell(which) -> void:
	for weight in weights:
		if weight != which:
			weight.wind_up()
	_fallen = which
	_weight_rest = WEIGHT_REST
	weight_fell.emit(which.global_position)


# The weight to hook: the nearest one that a player at `eye` sees past the machine at `hub`. Null while none hangs.
func weight_to_hook(ball: Vector3, eye: Vector3, hub: Vector3) -> Weight:
	var best: Weight = null
	var best_far := INF
	for weight in weights:
		if not weight.hookable():
			continue
		var kept := weight == _pointed
		var far := weight.global_position.distance_to(ball) - (KEEPS_NEAR if kept else 0.0)
		if _sight_gap(eye, weight.global_position, hub) < HIDES_R - (KEEPS_CLEAR if kept else 0.0):
			far += HIDDEN_COST
		if far < best_far:
			best = weight
			best_far = far
	_pointed = best
	return best


# How far the line from `eye` to `at` passes from the upright at `hub`, seen from above.
static func _sight_gap(eye: Vector3, at: Vector3, hub: Vector3) -> float:
	var post := Vector2(hub.x, hub.z)
	return Geometry2D.get_closest_point_to_segment(post, Vector2(eye.x, eye.z), Vector2(at.x, at.z)).distance_to(post)


# Height of the ground above the floor, with whatever is standing on it.
func surface(x: float, z: float) -> float:
	var local := Vector3(x - global_position.x, 0.0, z - global_position.z)
	var up := bank_at(local.length())
	if _kick >= 1.0:
		for k in _kickers.size():
			if _gives[k].stands():
				up = maxf(up, ramp_height(_kickers[k].transform.basis.inverse() * local))
	return global_position.y + up


func step(delta: float, ball: Vector3, held_body, velocity := Vector3.ZERO) -> void:
	_stand(_wreck, _wrecked, ball)
	_kick = move_toward(_kick, _kick_want, delta / KICK_SECONDS)
	for k in _kickers.size():
		var body := _kickers[k]
		var local := body.global_basis.inverse() * (ball - global_position)
		var clear := local.x < KICK_IN - 2.0 or local.x > KICK_OUT + 2.0 or absf(local.z) > KICK_HALF + KICK_UP + 2.0
		_gives[k].step(delta, local, body.global_basis.inverse() * velocity, ramp_height, clear)
		if _kick < 1.0 or not _gives[k].stands():
			body.collision_layer = 0
		elif clear:
			body.collision_layer = 1
	_pose_kickers()
	_weight_rest -= delta
	if _fallen != null and _weight_rest <= 0.0:
		_fallen = null
		for weight in weights:
			weight.come_down()
	for weight in weights:
		weight.step(delta, held_body == weight, global_position.y)
	for card in _cards.duplicate():
		card["left"] -= delta
		card["velocity"] += Vector3.DOWN * 14.0 * delta
		card["velocity"] *= 1.0 - CARD_DRAG * delta
		card["node"].position += card["velocity"] * delta
		card["node"].rotate_object_local(Vector3.RIGHT, 6.0 * delta)
		if card["left"] <= 0.0:
			card["node"].queue_free()
			_cards.erase(card)
