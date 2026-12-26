# smoke: solo timeout=1500s fixed-fps=120
extends SceneTree

# The way on in every round of the Lamp Warden's fight: to the plate with four pieces and with the last one, and to a lit
# mouth. Balls that keep rolling, some towards the plate, some across it and some away from it, eight of them with the last
# piece and three in each round before, are steered at the mark with the stick alone, with a machine beside the way. None is hit, no red lies between it and the mark, never more than two marks are up at once, and
# neither he nor the last lamp's cage hangs before the mark. The marks still come. A ball that stops is struck.
# The machines round it strike too, beside the way: a ball that goes on eight metres off it, or stops, is struck.
# One that was thrown off it and turns back to the mark in a bend is free again.
# And a blow on his shut cage is told no by the cage: the bars the ball met flash pale and shudder, sparks fly back off
# them to the ball, a clang of its own, and the lamps of what to hit instead swell once.
# PLANT --plant-on-the-way -> [60 Hz, 3 left: no ball that keeps rolling is hit]
# PLANT --plant-on-the-way -> [60 Hz, 2 left: no red between the ball and the mark]
# PLANT --plant-no-lane -> [60 Hz: the machines strike beside the way]
# PLANT --plant-wide-is-safe -> [60 Hz: a ball that drifts wide of the way is struck]
# PLANT --plant-no-way-back -> [60 Hz: a ball that turns back to the mark is not hit]
# PLANT --plant-before-the-mark -> [60 Hz, 1 left: he hangs clear of the mark]
# PLANT --plant-low-lamp -> [60 Hz, 1 left: so does the last lamp's cage]
# PLANT --plant-no-answer -> [60 Hz: the bars the ball met flash, and not those behind him]
# PLANT --plant-no-answer -> [60 Hz: sparks fly from them to the ball, in the picture]
# PLANT --plant-no-next -> [60 Hz: the lamps of what to hit instead swell once]
# PLANT --plant-dull -> [60 Hz: and sounds like nothing else]
# Evidence limit: the start of each ride is placed and the blow on the cage is struck by the test. The steering is a
# simple one, not a player's. How it looks is for a drawn run.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const FLAT := Vector3(1, 0, 1)
const RATES := [60, 90, 120]
const FROM_M := 33.0
const RIDE_S := 12.0
const LANE_RIDES := 4
const LANE_CREW := ["burrower", "drill_crew", "pit_jaw", "burrower", "drill_crew", "pit_jaw"]
const LANE_WIDE_M := 14.0
const HEADING := 0.92
const BACK_RIDES := 4
const BACK_ON_S := 2.4
const OWN_HEAT := "heat_cook_off"
const MACHINES := ["burrower", "prop_crew", "pit_jaw", "lamp_swarm", "chaser"]
# Half his cage and a little, and half the lamp's cage.
const HE_CLEAR_M := 5.5
const LAMP_CLEAR_M := 3.0

var t := T.new(_title())
var _game
var _warden
var _fight
var _marks := []
var _hits := []


# tests/lamp_help_last_way_test.gd plays the same rides with the high tube held open by the player's job.
func _title() -> String:
	return "lamp_warden_last_way_test"


func _won() -> Array:
	return []


# The rounds that are ridden, and whether what does not depend on the way on is played too.
func _rounds() -> Array:
	return [4, 3, 2, 1]


func _all() -> bool:
	return true


# Whether this ride still goes on. One that lies still for long is no ball that keeps rolling.
func _goes_on() -> bool:
	return true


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
		_fight.help(_won())
		_fight.spares_way = not T.plant_active("--plant-on-the-way")
		_fight.sends_beside = not T.plant_active("--plant-no-lane")
		_fight.strikes_wide = not T.plant_active("--plant-wide-is-safe")
		_fight.lets_back = not T.plant_active("--plant-no-way-back")
		_fight.hangs_aside = not T.plant_active("--plant-before-the-mark")
		_fight.rig.lifts_lantern = not T.plant_active("--plant-low-lamp")
		if T.plant_active("--plant-no-answer"):
			_fight.cage.answers = false
		if T.plant_active("--plant-no-next"):
			_fight.cage.refused.disconnect(_fight.show_next)
		if T.plant_active("--plant-dull"):
			_warden.remove_meta("shut_sound")
		_game.events.player_hit.connect(func(amount: float, source: String) -> void:
			if source != OWN_HEAT:
				_hits.append([source, snappedf(amount, 0.1)]))
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			for left: int in _rounds():
				await _rides(hz, left, 8 if left == 1 else 3)
			await _back(hz)
			if not _all():
				continue
			await _lane(hz, false)
			await _lane(hz, true)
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
			if not _goes_on():
				break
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


# Six machines on both sides of a ball that crosses the bowl to the lit mouth, or goes on nine metres beside the line there.
# Where each of their blows lies from the way when it begins, and what is struck.
func _lane(hz: int, wide: bool) -> void:
	var beside := []
	var hits := []
	var stray := 0
	for k in LANE_RIDES:
		await _anew(_fight.centre + Vector3.BACK * 20.0, 3)
		var goal: Vector3 = _fight.mouth(_fight.lit)
		var along: Vector3 = ((goal - _fight.centre) * FLAT).normalized().rotated(Vector3.UP, (k - (LANE_RIDES - 1) * 0.5) * 0.3)
		var ball := _over(_fight.centre - along * 30.0)
		along = ((goal - ball) * FLAT).normalized()
		var across := along.cross(Vector3.UP)
		for i in LANE_CREW.size():
			_warden.fleet.combat.spawn_enemy(LANE_CREW[i], _over(ball + along * (16.0 + 8.0 * i) + across * (13.0 if i % 2 == 0 else -13.0)))
		_game.player.reset_to(ball, along * 12.0)
		var from := ball
		var side := across * (1.0 if k % 2 == 0 else -1.0)
		_hits.clear()
		var known := {}
		for i in 6 * hz:
			_game.run.hp = _game.run.max_hp
			if wide and i > hz / 2:
				_hold(along * 12.0 + side * clampf((9.0 - side.dot(ball - from)) * 2.0, -9.0, 9.0) - _game.player.planar_velocity())
			else:
				_steer()
			await physics_frame
			ball = _game.player.shown_position()
			if _fight.riding >= 0:
				break
			for foe in get_nodes_in_group("enemy"):
				if foe == _warden or not foe.is_telegraphing() or known.has(foe.get_instance_id()):
					continue
				var mark = foe.telegraph()
				if mark == null or not mark.has_method("gap_to"):
					continue
				known[foe.get_instance_id()] = true
				var gap: float = _fight.lane().map(func(at: Vector3) -> float: return mark.gap_to(at)).min()
				if gap > 0.0 and gap < LANE_WIDE_M:
					beside.append(snappedf(gap, 0.1))
				else:
					stray += 1
		hits.append(_hits.map(func(hit) -> String: return hit[0]))
		_call_home()
	print("LAST %d Hz, %s: blows began %s m from the way, %d elsewhere, hits by ride %s" % [hz, "wide of the way" if wide else "on the way", beside, stray, hits])
	if wide:
		t.check("%d Hz: a ball that drifts wide of the way is struck" % hz, hits.filter(func(ride: Array) -> bool: return not ride.is_empty()).size() * 2 >= LANE_RIDES, str(hits))
	else:
		t.check("%d Hz: the machines strike beside the way" % hz, beside.size() >= LANE_RIDES and beside.size() >= stray * 3, "%s, %d elsewhere" % [beside, stray])
		t.check("%d Hz: and not the ball that stays on it" % hz, hits.all(func(ride: Array) -> bool: return ride.is_empty()), str(hits))


# With the last piece left a ball makes for the plate, goes off to the side for a moment and comes back in a bend, steered
# at the plate all the way. What was drawn before it turned back may still hit it, nothing after that.
func _back(hz: int) -> void:
	var hits := []
	var least := INF
	for k in BACK_RIDES:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / BACK_RIDES)
		var side := out.cross(Vector3.UP) * (1.0 if k % 2 == 0 else -1.0)
		var ball := await _anew(_fight.centre + out * 54.0)
		_game.player.reset_to(ball, side * -8.0)
		var aside := 0.6 + 0.1 * k
		var turned := 0
		var went := 0.0
		for i in 8 * hz:
			_game.run.hp = _game.run.max_hp
			var second := float(i) / hz
			if second < BACK_ON_S - 0.8:
				_hold((_fight.centre + out * 54.0 - ball) * FLAT - _game.player.planar_velocity())
			elif second < BACK_ON_S or second > BACK_ON_S + aside:
				_steer()
			else:
				_hold((side - out * 0.4) * 16.0 - _game.player.planar_velocity())
			await physics_frame
			ball = _game.player.shown_position()
			if second > BACK_ON_S + aside:
				turned += 1
				went += _game.player.planar_velocity().length() / hz
			if turned <= roundi((Fight.MEANT_S + 0.1 + Rig.WARN) * hz):
				_hits.clear()
			if _fight.riding >= 0 or (not _fight.stands_open and (_fight.lit >= 0 or not _fight.wants_knock())):
				break
		hits.append(_hits.duplicate())
		least = minf(least, went)
		_call_home()
	print("LAST %d Hz, thrown off and back: rolled %.0f m or more after it turned, hits by ride %s" % [hz, least, hits])
	t.check("%d Hz: a ball that turns back to the mark is not hit" % hz, least > 20.0 and hits.all(func(ride: Array) -> bool: return ride.is_empty()), str(hits))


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


# Close to him his own cage is out of the picture, and the sparks still tell it.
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
	var ball: Vector3 = _game.player.shown_position()
	var sides: Array = _fight.cage.find_children("CageSide*", "MeshInstance3D", true, false)
	var hidden: int = sides.filter(func(side): return side.layers == 0).size()
	var flashes: Array = _fight.cage.flashes()
	var away: Vector3 = (ball - _warden.global_position) * FLAT
	var front := 0.0
	var behind := 0.0
	for k in sides.size():
		var off: float = rad_to_deg((sides[k].global_position - _warden.global_position).slide(Vector3.UP).angle_to(away))
		if off <= 31.0:
			front = maxf(front, flashes[k])
		elif off > 149.0:
			behind = maxf(behind, flashes[k])
	var from: Array = _fight.cage.sparks()
	var bent := 0.0
	var swollen := 0.0
	var seen := 0
	var flown: Array = []
	for i in hz / 4:
		await physics_frame
		await process_frame
		bent = maxf(bent, sides.map(func(side) -> float: return absf(side.rotation.x)).max())
		swollen = maxf(swollen, _fight.rig.nodding())
		if i == hz / 12:
			flown = _fight.cage.sparks()
			seen = flown.filter(func(at: Vector3) -> bool: return cam.is_position_in_frustum(at)).size()
	var near := INF if from.is_empty() else ball.distance_to(from[0])
	var nearest: float = INF if flown.is_empty() else flown.map(func(at: Vector3) -> float: return at.distance_to(_game.player.shown_position())).min()
	print("LAST %d Hz: bars before him %.2f, behind him %.2f, bent %.1f degrees, %d sides hidden, %d sparks from %.1f m, %d in the picture, nearest %.1f m, lamps +%.2f" \
		% [hz, front, behind, rad_to_deg(bent), hidden, from.size(), near, seen, nearest, swollen])
	t.check("%d Hz: the bars the ball met flash, and not those behind him" % hz, front > 0.6 and behind < 0.05, "%.2f, %.2f" % [front, behind])
	t.check("%d Hz: and they shudder" % hz, rad_to_deg(bent) > 1.5, "%.1f degrees" % rad_to_deg(bent))
	t.check("%d Hz: close to him his own cage is out of the picture" % hz, hidden > 0, str(hidden))
	t.check("%d Hz: sparks fly from them to the ball, in the picture" % hz, near < 7.0 and seen * 2 >= flown.size() and seen > 5 and nearest < 3.0, "%d of %d, from %.1f m, nearest %.1f m" % [seen, flown.size(), near, nearest])
	var sparks: Node = _warden.get_parent().find_child("CageSparks", true, false)
	t.check("%d Hz: they have no warning colour" % hz, sparks.material_override.albedo_color.s < 0.15)
	t.check("%d Hz: the lamps of what to hit instead swell once" % hz, swollen > 0.6, "%.2f" % swollen)
	var cues: Array = _game.presentation.audio.cue_log.filter(func(cue): return cue[0] == "strike_deflected")
	# One blow may strike him twice; the second is told and not played.
	cues = cues.filter(func(cue): return cue[2] != "skip")
	t.check("%d Hz: and sounds like nothing else" % hz, cues.size() == 1 and "cage_shut" in cues[0], str(cues))
	for i in hz:
		await physics_frame
	t.check("%d Hz: a second later all of it is over" % hz, _fight.cage.sparks().is_empty() and _fight.cage.flashes().max() == 0.0 and _fight.rig.nodding() == 0.0)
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
	if _fight.lit < 0 and not _fight.wants_knock():
		_game.player.source.hold = {}
		return
	var at: Vector3 = _fight.approach(_fight.lit, ball) + _fight.ways[_fight.lit].first.z * 4.0 if _fight.lit >= 0 else _fight.centre
	_hold((at - ball) * FLAT - _game.player.planar_velocity() * 0.34)


func _hold(wish: Vector3) -> void:
	var yaw: float = _game.camera.yaw
	wish = wish.normalized()
	_game.player.source.hold = {"move": Vector2(wish.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), wish.dot(Vector3(-sin(yaw), 0.0, -cos(yaw))))}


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
