# smoke: timeout=600s fixed-fps=60 (the real Pit, the real ball, headless)
extends "res://tests/pit_reads_test.gd"

# Nothing on the way to what the ball should strike may say "leave": to the open Warden, and at the last piece to the
# props. While the Warden is open he says "come", so nothing on the way to him may say "leave". The real ball slams, goes
# straight for him and rams, OPENINGS times for each piece, and EARLY times it is there before he opens. No red mark
# lies on the last stretch of its way or where he is struck, and nothing hurts it. Rocks go on falling beside it.
# By itself it plays a FEW of each at 90 steps a second. `60`, `90` or `120` after `--` plays all of them at that rate, `piece4`, `piece3`, `piece2` or `piece1` for that piece alone.
# At the last piece a ball that stands about is aimed at again, and the rocks never pause for longer than QUIET_MOST.

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const OPENINGS := 24
const EARLY := 8
const FEW := 6
const EARLY_SECONDS := 0.5
const LAST_STRETCH := 15.0
const RUSH := 20.0
const OPEN_SECONDS := 5.0
const QUIET_MOST := 10.0
const RUNS := 24
# Where the runs at the hole start, and how long a ball stands about.
const HOLE_FROM := 45.0
const STANDS_SECONDS := 9.0

# What a set of openings came to.
var hurt := 0
var red := {}
var opened := 0
var taken := 0
var rocks := 0


func _initialize() -> void:
	t = T.new("pit_open_way_test")
	await _open()
	if t.check("the Pit's Warden rides the hoist", pit != null):
		var rate := Engine.physics_ticks_per_second
		var parts := OS.get_cmdline_user_args()
		var whole := RATES.any(func(hz: int) -> bool: return str(hz) in parts)
		var one_piece := range(1, 5).any(func(left: int) -> bool: return "piece%d" % left in parts)
		for hz: int in RATES:
			if not (str(hz) in parts if whole else hz == 90):
				continue
			Engine.physics_ticks_per_second = hz
			print("physics steps a second: %d" % Engine.physics_ticks_per_second)
			for left: int in [4, 3, 2]:
				if one_piece and not "piece%d" % left in parts:
					continue
				await _openings(hz, left, OPENINGS if whole else FEW, false)
				await _openings(hz, left, EARLY if whole else FEW / 2, true)
			if not one_piece or "piece1" in parts:
				await _hole(hz, RUNS if whole else FEW)
			if not one_piece or "piece4" in parts:
				await _quiet_while_open(hz)
		Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _openings(hz: int, left: int, count: int, early: bool) -> void:
	hurt = 0
	red = {}
	opened = 0
	taken = 0
	rocks = 0
	for k in count:
		await _opening(hz, left, k, early)
	var id := "%d pieces left, %s, at %d Hz" % [left, "there early" if early else "straight in", hz]
	print("OPENINGS %s: %d opened, %d pieces taken, %d rocks came down meanwhile, counters %d" % [id, opened, taken, rocks, warden.counters])
	t.eq("he opens every time: %s" % id, opened, count)
	t.eq("nothing hurts the ball: %s" % id, hurt, 0)
	t.eq("no red on its way or where he is struck: %s" % id, red, {})
	t.eq("he strikes no counter: %s" % id, warden.counters, 0)
	if not early:
		t.check("and rocks still fall: %s" % id, rocks > 0, "%d" % rocks)


# One slam with `left` pieces standing. The ball rolls about first, a little longer each time, so that the rocks are at
# another point of their fall whenever he opens.
func _opening(hz: int, left: int, k: int, early: bool) -> void:
	var skip: int = k % pit.rig.bearings.size()
	var out: Vector3 = pit.rig.bearings[skip]
	_fresh(false)
	pit.wake(warden)
	warden.posture_model().chunks = left
	if left < 4:
		pit.hoist.phase = Hoist.Phase.SWARM
	player.source.hold = {}
	_put(out, 60.0, 8.0 if k % 4 < 2 else -8.0, 6.0)
	for i in roundi((1.0 + 0.27 * k) * hz):
		await physics_frame
	# Later pieces want several blows. This is the last of them.
	if left < 4:
		pit.hoist.height = Hoist.LEVEL * 0.7
	player.reset_to(pit.rig.crest_mark(skip) + Vector3.UP * 5.0, -out * 6.0)
	game.camera.snap(-out)
	var slams: int = pit.slams
	for i in 2 * hz:
		player.source.hold = {"brake_held": true}
		await physics_frame
		if pit.slams > slams:
			break
	if early:
		# So near that it is at him this long before he opens.
		var rises: float = pit.hoist.speed / Hoist.SAG
		_put(out, maxf(5.0, RUSH * (rises - EARLY_SECONDS)), 0.0, RUSH)
	var before := pit.ore.landed as int
	var hp: float = game.run.hp
	var was_open := false
	for i in roundi((OPEN_SECONDS + 1.5) * hz):
		var way: Vector3 = (warden.global_position - player.shown_position()).slide(Vector3.UP)
		player.source.hold = {"move": Vector2(0, 1)}
		if way.length() > 4.0:
			game.camera.snap(way.normalized())
		await physics_frame
		hurt += int(game.run.hp < hp)
		hp = game.run.hp
		if warden.staggered() or pit.hoist.coming():
			_look_for_red(warden.global_position)
		was_open = was_open or warden.staggered()
		if was_open and warden.chunks_left() < left:
			taken += 1
			break
		if was_open and not warden.staggered():
			break
	opened += int(was_open)
	rocks += pit.ore.landed - before


# The longest time without a landing, fed once a step.
class Silence:
	var longest := 0.0
	var _now := 0.0
	var _landed := -1

	func step(delta: float, landed: int) -> void:
		_now = 0.0 if landed != _landed else _now + delta
		_landed = landed
		longest = maxf(longest, _now)


# The last piece: straight at the props from all round, again and again, and then a ball that only stands there.
func _hole(hz: int, runs: int) -> void:
	await _hang(hz)
	pit.wake(warden)
	hurt = 0
	red = {}
	var hp: float = game.run.hp
	var silence := Silence.new()
	var before: int = pit.ore.landed
	for k in runs:
		_hang_again()
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * (k + 0.5) / runs)
		_put(out, HOLE_FROM, 0.0, RUSH)
		for i in roundi(3.0 * hz):
			player.source.hold = {"move": Vector2(0, 1)} if (player.shown_position() - pit.rig.global_position).dot(out) > 0.0 else {}
			await physics_frame
			silence.step(1.0 / hz, pit.ore.landed)
			hurt += int(game.run.hp < hp)
			hp = game.run.hp
			if (player.shown_position() - pit.rig.global_position).dot(out) > 2.0:
				_look_for_red(pit.rig.hole())
			else:
				break
	print("HOLE at %d Hz: %d runs, %d rocks, longest silence %.1f s" % [hz, runs, pit.ore.landed - before, silence.longest])
	t.eq("nothing hurts a ball that goes straight for the props, at %d Hz" % hz, hurt, 0)
	t.eq("no red on its way or round the hole, at %d Hz" % hz, red, {})
	_hang_again()
	_put(Vector3.FORWARD.rotated(Vector3.UP, TAU * 0.6), HOLE_FROM, 0.0, 0.0)
	var hits_at: Array[float] = []
	for i in roundi(STANDS_SECONDS * hz):
		player.source.hold = {}
		await physics_frame
		silence.step(1.0 / hz, pit.ore.landed)
		if hits_at.is_empty() and pit.ore.falls.any(func(fall: Dictionary) -> bool: return is_instance_valid(fall["ring"]) and fall["ring"].contains(player.shown_position())):
			hits_at.append(float(i) / hz)
	var aimed: float = hits_at[0] if not hits_at.is_empty() else -1.0
	t.check("a ball that stands about is aimed at again, and not before its time, at %d Hz" % hz, not hits_at.is_empty() and aimed >= 2.9 and aimed <= 7.0, "%.1f s" % aimed)
	t.check("and the rocks never pause for long, at %d Hz" % hz, silence.longest <= QUIET_MOST, "%.1f s" % silence.longest)


# One fast touch takes the last timber: the cage goes back up on new ones before it has come far.
func _hang_again() -> void:
	pit.hoist.phase = Hoist.Phase.PROP
	pit.hoist.chips = 0
	pit.hoist.height = Hoist.HUNG
	pit.hoist.speed = 0.0


# He stays open as long as he can and nobody comes.
func _quiet_while_open(hz: int) -> void:
	_fresh(false)
	pit.wake(warden)
	_put(pit.rig.bearings[0], 60.0, 20.0, 0.0)
	pit.hoist.strike(0, 0.0, HEFT, false, pit.hoist.slam_speed())
	var silence := Silence.new()
	var open := 0.0
	for i in 14 * hz:
		player.source.hold = {}
		await physics_frame
		silence.step(1.0 / hz, pit.ore.landed)
		open += 1.0 / hz if warden.staggered() else 0.0
	t.check("rocks go on falling while he is open and nobody comes, at %d Hz" % hz, open > 8.0 and silence.longest <= QUIET_MOST,
		"open %.1f s, longest silence %.1f s" % [open, silence.longest])


func _look_for_red(core: Vector3) -> void:
	var ball: Vector3 = player.shown_position()
	var way := (ball - core).slide(Vector3.UP)
	way = way.limit_length(LAST_STRETCH)
	for mark in get_nodes_in_group(Threat.GROUP):
		if not mark is Telegraph or mark.is_queued_for_deletion() or not mark.is_visible_in_tree():
			continue
		if mark.gap_to(core) <= Rig.HATCH or range(5).any(func(i: int) -> bool: return mark.gap_to(core + way * i / 4.0) <= 1.05):
			var what := "%s, %.0f m wide" % [Telegraph.Shape.keys()[mark.shape], mark.radius]
			red[what] = int(red.get(what, 0)) + 1


func _put(out: Vector3, out_m: float, side_m: float, speed: float) -> void:
	var at: Vector3 = pit.rig.global_position + out * out_m + out.cross(Vector3.UP) * side_m
	at.y = pit.rig.ground.height(at.x, at.z) + 1.05
	player.reset_to(at, -out * speed)
	game.camera.snap(-out)
