# smoke: timeout=360s fixed-fps=60
extends SceneTree

# A beaten Warden's body sinks into the ground behind low dust (hero_assets.gd, fallen_dust.gd), at 60, 90 and 120 steps
# a second, with the ball lying beside him, rolling past him and lying on him:
#   body    from the moment the dust rises he goes straight down, does not turn or shrink, and is under the ground
#           before he is taken away, 0.4 s after the dust rose;
#   ball    it moves as it does from the same place with nobody there, and never ends under the ground;
#   dust    no breath is wider than 2.5 m, nearer to the ball than 3 m, between the ball and the eye or above half of him.
# The dust's material is on the warm list of every park with a Warden.
# PLANT --plant-solid -> ball: a solid box stands where he lay until he is taken away
# PLANT --plant-blind -> dust: the breaths do not know where the ball is

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const WardenScript := preload("res://src/combat/warden.gd")
const FallenDust := preload("res://src/presentation/fallen_dust.gd")
const ParkAssets := preload("res://src/presentation/park_assets.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]
const AWAY := Vector3(70.0, 0.0, 70.0)
const LIES_S := 1.6
const WATCHED_S := 1.2
const PAST_MPS := 12.0

var _t := T.new("fallen_dust_test")
var _game
var _player
var _home := Vector3.ZERO


func _initialize() -> void:
	if not _t.refused:
		_run()


func _run() -> void:
	for park: String in PARKS:
		_t.check("%s warms the dust" % park, FallenDust.LOOK.resource_path in ParkAssets.paths(park))
	_game = Game.new()
	_game.test_mode = true
	_game.table = "alpha"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _frames(30)
	_game.run.set_max_hp(99999.0)
	if is_instance_valid(_game.flow.warden):
		_home = _game.flow.warden.global_position
	for enemy in get_nodes_in_group("enemy"):
		if enemy.get("kind") != "vault":
			enemy.queue_free()
	await _frames(2)
	var usual := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for place in ["beside", "past", "on"]:
			await _fall(place, hz)
	Engine.physics_ticks_per_second = usual
	_game.free()
	quit(_t.verdict())


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _fall(place: String, hz: int) -> void:
	var label := "ball %s, %d Hz" % [place, hz]
	var warden = WardenScript.new()
	_game.ctx.root.add_child(warden)
	warden.global_position = _home + AWAY
	var spec: Dictionary = _game.ctx.spawner.fleet.dress("warden", {"family": "swarm", "stage": 3, "plating": 90.0, "hp": 650.0, "reach": 30.0})
	spec.merge({"harpoon_anchor": true, "family": "swarm", "mounting": "headframe", "variant": "", "lies_s": LIES_S}, true)
	warden.setup(_player, _game.ctx.terrain, _game.ctx.root, Callable(_game.flow, "in_play"), 1.0, spec)
	await _frames(6)
	var body := warden.get_node_or_null("HeroWarden") as Node3D
	if not _t.check(label + ": the Warden was dressed", body != null):
		warden.queue_free()
		return
	var stay := warden.get_parent() as Node
	var eye := Camera3D.new()
	_game.ctx.root.add_child(eye)
	eye.look_at_from_position(body.global_position + Vector3(34.0, 16.0, 0.0), body.global_position)
	eye.make_current()
	warden.hp = 0.0
	warden.take_damage(0.0)
	var dust: Node3D = null
	for i in 4 * hz:
		await physics_frame
		dust = stay.get_node_or_null("FallenWardenDust")
		if dust != null or not is_instance_valid(body):
			break
	if not _t.check(label + ": dust rises while he lies there", dust != null and is_instance_valid(body)):
		eye.queue_free()
		return
	if T.plant_active("--plant-blind"):
		dust.keep_off(null)
	var box := _box(body)
	if T.plant_active("--plant-solid"):
		_make_solid(body, box)
	var middle := box.get_center()
	var ground: float = _game.ctx.terrain.height(middle.x, middle.z)
	var ball := Vector3(box.end.x + Tuning.RADIUS, 0.0, middle.z)
	ball.y = _game.ctx.terrain.height(ball.x, ball.z) + Tuning.RADIUS
	if place == "on":
		ball = Vector3(middle.x, box.end.y + Tuning.RADIUS, middle.z)
	var speed := Vector3(0.0, 0.0, PAST_MPS) if place == "past" else Vector3.ZERO
	var from := body.global_transform
	var last := from.origin.y
	var rose := 0
	var aside := 0.0
	var turned := 0.0
	var stood_s := 0.0
	var top := INF
	var wide := 0.0
	var near := INF
	var before := INF
	var high := -INF
	var seen := 0
	var track := PackedVector3Array()
	_player.reset_to(ball, speed)
	for i in roundi(WATCHED_S * hz):
		await physics_frame
		track.append(_player.ball_position())
		if is_instance_valid(body) and not body.is_queued_for_deletion():
			stood_s = float(i + 1) / hz
			var now := body.global_transform
			rose += int(now.origin.y > last + 0.001)
			last = now.origin.y
			aside = maxf(aside, Vector2(now.origin.x - from.origin.x, now.origin.z - from.origin.z).length())
			for axis in 3:
				turned = maxf(turned, now.basis[axis].distance_to(from.basis[axis]))
			top = _box(body).end.y
		if not is_instance_valid(dust):
			continue
		var shown: Vector3 = _player.shown_position()
		for breath: Dictionary in dust.shown():
			seen += 1
			var at: Vector3 = breath.at
			var reach: float = breath.reach
			wide = maxf(wide, reach * 2.0)
			near = minf(near, at.distance_to(shown) - reach)
			before = minf(before, at.distance_to(Geometry3D.get_closest_point_to_segment(at, shown, eye.global_position)) - reach)
			high = maxf(high, at.y + reach)
	_t.check(label + ": he goes straight down", rose == 0 and aside < 0.01, "%d steps up, %.3f m aside" % [rose, aside])
	_t.check(label + ": he does not turn or shrink", turned < 0.001, "%.4f" % turned)
	_t.check(label + ": he is under the ground before he is taken away", top < ground, "top %.2f m over the ground" % (top - ground))
	_t.check(label + ": he is gone after 0.4 s", not is_instance_valid(body) and absf(stood_s - 0.4) < 0.06, "%.3f s" % stood_s)
	_t.check(label + ": the dust shows", seen > 0, "%d breaths over all steps" % seen)
	_t.check(label + ": no breath is wider than 2.5 m", wide <= 2.5, "%.2f m" % wide)
	# The picture is up to two steps behind the ball.
	_t.check(label + ": no breath is nearer to the ball than 3 m", near >= 3.0 - PAST_MPS / 30.0, "%.2f m" % near)
	_t.check(label + ": no breath stands between ball and eye", before > 0.0, "%.2f m beside the line" % before)
	_t.check(label + ": no breath is higher than half of him", high <= middle.y + 0.05, "%.2f m over his middle" % (high - middle.y))
	while is_instance_valid(dust) or is_instance_valid(body):
		await physics_frame
	await _frames(2)
	_player.reset_to(ball, speed)
	var off := 0.0
	var under := INF
	for i in track.size():
		await physics_frame
		off = maxf(off, track[i].distance_to(_player.ball_position()))
		under = minf(under, track[i].y - _game.ctx.terrain.height(track[i].x, track[i].z))
	_t.check(label + ": it moves as if he were not there", off < 0.05, "%.3f m apart at most" % off)
	_t.check(label + ": it is never pressed under the ground", under > Tuning.RADIUS * 0.7, "lowest %.2f m over the ground" % under)
	eye.queue_free()
	await _frames(2)


static func _make_solid(body: Node3D, box: AABB) -> void:
	var solid := StaticBody3D.new()
	solid.top_level = true
	var shape := CollisionShape3D.new()
	var whole := BoxShape3D.new()
	whole.size = box.size
	shape.shape = whole
	solid.add_child(shape)
	body.add_child(solid)
	solid.global_transform = Transform3D(Basis.IDENTITY, box.get_center())


static func _box(body: Node3D) -> AABB:
	var box := AABB(body.global_position, Vector3.ZERO)
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree():
			box = box.merge(part.global_transform * part.get_aabb())
	return box
