# smoke: timeout=600s fixed-fps=60 (the real Pit, the real ball, headless)
extends "res://tests/pit_wake_test.gd"

# What leads a player who has never seen the hoist to its ramp. One sign at a time, whichever way the ball looks: on the
# ramp while that is in the picture, else at the edge, and on the Warden himself once the lid is open. The ramp to slam
# is the one whose round plate is cream, a slam anywhere on it counts, and the tower's lamp follows the ball. A blow in the wrong place is answered
# there and leads to the ramp, a ram on the right one counts half, and no ore falls before the first slam that counts.
# `60`, `90` or `120` after `--` runs that rate alone.

const Fight := preload("res://src/combat/pit_fight.gd")
const Objectives := preload("res://src/core/objectives.gd")
const FlourishRows := preload("res://src/presentation/flourish_rows.gd")

const VIEW := Vector2(1600.0, 900.0)
const LOOKS := 24
const RAM_SPEED := 26.0

var misses := 0


func _initialize() -> void:
	t = T.new("pit_signs_test")
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.events.world_fact.connect(func(id: String, _at: Vector3) -> void: misses += int(id == "hoist_miss"))
	game.flow.press_start()
	game.flow.choose_class(0)
	await _same_words()
	var parts := OS.get_cmdline_user_args()
	var rate := Engine.physics_ticks_per_second
	for hz: int in RATES:
		if parts.is_empty() or str(hz) in parts:
			Engine.physics_ticks_per_second = hz
			print("physics steps a second: %d" % Engine.physics_ticks_per_second)
			await _again()
			if t.check("the Pit stands its hoist", pit != null):
				await _one_sign(hz)
				await _key_or_plate(hz)
				await _stands_out(hz)
				await _wrong(hz)
				await _dry(hz)
				await _half_counts(hz)
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


# Card, job and hint say one first step in the same words, whichever of the two it is.
func _same_words() -> void:
	await _again()
	if not t.check("the Pit stands its hoist for the words", pit != null):
		return
	pit.lesson.end()
	var row: Dictionary = game.flow.stage_def()
	t.check("the stage's own hint begins with the words of the job", String(row.warden_hint).begins_with(Objectives.PIT_RAM), row.warden_hint)
	t.eq("the stage the game plays names its first step", row.get("hoist_first_step", ""), "ram_cage")
	t.eq("the stage's row turns the first step over", [Fight.cage_leads(row), Fight.cage_leads(row.merged({"hoist_first_step": "slam"}, true))], [true, false])
	for first: Array in [[false, "Slam the ore ramp"], [true, "Ram the hanging cage"]]:
		pit.begin_with_cage(warden, first[0])
		await _look(_spot(98.0, 10.0), 0.0, 60)
		var card: String = warden.get_meta("reveal", "")
		var told := [Objectives.words(pit.job(warden)), String(warden.get_meta("warden_hint", "")).split(",")[0]]
		for short in [false, true]:
			told.append(FlourishRows.pieces(card, short)[0].card[1])
		t.eq("card, job and hint all say '%s'" % first[1], told, [first[1], first[1], first[1], first[1]])


func _spot(r: float, off: float) -> Vector3:
	var out: Vector3 = pit.rig.bearings[0]
	var at: Vector3 = pit.rig.global_position + out * r + out.cross(Vector3.UP) * off
	at.y = pit.rig.ground.height(at.x, at.z) + REST
	return at


# The ball lies at `at` and the camera looks `turned` radians away from the tower, for `ticks`.
func _look(at: Vector3, turned: float, ticks := 3) -> void:
	player.source.hold = {}
	for i in ticks:
		player.reset_to(at, Vector3.ZERO)
		game.camera.snap((pit.rig.global_position - at).slide(Vector3.UP).normalized().rotated(Vector3.UP, turned))
		await physics_frame
	await process_frame


# The signs shown now, each with where it stands.
func _signs() -> Array:
	return game.hud.edge_markers.markers(VIEW).filter(func(mark): return mark.get("head", "") != "") \
		.map(func(mark) -> String: return mark.head + (" on it" if mark.has("box") else " at the edge"))


func _all_round(hz: int, who: String, at: Vector3, sign_id: String) -> void:
	await _look(at, 0.0, hz / 2)
	var wrong := []
	var seen := {}
	for k in LOOKS:
		await _look(at, TAU * k / LOOKS)
		var signs := _signs()
		if signs.size() == 1:
			seen[signs[0]] = true
		if signs.size() != 1 or not signs[0].begins_with(sign_id):
			wrong.append("%d deg %s" % [360 * k / LOOKS, signs])
	t.check("%s at %d Hz: one sign from every side, on the ramp or at the edge" % [who, hz],
		wrong.is_empty() and seen.has(sign_id + " on it") and seen.has(sign_id + " at the edge"), "%s, seen %s" % [wrong, seen.keys()])


# Over the ramp to slam the slam's own key is shown for a moment. The plate is away for as long, and then back.
func _key_or_plate(hz: int) -> void:
	await _again()
	# The key stays away after three slams, and the passes before this one slam too.
	game.hud.first_steps.profile.glyph_uses.erase("slam")
	pit.lesson.end()
	pit.wake(warden)
	await _look(_spot(98.0, 10.0), 0.0, hz)
	var plate := _signs()
	var mark: Vector3 = pit.rig.skip_mark(pit.mark_on.held)
	player.reset_to(mark + Vector3.UP * 26.0, Vector3.ZERO)
	var keys := 0
	var both := 0
	for i in 3 * hz:
		await physics_frame
		if game.hud.first_steps.asking():
			keys += 1
			both += int(_signs().any(func(sign_at): return sign_at.begins_with("slam")))
		elif keys > 0:
			break
	await _look(_spot(98.0, 10.0), 0.0, hz)
	t.check("the slam's key and the plate never stand together, at %d Hz" % hz, keys > 0 and both == 0 and plate == ["slam on it"] and _signs() == plate,
		"%d steps with the key, %d with both, plate %s then %s" % [keys, both, plate, _signs()])


func _one_sign(hz: int) -> void:
	var at := _spot(98.0, 10.0)
	pit.lesson.end()
	await _all_round(hz, "asleep", at, "slam")
	pit.wake(warden)
	await _all_round(hz, "awake", at, "slam")
	# To and fro over the border by less than it is wide: the sign changes its place once at the most.
	var border := 0.0
	for k in 120:
		border = deg_to_rad(k)
		await _look(at, border, 1)
		if _signs().any(func(sign_at): return sign_at.ends_with("edge")):
			break
	var changes := 0
	var last := ""
	for k in 40:
		await _look(at, border + deg_to_rad(0.25) * (k % 2), 1)
		var now := str(_signs())
		changes += int(last != "" and now != last)
		last = now
	t.check("at %d Hz the sign does not flicker at the border" % hz, changes <= 1, "%d changes at %.0f degrees" % [changes, rad_to_deg(border)])
	await _look(at, PI, 2)
	game.events.slammed.emit(pit.rig.skip_mark(pit.mark_on.held), 1.0, 1.0)
	for i in hz * 3:
		await _look(at, PI, 1)
		if pit.hoist.is_open():
			break
	await _look(at, PI, hz / 4)
	t.check("at %d Hz the open lid turns the sign to the Warden" % hz, pit.hoist.is_open() and _signs() == ["hoist at the edge"], str(_signs()))
	t.check("at %d Hz his lamp is dark while he lies open" % hz, warden.staggered() and not pit.rig.eye_lit())


func _stands_out(hz: int) -> void:
	await _again()
	await _look(_spot(200.0, 0.0), 0.0, hz)
	t.check("at %d Hz his lamp is dark from afar" % hz, not pit.rig.eye_lit())
	pit.lesson.end()
	for off: float in [-30.0, 30.0]:
		var at := _spot(98.0, off)
		await _look(at, 0.0, hz * 2)
		var held: int = pit.mark_on.held
		t.check("at %d Hz only the ramp with the sign has a cream plate" % hz, held >= 0 and pit.rig.cream_of(held) == 1.0
			and pit.rig.cream_of(1 - held) == 0.0 and pit.rig.plates_shown())
		t.check("at %d Hz the sign stands on that plate" % hz, pit.mark_on.at.distance_to(pit.rig.plate_mark(held)) < 0.1)
		t.check("at %d Hz his lamp looks at the ball" % hz, pit.rig.eye_lit() and pit.rig.eye_off(at) < 0.06, "%.2f rad off" % pit.rig.eye_off(at))
	t.check("a slam on any part of the plate counts, out to the ends of its rays", _off_plate().is_empty(), str(_off_plate()))
	t.check("a slam below the rays, or beside them down there, does not count", _beyond_rays().is_empty(), str(_beyond_rays()))
	t.eq("at %d Hz the marks round the lift beside him are dull from his name on" % hz, _machines().lifts_quiet(), 1)
	var small: float = pit.where_sign(warden).swell
	await _look(_spot(98.0, 0.0), 0.0, hz * 18)
	t.check("at %d Hz the sign grows for a player who finds nothing for 20 s" % hz, pit.where_sign(warden).swell > small * 1.2)


func _machines():
	return game.world.contraptions.get(game.flow.stage())


# The places on both plates, rays and all, where a slam would be lost.
func _off_plate() -> Array:
	var rig = pit.rig
	var lost := []
	for i in rig.bearings.size():
		for k in 24:
			for share in [0.0, 0.9, rig.PLATE_RAYS.y - 0.01]:
				var off: Vector2 = Vector2.from_angle(TAU * k / 24.0) * share * rig.PLATE_HALF
				var at: Vector3 = rig.global_position + rig.bearings[i] * (rig.PLATE_AT + off.x) + rig.bearings[i].cross(Vector3.UP) * off.y
				at.y = rig.ground.height(at.x, at.z) + REST
				if rig.slammed_skip(at) != i:
					lost.append([i, k, share])
	return lost


# The places round the lower half of both plates, just past the rays, where a slam counts all the same.
func _beyond_rays() -> Array:
	var rig = pit.rig
	var counted := []
	for i in rig.bearings.size():
		for k in 24:
			var off: Vector2 = Vector2.from_angle(TAU * k / 24.0) * (rig.PLATE_RAYS.y + 0.05) * rig.PLATE_HALF
			if rig.PLATE_AT + off.x <= rig.CLIMB_FROM:
				continue
			var at: Vector3 = rig.global_position + rig.bearings[i] * (rig.PLATE_AT + off.x) + rig.bearings[i].cross(Vector3.UP) * off.y
			at.y = rig.ground.height(at.x, at.z) + REST
			if rig.slammed_skip(at) >= 0:
				counted.append([i, k])
	return counted


# Straight through the bars of the cage from the west, clear of the tower's legs.
func _through_cage(hz: int, seconds: float) -> void:
	var middle := _middle()
	await _roll(middle + Vector2(-31.0, 0.0), Vector2(RAM_SPEED, 0.0), 0.0)
	for i in roundi(seconds * hz):
		await physics_frame
		if pit.rig.in_cage(player.ball_position()):
			break


func _wrong(hz: int) -> void:
	await _again()
	pit.lesson.end()
	await _look(_spot(98.0, 0.0), 0.0, hz)
	pit.wake(warden)
	await _look(_spot(98.0, 0.0), 0.0, hz)
	misses = 0
	await _through_cage(hz, 2.0)
	for i in 3:
		await physics_frame
	var ball: Vector3 = player.ball_position()
	var held: int = pit.mark_on.held
	t.check("at %d Hz a ram on the shut cage is answered there" % hz, misses == 1 and pit.rig.cream_of(held) > 1.2
		and pit.mark_on.at.distance_to(ball) < 12.0, "%d answers, plate %.2f, sign %.0f m from the ball" % [misses, pit.rig.cream_of(held), pit.mark_on.at.distance_to(ball)])
	for i in hz:
		await physics_frame
	t.check("at %d Hz the sign goes from there to the ramp" % hz, pit.mark_on.at.distance_to(pit.rig.plate_mark(pit.mark_on.held)) < 1.0)
	await _through_cage(hz, 1.0)
	t.check("at %d Hz a second one within 3 s is not told again" % hz, misses == 1, "%d answers" % misses)


func _dry(hz: int) -> void:
	await _again()
	pit.lesson.end()
	await _look(_spot(70.0, 30.0), 0.0, hz)
	pit.wake(warden)
	var from := Engine.get_physics_frames()
	while Engine.get_physics_frames() - from < hz * 70 and pit.ore.falls.is_empty():
		await _look(_spot(70.0, 30.0), 0.0, 1)
	var seconds := float(Engine.get_physics_frames() - from) / hz
	t.check("at %d Hz the first ore falls a minute after he woke, if nobody slams" % hz, seconds > 59.0 and seconds < 68.0, "%.1f s" % seconds)


# Into the flank of the ramp with the sign, hard.
func _half_counts(hz: int) -> void:
	await _again()
	pit.lesson.end()
	await _look(_spot(98.0, 0.0), 0.0, hz)
	var rig = pit.rig
	var held: int = pit.mark_on.held
	var out: Vector3 = rig.bearings[held]
	var from: Vector3 = rig.global_position + out * 58.0 + out.cross(Vector3.UP) * 42.0
	var rams := 0
	for i in 8:
		if pit.awake():
			break
		rams += 1
		var way := -out.cross(Vector3.UP) * RAM_SPEED
		await _roll(Vector2(from.x, from.z), Vector2(way.x, way.z), 1.2)
		await _look(_spot(98.0, 0.0), 0.0, hz)
	t.check("at %d Hz three rams on the flank of the right ramp wake him, not fewer" % hz, pit.awake() and rams == pit.RAMS_WAKE, "%d rams" % rams)
