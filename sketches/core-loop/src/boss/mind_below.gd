extends Node3D

# Something under the clock goes on beating: one long blow, one short. Everything small on the floor hops to it, dust
# jumps, and a warm light comes up through the floor's dial from the middle outward. It never touches the ball.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const MindRoom := preload("res://src/boss/mind_room.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")

# The name this floor asks for the game's one double beat by.
const PLACE := "mind_hall"
const LONG := "below_long"
const SHORT := "below_short"
const PRIORITY := 3
const TIN := "res://assets/models/camp/story/lunch_tin_closed.glb"
# The hall is built for machines, and a tin has to be seen hopping from across it.
const TIN_SCALE := 4.0
# Bare tin: paler than the dark walls behind it, darker than the ball, and never the cream of what a player can use.
const TIN_GREY := Color("959ea5")
const SHAFT := preload("res://src/boss/mind_below.gdshader")

# While the machine still fights: a pair every so often. The first blow stops the machine, and for a second after the other
# it stands loose.
const EVERY := 4.0
const LISTENS := DeepBeat.GAP_S + DeepBeat.LOOSE_S

const PULL := 22.0
const HOP_LONG := 5.4
const HOP_SHORT := 3.6
const WAVE := 130.0
const PARTS := 54
const PART_SIZE := Vector2(0.55, 1.15)
const SPILL_SECONDS := Vector2(0.9, 1.7)
const SPILL_R := Vector2(7.0, 33.0)
const SPILL_UP := 5.0
const IN_SIGHT := 0.55
const SIGHT_HALF := deg_to_rad(34.0)
const SIGHT_FAR := Vector2(9.0, 27.0)
const KICK_R := 2.2
const KICK_SHARE := 0.55
const KICK_SPEED := 3.0

const GLOW_SECONDS := 0.62
const GLOW_WAVE := 70.0
const SHAFT_UP := 17.0
const SHAFT_R := 3.1
const SHAFT_GLOW := 0.9
const DUST_AT := [Vector2(0.0, 0.0), Vector2(9.0, 0.7), Vector2(11.0, 2.9), Vector2(10.0, 4.9), Vector2(17.0, 1.8), Vector2(19.0, 5.7)]

signal blow(strong)
signal dust(at, motes)

# Height of the floor or the bank under a place, set by the fight.
var ground := func(_x: float, _z: float) -> float: return global_position.y

var _sound
var _parts: Array[Dictionary] = []
var _swarms: Array[MultiMeshInstance3D] = []
var _tins: Array[Dictionary] = []
var _deep: DeepBeat
var _strength := 1.0
var _asks := false
var _glow_age := INF
var _glow_most := 0.0
var _shaft: MeshInstance3D
var _shaft_mat: ShaderMaterial
# Every tin shares these: {the metal: the same, thinning out near the camera}.
var _tin_looks := {}
var _wait := INF
var _listens := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "MindBelow"


func build(sound, tops: Array, deep: DeepBeat) -> void:
	_sound = sound
	_deep = deep
	_deep.struck.connect(_on_struck)
	_deep.dropped.connect(_on_dropped)
	_rng.seed = 41
	_shaft_mat = ShaderMaterial.new()
	_shaft_mat.shader = SHAFT
	_shaft_mat.set_shader_parameter("tint", Palette.AMBER)
	_shaft = MeshInstance3D.new()
	_shaft.name = "Shaft"
	_shaft.mesh = PropMeshes.cached_mesh("mind_below_shaft", _shaft_mesh)
	_shaft.material_override = _shaft_mat
	_shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shaft)
	for shape in [_nut, _cog]:
		var swarm := MultiMeshInstance3D.new()
		swarm.name = "Spill%d" % _swarms.size()
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = PropMeshes.cached_mesh("mind_spill_%d" % _swarms.size(), shape)
		many.instance_count = PARTS / 2
		many.visible_instance_count = 0
		swarm.multimesh = many
		swarm.material_override = PropMeshes.weathered_material(Palette.BRASS if _swarms.is_empty() else Palette.STEEL, 0.6, 0.3)
		LoosePaint.wear(swarm)
		add_child(swarm)
		_swarms.append(swarm)
	for k in tops.size():
		_add_tin(k, tops[k])
	_show_glow()


# Crews left their lunch tins on the cabinets. `top` is {"box": the cabinet, "up": its height}.
func _add_tin(k: int, top: Dictionary) -> void:
	if not ResourceLoader.exists(TIN):
		return
	var tin := (load(TIN) as PackedScene).instantiate() as Node3D
	tin.scale = Vector3.ONE * TIN_SCALE
	_bare(tin)
	add_child(tin)
	var at: Vector3 = top["box"].position + Vector3.UP * float(top["up"])
	_tins.append({"node": tin, "at": at, "hop": Vector3.ZERO, "box": top["box"], "up": float(top["up"]), "turn": 1.3 * k})
	_pose_tin(_tins.back())


# The enamel is worn off all of it. The edges and the clasp keep their own darker metal. Near the camera it thins out
# together with the cabinet, so it never hangs in the air above one that is gone.
func _bare(tin: Node3D) -> void:
	for view: MeshInstance3D in tin.find_children("*", "MeshInstance3D", true, false):
		for surface in view.mesh.get_surface_count():
			if view.mesh.surface_get_material(surface).resource_name == "tin_enamel":
				view.set_surface_override_material(surface, PropMeshes.weathered_material(TIN_GREY, 0.6, 0.1, 0.0, "", false))
			var look := view.get_active_material(surface)
			if not _tin_looks.has(look):
				_tin_looks[look] = MindRoom.see_past(look)
			view.set_surface_override_material(surface, _tin_looks[look])


# The machine breaks: its loose parts fly out over the floor, more than half of them to where the player looks.
func spill(from: Vector3, ball: Vector3, looking: Vector3) -> void:
	var start := to_local(from) + Vector3.UP * SPILL_UP
	for k in PARTS:
		var to := Vector3.ZERO
		if _rng.randf() < IN_SIGHT:
			to = to_local(ball) + looking.rotated(Vector3.UP, _rng.randf_range(-SIGHT_HALF, SIGHT_HALF)) * _rng.randf_range(SIGHT_FAR.x, SIGHT_FAR.y)
			to.y = 0.0
			to = to.limit_length(SPILL_R.y)
		else:
			to = Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(SPILL_R.x, SPILL_R.y)
		var seconds := _rng.randf_range(SPILL_SECONDS.x, SPILL_SECONDS.y)
		var size := _rng.randf_range(PART_SIZE.x, PART_SIZE.y)
		var hop := (to - start) / seconds
		hop.y = 0.5 * PULL * seconds - start.y / seconds
		_parts.append({"at": start, "hop": hop, "turn": _rng.randf() * TAU, "spin": _rng.randf_range(-9.0, 9.0), "size": size, "rests": false, "tip": _rng.randf() * TAU})
	for swarm in _swarms:
		swarm.multimesh.visible_instance_count = PARTS / 2


# One pair of blows as soon as no other falls, `strength` 1 for a whole one.
func beat(strength := 1.0) -> void:
	_strength = strength
	_asks = true


func _on_struck(blow_number: int, falling: Dictionary) -> void:
	if falling["place"] != PLACE:
		return
	if blow_number == 1:
		_listens = LISTENS
	_strike(blow_number == 1, falling["strength"])


func _on_dropped(falling: Dictionary) -> void:
	if falling["place"] == PLACE:
		_listens = 0.0


# The pairs that come while the machine fights without its clock, the first one `after` seconds from now.
func keep_beating(after: float) -> void:
	_wait = after


func fall_silent() -> void:
	_wait = INF
	_listens = 0.0
	_asks = false


# The machine stands still and hears it.
func heard() -> bool:
	return _listens > 0.0


# How bright the light under the floor is `r` metres out, 0 to 1.
func glow_at(r: float) -> float:
	var age := _glow_age - r / GLOW_WAVE
	if age < 0.0 or age >= GLOW_SECONDS:
		return 0.0
	return _glow_most * pow(1.0 - age / GLOW_SECONDS, 1.6)


func step(delta: float, ball: Vector3, velocity: Vector3) -> void:
	_listens = maxf(0.0, _listens - delta)
	_wait -= delta
	if _wait <= 0.0:
		beat()
	if _asks and _deep.fall(PLACE, global_position, _strength):
		_asks = false
		if _wait <= 0.0:
			_wait = EVERY
	_glow_age += delta
	_show_glow()
	_step_parts(delta, to_local(ball), velocity)
	_step_tins(delta, to_local(ball), velocity)


func _strike(strong: bool, strength: float) -> void:
	if _sound != null:
		_sound.play(LONG if strong else SHORT, linear_to_db(strength), 1.0, "SFX", LONG if strong else SHORT, PRIORITY)
	_glow_age = 0.0
	_glow_most = strength * (1.0 if strong else 0.6)
	var hop := (HOP_LONG if strong else HOP_SHORT) * sqrt(strength)
	for piece in _parts + _tins:
		piece["due"] = Vector2(piece["at"].x, piece["at"].z).length() / WAVE
		piece["hops"] = hop
	if is_inside_tree():
		for spot: Vector2 in DUST_AT:
			var at := global_position + Vector3(cos(spot.y), 0.0, sin(spot.y)) * spot.x
			at.y = float(ground.call(at.x, at.z)) + 0.15
			dust.emit(at, 14 if strong else 7)
	blow.emit(strong)


func _show_glow() -> void:
	var share := glow_at(0.0)
	_shaft.visible = share > 0.01
	_shaft_mat.set_shader_parameter("glow", FlashGuard.alpha(SHAFT_GLOW * share))


func _step_parts(delta: float, ball: Vector3, velocity: Vector3) -> void:
	for k in _parts.size():
		var piece := _parts[k]
		var up := float(ground.call(global_position.x + piece["at"].x, global_position.z + piece["at"].z)) - global_position.y
		if not _step_piece(piece, delta, ball, velocity, up):
			continue
		if not piece["rests"]:
			piece["turn"] += piece["spin"] * delta
			piece["tip"] += piece["spin"] * delta
		var stands := Basis(Vector3.UP, piece["turn"]) * Basis(Vector3.RIGHT, 0.0 if piece["rests"] else piece["tip"])
		_swarms[k % 2].multimesh.set_instance_transform(k / 2, Transform3D(stands.scaled(Vector3.ONE * piece["size"]), piece["at"] + Vector3.UP * 0.16 * piece["size"]))


func _step_tins(delta: float, ball: Vector3, velocity: Vector3) -> void:
	for tin in _tins:
		var up: float
		if is_instance_valid(tin["box"]) and not tin["box"].is_queued_for_deletion():
			up = float(tin["up"])
		else:
			up = float(ground.call(global_position.x + tin["at"].x, global_position.z + tin["at"].z)) - global_position.y
		if _step_piece(tin, delta, ball, velocity, up):
			_pose_tin(tin)


static func _pose_tin(tin: Dictionary) -> void:
	tin["node"].position = tin["at"]
	tin["node"].rotation.y = tin["turn"]


# One small thing: it hops when the blow reaches it, falls, and gives way to a ball that rolls through. True while it moves.
static func _step_piece(piece: Dictionary, delta: float, ball: Vector3, velocity: Vector3, up: float) -> bool:
	var at: Vector3 = piece["at"]
	var hop: Vector3 = piece["hop"]
	var lies: bool = at.y <= up + 0.01 and hop.y <= 0.0
	if piece.has("due"):
		piece["due"] -= delta
		if piece["due"] <= 0.0:
			if at.y <= up + 0.25:
				hop.y = piece["hops"]
				lies = false
			piece.erase("due")
	var off := at - ball
	if lies and velocity.length() > KICK_SPEED and off.length() < KICK_R:
		hop = Vector3(velocity.x, 0.0, velocity.z) * KICK_SHARE + Vector3(off.x, 0.0, off.z).normalized() * 4.0 + Vector3.UP * 5.0
		lies = false
	if lies and hop.length() < 0.05 and at.y > up - 0.05:
		return false
	hop.y -= PULL * delta
	at += hop * delta
	if at.y <= up:
		at.y = up
		hop = Vector3(hop.x * 0.35, -0.22 * hop.y if hop.y < -3.0 else 0.0, hop.z * 0.35)
		piece["rests"] = true
	piece["at"] = at
	piece["hop"] = hop
	return true


# The highest anything small stands above where it lies, for a test and the pictures.
func highest_hop() -> float:
	var most := 0.0
	for tin in _tins:
		if is_instance_valid(tin["box"]):
			most = maxf(most, tin["at"].y - float(tin["up"]))
	for piece in _parts:
		if piece["rests"]:
			most = maxf(most, piece["at"].y + global_position.y - float(ground.call(global_position.x + piece["at"].x, global_position.z + piece["at"].z)))
	return most


static func _shaft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 48
	for i in sides:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / sides)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / sides)
		var low := [a * SHAFT_R, b * SHAFT_R]
		var high := [a * SHAFT_R * 1.7 + Vector3.UP * SHAFT_UP, b * SHAFT_R * 1.7 + Vector3.UP * SHAFT_UP]
		for p in [[low[0], 1.0], [low[1], 1.0], [high[1], 0.0], [low[0], 1.0], [high[1], 0.0], [high[0], 0.0]]:
			st.set_color(Color(1.0, 1.0, 1.0, p[1]))
			st.set_normal(Vector3(p[0].x, 0.0, p[0].z).normalized())
			st.add_vertex(p[0])
	return st.commit()


static func _nut() -> ArrayMesh:
	return _toothed(6, 0.28, 0.5, 0.0)


static func _cog() -> ArrayMesh:
	return _toothed(10, 0.2, 0.44, 0.14)


# A flat ring with a hole, its rim cut into `sides`, each second one `tooth` further out.
static func _toothed(sides: int, hole: float, rim: float, tooth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var steps := sides if tooth == 0.0 else sides * 2
	for i in steps:
		var out := rim + (tooth if i % 2 == 0 else 0.0)
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / steps)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / steps)
		var up := Vector3.UP * 0.16
		for quad in [[a * hole + up, b * hole + up, b * out + up, a * out + up], [a * out + up, b * out + up, b * out - up, a * out - up],
				[b * hole + up, a * hole + up, a * hole - up, b * hole - up], [a * hole + up, a * out + up, a * out - up, a * hole - up], [b * out + up, b * hole + up, b * hole - up, b * out - up]]:
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_uv(Vector2(quad[k].x, quad[k].z))
				st.add_vertex(quad[k])
	st.generate_normals()
	st.generate_tangents()
	return st.commit()
