# smoke: solo timeout=480s fixed-fps=120
extends SceneTree

# While the Lamp Warden can be struck he is drawn whole. Six balls leave a lit tube at speed and meet him, four more come
# at him over the floor. In every picture until the blow lands the share of him that is drawn is worked out part by part
# from what the renderer goes by: the layer it is on, its transparency and what its paint loses this near the lens.
# PLANT --plant-goes -> [60 Hz: he is whole in every picture until the blow lands]
# Evidence limit: the start of each approach is placed. The share is reckoned, not read off a picture.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const WHOLE := 0.98
const RUN_S := 3.0
# [pieces left, tube], and with no tube over the floor from so many degrees.
const WAYS := [[3, 0], [3, 1], [3, 2], [2, 0], [2, 1], [2, 2]]
const FLOOR := [0.0, 90.0, 180.0, 270.0]

var t := T.new("lamp_warden_solid_test")
var _game
var _warden
var _fight
var _body: Node3D
var _pictures := 0
var _least := 1.0
var _thin := []
var _case := ""
var _watching := false
var _eye := Eye.new()


class Eye extends Node:
	var look := Callable()

	func _init() -> void:
		process_priority = 4096

	func _process(_delta: float) -> void:
		if look.is_valid():
			look.call()


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	root.add_child(_eye)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and _game.ctx.terrain.is_ready(4):
			break
	_warden = _game.flow.warden
	for i in 900:
		if _warden.mount_driver.caisson != null:
			break
		await physics_frame
	_fight = _warden.mount_driver.caisson
	_body = _warden.get_node_or_null("HeroWarden") as Node3D
	var rate := Engine.physics_ticks_per_second
	if t.check("the park uses the caisson and he wears his body", _fight != null and _body != null):
		if T.plant_active("--plant-goes"):
			_fight.stays_whole = false
		_eye.look = _look
		for hz: int in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			await _approach(hz)
		_eye.look = Callable()
	Engine.physics_ticks_per_second = rate
	StageLocks.active = locks
	_game.free()
	_eye.free()
	quit(t.verdict())


func _approach(hz: int) -> void:
	_pictures = 0
	_least = 1.0
	_thin.clear()
	var struck := 0
	for k in WAYS.size() + FLOOR.size():
		var left: int = WAYS[k][0] if k < WAYS.size() else 2
		await _anew(left)
		if k < WAYS.size():
			var way = _fight.ways[WAYS[k][1]]
			_fight.lit = WAYS[k][1]
			_case = "tube %d, %d left" % [WAYS[k][1], left]
			var lip: Transform3D = way.frame(way.total - 6.0)
			_game.camera.snap((lip.basis.z * Vector3(1, 0, 1)).normalized())
			_game.player.reset_to(lip.origin + lip.basis.y * way.lift(way.total - 6.0), lip.basis.z * (26.0 + 3.0 * (k % 3)))
		else:
			var out := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(FLOOR[k - WAYS.size()]))
			_case = "floor %.0f" % FLOOR[k - WAYS.size()]
			_warden.open_guard(Fight.WINDOW)
			_game.camera.snap(-out)
			var at: Vector3 = _warden.global_position + out * 26.0
			at.y = _warden.global_position.y
			_game.player.reset_to(at, -out * 24.0 + Vector3.UP * 6.0)
		_watching = true
		for i in roundi(RUN_S * hz):
			_game.run.hp = _game.run.max_hp
			_fight.rig.call_off()
			await physics_frame
			if _warden.chunks_left() < left:
				struck += 1
				break
		_watching = false
		_call_home()
	print("SOLID %d Hz: %d of %d balls struck him, %d pictures with him open, least share drawn %.2f, thin in %d: %s" \
		% [hz, struck, WAYS.size() + FLOOR.size(), _pictures, _least, _thin.size(), _thin.slice(0, 8)])
	t.check("%d Hz: most of the balls strike him" % hz, struck * 10 >= (WAYS.size() + FLOOR.size()) * 7, str(struck))
	t.check("%d Hz: he is whole in every picture until the blow lands" % hz, _pictures > 60 and _thin.is_empty(),
		"%d of %d pictures, least %.2f" % [_thin.size(), _pictures, _least])


func _look() -> void:
	if not _watching or not _warden.staggered():
		return
	_pictures += 1
	var lens: Vector3 = _game.camera.cam.global_position
	var all := 0.0
	var drawn := 0.0
	for part: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		var box: AABB = part.global_transform * part.get_aabb()
		var size := box.size.x * box.size.y + box.size.y * box.size.z + box.size.z * box.size.x
		all += size
		if part.layers == 0:
			continue
		var kept := 1.0
		for i in part.mesh.get_surface_count():
			var paint := part.get_active_material(i) as BaseMaterial3D
			if paint != null and paint.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED:
				kept = minf(kept, clampf(inverse_lerp(paint.distance_fade_min_distance, paint.distance_fade_max_distance, lens.distance_to(box.get_center())), 0.0, 1.0))
		drawn += size * kept * (1.0 - part.transparency)
	var share := drawn / maxf(all, 0.001)
	_least = minf(_least, share)
	if share < WHOLE:
		_thin.append([_case, snappedf(share, 0.01), snappedf(_game.player.shown_position().distance_to(_warden.global_position), 0.1)])


func _anew(left: int) -> void:
	_warden.close_guard()
	_warden.posture_model().chunks = left
	_warden.hp = _warden.max_hp
	var rest: Vector3 = _game.ctx.terrain.drop_point(_fight.centre.x, _fight.centre.z + 24.0, 1.3)
	_game.player.reset_to(rest, Vector3.ZERO)
	for i in roundi(1.5 * Engine.physics_ticks_per_second):
		_game.run.hp = _game.run.max_hp
		_fight.rig.call_off()
		await physics_frame
	_fight.lose(left)
	_fight.rig.call_off()


func _call_home() -> void:
	for foe in get_nodes_in_group("enemy"):
		if foe != _warden and not foe.is_dead():
			foe.withdraw()
