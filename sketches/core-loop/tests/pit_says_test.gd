# smoke: timeout=300s fixed-fps=60 (the real Pit, the real ball, headless)
extends "res://tests/pit_reads_test.gd"

# What a player who has never seen the hoist is told: one mark at a time, that never jumps. On the ramp until a slam
# counts, over to the Warden as the lid comes up, there until the lid is shut. Nothing but the ball moves the lid, a
# mere touch does not make it look open, and a slam gone wide sends the mark from where it landed to where it belongs.
# `60`, `90` or `120` after `--` asks at that rate alone.

const Fight := preload("res://src/combat/pit_fight.gd")

# The mark may cross the whole hoist in its glide, and no faster.
const MARK_MPS := 180.0
# A lid that hangs higher than this over the hatch shows what is under it.
const LOOKS_SHUT := 1.0
const QUIET_SECONDS := 45.0
# A middling run: this fast at the ramp, then forward and the view alone.
const MIDDLING := 20.0
# The first piece stands open this long to within so much, at every rate.
const OPEN_WITHIN := 0.15
# A ball that only watches is put back beside the ramp this often, or it rolls down into the Warden.
const KEEP_AWAY := 1.0

# Everything the marks did since `_listen`.
var most := 0
var fastest := 0.0
var last_at := Vector3.INF
var whats: Array[String] = []
# How the last `_run` ended, and how long the lid had been up by then.
var lost_piece := false
var open_for := 0.0


func _initialize() -> void:
	t = T.new("pit_says_test")
	await _open()
	if t.check("the Pit's Warden rides the hoist", pit != null):
		game.events.world_fact.connect(func(kind: String, _at: Vector3): heard.append(kind))
		var rate := Engine.physics_ticks_per_second
		var parts := OS.get_cmdline_user_args()
		for hz: int in RATES:
			if not parts.is_empty() and not str(hz) in parts:
				continue
			Engine.physics_ticks_per_second = hz
			print("physics steps a second: %d" % Engine.physics_ticks_per_second)
			await _quiet(hz)
			await _rolled_over(hz)
			await _gone_wide(hz)
			await _beside(hz, false)
			await _beside(hz, true)
			for skip in pit.rig.skips.size():
				await _opened(hz, skip)
		Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _listen() -> void:
	most = 0
	fastest = 0.0
	last_at = Vector3.INF
	whats.clear()
	heard.clear()


func _look(hz: int) -> void:
	var marks: Array = pit.targets(warden)
	most = maxi(most, marks.size())
	if marks.size() != 1:
		last_at = Vector3.INF
		return
	if last_at.is_finite():
		fastest = maxf(fastest, last_at.distance_to(marks[0]["at"]) * hz)
	last_at = marks[0]["at"]
	if whats.is_empty() or whats[-1] != marks[0]["what"]:
		whats.append(marks[0]["what"])


func _place(skip: int, out_m: float, side_m: float, speed: float, up := 1.05) -> void:
	var out: Vector3 = pit.rig.bearings[skip]
	var at: Vector3 = pit.rig.global_position + out * out_m + out.cross(Vector3.UP) * side_m
	at.y = pit.rig.ground.height(at.x, at.z) + up
	player.reset_to(at, -out * speed)
	game.camera.snap(-out)


func _start(hz: int, skip: int, out_m: float) -> void:
	player.source.hold = {}
	_place(skip, out_m, 0.0, 0.0)
	for i in roundi(1.7 * hz):
		await physics_frame
	_fresh(false)
	for i in 2:
		await physics_frame
	_listen()


# Nobody strikes anything.
func _quiet(hz: int) -> void:
	await _start(hz, 0, 100.0)
	var top := 0.0
	for i in roundi(QUIET_SECONDS * hz):
		await physics_frame
		_look(hz)
		top = maxf(top, pit.hoist.height)
	t.eq("in %.0f quiet seconds the lid does not move, at %d Hz" % [QUIET_SECONDS, hz], snappedf(top, 0.01), 0.0)
	t.eq("and one mark stands on one ramp, at %d Hz" % hz, [most, fastest, whats], [1, 0.0, ["skip"]])


# Over the first ramp without a slam, three times.
func _rolled_over(hz: int) -> void:
	await _start(hz, 0, 100.0)
	var top := 0.0
	for run in 3:
		_place(0, 95.0, 0.0, MIDDLING)
		last_at = Vector3.INF
		for i in roundi(5.0 * hz):
			player.source.hold = {"move": Vector2(0, 1)}
			await physics_frame
			_look(hz)
			top = maxf(top, pit.hoist.height)
			if (player.shown_position() - pit.rig.global_position).dot(pit.rig.bearings[0]) < -20.0:
				break
	t.check("a ball that only rolls over the ramp stirs the lid and does not make it look open, at %d Hz" % hz, top > 0.05 and top <= LOOKS_SHUT, "%.2f m" % top)
	t.check("with one mark all the while, at %d Hz" % hz, most == 1 and whats == ["skip"], "%d marks, %s" % [most, whats])


# A slam at the foot of the ramp, below what counts.
func _gone_wide(hz: int) -> void:
	await _start(hz, 0, 100.0)
	var landed := [Vector3.INF]
	var note := func(at: Vector3, _strength: float, _flat: float): landed[0] = at
	game.events.slammed.connect(note)
	_place(0, 68.0, 0.0, 0.0, 8.0)
	var nearest := INF
	for i in roundi(3.0 * hz):
		player.source.hold = {"brake_held": not landed[0].is_finite()}
		await physics_frame
		_look(hz)
		if landed[0].is_finite() and last_at.is_finite():
			nearest = minf(nearest, last_at.distance_to(landed[0]))
	game.events.slammed.disconnect(note)
	t.check("a slam beside the mark is heard as a miss and at the ramp, at %d Hz" % hz, heard.count("hoist_miss") == 1 and heard.count("hoist_tap") == 1, str(heard))
	t.check("the mark starts where it landed and ends on the ramp, at %d Hz" % hz,
		nearest < 6.0 and last_at.is_finite() and last_at.distance_to(pit.rig.plate_mark(0)) < 0.1, "nearest %.1f m" % nearest)


# The two passes of tools/pit_reads_film.gd beside the posts, one that only rolls and one that slams there. The cage ends
# where it began, and only the slam sends the mark out.
func _beside(hz: int, slams: bool) -> void:
	await _start(hz, 0, 118.0)
	var began: float = pit.hoist.height
	var out: Vector3 = pit.rig.bearings[0]
	var landed := [Vector3.INF]
	var note := func(at: Vector3, _strength: float, _flat: float): landed[0] = at
	game.events.slammed.connect(note)
	_place(0, 118.0, 16.0, 26.0)
	var hopped := false
	var top := 0.0
	var off := 0.0
	for i in roundi(12.0 * hz):
		var along: float = (player.shown_position() - pit.rig.global_position).dot(out)
		player.source.hold = {"move": Vector2(0, 1)} if along > 0.0 else {}
		if slams and not landed[0].is_finite():
			if along < 45.6 and not hopped:
				hopped = true
				player.source.press["jump_pressed"] = true
			if along < 41.0 and along > 24.0:
				player.source.hold["brake_held"] = true
		await physics_frame
		_look(hz)
		top = maxf(top, pit.hoist.height)
		if last_at.is_finite():
			off = maxf(off, last_at.distance_to(pit.rig.plate_mark(pit.mark_on.held)))
	game.events.slammed.disconnect(note)
	var local: Vector3 = landed[0] - pit.rig.global_position
	print("beside, %s, %d Hz: slam %s, heard %s, cage top %.2f, mark off its ramp by up to %.1f m" % ["slammed" if slams else "rolled", hz,
		"%.1f m out, %.1f m aside" % [local.dot(out), local.dot(out.cross(Vector3.UP))] if landed[0].is_finite() else "none", heard, top, off])
	var id := "%s beside the posts, at %d Hz" % ["slammed" if slams else "rolled", hz]
	t.check("%s: the cage ends where it began" % id, began == 0.0 and top <= 0.01, "%.2f m" % top)
	t.eq("%s: a miss is said for a slam alone" % id, [landed[0].is_finite(), heard.count("hoist_miss")], [slams, int(slams)])
	t.check("%s: the mark goes out to a slam alone" % id, (off > 3.0) == slams, "%.1f m" % off)


# A middling run up a ramp, a slam, and the drive to the Warden. Once driven, once only watched until the lid is shut.
func _opened(hz: int, skip: int) -> void:
	var drive := await _run(hz, skip, true)
	var broke := lost_piece
	var watched := await _run(hz, skip, false)
	print("ramp %d at %d Hz: drive %.2f s from the slam, lid shut %.2f s after it and up for %.2f s" % [skip, hz, drive, watched, open_for])
	var id := "ramp %d at %d Hz" % [skip, hz]
	t.check("%s: the drive gets there" % id, drive > 0.0 and broke, "%.1f s" % drive)
	t.check("%s: the lid shuts by its own clock, after the same time at every rate" % id,
		not lost_piece and absf(open_for - Hoist.FIRST_OPEN) <= OPEN_WITHIN, "up for %.2f s, piece lost: %s" % [open_for, lost_piece])
	t.check("%s: the lid stays up for twice that drive" % id, watched >= 2.0 * drive and drive > 0.0, "%.1f s against %.1f s" % [watched, drive])


# Seconds from the slam to the piece, or to the shut lid when the ball keeps away from it. -1 for never.
func _run(hz: int, skip: int, drives: bool) -> float:
	await _start(hz, skip, 100.0)
	var rig = pit.rig
	var out: Vector3 = rig.bearings[skip]
	_place(skip, 95.0, 0.0, MIDDLING)
	last_at = Vector3.INF
	var chunks: int = warden.chunks_left()
	var slams: int = pit.slams
	var since := -1.0
	var hopped := false
	var up := false
	var left_early := 0
	var ended := -1.0
	var away := 0.0
	lost_piece = false
	open_for = 0.0
	for i in roundi(22.0 * hz):
		var along: float = (player.shown_position() - rig.global_position).dot(out)
		player.source.hold = {"move": Vector2(0, 1)} if since < 0.0 or drives else {}
		if since < 0.0 and along < 44.0 and not hopped:
			hopped = true
			player.source.press["jump_pressed"] = true
		if since < 0.0 and along < 41.0 and along > 24.0:
			player.source.hold["brake_held"] = true
		if since >= 0.0 and drives:
			game.camera.snap((warden.global_position - player.shown_position()).slide(Vector3.UP).normalized())
		await physics_frame
		_look(hz)
		if since >= 0.0:
			since += 1.0 / hz
			away += 1.0 / hz
			if not drives and away >= KEEP_AWAY:
				away = 0.0
				_place(skip, 60.0, 30.0, 12.0)
		elif pit.slams > slams:
			since = 0.0
			if not drives:
				# Off to the side, out of the Warden's way, but rolling.
				_place(skip, 60.0, 30.0, 12.0)
		if warden.chunks_left() < chunks:
			ended = since
			lost_piece = true
			break
		up = up or warden.staggered()
		open_for += 1.0 / hz if warden.staggered() else 0.0
		if up and not warden.staggered():
			ended = since
			break
		if up and pit.targets(warden).map(func(mark): return mark["what"]) != ["ram"]:
			left_early += 1
	var id := "ramp %d at %d Hz, %s" % [skip, hz, "driven" if drives else "watched"]
	t.check("%s: one mark at a time, and it never jumps" % id, most == 1 and fastest < MARK_MPS, "%d marks, %.0f m/s" % [most, fastest])
	t.check("%s: it goes from the ramp to the Warden and stays there while the lid is up" % id, up and whats.slice(0, 2) == ["skip", "ram"] and left_early == 0,
		"%s, %d steps elsewhere" % [whats, left_early])
	return ended
