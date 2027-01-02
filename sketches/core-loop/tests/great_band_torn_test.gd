extends SceneTree
# smoke: fixed-fps=60
# guards: src/presentation/great_show.gd tear_band mend burst_band
# guards: src/presentation/great_stone.gd show
# guards: src/presentation/great_fight.gd begin
#
# In the last fight every push tears pieces off the band of the stone that goes next, and the end of the phase throws the rest.
# PLANT --plant-untorn -> [a push takes the nearest pieces off a whole band, more when it was hard or had steam]
# PLANT --plant-last -> [however often it is pushed, the last piece stays]
# PLANT --plant-solid -> [a torn piece is a body of its own from where it sat, and passes through the ball]
# PLANT --plant-astray -> [what still stands is drawn where it was on the whole band, and the whole one is not]
# PLANT --plant-cold -> [heat and loose reach the pieces]
# PLANT --plant-all-nine -> [the end of a phase throws only what still stands]
# PLANT --plant-landed-whole -> [the landing throws only what the last phase left standing]
# PLANT --plant-unmended -> [a fight that begins again has every band whole]
# PLANT --plant-other-band -> [each phase tears its own band and no other]

const GameEvents := preload("res://src/core/game_events.gd")
const GreatBout := preload("res://src/world/great_bout.gd")
const GreatFight := preload("res://src/presentation/great_fight.gd")
const GreatGround := preload("res://src/world/great_ground.gd")
const GreatShow := preload("res://src/presentation/great_show.gd")
const GreatStone := preload("res://src/presentation/great_stone.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const LIGHT := 0.3
const HARD := 1.0
# How hard, whether with steam, and how many pieces that takes off a whole band.
const PUSHES := [[LIGHT, false, 1], [HARD, false, 2], [LIGHT, true, 2], [HARD, true, 3]]
const FROM: Array[Vector3] = [Vector3(1.0, 0.1, 0.2), Vector3(-0.3, 0.2, 1.0), Vector3(-0.8, 0.5, -0.6)]
const REACH_M := 9.3
const NEXT: Array[String] = ["Band4", "Band3", "Band2"]


# All that a push asks of the camera.
class Onlooker:
	func shake(_much: float, _for_s: float) -> void:
		pass

	func kick(_way: Vector3, _much: float) -> void:
		pass


var t := T.new("great_band_torn_test")
var fight := GreatFight.new()
var player := PlayerBall.new()
var skin: Node3D


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	root.add_child(player)
	player.setup(Tuning.new(), events, Vector3.UP * 300.0)
	var ground := GreatGround.new()
	ground.land = GreatGround.read("res://assets/grounds/climb.heights")
	root.add_child(fight)
	fight.add_child(ground)
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/grounds/climb.json"))
	fight.setup(player, Onlooker.new(), null, ground, plan)
	# The stone stands still, and only this test pushes it.
	fight.bout.set_physics_process(false)
	fight.works.set_physics_process(false)
	skin = fight.bout.body().find_child("Band4", true, false).get_parent()
	await physics_frame
	_nearest()
	_last()
	_standing()
	await _heat()
	_burst()
	_landing()
	_mended()
	_phases()
	await _flight()
	# It stands in no tree until the climb is lit.
	fight.lamps.free()
	fight.free()
	player.free()
	quit(t.verdict())


func _band(band: String) -> MeshInstance3D:
	return skin.get_node(band)


func _pieces(band: String) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	out.assign(_band(band).get_children())
	return out


func _flying() -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	out.assign(fight.show.get_children().filter(func(n: Node) -> bool: return n is RigidBody3D))
	return out


# Every band whole and nothing in the air.
func _fresh() -> void:
	GreatShow.mend(skin)
	for bit in _flying():
		bit.free()


func _hit(from: Vector3) -> Vector3:
	return skin.global_position + from.normalized() * REACH_M


func _tear(band: String, from: Vector3, strength: float, steamed: bool) -> void:
	fight.show.tear_band(skin, band, _hit(from), Vector3.ZERO, strength, steamed)


func _nearest() -> void:
	var wrong: Array[String] = []
	for from in FROM:
		for push: Array in PUSHES:
			_fresh()
			if not T.plant_active("--plant-untorn"):
				_tear("Band4", from, push[0], push[1])
			var furthest := 0.0
			for bit in _flying():
				furthest = maxf(furthest, bit.global_position.distance_to(_hit(from)))
			var next := INF
			for part in _pieces("Band4"):
				next = minf(next, part.global_position.distance_to(_hit(from)))
			var torn := _flying().size()
			if torn != push[2] or torn + _pieces("Band4").size() != GreatShow.BAND_PIECES or furthest > next:
				wrong.append("%s from %s: %d torn, out to %.1f m, the next at %.1f m" % [push, from, torn, furthest, next])
	var _ok := t.check("a push takes the nearest pieces off a whole band, more when it was hard or had steam", wrong.is_empty(), ", ".join(wrong))


func _last() -> void:
	_fresh()
	var left: Array[int] = []
	for i in 12:
		_tear("Band4", FROM[i % FROM.size()], HARD, true)
		left.append(_pieces("Band4").size() - int(i == 11 and T.plant_active("--plant-last")))
	var _ok := t.check("however often it is pushed, the last piece stays", left[0] < GreatShow.BAND_PIECES and left.min() == 1 and left[-1] == 1, str(left))


# How far a piece is at most from where its corners were on the whole band: each corner carries that place.
func _astray(part: MeshInstance3D, whole: MeshInstance3D) -> float:
	var arrays := part.mesh.surface_get_arrays(0)
	var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var rest: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var rest_z: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var most := 0.0
	for i in spots.size():
		# The shader takes the place from here only with this mark.
		if rest_z[i].y < 1.5:
			return INF
		most = maxf(most, (part.global_transform * spots[i]).distance_to(whole.global_transform * Vector3(rest[i].x, rest[i].y, rest_z[i].x)))
	return most


# Where the corners of a mesh are and what colour they have, each so many times.
static func _corners(mesh: Mesh, at_rest: bool, into: Dictionary[String, int], by: int) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var order: PackedInt32Array = PackedInt32Array(range(spots.size())) if at_rest else arrays[Mesh.ARRAY_INDEX]
	for i in order:
		var spot := spots[i]
		if at_rest:
			var rest: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var rest_z: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
			spot = Vector3(rest[i].x, rest[i].y, rest_z[i].x)
		var key := "%s %s" % [spot.snappedf(0.001), colours[i].to_html()]
		into[key] = into.get(key, 0) + by


func _standing() -> void:
	_fresh()
	var whole := _band("Band4")
	var layers := whole.layers
	_tear("Band4", FROM[0], LIGHT, false)
	if T.plant_active("--plant-astray"):
		_pieces("Band4")[3].position *= 1.02
	var wrong: Array[String] = []
	if whole.layers != 0 or layers == 0:
		wrong.append("the whole band is on layers %d, before %d" % [whole.layers, layers])
	var corners: Dictionary[String, int] = {}
	_corners(whole.mesh, false, corners, 1)
	_corners((_flying()[0].find_children("*", "MeshInstance3D", false, false)[0] as MeshInstance3D).mesh, true, corners, -1)
	for part in _pieces("Band4"):
		_corners(part.mesh, true, corners, -1)
		var off := _astray(part, whole)
		if off > 0.01:
			wrong.append("a piece is %.2f m off" % off)
		if part.layers != layers or not part.is_visible_in_tree() or part.material_override != whole.material_override or part.cast_shadow != whole.cast_shadow:
			wrong.append("a piece is not drawn as the band was")
	var odd := corners.values().filter(func(n: int) -> bool: return n != 0).size()
	if odd > 0:
		wrong.append("%d corners are not those of the band" % odd)
	var _ok := t.check("what still stands is drawn where it was on the whole band, and the whole one is not", wrong.is_empty(), ", ".join(wrong))


func _heat() -> void:
	_fresh()
	_tear("Band4", FROM[0], LIGHT, false)
	# As the fight itself tells them.
	fight.bout.hot = true
	await process_frame
	await process_frame
	var told := _said("Band4")
	fight.bout.hot = false
	GreatStone.show(skin, 4, 0.25, 0.75)
	if T.plant_active("--plant-cold"):
		_pieces("Band4")[2].set_instance_shader_parameter("heat", 0.0)
	var then := _said("Band4")
	var _ok := t.check("heat and loose reach the pieces", told == [[1.0, 0.0]] and then == [[0.25, 0.75]], "%s, then %s" % [told, then])


# The different heats and loosenesses of its pieces.
func _said(band: String) -> Array:
	var out := []
	for part in _pieces(band):
		var one := [part.get_instance_shader_parameter("heat"), part.get_instance_shader_parameter("loose")]
		if one not in out:
			out.append(one)
	return out


func _burst() -> void:
	var thrown: Array[int] = []
	for pushes: int in [0, 1, 12]:
		_fresh()
		for i in pushes:
			_tear("Band4", FROM[0], HARD, false)
		var torn := _flying().size()
		if pushes == 1 and T.plant_active("--plant-all-nine"):
			GreatShow.mend(skin)
		fight.show.burst_band(skin, "Band4", Vector3.ZERO)
		thrown.append(_flying().size() - torn)
	var _ok := t.eq("the end of a phase throws only what still stands", thrown, [9, 7, 1])


static func _mesh_of(piece: Node) -> Mesh:
	var view: MeshInstance3D = piece if piece is MeshInstance3D else piece.find_children("*", "MeshInstance3D", false, false)[0]
	return view.mesh


# The stone itself comes down: its landing begins the climb before it tells that the band goes.
func _landing() -> void:
	_fresh()
	fight.begin(GreatBout.HOT)
	for i in 2:
		_tear("Band2", FROM[0], HARD, true)
	var stood := _pieces("Band2").size()
	var torn := _flying()
	var bronze := _pieces("Band2").map(_mesh_of) + torn.map(_mesh_of)
	if T.plant_active("--plant-landed-whole"):
		var _heard := fight.bout.landed.connect(func(_at: Vector3) -> void: GreatShow.mend(skin))
	fight.bout.state = GreatBout.THROWN
	var rate := Engine.physics_ticks_per_second
	for i in int(GreatBout.FLIGHT_S * 2.0) * rate:
		if fight.bout.state == GreatBout.DONE:
			break
		fight.bout.step(1.0 / rate)
	# The posts of the way out break as well, and their lumps are not of the band.
	var thrown := _flying().filter(func(bit: RigidBody3D) -> bool: return _mesh_of(bit) in bronze).size() - torn.size()
	var _ok := t.check("the landing throws only what the last phase left standing",
		fight.bout.state == GreatBout.DONE and fight.phase == GreatBout.THROWN and stood < GreatShow.BAND_PIECES and thrown == stood, "%d stood, %d thrown" % [stood, thrown])


func _mended() -> void:
	var wrong: Array[String] = []
	# The last one begins again after the climb, which itself mends nothing.
	for which: int in [GreatBout.GROOVE, GreatBout.FREE, GreatBout.HOT, GreatBout.THROWN]:
		_fresh()
		for band in GreatStone.BANDS:
			_tear(band, FROM[0], HARD, true)
		fight.show.burst_band(skin, "Band4", Vector3.ZERO)
		fight.begin(which)
		if which == GreatBout.THROWN:
			fight.begin(GreatBout.GROOVE)
		if T.plant_active("--plant-unmended"):
			_tear("Band2", FROM[0], LIGHT, false)
		for band in GreatStone.BANDS:
			if not _pieces(band).is_empty() or _band(band).layers != 1:
				wrong.append("phase %d, %s: %d pieces, layers %d" % [which, band, _pieces(band).size(), _band(band).layers])
	var _ok := t.check("a fight that begins again has every band whole", wrong.is_empty(), ", ".join(wrong))


# As the fight goes: a push, then the end of the phase.
func _phases() -> void:
	_fresh()
	fight.begin(GreatBout.GROOVE)
	var seen := []
	for which: int in [GreatBout.GROOVE, GreatBout.FREE, GreatBout.HOT]:
		if T.plant_active("--plant-other-band") and which == GreatBout.FREE:
			fight.phase = GreatBout.HOT
		var before := _torn_of()
		player.reset_to(_hit(FROM[1]))
		fight.bout.pushed.emit(LIGHT, false, false, Vector3.UP)
		var now := _torn_of()
		seen.append(GreatStone.BANDS.filter(func(band: String) -> bool: return now[band] != before[band]))
		if which < GreatBout.HOT:
			fight.bout.band_burst.emit(which + 1, Vector3.ZERO)
	var _ok := t.eq("each phase tears its own band and no other", seen, NEXT.map(func(band: String) -> Array: return [band]))


func _torn_of() -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	for band in GreatStone.BANDS:
		out[band] = _pieces(band).size()
	return out


func _flight() -> void:
	_fresh()
	_tear("Band4", FROM[0], LIGHT, false)
	var bit := _flying()[0]
	var view: MeshInstance3D = bit.find_children("*", "MeshInstance3D", false, false)[0]
	var off := _astray(view, _band("Band4"))
	var layer := bit.collision_layer
	if T.plant_active("--plant-solid"):
		bit.collision_layer = 1
	# Sent straight through the ball, high over everything.
	player.reset_to(Vector3.UP * 300.0)
	await physics_frame
	bit.global_position = player.ball_position() + Vector3.LEFT * 4.0
	bit.linear_velocity = Vector3.RIGHT * 40.0
	var near := INF
	var shoved := 0.0
	for i in 15:
		await physics_frame
		near = minf(near, bit.global_position.distance_to(player.ball_position()))
		shoved = maxf(shoved, absf(player.active_body().linear_velocity.x))
	var through := bit.global_position.x > player.ball_position().x + 1.0
	var _ok := t.check("a torn piece is a body of its own from where it sat, and passes through the ball",
		off < 0.01 and layer == 0 and near < 1.0 and through and shoved < 0.01,
		"%.3f m off, layer %d, %.1f m from its middle, ball shoved %.2f m/s" % [off, layer, near, shoved])
