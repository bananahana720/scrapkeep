extends SceneTree

const Game := preload("res://src/game.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const WardenMusic := preload("res://src/presentation/warden_music.gd")
const T := preload("res://tests/support/t.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")

# The band climbs as the player winds the flume Warden's wheel (warden_music.gd, "climb"): denser drums come up under
# it with the wheel, hold where the wheel holds, and go within a beat when it is let go. The band's own stems, its
# sections and the drop are the same as without it. Each case plays beside a twin whose row has no climb.
const PARK := "cable_reach"

var t := T.new("warden_climb_test")


class Driver extends RefCounted:
	var share := 0.0

	func build_share() -> float:
		return share


class Guard extends Node3D:
	var mount_driver := Driver.new()
	var open := false

	func staggered() -> bool:
		return open

	func chunks_left() -> int:
		return 4


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	_row_off()
	_let_go()
	_waits()
	_jumps()
	_flutters()
	_torn_at_once()
	_over_the_drop()
	var ended = await _in_the_game()
	t.eq("the part in the game ran to its end", ended, true)
	WardenMusic.reset_for_tests()
	quit(t.verdict())


func _band(climbs := true, native := true) -> Ace:
	WardenMusic.reset_for_tests()
	if not climbs:
		var row := WardenMusic.row(PARK).duplicate()
		row.erase("climb")
		WardenMusic.stand_in = {PARK: row}
	var band := Ace.new("res://assets/music_ace/%s/manifest.json" % PARK)
	band.native_mode = native
	band.start_level(0, true)
	WardenMusic.reset_for_tests()
	return band


func _beats(band: Ace, beats: float) -> void:
	band.step_native(int(band.grid_beat * beats))


func _to_the_fight(climbs := true) -> Ace:
	var band := _band(climbs)
	_beats(band, 28.0)
	return band


func _guest(band: Ace) -> float:
	var sum := 0.0
	for v: Ace.Voice in band.voices:
		if v.guest.has("climbs"):
			sum += v.effective_gain
	return sum


# Every voice but the climbing one, so a twin can be laid beside it.
func _own(band: Ace) -> Array:
	return (band.voices + band.fading).filter(func(v): return not v.guest.has("climbs")).map(func(v): return [v.stem, v.pos, snappedf(v.effective_gain, 0.0001)])


func _row_off() -> void:
	var sound := []
	for case: Array in [[true, 0.0], [false, 1.0], [false, 0.0]]:
		var band := _band(case[0], false)
		var all := PackedVector2Array()
		for part in 9 * 4:
			band.follow_climb(case[1])
			all.append_array(band.render(band.grid_beat))
		band.follow_guard(0.0, true, false)
		all.append_array(band.render(band.grid_beat))
		band.follow_guard(0.0, false, true)
		all.append_array(band.render(band.grid_beat * 6))
		sound.append(all)
	t.check("without its row the wheel changes no sample", sound[1] == sound[2] and sound[2].size() > 0)
	var apart := 0.0
	for i in sound[0].size():
		apart = maxf(apart, (sound[0][i] - sound[2][i]).length())
	t.check("with it and an idle wheel neither", apart < 0.00001, "furthest apart %.6f" % apart)


func _let_go() -> void:
	var band := _to_the_fight()
	var twin := _to_the_fight(false)
	t.check("the fight plays its build", band.section == "build" and _guest(band) == 0.0, "%s %.3f" % [band.section, _guest(band)])
	for step: Array in [[0.6, 4.0, 0.6], [0.0, 0.5, 0.1], [0.0, 0.6, 0.0]]:
		band.follow_climb(step[0])
		_beats(band, step[1])
		_beats(twin, step[1])
		t.near("wheel %.1f, %.1f beats on" % [step[0], step[1]], band.climb, step[2], 0.01)
		t.check("and the band under it is the same", _own(band) == _own(twin) and band.section == twin.section, "%s beside %s" % [_own(band), _own(twin)])
	t.eq("the drums are gone with it", _guest(band), 0.0)


func _waits() -> void:
	var band := _to_the_fight()
	band.follow_climb(0.8)
	_beats(band, 2.0)
	var lowest := 1.0
	var highest := 0.0
	var beats := ceili(20.0 * Ace.RATE / band.grid_beat)
	for i in beats:
		band.follow_climb(0.8)
		_beats(band, 1.0)
		lowest = minf(lowest, _guest(band))
		highest = maxf(highest, _guest(band))
	t.check("a wheel that waits at 0.8 for 20 seconds holds the band there", band.section == "build" and lowest > 0.5 and is_equal_approx(lowest, highest), "%s %.3f to %.3f" % [band.section, lowest, highest])


func _jumps() -> void:
	var band := _to_the_fight()
	band.follow_climb(1.0)
	_beats(band, 0.5)
	t.near("a jump is half up after half a beat", band.climb, 0.5, 0.01)
	_beats(band, 0.5)
	t.near("and all the way after a beat", band.climb, 1.0, 0.01)


func _flutters() -> void:
	var band := _to_the_fight()
	band.follow_climb(0.6)
	_beats(band, 2.0)
	var least := 1.0
	var most := 0.0
	for i in 240:
		band.follow_climb(0.6 + (0.02 if i % 2 == 0 else -0.02))
		band.step_native(Ace.RATE / 60)
		least = minf(least, band.climb)
		most = maxf(most, band.climb)
	t.check("a wobble of two hundredths of the wheel moves the drums by less than 0.65 dB", linear_to_db(most / least) < 0.65, "%.2f dB" % linear_to_db(most / least))


# The whole wheel in less than a bar, then torn in the tick it opens: the drop is where it is without the climb.
func _torn_at_once() -> void:
	for wound: float in [0.0, 0.7, 3.0]:
		var drops := []
		for climbs in [true, false]:
			var band := _to_the_fight(climbs)
			var parts := maxi(1, int(wound * 8.0))
			for i in parts:
				band.follow_climb((i + 1.0) / parts)
				band.step_native(int(band.grid_beat * wound / parts))
			band.follow_climb(1.0)
			drops.append(band.follow_guard(0.0, true, true))
			band.follow_climb(0.0)
			var asked := band.clock
			_beats(band, 2.0)
			drops.append(band.section)
			t.check("%.1f beats of wheel: the drop is on the next beat" % wound, drops[-2] > asked and drops[-2] - asked <= band.grid_beat * 1.1 and band.section == "drop", "%d after %d, %s" % [drops[-2], asked, band.section])
		t.check("%.1f beats of wheel: and where it is without the climb" % wound, drops[0] == drops[2] and drops[1] == drops[3], str(drops))


func _over_the_drop() -> void:
	var band := _to_the_fight()
	band.follow_guard(0.0, false, true)
	_beats(band, 4.0)
	t.check("a drop starts with the wheel at rest", band.section == "drop" and _guest(band) == 0.0, band.section)
	band.follow_climb(0.5)
	_beats(band, 1.0)
	t.check("the next wheel is heard before the drop is over", band.section == "drop" and _guest(band) > 0.3, "%s %.3f" % [band.section, _guest(band)])
	_beats(band, 14.0)
	t.check("and stays as the fight comes back", band.section == "build" and _guest(band) > 0.3, "%s %.3f" % [band.section, _guest(band)])


# The number on its way from the Warden's driver to the band, in the real Game.
func _in_the_game() -> bool:
	WardenMusic.stand_in = {"spillway": WardenMusic.row("spillway").merged({"climb": WardenMusic.WHEEL})}
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	var guard := Guard.new()
	root.add_child(guard)
	audio.advance_music(4096)
	t.check("the game loads the park's recorded band", audio.ace_ready() and audio.ace.manifest.get("theme") == "spillway", audio.ace_missing)
	audio.ace.start_level(audio.ace.clock, true)
	game.flow.warden = guard
	if t.check("the recorded band plays the fight", audio.ace_playing() and audio.ace.mode == "warden", audio.ace.mode):
		for step: Array in [[0.0, false], [0.05, false], [0.45, false], [1.0, true], [0.0, false]]:
			guard.mount_driver.share = step[0]
			guard.open = step[1]
			audio.tend_climb()
			t.near("a wheel at %.2f reaches the band" % step[0], audio.ace.climb_want, step[0], 0.0001)
		var log: Array = audio.cue_log.filter(func(cue): return cue[0] == "warden_climb").map(func(cue): return [cue[1], cue[4]])
		t.eq("the log has the catch, the way up, the mouth and the end", log, [["wind", 0.05], ["wind", 0.45], ["open", 1.0], ["wind", 0.0]])
		guard.mount_driver.share = 0.7
		audio.tend_climb()
		game.flow.warden = null
		audio.tend_climb()
		t.eq("a Warden that is gone winds nothing", audio.ace.climb_want, 0.0)
	game.flow.warden = null
	guard.free()
	game.queue_free()
	await process_frame
	return true
