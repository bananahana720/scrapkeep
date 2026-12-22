extends RefCounted

# The Mind's count and its guard rule, with no scene: a count lasts half a bar of the track at any physics rate, leans
# on the heard bar, and may miss one count but never one that a mark is shown for. One way in is always clear.

const MindBeat := preload("res://src/boss/mind_beat.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const Habits := preload("res://src/combat/habits.gd")

const MARK := 2
const BANG := 4


func run(t) -> void:
	for hz in [60.0, 90.0, 120.0]:
		_keeps_time(t, hz)
		_follows(t, hz)
		_misses(t, hz)
	_jams(t)
	_guard(t)
	_help(t)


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
