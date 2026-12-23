extends RefCounted

# The Mind's count and its guard rule, with no scene: a count lasts half a bar of the track at any physics rate, leans
# on the heard bar, and may miss one count but never one that a mark is shown for. One way in is always clear. The
# fight's own scripts only read the ball and leave the camera alone.

const MindBeat := preload("res://src/boss/mind_beat.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const Mind := preload("res://src/boss/mind.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const MindRoom := preload("res://src/boss/mind_room.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Habits := preload("res://src/combat/habits.gd")

const MARK := 2
const BANG := 4
const ROLL := 14.0


func run(t) -> void:
	for hz in [60.0, 90.0, 120.0]:
		_keeps_time(t, hz)
		_follows(t, hz)
		_misses(t, hz)
	_jams(t)
	_guard(t)
	_help(t)
	_hands_off(t)
	_fair(t)
	_ahead(t)
	_ahead_on_a_circle(t)
	_wide(t)


# After a hit the next strike is a clear miss for a ball that stands, brakes or rolls on, wherever it is and whichever way
# it goes. The machine stops a ball that comes at it.
func _wide(t) -> void:
	var nearest := INF
	var where := ""
	for half: float in [MindAttacks.HAND_HALF, MindAttacks.SLAP_HALF]:
		for warn: float in [0.7, 1.0, 1.6]:
			for r: float in [3.5, 5.0, 8.0, 14.0, 22.0, 33.0]:
				for speed: float in [0.0, 6.0, 14.0, 24.0]:
					for k in 16:
						var ball := Vector3.RIGHT * r
						var going := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 16.0) * speed
						var lands := warn + MindAttacks.HAND_LIVE
						var way := Mind.way_wide(Vector3.ZERO, Mind.path_ahead(ball, going, lands, Vector3.ZERO), half)
						var near := r
						for tick in int(lands * 30.0) + 1:
							var at := (ball + going * tick / 30.0).limit_length(MindRoom.rim_r())
							if at.length() < near and at.length() < Mind.BLOCKED_R:
								break
							near = at.length()
							var beside := absf(way.cross(at).y) - half
							var behind := -at.dot(way)
							var gap := maxf(beside, behind)
							if gap < nearest:
								nearest = gap
								where = "%.0f m out, %.0f m/s, turn %d of 16, %.1f s ahead, after %.1f s" % [r, speed, k, warn, tick / 30.0]
	t.check("a strike that spares the ball passes it by at least 1.5 m", nearest >= 1.5, "%.2f m: %s" % [nearest, where])


# {count: [seconds it was passed]} over some seconds, with the music `heard` as a Callable(clock) -> bar row.
func _play(beat: MindBeat, hz: float, seconds: float, heard := Callable()) -> Dictionary:
	var out := {}
	for i in roundi(seconds * hz):
		var clock := (i + 1) / hz
		beat.hear(heard.call(clock) if heard.is_valid() else {}, 1.0 / hz)
		for count in beat.step(1.0 / hz):
			out.get_or_add(count, []).append(clock)
	return out


func _keeps_time(t, hz: float) -> void:
	for phase in [1, 2, 3]:
		var beat := MindBeat.new()
		beat.tempo(phase)
		beat.arm()
		var at := _play(beat, hz, 30.0)
		var cycle: float = MindBeat.CYCLE * 120.0 / MindBeat.TRACK_BPM[phase - 1]
		var worst := 0.0
		for k in at[BANG].size() - 1:
			worst = maxf(worst, absf(at[BANG][k + 1] - at[BANG][k] - cycle))
		t.check("phase %d at %d Hz: a blow every four bars" % [phase, hz], worst <= 1.01 / hz and at[BANG].size() >= 3, "worst %.4f s" % worst)


# A track that began 0.37 s before the fight and runs at another tempo than the table's.
func _follows(t, hz: float) -> void:
	var bar := 1.52
	var beat := MindBeat.new()
	beat.tempo(1)
	beat.arm()
	var at := _play(beat, hz, 40.0, func(clock: float) -> Dictionary: return {"bar": bar, "at": fposmod(clock + 0.37, bar)})
	var worst := 0.0
	for when: float in at[BANG]:
		var off := fposmod(when + 0.37, bar)
		worst = maxf(worst, minf(off, bar - off))
	t.check("at %d Hz every blow lands on the heard bar line" % hz, worst <= 0.03, "worst %.3f s" % worst)


func _misses(t, hz: float) -> void:
	var beat := MindBeat.new()
	beat.tempo(3)
	beat.arm()
	var least := INF
	var marked := 0.0
	var gaps := []
	var last := 0.0
	for i in roundi(40.0 * hz):
		var clock := (i + 1) / hz
		for count in beat.step(1.0 / hz):
			if count == 0:
				beat.drop()
			elif count == MARK:
				marked = clock
			elif count == BANG:
				least = minf(least, clock - marked)
				if last > 0.0:
					gaps.append(clock - last)
				last = clock
	t.check("at %d Hz a missed count never shortens the mark" % hz, least >= 0.9 and absf(least - 2.0 * beat.seconds) < 0.02, "%.2f s" % least)
	t.check("at %d Hz it brings the blow one count early" % hz, gaps.all(func(g): return absf(g - 7.0 * beat.seconds) < 0.03), str(gaps))


func _jams(t) -> void:
	var beat := MindBeat.new()
	beat.tempo(3)
	beat.arm()
	beat.jam(BANG, 8.0)
	var held := 0.0
	while beat.held() and held < 30.0:
		beat.step(1.0 / 90.0)
		held += 1.0 / 90.0
	t.near("a jammed clock stands for eight counts", held, 8.0 * beat.seconds, 0.05)
	t.eq("and picks up with its hand down", beat.count(), BANG)


func _guard(t) -> void:
	var habits := Habits.new()
	var guard := MindGuard.new()
	habits.add("ram", 5.0)
	guard.cover_habit(habits)
	t.eq("it covers the way a rammer comes in", guard.cover, MindGuard.SIDES)
	habits.add("smash", 9.0)
	guard.cover_habit(habits)
	t.eq("and the way a slammer does", guard.cover, MindGuard.TOP)
	var stuck := []
	for first in [MindGuard.SIDES, MindGuard.TOP]:
		for order in 8:
			guard = MindGuard.new()
			guard.cover = first
			for k in 3:
				var way: String = MindGuard.TOP if guard.cover == MindGuard.SIDES else MindGuard.SIDES
				if guard.strike(guard.cover, false) != "blocked" or guard.strike(way, false) == "blocked":
					stuck.append([first, order, k])
	t.eq("one way in is blocked and the other always works", stuck, [])
	t.eq("three good blows take the piece and three gloves", [guard.blows, guard.gloves], [3, 1])
	t.eq("a ram from above the gloves goes over them", MindGuard.way_of("ram", 3.6), MindGuard.TOP)
	t.eq("a ram on the floor meets them", MindGuard.way_of("ram", 1.0), MindGuard.SIDES)
	guard = MindGuard.new()
	t.eq("a monster build needs two blows", [guard.strike(MindGuard.SIDES, true), guard.strike(MindGuard.SIDES, true)], ["blow", "broken"])


func _help(t) -> void:
	var guard := MindGuard.new()
	var opens := []
	for k in 6:
		opens.append(guard.open_counts(3))
		guard.end_cycle(false)
	t.eq("a player who finds no way in gets longer to look", opens, [3, 3, 3, 5, 5, 7])
	guard.end_cycle(true)
	t.eq("until a blow lands", guard.open_counts(3), 3)


# Every line of a script that reaches the ball or the camera by anything but a plain read.
func _touches(code: String) -> Array:
	var unwritten := "(?!(\\.\\w+)?\\s*[-+*/]?=[^=])"
	var reads := RegEx.create_from_string("ctx\\.player\\.(ball_position\\(\\)|shown_position\\(\\)|planar_velocity\\(\\)|speed_tier\\(\\)|state\\.(velocity|grounded)\\b" + unwritten + "|kit$)|ctx\\.player [!=]= null|\\bcamera\\.global_position\\b" + unwritten)
	var bad := RegEx.create_from_string("ctx\\.player\\b|linear_velocity|angular_velocity|apply_(central_)?(impulse|force)|reset_to|camera\\.|\\.yaw\\b|kit\\.(hooked|anchor_body)\\s*=[^=]|kit\\.\\w*(hook|winch|release|grapple|brake|boost)\\w*\\(")
	var out := []
	for line in code.split("\n"):
		var text := line.strip_edges()
		if not text.begins_with("#") and bad.search(reads.sub(text, "", true)) != null:
			out.append(text)
	return out


func _hands_off(t) -> void:
	var found := []
	var scripts := Array(DirAccess.get_files_at("res://src/boss")).filter(func(f): return f.begins_with("mind") and f.ends_with(".gd"))
	for file in scripts:
		for line in _touches(FileAccess.get_file_as_string("res://src/boss/" + file)):
			found.append("%s: %s" % [file, line])
	t.check("no script of the fight writes the ball or the camera", found.is_empty() and scripts.size() >= 8, "%s" % [found])
	var planted := ["ctx.player.state.velocity = Vector3.ZERO", "ctx.player.state.velocity *= 0.5", "ctx.player.body().linear_velocity = push",
		"ctx.player.reset_to(at)", "ctx.player.body().apply_central_impulse(push)", "kit.hooked = false", "kit.release_hook()", "ctx.camera.yaw = 0.0",
		"ctx.player.state.velocity.x = 0.0", "ctx.player.state.grounded = true", "camera.global_position = eye", "camera.global_position.y += 1.0"]
	t.eq("a write planted in it is caught", _touches("\n".join(planted)), planted)
	t.eq("a plain read is not", _touches("var gap := ctx.player.state.velocity == Vector3.ZERO\nvar ball: Vector3 = ctx.player.ball_position()"
		+ "\nif not ctx.player.state.grounded:\nvar eye := camera.global_position if camera != null else ball"), [])


# A ball that rolls straight on at 14 m/s from the middle of a mark is out before it strikes. The hand is as long as the
# room, so only a ball that rolls along the hand's own line stays under it.
func _fair(t) -> void:
	var marks := []
	for phase in [1, 2, 3]:
		var beat := MindBeat.new()
		beat.tempo(phase)
		var warn := (BANG - MARK) * beat.seconds
		marks.append(["hand, phase %d" % phase, MindAttacks.hand_lane(Vector3.ZERO, Vector3.FORWARD, MindRoom.rim_r(), warn), 15])
		if phase >= 2:
			marks.append(["glove, phase %d" % phase, MindAttacks.glove_slap(Vector3.ZERO, Vector3.FORWARD, warn), 0])
	marks.append(["last glove", MindAttacks.glove_slap(Vector3.ZERO, Vector3.FORWARD, Mind.LOOSE_WARN, MindAttacks.LOOSE_REACH), 0])
	for row in marks:
		var d: Dictionary = row[1]
		var caught := []
		for turn in range(0, 91, 5):
			var at: Vector3 = d["dir"] * d["ahead"] * 0.5 + d["dir"].rotated(Vector3.UP, deg_to_rad(turn)) * ROLL * d["warn"]
			if absf(at.x) <= d["half"] and at.dot(d["dir"]) <= d["ahead"]:
				caught.append(turn)
		t.check("%s: a straight roll at %d m/s is out in time" % [row[0], ROLL], caught.all(func(turn): return turn < row[2]), "caught at %s degrees off the line, %.2f s" % [caught, d["warn"]])


# A mark laid ahead catches the ball that keeps its line, and lets go of the one that turns a little, at every speed
# the ball fights at.
func _ahead(t) -> void:
	var beat := MindBeat.new()
	beat.tempo(3)
	var warn := (BANG - MARK) * beat.seconds
	var held := []
	var missed := []
	for speed in [14.0, 20.0, 28.0]:
		for from in [Vector3(20, 0, 0), Vector3(-14, 0, 12), Vector3(0, 0, -26)]:
			for turn in range(0, 360, 30):
				var velocity: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(turn)) * speed
				var there: Vector3 = Mind.ahead_of(from, velocity, warn, Vector3.ZERO)
				var straight: Vector3 = from + velocity * warn
				if straight.length() > MindRoom.rim_r() - Tuning.RADIUS or straight.length() < Mind.BLOCKED_R:
					continue
				var lane: Dictionary = MindAttacks.hand_lane(Vector3.ZERO, there.normalized(), MindRoom.rim_r(), warn)
				if not _under(lane, straight):
					missed.append([speed, from, turn])
				var clear := false
				for steer in [-35.0, 35.0]:
					clear = clear or not _under(lane, from + velocity.rotated(Vector3.UP, deg_to_rad(steer)) * warn)
				if not clear:
					held.append([speed, from, turn])
	t.eq("a ball that keeps its line is under the mark when it strikes", missed, [])
	t.eq("a turn of 35 degrees gets it out", held, [])
	var ball := Vector3(15, 0, 0)
	t.eq("a ball that comes at the machine is met on its own side", Mind.way_ahead(Vector3.ZERO, ball, Vector3(-15, 0, 2)), Vector3.RIGHT)
	t.eq("a ball that passes it wide is met where it goes", Mind.way_ahead(Vector3.ZERO, ball, Vector3(0, 0, 15)), Vector3.BACK)


# Circling the clock is a line too. The mark waits on the circle; braking or turning out of it gets the ball clear.
func _ahead_on_a_circle(t) -> void:
	var beat := MindBeat.new()
	beat.tempo(3)
	var warn := (BANG - MARK) * beat.seconds
	var missed := []
	var held := []
	for speed in [14.0, 20.0, 28.0]:
		for radius in [14.0, 20.0, 28.0]:
			for way in [-1.0, 1.0]:
				var bend: float = way * speed / radius
				var from := Vector3(radius, 0.0, 0.0)
				var velocity: Vector3 = Vector3.FORWARD * way * speed
				var there: Vector3 = Mind.ahead_of(from, velocity, warn, Vector3.ZERO, bend)
				var lane: Dictionary = MindAttacks.hand_lane(Vector3.ZERO, there.normalized(), MindRoom.rim_r(), warn)
				if not _under(lane, from.rotated(Vector3.UP, bend * warn)):
					missed.append([speed, radius, way])
				var late: float = 0.35
				var at: Vector3 = from.rotated(Vector3.UP, bend * late)
				var going: Vector3 = velocity.rotated(Vector3.UP, bend * late)
				if _under(lane, at + going * (warn - late) * 0.5) and _under(lane, at + going * (warn - late)):
					held.append([speed, radius, way])
	t.eq("a ball that keeps its circle is under the mark when it strikes", missed, [])
	t.eq("half its speed or a straight line gets it out", held, [])


func _under(lane: Dictionary, ball: Vector3) -> bool:
	var along: float = ball.dot(lane["dir"])
	return along >= 0.0 and along <= lane["ahead"] and absf(ball.dot(lane["dir"].cross(Vector3.UP))) <= lane["half"]
