extends Node3D

# Things that stand in groups to be smashed (a park's smash_rows), and what a group changes for good: a nest stops,
# a floor opens, a deck turns slick in your colour, a veil falls, a deck rises into a ramp. It lives under the stage's
# destructible host and goes with it, so a retry finds everything whole again. It never touches the ball: a piece is
# out of the way before it is reached.

const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const SmashShow := preload("res://src/world/smash_show.gd")
const RollingLoads := preload("res://src/world/rolling_loads.gd")
const TipDeck := preload("res://src/world/tip_deck.gd")
const TipLid := preload("res://src/world/tip_lid.gd")

const PIECES := {
	"warp_frame": {"size": Vector3(8.7, 12.6, 2.2), "tier": 1, "family": "wood"},
	"dye_vat": {"size": Vector3(3.4, 2.5, 3.4), "tier": 1, "family": "wood"},
	"wind_screen": {"size": Vector3(5.0, 4.0, 0.8), "tier": 1, "family": "cloth"},
	# "rolls": how thick it is as it rolls away from the ball that hit it.
	"rope_spool": {"size": Vector3(2.0, 3.0, 3.0), "tier": 1, "family": "wood", "rolls": 1.5},
	"cloth_line": {"size": Vector3(54.0, 13.0, 1.0), "tier": 1, "family": "cloth"},
	"stone_basket": {"size": Vector3(2.8, 3.4, 2.8), "tier": 1, "family": "wood"},
	"deck_kite": {"size": Vector3(5.0, 1.8, 3.5), "tier": 1, "family": "cloth"},
	"wheel_cover": {"size": Vector3(6.6, 2.4, 6.6), "tier": 1, "family": "wood"},
	"cage_rope": {"size": Vector3(1.2, 8.0, 1.2), "tier": 1, "family": "wood"},
	"capstan": {"size": Vector3(3.7, 1.62, 1.84), "tier": 1, "family": "wood"},
	"bitts": {"size": Vector3(2.35, 1.44, 0.92), "tier": 1, "family": "wood"},
	"windlass": {"size": Vector3(2.49, 1.58, 1.12), "tier": 1, "family": "wood"},
	"saggar_stack": {"size": Vector3(2.4, 8.0, 2.4), "tier": 1, "family": "masonry"},
	# Two of them carry a curtain of loose threads between them.
	"curtain_post": {"size": Vector3(0.5, 6.5, 0.5), "tier": 1, "family": "wood"},
	# "passable": too light to turn a ball. It gives way at any pace and any angle.
	"walk_rail": {"size": Vector3(0.6, 1.4, 6.2), "tier": 1, "family": "wood", "passable": true},
	"drying_line": {"size": Vector3(14.2, 4.0, 0.7), "tier": 1, "family": "wood", "passable": true},
	# A rope over the road, a ball high.
	"mooring_line": {"size": Vector3(2.5, 1.9, 40.0), "tier": 1, "family": "wood", "passable": true},
}
# These snap, tear or spill with a sound of their own on top of the wood.
const SOUNDS := {"warp_frame": SNAP, "wind_screen": SNAP, "cloth_line": SNAP, "cage_rope": SNAP, "curtain_post": SNAP, "drying_line": SNAP, "mooring_line": SNAP, "dye_vat": SPILL}
# A loose spool goes mostly the way the ball goes, and a little the way it was knocked, so a stack fans out.
const FAN := 0.4
const GUST_GAP_S := 0.14
const WHEEL_FEET := [Vector2(-3, -3), Vector2(3, -3), Vector2(-3, 3), Vector2(3, 3)]
const WHEEL_HIGH_M := 5.0
# Each piece of a group sounds one step higher than the one before it: semitones of a five-note scale.
const STEPS := [0, 2, 4, 7, 9, 12, 14, 16, 19, 21]
const SNAP := "warp_snapped"
const SPILL := "dye_spilled"
const STOP := "works_stopped"
# The lid over a floor that can open lies this far over the edge all round. At the edge itself it is a little higher,
# so a ball never touches the rim of the hole, and further out it dips under the deck
# so slightly that a fast ball does not hop as it crosses from one to the other.
const LID_LAP_M := [[8.0, -0.06], [2.0, 0.03]]


class Group extends RefCounted:
	var row: Dictionary
	var spots: Array[Vector3] = []
	var yaws: Array[float] = []
	var left := 0
	var done := false
	var gust_in := 0.0


var _world
var _pieces
var _groups := {}
var _lids := {}
var _veils := {}
var _decks := {}
var _loads: RollingLoads
var _show: SmashShow


static func rows_of(map) -> Array:
	return map.park.get("smash_rows", []) if map != null and "park" in map else []


static func install(map, pieces: Node, world, draw: bool) -> Node3D:
	if rows_of(map).is_empty():
		return null
	var works: Node3D = load("res://src/world/smash_groups.gd").new()
	works.name = "SmashGroups"
	pieces.add_child(works)
	works._build(map, pieces, world, draw)
	return works


static func piece_id(group_id: String, index: int) -> String:
	return "%s_%d" % [group_id, index + 1]


func left_in(group_id: String) -> int:
	return (_groups[group_id] as Group).left if _groups.has(group_id) else 0


func is_open(floor_id: String) -> bool:
	return _lids.has(floor_id) and (_lids[floor_id] as TipLid).open


func veil_up(group_id: String) -> bool:
	return _veils.has(group_id)


func tipped(group_id: String) -> bool:
	return _decks.has(group_id) and (_decks[group_id] as TipDeck).is_up()


func loads() -> RollingLoads:
	return _loads


# A nest can go before the group that feeds it. Whatever the group would have opened opens then too.
func nest_broken(home_id: String) -> void:
	for group: Group in _groups.values():
		if group.row.get("stops_nest", "") == home_id:
			_open(String(group.row.get("opens", "")))


func step(delta: float) -> void:
	for group: Group in _groups.values():
		if group.done and group.row.get("gust", false) and group.left > 0:
			_blow(group, delta)
	for deck: TipDeck in _decks.values():
		deck.step(delta, _world.ctx.player.ball_position())
	for floor_id: String in _lids:
		_tip(floor_id, delta)
	if _loads != null:
		_loads.step(delta)
	if not _veils.is_empty():
		_touch_veils(_world.ctx.player.shown_position())
	if _show != null:
		_show.step(delta)
		_show.sway(delta, _world.ctx.player.shown_position(), _world.ctx.player.state.velocity)


func _build(map, pieces: Node, world, draw: bool) -> void:
	_world = world
	_pieces = pieces
	if draw:
		_show = SmashShow.new()
		_show.name = "Show"
		add_child(_show)
		_show.setup(world.ctx.player.class_color(), Callable(world.terrain, "height"))
	for row: Dictionary in rows_of(map):
		if row.has("opens"):
			_cover(map, String(row["opens"]))
		if PIECES[String(row["piece"])].has("rolls") and _loads == null:
			_loads = RollingLoads.new()
			_loads.name = "Loads"
			add_child(_loads)
			_loads.setup(Callable(world.terrain, "height"), world.ctx.tuning.f("gravity"), map.park.get("air", {}))
		_stand(row)


func _stand(row: Dictionary) -> void:
	var group := Group.new()
	group.row = row
	group.left = (row["at"] as Array).size()
	_groups[String(row["id"])] = group
	var kind := String(row["piece"])
	var size: Vector3 = PIECES[kind]["size"]
	for i in group.left:
		var spot: Array = row["at"][i]
		# A fourth number is the height of something that hangs. Everything else stands on the ground.
		var low: float = float(spot[3]) if spot.size() > 3 else _world.terrain.height(float(spot[0]), float(spot[1]))
		var foot := Vector3(float(spot[0]), low, float(spot[1]))
		group.spots.append(foot)
		group.yaws.append(deg_to_rad(float(spot[2])))
		var piece := {
			"id": piece_id(String(row["id"]), i), "tier": PIECES[kind]["tier"], "family": PIECES[kind]["family"],
			"at": foot + Vector3.UP * size.y * 0.5, "size": size, "yaw_deg": float(spot[2]), "passable": PIECES[kind].has("passable"),
			"on_break": func(id: String, at: Vector3) -> void: _broke(id, at, group, i),
		}
		if _show != null:
			piece.merge(_show.dress(kind, size.y * 0.5, piece["id"], i, piece["at"]))
		_pieces.add_piece(piece)
	if _show != null and row.has("yarn_to"):
		_show.string_yarn(String(row["id"]), group.spots, Vector3(float(row["yarn_to"][0]), 0.0, float(row["yarn_to"][1])))
	if _show != null and kind == "curtain_post":
		_show.hang_curtain(String(row["id"]), group.spots)
	if row.has("veil"):
		var veil: Dictionary = row["veil"]
		var at := Vector3(float(veil["at"][0]), float(veil["at"][1]), float(veil["at"][2]))
		_veils[String(row["id"])] = {"at": Transform3D(Basis(Vector3.UP, deg_to_rad(float(veil["yaw_deg"]))), at),
			"half": Vector2(float(veil["size"][0]), float(veil["size"][1])) * 0.5}
		if _show != null:
			_show.hang_veil(String(row["id"]), _veils[String(row["id"])]["at"], Vector2(float(veil["size"][0]), float(veil["size"][1])))
	if row.has("tips"):
		var deck := TipDeck.new()
		deck.name = "Tip_" + String(row["id"])
		add_child(deck)
		var tips: Dictionary = row["tips"]
		deck.setup(Vector2(float(tips["at"][0]), float(tips["at"][1])), Vector2(float(tips["size"][0]), float(tips["size"][1])),
			deg_to_rad(float(tips["yaw_deg"])), deg_to_rad(float(tips["rise_deg"])), Callable(_world.terrain, "height"), bool(tips.get("stands", false)))
		_decks[String(row["id"])] = deck
		if _show != null:
			_show.plank(deck)
	if row.has("wheel"):
		_wheel(row["wheel"])


func _broke(id: String, at: Vector3, group: Group, index: int) -> void:
	group.left -= 1
	var kind := String(group.row["piece"])
	var total := (group.row["at"] as Array).size()
	var ball: Vector3 = _world.ctx.player.shown_position()
	var going: Vector3 = _world.ctx.player.state.velocity
	if group.row.has("spill"):
		_spill(group, index)
	var piece: Dictionary = PIECES[kind]
	if piece.has("rolls"):
		_roll_off(kind, at, ball, going)
	if _show != null:
		_show.broke(id, String(group.row["id"]), index, ball, going, group.row.get("swept", []).any(func(n: float) -> bool: return int(n) == index + 1))
		if SOUNDS.has(kind):
			_sound(SOUNDS[kind], at, pow(2.0, float(STEPS[mini(total - group.left - 1, STEPS.size() - 1)]) / 12.0))
	if not group.done and total - group.left >= int(group.row.get("after", total)):
		group.done = true
		_change(group, at)


# What is different from now on, once enough of a group is gone.
func _change(group: Group, at: Vector3) -> void:
	var id := String(group.row["id"])
	if group.row.has("stops_nest"):
		_world.stop_nest(String(group.row["stops_nest"]))
	if _decks.has(id):
		(_decks[id] as TipDeck).rise_now()
	if group.row.has("frees"):
		_world.rescue.drop(String(group.row["frees"]))
	if group.row.has("stops_nest") or _decks.has(id):
		_world.ctx.events.world_fact.emit(STOP, at)
	if _veils.has(id):
		_drop_veil(id)
	_open(String(group.row.get("opens", "")))


# Once the wind is under one screen it takes the others too, one after the other.
func _blow(group: Group, delta: float) -> void:
	group.gust_in -= delta
	if group.gust_in > 0.0:
		return
	group.gust_in = GUST_GAP_S
	var going: Vector3 = _world.ctx.player.state.velocity
	var way := Vector3(going.x, 0.0, going.z).normalized()
	var best := -1
	var near := INF
	for i in group.spots.size():
		var id := piece_id(String(group.row["id"]), i)
		var far: float = group.spots[i].distance_squared_to(_world.ctx.player.shown_position())
		if _pieces.state_of(id) == "intact" and far < near:
			near = far
			best = i
	if best >= 0:
		_pieces.hit_piece(piece_id(String(group.row["id"]), best), "gust", 0.0, group.spots[best], way, going.length())


func _roll_off(kind: String, at: Vector3, ball: Vector3, going: Vector3) -> void:
	var flat := Vector3(going.x, 0.0, going.z)
	var knocked := Vector3(at.x - ball.x, 0.0, at.z - ball.z)
	var way := (flat.normalized() + knocked.normalized() * FAN).normalized() * flat.length()
	var radius: float = PIECES[kind]["rolls"]
	_loads.send(at, way, radius, _show.loose(kind, radius) if _show != null else null)


# A ball that flies into a veil takes it down as well.
func _touch_veils(ball: Vector3) -> void:
	for id: String in _veils.keys():
		var local: Vector3 = (_veils[id]["at"] as Transform3D).affine_inverse() * ball
		var half: Vector2 = _veils[id]["half"]
		if absf(local.z) < 2.0 and absf(local.x) < half.x and absf(local.y) < half.y:
			_drop_veil(id)


func _drop_veil(group_id: String) -> void:
	_veils.erase(group_id)
	if _show != null:
		_show.drop_veil(group_id, _world.ctx.player.state.velocity)


# The wheel at the end of a cable line. The posts it stands on are solid.
func _wheel(row: Array) -> void:
	var seat := Transform3D(Basis(Vector3.UP, deg_to_rad(float(row[2]))),
		Vector3(float(row[0]), _world.terrain.height(float(row[0]), float(row[1])), float(row[1])))
	var body := StaticBody3D.new()
	body.name = "WheelPosts"
	for foot: Vector2 in WHEEL_FEET:
		var shape := CollisionShape3D.new()
		var post := CylinderShape3D.new()
		post.radius = 0.6
		post.height = WHEEL_HIGH_M
		shape.shape = post
		shape.position = Vector3(foot.x, WHEEL_HIGH_M * 0.5, foot.y)
		body.add_child(shape)
	add_child(body)
	body.transform = seat
	if _show != null:
		_show.stand_wheel(seat)


func _spill(group: Group, index: int) -> void:
	var spill: Dictionary = group.row["spill"]
	var at := group.spots[index]
	var yaw := group.yaws[index]
	var length := float(spill["length_m"])
	var middle := Vector2(at.x, at.z) + Vector2(sin(yaw), cos(yaw)) * length * 0.5
	_world.spill_slick([middle.x, middle.y, rad_to_deg(yaw), length, 0.0, float(spill["width_m"]) * 0.5], float(spill["push"]), float(spill["cap"]))
	if _show != null:
		_show.stain(at, yaw, length, float(spill["width_m"]))


func _sound(kind: String, at: Vector3, pitch: float) -> void:
	var game = _world.ctx.root
	var audio = game.audio() if game != null and game.has_method("audio") else null
	if is_instance_valid(audio):
		audio.play_at(kind, at, 0.0, pitch)


# ---- a floor that can open ----

func _cover(map, floor_id: String) -> void:
	for row: Dictionary in map.park["park_rows"]:
		if String(row["id"]) == floor_id:
			var frame := ParkStamps.frame(row)
			var faces := lid_faces(frame, Callable(_world.terrain, "height"))
			var lid := TipLid.new()
			lid.name = "Lid_" + floor_id
			lid.setup(faces, frame)
			add_child(lid)
			_lids[floor_id] = lid
			if _show != null:
				_show.lay_lid(floor_id, frame, Callable(_world.terrain, "height"), lid.hinge)


# Triangles of the lid: level with the deck it lies in, from the heights just outside the hole's corners.
static func lid_faces(frame: Dictionary, height: Callable) -> PackedVector3Array:
	var at: Vector2 = frame["at"]
	var along: Vector2 = frame["along"]
	var across: Vector2 = frame["across"]
	var half := Vector2(float(frame["width"]), float(frame["length"])) * 0.5
	var out := float(LID_LAP_M[0][0])
	var corner := {}
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var p := at + across * sx * (half.x + out) + along * sz * (half.y + out)
			corner[Vector2(sx, sz)] = float(height.call(p.x, p.y))
	var spots := func(reach: float) -> Array:
		var line := []
		for lap: Array in LID_LAP_M:
			line.append([-reach - float(lap[0]), float(lap[1])])
		for i in range(LID_LAP_M.size() - 1, -1, -1):
			line.append([reach + float(LID_LAP_M[i][0]), float(LID_LAP_M[i][1])])
		return line
	var xs: Array = spots.call(half.x)
	var zs: Array = spots.call(half.y)
	var point := func(i: int, j: int) -> Vector3:
		var p := at + across * float(xs[i][0]) + along * float(zs[j][0])
		var s := Vector2(float(xs[i][0]) / (half.x + out), float(zs[j][0]) / (half.y + out)) * 0.5 + Vector2.ONE * 0.5
		var y := lerpf(lerpf(corner[Vector2(-1, -1)], corner[Vector2(1, -1)], s.x), lerpf(corner[Vector2(-1, 1)], corner[Vector2(1, 1)], s.x), s.y)
		return Vector3(p.x, y + minf(float(xs[i][1]), float(zs[j][1])), p.y)
	var faces := PackedVector3Array()
	for j in zs.size() - 1:
		for i in xs.size() - 1:
			var a: Vector3 = point.call(i, j)
			var b: Vector3 = point.call(i + 1, j)
			var c: Vector3 = point.call(i, j + 1)
			var d: Vector3 = point.call(i + 1, j + 1)
			var tris := [a, b, c, b, d, c]
			if (b - a).cross(c - a).y > 0.0:
				tris = [a, c, b, b, c, d]
			faces.append_array(PackedVector3Array(tris))
	return faces


func _open(floor_id: String) -> void:
	if _lids.has(floor_id):
		(_lids[floor_id] as TipLid).give_way()


func _tip(floor_id: String, delta: float) -> void:
	var lid: TipLid = _lids[floor_id]
	if not lid.giving():
		return
	lid.step(delta)
	if _show != null:
		_show.tip_lid(floor_id, lid.basis)
		if lid.open:
			_show.drop_lid(floor_id, lid.axis, lid.tipped())
