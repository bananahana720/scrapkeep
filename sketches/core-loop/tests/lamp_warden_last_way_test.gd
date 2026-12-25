# smoke: solo timeout=900s fixed-fps=120
extends SceneTree

# The way on in every round of the Lamp Warden's fight: to the plate with four pieces and with the last one, and to a lit
# mouth. Balls that keep rolling, some towards the plate, some across it and some away from it, eight of them with the last
# piece and three in each round before, are steered at the mark with the stick alone, with a machine beside the way. None is hit, no red lies between it and the mark, never more than two marks are up at once, and
# neither he nor the last lamp's cage hangs before the mark. The marks still come. A ball that stops is struck.
# And a blow on his shut cage is told no where the ball met him: a small pale grille and a knock of its own.
# PLANT --plant-on-the-way -> [60 Hz, 3 left: no ball that keeps rolling is hit]
# PLANT --plant-on-the-way -> [60 Hz, 2 left: no red between the ball and the mark]
# PLANT --plant-before-the-mark -> [60 Hz, 1 left: he hangs clear of the mark]
# PLANT --plant-low-lamp -> [60 Hz, 1 left: so does the last lamp's cage]
# PLANT --plant-no-grille -> [60 Hz: a blow on the shut cage puts up the grille]
# PLANT --plant-dull -> [60 Hz: and sounds like nothing else]
# Evidence limit: the start of each ride is placed and the blow on the cage is struck by the test. The steering is a
# simple one, not a player's. How it looks is for a drawn run.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Intent := preload("res://src/movement/intent.gd")
const Cage := preload("res://src/combat/caisson_cage.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const FLAT := Vector3(1, 0, 1)
const RATES := [60, 90, 120]
const FROM_M := 33.0
const RIDE_S := 12.0
const HEADING := 0.92
const OWN_HEAT := "heat_cook_off"
const MACHINES := ["burrower", "prop_crew", "pit_jaw", "lamp_swarm", "chaser"]
# Half his cage and a little, and half the lamp's cage.
const HE_CLEAR_M := 5.5
const LAMP_CLEAR_M := 3.0

var t := T.new("lamp_warden_last_way_test")
var _game
var _warden
var _fight
var _marks := []
var _hits := []


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	node_added.connect(func(node: Node) -> void:
		if node.get_script() == Telegraph:
			_marks.append(node))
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
	var rate := Engine.physics_ticks_per_second
	if t.check("the park uses the caisson", _fight != null):
		_fight.spares_way = not T.plant_active("--plant-on-the-way")
		_fight.hangs_aside = not T.plant_active("--plant-before-the-mark")
		_fight.rig.lifts_lantern = not T.plant_active("--plant-low-lamp")
		if T.plant_active("--plant-no-grille"):
			_fight.cage.shows_refusal = false
		if T.plant_active("--plant-dull"):
			_warden.remove_meta("shut_sound")
		_game.events.player_hit.connect(func(amount: float, source: String) -> void:
			if source != OWN_HEAT:
				_hits.append([source, snappedf(amount, 0.1)]))
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			for left: int in [4, 3, 2, 1]:
				await _rides(hz, left, 8 if left == 1 else 3)
			await _stopped(hz)
			await _refused(hz)
	Engine.physics_ticks_per_second = rate
	StageLocks.active = locks
	_game.free()
	quit(t.verdict())


func _rides(hz: int, left: int, rides: int) -> void:
	var label := "%d Hz, %d left" % [hz, left]
	var hits := []
	var red := []
	var most := 0
	var over := []
	var he_near := INF
	var lamp_near := INF
	var struck := 0
	var inside := 0
	var laid := 0
	var rolled := 0.0
	var walked := 0
	for k in rides:
		var out := Vector3.BACK.rotated(Vector3.UP, TAU * k / rides)
		var ball := await _anew(_fight.centre + out * FROM_M, left)
		var kind: String = MACHINES[k % MACHINES.size()]
		_warden.fleet.combat.spawn_enemy(kind, _over(_fight.centre + out * 17.0 + out.cross(Vector3.UP) * 5.0))
		var start: Vector3 = [-out, out.cross(Vector3.UP), (out * 0.5 - out.cross(Vector3.UP)).normalized()][k % 3]
		_game.player.reset_to(ball, start * 15.0)
		_hits.clear()
		var known := {}
		var in_time := false
		var crowded := 0
		for i in roundi(RIDE_S * hz):
			_game.run.hp = _game.run.max_hp
			_steer()
			await physics_frame
			ball = _game.player.shown_position()
			var up := _marks_up()
			most = maxi(most, up.size())
			# Two machines that begin in the same tick stand for that one tick, then the fight breaks the second one off.
			crowded = crowded + 1 if up.size() > Fight.MOST_RED else 0
			if crowded > 1:
				over.append([k, i, up.map(func(mark) -> String: return String(mark.get_parent().name))])
			for fall in _fight.rig.falls:
				known[fall.ring.get_instance_id()] = true
			if _fight.riding >= 0 and _fight.riding in [_fight.lit, _fight.alternate]:
				in_time = true
				break
			rolled += 1.0 / hz
			if not _fight.wants_knock() and _fight.pointed < 0:
				continue
			var goal: Vector3 = _fight.centre if _fight.wants_knock() else _fight.mouth(_fight.pointed)
			var to: Vector3 = (goal - ball) * FLAT
			var lens: Vector3 = _game.camera.cam.global_position
			var mark: Vector3 = _fight.centre + Vector3.UP
			if i > hz / 2 and left == 1 and _fight.wants_knock():
				he_near = minf(he_near, _beside(lens, mark, _warden.global_position))
				lamp_near = minf(lamp_near, _beside(lens, mark, _fight.rig.lantern.global_position))
			if to.length() > 2.0 and _game.player.planar_velocity().normalized().dot(to.normalized()) > HEADING:
				walked += 1
				for sign in up:
					if range(21).any(func(step: int) -> bool: return sign.gap_to(ball + to * (step / 20.0)) <= 0.0):
						red.append([k, i, String(sign.get_parent().name)])
						break
		struck += int(_fight.lit >= 0)
		inside += int(in_time)
		laid += known.size()
		if not _hits.is_empty():
			hits.append([k, kind, _hits.duplicate()])
		_call_home()
	print("LAST %s: %d struck the plate, %d in the tube, %.1f s rolled, %d marks laid, most %d at once, red on %d of %d ticks, he %.1f m and lamp %.1f m from the line, hits %s" \
		% [label, struck, inside, rolled, laid, most, red.size(), walked, he_near, lamp_near, hits])
	t.eq("%s: a mouth is lit for every ball" % label, struck, rides)
	t.check("%s: most of them take a tube that answers" % label, inside * 4 >= rides * 3, "%d of %d" % [inside, rides])
	t.check("%s: no ball that keeps rolling is hit" % label, hits.is_empty(), str(hits))
	t.check("%s: no red between the ball and the mark" % label, walked > hz and red.is_empty(), "%d of %d ticks, %s" % [red.size(), walked, red.slice(0, 4)])
	t.check("%s: never more than two marks for longer than a tick" % label, over.is_empty(), "%d, on %d ticks %s" % [most, over.size(), over.slice(0, 4)])
	if left == 1:
		t.check("%s: he hangs clear of the mark" % label, he_near >= HE_CLEAR_M, "%.1f m" % he_near)
		t.check("%s: so does the last lamp's cage" % label, lamp_near >= LAMP_CLEAR_M, "%.1f m" % lamp_near)
	t.check("%s: the marks still come" % label, laid >= rolled / (4.0 if left == 4 else 1.5), "%d in %.1f s" % [laid, rolled])


# A ball that lies still is struck where it lies, again and again.
func _stopped(hz: int) -> void:
	var ball := await _anew(_fight.centre + Vector3.RIGHT * 20.0)
	_game.player.source.hold = {}
	_game.player.reset_to(ball, Vector3.ZERO)
	_hits.clear()
	for i in 4 * hz:
		_game.run.hp = _game.run.max_hp
		await physics_frame
	t.check("%d Hz: a ball that stops is struck" % hz, _hits.size() >= 1, str(_hits))
	_call_home()


# Close to him his own cage is out of the picture, and the answer still stands in it.
func _refused(hz: int) -> void:
	await _anew(_fight.centre + Vector3.BACK * 24.0)
	# So long after a blow that broke him he does not say no.
	for i in roundi((Fight.AFTER_BREAK_S + 0.15) * hz):
		_fight.rig.call_off()
		await physics_frame
	# He gives way to a ball that rolls up to him, so it is put there.
	_game.player.reset_to(_warden.global_position + Vector3.BACK * 5.5, Vector3.FORWARD * 3.0)
	for i in hz / 20:
		await physics_frame
	await process_frame
	_game.presentation.audio.cue_log.clear()
	_warden.fleet.combat.strike(_warden, "ram", 60.0)
	await process_frame
	var cam: Camera3D = _game.camera.cam
	var spot: Vector3 = _fight.cage.refusal()
	var ball: Vector3 = _game.player.shown_position()
	var hidden: int = _fight.cage.find_children("CageSide*", "MeshInstance3D", true, false).filter(func(side): return side.layers == 0).size()
	var tall := 0.0
	if spot.is_finite():
		var up: Vector3 = cam.global_basis.y * _warden.get_parent().find_child("ShutGrille", true, false).scale.y * Cage.NO_TALL * 0.5
		tall = absf(cam.unproject_position(spot + up).y - cam.unproject_position(spot - up).y) / root.get_visible_rect().size.y
	print("LAST %d Hz: grille %s, ball %s, %d cage sides hidden, it is %.0f %% of the picture's height" % [hz, spot, ball, hidden, tall * 100.0])
	t.check("%d Hz: a blow on the shut cage puts up the grille" % hz, spot.is_finite())
	t.check("%d Hz: close to him his own cage is out of the picture" % hz, hidden > 0, str(hidden))
	t.check("%d Hz: the grille stands by the ball and in the picture" % hz, spot.is_finite() and spot.distance_to(ball) < 7.0
		and cam.is_position_in_frustum(spot) and tall > 0.08 and tall < 0.3, "%s, %.1f m, %.2f" % [spot, spot.distance_to(ball), tall])
	var paints: Array = _fight.cage.refusal_paints()
	t.check("%d Hz: nothing covers it, and it is no warning colour" % hz, paints.size() == 2 and paints.all(func(paint: StandardMaterial3D) -> bool: return paint.no_depth_test and paint.albedo_color.s < 0.15), str(paints.size()))
	var cues: Array = _game.presentation.audio.cue_log.filter(func(cue): return cue[0] == "strike_deflected")
	# One blow may strike him twice; the second is told and not played.
	cues = cues.filter(func(cue): return cue[2] != "skip")
	t.check("%d Hz: and sounds like nothing else" % hz, cues.size() == 1 and "cage_shut" in cues[0], str(cues))
	for i in hz:
		await physics_frame
	t.check("%d Hz: a second later it is gone" % hz, not _fight.cage.refusal().is_finite())
	_call_home()


# So many pieces left, the ball at rest at `at` and he where he belongs.
func _anew(at: Vector3, left := 1) -> Vector3:
	_warden.close_guard()
	_warden.posture_model().chunks = left
	_warden.hp = _warden.max_hp
	_fight.rig.drain(left)
	_fight.lose(left)
	var spot := _over(at)
	_game.player.source.hold = {}
	var hz := Engine.physics_ticks_per_second
	for i in roundi(1.8 * hz):
		if i % (hz / 4) == 0:
			_game.player.reset_to(spot, Vector3.ZERO)
		_game.run.hp = _game.run.max_hp
		_fight.rig.call_off()
		await physics_frame
	_fight.lose(left)
	_fight.rig.call_off()
	return spot


func _over(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, 1.3)


func _steer() -> void:
	var ball: Vector3 = _game.player.shown_position()
	var hold: Dictionary = {}
	if _fight.lit >= 0 or _fight.wants_knock():
		var at: Vector3 = _fight.approach(_fight.lit, ball) + _fight.ways[_fight.lit].first.z * 4.0 if _fight.lit >= 0 else _fight.centre
		var wish: Vector3 = (at - ball) * FLAT - _game.player.planar_velocity() * 0.34
		var yaw: float = _game.camera.yaw
		wish = wish.normalized()
		hold["move"] = Vector2(wish.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), wish.dot(Vector3(-sin(yaw), 0.0, -cos(yaw))))
	_game.player.source.hold = hold


func _marks_up() -> Array:
	_marks = _marks.filter(func(mark) -> bool: return is_instance_valid(mark))
	return _marks.filter(func(mark) -> bool: return not mark.is_queued_for_deletion() and mark.is_inside_tree() and mark.is_visible_in_tree() \
		and ((mark.global_position - _fight.centre) * FLAT).length() < _fight.bowl.x + Fight.BANK_BEYOND)


static func _beside(from: Vector3, to: Vector3, what: Vector3) -> float:
	return Geometry3D.get_closest_point_to_segment(what, from, to).distance_to(what)


func _call_home() -> void:
	for foe in get_nodes_in_group("enemy"):
		if foe != _warden and not foe.is_dead():
			foe.withdraw()
