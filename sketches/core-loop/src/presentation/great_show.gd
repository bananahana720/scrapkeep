extends Node3D
# The view and sound of the great ball: skin, glow, knocks, dust, steam, shards, a second small ball and one light from above.
# All places are the world's. None of its lights follow the run's lamps.

const PictureLayers := preload("res://src/core/picture_layers.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatRest := preload("res://src/world/great_rest.gd")
const GreatStone := preload("res://src/presentation/great_stone.gd")
const GreatView := preload("res://src/presentation/great_view.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const WallInLumps := preload("res://src/presentation/wall_in_lumps.gd")

const DUST := Color(0.62, 0.52, 0.42, 0.34)
const STEAM := Color(0.95, 0.97, 1.0, 0.6)
const STEAM_GONE := Color(0.8, 0.86, 0.95, 0.0)
# What breaks flies in so many pieces, and lies there so long before it is gone.
const BAND_PIECES := 9
const PIECE_LIES_S := 7.0
# What a push tears off the band that goes next, by how hard it was. The last piece waits for the end of the phase.
const TORN_HARD := 0.6
const PIECE_GOES_S := 1.2
const PIECE_MASS := 0.2
# As fast as the ball falls.
const PIECE_FALLS := 2.6
const TORN_SPARKS := Color(1.0, 0.36, 0.08)
const BRICK_DUST := Color(0.40, 0.34, 0.31, 0.5)
# A wall gives way where it is hit and then outward from there, so many metres a second. No piece waits longer than this.
const CRACK_MPS := 34.0
const CRACK_S := 0.5
# The water throws the stone: thin jets first, a column under them, then its drops come down and a white skirt drifts off.
const JETS := 7
const JET_S := 0.55
const COLUMN_S := 0.7
const DROPS_FALL := 26.0
const SKIRT_S := 3.2
# How far off its two knocks are felt, and how hard: the flat side coming down, and the edge.
const FELT_M := 170.0
const FELT := {"long": 0.34, "short": 0.16}
# Beyond this it sounds as if from here, only fainter, so its beat always tells where it is.
const HEARD_M := 55.0
const FAINTER_M := 45.0
# Its glow on the walls round it, and how much more once it has taken fire.
const GLOW_M := 120.0
const GLOW_HOT := 7.0
# How wide the light from above falls.
const DAY_ROUND_M := 19.0
const DAY := Color(0.86, 0.93, 1.0)
const DAY_S := 3.0
# The sound of the updraft: how loud, how long until it comes round again, and how dull.
const AIR_DB := -32.0
const AIR_S := 6.0
const AIR_RATE := 22050
const AIR_JOIN_S := 1.0
const AIR_DULL := 0.035
# An iron eye round each chain hole, in the colour of the hook's own line once a throw could reach it.
const EYE_M := 2.3
const EYE_THICK_M := 0.7
const EYE_OUT_M := 7.75
const EYE_LIT_M := Vector2(72.0, 82.0)
const GRIND_EVERY_S := 1.1
const GRIND_M := 90.0
# The second small ball is so many seconds behind the stone, between these distances.
const MATE_BEHIND_S := 1.3
const MATE_BEHIND_M := Vector2(11.0, 60.0)
const MATE_UP_M := 1.2

var player
var camera
var audio
# The second small ball.
var mate: OmniLight3D
# Not the run's: how a piece flies changes nothing.
var chance := RandomNumberGenerator.new()
var _cut := {}
var _daylight: SpotLight3D
var _shaft: MeshInstance3D
var _air := AudioStreamPlayer.new()
var _round: GreatBall
var _grind_in := 0.0
var _eyes: StandardMaterial3D
var _eyes_lit := false
var _shadow: Array[Decal] = []


func setup(player_ref, camera_ref, audio_ref) -> void:
	player = player_ref
	camera = camera_ref
	audio = audio_ref
	mate = _light(6.0, 26.0)
	add_child(mate)
	mate.top_level = true
	var dot := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	dot.mesh = mesh
	dot.material_override = HeatView.paint(HeatView.FIRE, 1.6)
	mate.add_child(dot)
	_open_roof()


# Everything of a stone that rolls its round, for as long as it rolls.
func follow(stone: GreatBall) -> void:
	_round = stone
	dress(stone.body())
	_eyes = HeatView.paint(HeatView.SOOT, 0.0)
	for side: float in [-1.0, 1.0]:
		stone.body().skin.add_child(_eye(side))
	stone.knocked.connect(knock)


func _eye(side: float) -> MeshInstance3D:
	var hoop := TorusMesh.new()
	hoop.inner_radius = EYE_M
	hoop.outer_radius = EYE_M + EYE_THICK_M
	var out := MeshInstance3D.new()
	out.mesh = hoop
	out.material_override = _eyes
	out.rotation.z = PI * 0.5
	out.position.x = side * EYE_OUT_M
	return out


func _light_eyes() -> void:
	var lit := _round.centre().distance_to(player.shown_position()) < (EYE_LIT_M.y if _eyes_lit else EYE_LIT_M.x)
	if lit == _eyes_lit:
		return
	_eyes_lit = lit
	var hook: Color = EventKinds.line_color("latched_world")
	_eyes.albedo_color = hook if lit else HeatView.SOOT
	_eyes.emission_enabled = lit
	_eyes.emission = hook
	_eyes.emission_energy_multiplier = 1.0


func _process(delta: float) -> void:
	if _round == null:
		return
	var fast := maxf(_round.now.speed, 1.0)
	var gap := clampf(fast * MATE_BEHIND_S, MATE_BEHIND_M.x, MATE_BEHIND_M.y)
	mate.global_position = _round.to_global(_round.path.where(maxf(0.0, _round.clock - gap / fast)).at + Vector3.UP * MATE_UP_M)
	_light_eyes()
	_grind_in -= delta
	if _grind_in <= 0.0 and _round.centre().distance_to(player.shown_position()) < GRIND_M:
		_grind_in = GRIND_EVERY_S
		hear(_round.centre(), -4.0, clampf(0.5 + fast / 80.0, 0.5, 1.1), "rock_grind_dust_hiss")


# The same shadow runs before a loose stone as before one on its round. `soon` as in great_bout.gd, empty for none.
func shade(soon: Array[Dictionary]) -> void:
	if _shadow.is_empty() and not soon.is_empty():
		_shadow = GreatView.shadow_under(self)
	for patch in _shadow:
		patch.visible = not soon.is_empty()
	if not soon.is_empty():
		GreatView.lay_shadow(_shadow, soon)


# It went over something at `at`.
func flattened(at: Vector3) -> void:
	dust(at, 40, 12.0, Vector3.UP, 80.0)
	hear(at, 2.0, 1.0, "rockfall_boom")


# Puts the skin and its glow on a great ball. `look` changes them.
func dress(on: Node3D) -> Node3D:
	var view := GreatStone.make()
	on.add_child(view)
	view.add_child(_light(2.2, GLOW_M))
	var hot := _light(0.0, GLOW_M)
	hot.name = "Hot"
	view.add_child(hot)
	# Its bands are cut now, so that none has to be in the middle of a fight.
	for band in GreatStone.BANDS:
		var _pieces := _sectors((view.get_node(band) as MeshInstance3D).mesh)
	return view


static func look(view: Node3D, bands: int, hot: bool, loose: bool) -> void:
	GreatStone.show(view, bands, 1.0 if hot else 0.0, 1.0 if loose else 0.0)
	view.get_node("Hot").light_energy = GLOW_HOT if hot else 0.0


static func _light(energy: float, reach: float) -> OmniLight3D:
	var out := OmniLight3D.new()
	out.light_color = HeatView.FIRE
	out.light_energy = energy
	out.omni_range = reach
	return out


# A push in the bowl. `into` points from the ball to the stone.
func pushed_off(strength: float, on_beat: bool, steamed: bool, into: Vector3) -> void:
	var at: Vector3 = player.shown_position()
	camera.kick(into, 0.2 + 0.3 * strength)
	_shake(0.12 + 0.25 * strength, 0.35)
	dust(at + into, 20 + int(40 * strength), 9.0, -into, 60.0)
	hear(at, 4.0 * strength, 1.1 if on_beat else 0.85, "rockfall_boom")
	if steamed:
		_steam(at, -into, 30.0)
		hear(at, 5.0, 0.8, "steam_whistle_percussion_drop")


# A push that sends it up a turn. What steam there is goes back and down and is gone in a second.
func pushed_up(way: Vector3, steamed: bool) -> void:
	var at: Vector3 = player.shown_position()
	camera.kick(way, 0.5 if steamed else 0.25)
	_shake(0.4 if steamed else 0.2, 0.4)
	dust(at + way + Vector3.DOWN, 40, 8.0, -way, 50.0)
	hear(at, 2.0, 0.9, "rockfall_boom")
	if not steamed:
		return
	for from: Vector3 in [at, mate.global_position]:
		_steam(from, (-way + Vector3.DOWN * 0.35).normalized(), 24.0)
	hear(at, 5.0, 0.8, "steam_whistle_percussion_drop")


func _shake(much: float, for_s: float) -> void:
	camera.shake(much, for_s)


func ground_on(at: Vector3, way: Vector3, strength: float) -> void:
	_shake(0.05 + 0.2 * strength, 0.2)
	dust(at - way * 3.0 + Vector3.DOWN * GreatBall.RADIUS * 0.8, 8 + int(40 * strength), 4.0, -way, 70.0)
	hear(at, -6.0 + 8.0 * strength, 0.8, "rock_grind_dust_hiss")


# It takes fire: a flash of flame and sparks all round it.
func burst(at: Vector3, colour: Color) -> void:
	_shake(0.35, 0.5)
	_puff(at, 90, Vector2(6.0, 6.0), Color(colour, 0.6), Color(colour, 0.0), Vector3.UP, 80.0, Vector2(12.0, 30.0), 1.3)
	hear(at, 5.0, 0.8, "crater_crump_sub_boom")


func _steam(at: Vector3, way: Vector3, spread: float) -> void:
	_puff(at, 90, Vector2(3.5, 3.5), STEAM, STEAM_GONE, way, spread, Vector2(16.0, 34.0), 0.9)


# The light from above comes on over `at`.
func let_day_in(at: Vector3) -> void:
	_daylight.global_position = at + Vector3.UP * GreatRest.HOLE_UP_M
	_shaft.global_position = at + Vector3.UP * (GreatRest.HOLE_UP_M * 0.5 - GreatBall.RADIUS)
	create_tween().tween_method(_let_in, 0.0, 1.0, DAY_S)


func shut_day_out() -> void:
	_let_in(0.0)


func knock(kind: String, at: Vector3) -> void:
	var near := clampf(1.0 - at.distance_to(player.shown_position()) / FELT_M, 0.0, 1.0)
	var foot := at + Vector3.DOWN * GreatBall.RADIUS * 0.85
	if near > 0.0:
		_shake(FELT[kind] * near * near, 0.45 if kind == "long" else 0.25)
	if kind == "long":
		hear(at, 4.0, 0.7, "crater_crump_sub_boom")
		dust(foot, 60, 9.0, Vector3.UP, 85.0)
		# A column over the walls, warm from below: where it is, from anywhere.
		_puff(foot, 16, Vector2(11.0, 11.0), Color(0.75, 0.42, 0.2, 0.30), Color(0.4, 0.25, 0.2, 0.0), Vector3.UP, 9.0, Vector2(14.0, 34.0), 3.2)
	else:
		hear(at, 0.0, 0.8, "rockfall_boom")
		dust(foot, 20, 5.0, Vector3.UP, 80.0)


func hear(at: Vector3, db: float, pitch: float, sound: String) -> void:
	var here: Vector3 = player.shown_position()
	var far: float = maxf(0.0, at.distance_to(here) - HEARD_M)
	at = here + (at - here).limit_length(HEARD_M)
	db -= far / FAINTER_M
	if audio != null:
		audio.play_at("boss_phase_changed", at, db, pitch, "SFX", sound)


func dust(at: Vector3, count: int, speed: float, way: Vector3, spread: float) -> void:
	_puff(at, count, Vector2(4.0, 4.0), DUST, Color(DUST, 0.0), way, spread, Vector2(speed * 0.4, speed), 1.4)


# A push tears pieces off the band at `hit`, where the ball struck. They fly up and aside, out of the ball's way.
func tear_band(skin: Node3D, band: String, hit: Vector3, going: Vector3, strength: float, steamed: bool) -> void:
	var whole: MeshInstance3D = skin.get_node(band)
	if whole.get_child_count() == 0:
		_part_band(whole)
	var standing := whole.get_children()
	standing.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(hit) < b.global_position.distance_squared_to(hit))
	var torn := 1 + int(strength >= TORN_HARD) + int(steamed)
	var left := standing.size()
	torn = mini(torn, maxi(mini(1, left - 1), int(left / 3.0)))
	var to_ball := skin.global_position.direction_to(hit)
	for part: MeshInstance3D in standing.slice(0, torn):
		var at := part.global_transform
		var out := (at.origin - skin.global_position).normalized()
		var aside := (out.slide(to_ball) + Vector3.UP).normalized()
		whole.remove_child(part)
		part.transform = Transform3D.IDENTITY
		_piece(part, part.mesh.get_aabb(), at, going * 0.6 + aside * chance.randf_range(13.0, 19.0), aside.cross(to_ball) * chance.randf_range(3.0, 6.0), 0.0)
		_puff(at.origin, 24, Vector2(0.5, 0.5), TORN_SPARKS, Color(TORN_SPARKS, 0.0), aside, 50.0, Vector2(14.0, 30.0), 0.5)


# The band stands there in its pieces from now on, so that each can go by itself. No layer draws the whole one.
func _part_band(whole: MeshInstance3D) -> void:
	for piece: Array in _sectors(whole.mesh):
		var chip: Mesh = piece[0]
		var part := _seen(chip)
		part.position = piece[1]
		PictureLayers.put(part, whole.layers)
		var shown: Dictionary = whole.get_meta(&"shown", {})
		for how: StringName in shown:
			part.set_instance_shader_parameter(how, shown[how])
		whole.add_child(part)
	PictureLayers.put(whole, 0)


# Every band whole again, for a fight that is tried again.
static func mend(skin: Node3D) -> void:
	for band in GreatStone.BANDS:
		var whole: MeshInstance3D = skin.get_node(band)
		for part: MeshInstance3D in whole.get_children():
			PictureLayers.put(whole, maxi(whole.layers, part.layers))
			part.free()


# One band of the stone `skin` bursts from where it sat, and its pieces fly off the way the stone goes and outward.
func burst_band(skin: Node3D, band: String, going: Vector3) -> void:
	var view: MeshInstance3D = skin.get_node(band)
	var middle := skin.global_position
	if view.get_child_count() == 0:
		_part_band(view)
	for part: MeshInstance3D in view.get_children():
		var at := part.global_transform
		var out := (at.origin - middle).normalized()
		var chip := part.mesh
		_piece(_seen(chip), chip.get_aabb(), at, going * 0.6 + (out + Vector3.UP * 0.35) * chance.randf_range(13.0, 21.0), out.cross(Vector3.UP) * chance.randf_range(2.0, 6.0), 0.0)
	_shake(0.45, 0.5)
	# Dry dust from under the bronze, and sparks where it tore.
	_puff(middle, 50, Vector2(5.0, 5.0), DUST, Color(DUST, 0.0), Vector3.UP, 180.0, Vector2(8.0, 20.0), 1.2)
	_puff(middle, 40, Vector2(0.5, 0.5), TORN_SPARKS, Color(TORN_SPARKS, 0.0), Vector3.UP, 180.0, Vector2(22.0, 42.0), 0.6)
	hear(middle, 5.0, 0.8, "crater_crump_sub_boom")


# The lumps of `kit` whose names begin so, each from its own place in `frame`, thrown `way` from the `hit`.
func break_up(kit: PackedScene, lump: String, frame: Transform3D, hit: Vector3, way: Vector3) -> void:
	var scene := kit.instantiate()
	for view: MeshInstance3D in scene.find_children(lump + "*", "MeshInstance3D", true, false):
		_throw_lump(_seen(view.mesh), view.mesh.get_aabb(), frame * view.transform, hit, way)
	scene.free()
	_dust_of_a_break(hit, way)


# The same for a wall that is one skin.
func break_wall(lumps: WallInLumps.Lumps, frame: Transform3D, hit: Vector3, way: Vector3) -> void:
	var wall := WallInLumps.new()
	add_child(wall)
	wall.stand(lumps, GreatStone.FINISH, frame)
	for i in lumps.middles.size():
		_throw_lump(wall.holders[i], lumps.boxes[i], frame.translated_local(lumps.middles[i]), hit, way)
	_dust_of_a_break(hit, way)


func _throw_lump(view: Node3D, box: AABB, at: Transform3D, hit: Vector3, way: Vector3) -> void:
	var off := at.origin - hit
	var wait := minf(off.length() / CRACK_MPS, CRACK_S)
	var out := (way + off.normalized() * 0.55 + Vector3.UP * 0.25).normalized()
	_piece(view, box, at, out * chance.randf_range(9.0, 24.0) * (1.0 - 0.5 * wait / CRACK_S),
		Vector3(chance.randf_range(-4.0, 4.0), chance.randf_range(-3.0, 3.0), chance.randf_range(-4.0, 4.0)), wait)


func _dust_of_a_break(hit: Vector3, way: Vector3) -> void:
	_shake(0.45, 0.6)
	# The dust is out before the big pieces are.
	_puff(hit, 90, Vector2(7.0, 7.0), BRICK_DUST, Color(BRICK_DUST, 0.0), way, 70.0, Vector2(12.0, 34.0), 2.2)
	_puff(hit, 40, Vector2(6.0, 6.0), BRICK_DUST, Color(BRICK_DUST, 0.0), -way, 80.0, Vector2(5.0, 14.0), 2.6)
	hear(hit, 5.0, 0.8, "crater_crump_sub_boom")
	hear(hit, 2.0, 0.8, "rockfall_boom")


# The water throws the stone. `stone` carries the last of it up with it.
func throw_up(foot: Vector3, stone: Node3D) -> void:
	_shake(0.6, 0.8)
	hear(foot, 6.0, 0.7, "steam_whistle_percussion_drop")
	hear(foot, 5.0, 0.7, "crater_crump_sub_boom")
	for i in JETS:
		var side := Vector3(sin(TAU * i / JETS), 0.0, cos(TAU * i / JETS))
		var jet := cloud_from(foot + side * 6.0, 26, Vector2(1.6, 1.6), STEAM, STEAM_GONE, (Vector3.UP + side * chance.randf_range(0.10, 0.45)).normalized(), 3.0, Vector2(30.0, 74.0), JET_S * chance.randf_range(0.8, 1.7))
		(jet.process_material as ParticleProcessMaterial).emission_sphere_radius = 0.4
	var column := cloud_from(foot, 110, Vector2(8.0, 8.0), Color(STEAM, 0.4), STEAM_GONE, Vector3.UP, 9.0, Vector2(26.0, 62.0), 1.6)
	column.explosiveness = 1.0 - COLUMN_S / column.lifetime
	(column.process_material as ParticleProcessMaterial).emission_sphere_radius = 5.0
	var skirt := cloud_from(foot, 80, Vector2(11.0, 11.0), Color(STEAM, 0.42), STEAM_GONE, Vector3.UP, 88.0, Vector2(9.0, 26.0), SKIRT_S)
	(skirt.process_material as ParticleProcessMaterial).gravity = Vector3(0.6, 1.2, 2.4)
	var drops := cloud_from(foot, 120, Vector2(0.7, 0.7), Color(STEAM, 0.95), Color(STEAM, 0.5), Vector3.UP, 24.0, Vector2(22.0, 46.0), 2.6)
	var fall: ParticleProcessMaterial = drops.process_material
	fall.gravity = Vector3.DOWN * DROPS_FALL
	fall.damping_min = 0.0
	fall.damping_max = 0.0
	var tail := HeatView.cloud(60, 1.1, Vector2(7.0, 7.0), Color(STEAM, 0.45), STEAM_GONE)
	tail.one_shot = true
	tail.explosiveness = 0.0
	(tail.process_material as ParticleProcessMaterial).emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	(tail.process_material as ParticleProcessMaterial).emission_sphere_radius = 4.0
	(tail.process_material as ParticleProcessMaterial).gravity = Vector3.DOWN * 4.0
	stone.add_child(tail)
	tail.emitting = true
	var _done := tail.finished.connect(tail.queue_free)


# It is there from the first moment, lets go after `wait`, falls, lies, and shrinks away.
func _piece(view: Node3D, size: AABB, at: Transform3D, speed: Vector3, spin: Vector3, wait: float) -> void:
	var bit := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size.size * 0.85
	shape.shape = box
	shape.position = size.get_center()
	bit.add_child(shape)
	bit.add_child(view)
	bit.mass = PIECE_MASS
	bit.gravity_scale = PIECE_FALLS
	bit.collision_layer = 0
	bit.freeze = wait > 0.0
	bit.top_level = true
	add_child(bit)
	bit.global_transform = at.orthonormalized()
	bit.linear_velocity = speed
	bit.angular_velocity = spin
	var life := bit.create_tween()
	if wait > 0.0:
		var _wait := life.tween_interval(wait)
		var _let_go := life.tween_callback(func() -> void:
			bit.freeze = false
			bit.linear_velocity = speed
			bit.angular_velocity = spin)
	var _lie := life.tween_interval(PIECE_LIES_S)
	var _shrink := life.tween_property(view, "scale", Vector3.ONE * 0.01, PIECE_GOES_S)
	var _gone := life.tween_callback(bit.queue_free)


static func _seen(mesh: Mesh) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = GreatStone.FINISH
	return view


# A band cut across into pieces: each its mesh round its own middle, and where that middle is on the band.
func _sectors(band: Mesh) -> Array:
	if _cut.has(band):
		return _cut[band]
	var arrays := band.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# It lies round the axis it is narrowest along.
	var axis := band.get_aabb().get_shortest_axis_index()
	var middle := band.get_aabb().get_center()
	var makers: Array[SurfaceTool] = []
	var centres := PackedVector3Array()
	var _centres := centres.resize(BAND_PIECES)
	var counts := PackedInt32Array()
	var _counts := counts.resize(BAND_PIECES)
	for i in BAND_PIECES:
		makers.append(SurfaceTool.new())
		makers[i].begin(Mesh.PRIMITIVE_TRIANGLES)
	var owner_of := PackedInt32Array()
	for i in range(0, corners.size(), 3):
		var p := (points[corners[i]] + points[corners[i + 1]] + points[corners[i + 2]]) / 3.0
		var off := p - middle
		var turn := atan2(off[(axis + 1) % 3], off[(axis + 2) % 3]) / TAU + 0.5
		var own := mini(int(turn * BAND_PIECES), BAND_PIECES - 1)
		var _added := owner_of.append(own)
		centres[own] += p
		counts[own] += 1
	for i in owner_of.size():
		var own := owner_of[i]
		for k in 3:
			var v := corners[i * 3 + k]
			makers[own].set_normal(normals[v])
			makers[own].set_color(colours[v])
			# Where it was on the whole band, so that its grain stays when the band comes apart.
			makers[own].set_uv(Vector2(points[v].x, points[v].y))
			makers[own].set_uv2(Vector2(points[v].z, 2.0))
			makers[own].add_vertex(points[v] - centres[own] / counts[own])
	var out := []
	for i in BAND_PIECES:
		if counts[i] > 0:
			out.append([makers[i].commit(), centres[i] / counts[i]])
	_cut[band] = out
	return out


# The cone of that light, and the dust in it.
func _open_roof() -> void:
	_daylight = SpotLight3D.new()
	_daylight.light_color = DAY
	_daylight.spot_range = GreatRest.HOLE_UP_M * 1.8
	_daylight.spot_angle = rad_to_deg(atan(DAY_ROUND_M / GreatRest.HOLE_UP_M))
	_daylight.spot_attenuation = 0.3
	_daylight.shadow_enabled = true
	_daylight.rotation.x = -PI * 0.5
	add_child(_daylight)
	_daylight.top_level = true
	_shaft = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = GreatRest.HOLE_M
	mesh.bottom_radius = DAY_ROUND_M
	mesh.height = GreatRest.HOLE_UP_M
	mesh.cap_top = false
	mesh.cap_bottom = false
	_shaft.mesh = mesh
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = "shader_type spatial;\nrender_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled;\nuniform float lit = 0.0;\nuniform vec3 day : source_color;\nvoid fragment() {\n\tfloat edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);\n\tALBEDO = day;\n\tALPHA = lit * edge * mix(0.34, 0.06, UV.y * 2.0);\n}"
	look.set_shader_parameter("day", DAY)
	_shaft.material_override = look
	add_child(_shaft)
	_shaft.top_level = true
	_air.stream = _moving_air()
	_air.bus = "SFX"
	add_child(_air)
	_let_in(0.0)


func _let_in(much: float) -> void:
	_daylight.light_energy = 14.0 * much
	_daylight.visible = much > 0.0
	_shaft.visible = much > 0.0
	_shaft.material_override.set_shader_parameter("lit", much)
	_air.volume_db = AIR_DB + linear_to_db(maxf(much, 0.001))
	if _air.playing != (much > 0.0):
		_air.playing = much > 0.0


# Dull noise that swells twice a round, its end laid over its beginning so that it never clicks.
static func _moving_air() -> AudioStreamWAV:
	var dice := RandomNumberGenerator.new()
	dice.seed = 8
	var count := int(AIR_S * AIR_RATE)
	var join := int(AIR_JOIN_S * AIR_RATE)
	var made := PackedFloat32Array()
	made.resize(count + join)
	var one := 0.0
	var two := 0.0
	for i in count + join:
		one += (dice.randf_range(-1.0, 1.0) - one) * AIR_DULL
		two += (one - two) * AIR_DULL * 2.0
		made[i] = two * 3.0 * (1.0 + 0.45 * sin(TAU * 2.0 * i / count))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var s := made[i] if i >= join else made[i] * sqrt(float(i) / join) + made[count + i] * sqrt(1.0 - float(i) / join)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = AIR_RATE
	out.loop_mode = AudioStreamWAV.LOOP_FORWARD
	out.loop_end = count
	out.data = data
	return out


func _puff(at: Vector3, count: int, size: Vector2, colour: Color, fade: Color, way: Vector3, spread: float, speed: Vector2, life: float) -> void:
	var _cloud := cloud_from(at, count, size, colour, fade, way, spread, speed, life)


# The same for one that is changed once it is made.
func cloud_from(at: Vector3, count: int, size: Vector2, colour: Color, fade: Color, way: Vector3, spread: float, speed: Vector2, life: float) -> GPUParticles3D:
	var out := HeatView.cloud(count, life, size, colour, fade)
	out.one_shot = true
	out.explosiveness = 0.95
	var how: ParticleProcessMaterial = out.process_material
	how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	how.emission_sphere_radius = 1.5
	how.direction = way
	how.spread = spread
	how.initial_velocity_min = speed.x
	how.initial_velocity_max = speed.y
	how.damping_min = speed.x
	how.damping_max = speed.y
	how.gravity = Vector3.ZERO
	add_child(out)
	out.top_level = true
	out.global_position = at
	out.emitting = true
	out.finished.connect(out.queue_free)
	return out
