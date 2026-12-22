extends SceneTree

const MindBells := preload("res://src/boss/mind_bells.gd")
const MindBeat := preload("res://src/boss/mind_beat.gd")
const Mind := preload("res://src/boss/mind.gd")
const Face := preload("res://src/presentation/arena_mind_face.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")

# The bell above the struck hour is heard on each count of the mark and on the blow, from its own place. Its hammer is
# up before the blow and touches on it. A mark that is let go rings nothing more. A clock that has lost its time rings
# cracked bells at uneven gaps, none before the band has gone and none while a red mark is shown.
#
# Evidence limit: the bells here are plain nodes with the names and the clip the hall's bells have, and what is heard is
# read from the calls, not from a recording.

const HUB := Vector3(100.0, 5.0, -40.0)
const COUNT_S := 0.75


class Ear:
	extends RefCounted

	var heard: Array = []
	var now := 0.0

	func play_at(_kind: String, at: Vector3, _db: float, pitch: float, _bus: String, sound: String, _priority: int) -> bool:
		heard.append({"sound": sound, "at": at, "pitch": pitch, "now": now})
		return true


var _t := T.new("mind_bells_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_hours()
	for hz in [60.0, 90.0, 120.0]:
		_counts(hz)
	_let_go()
	_lost()
	_hung()
	quit(_t.verdict())


func _dress() -> Node3D:
	var dress := Node3D.new()
	root.add_child(dress)
	dress.global_position = HUB
	var ring := Node3D.new()
	ring.name = MindBells.NODE
	dress.add_child(ring)
	for hour in range(1, MindBells.HOURS + 1):
		var bell := Node3D.new()
		bell.name = "Bell_%d" % hour
		ring.add_child(bell)
		bell.position = MindBells.way_of(hour) * 44.8 + Vector3.UP * 10.5
		var hammer := Node3D.new()
		hammer.name = "Hammer"
		bell.add_child(hammer)
		var player := AnimationPlayer.new()
		bell.add_child(player)
		var clip := Animation.new()
		clip.length = 0.9
		var track := clip.add_track(Animation.TYPE_VALUE)
		clip.track_set_path(track, "Hammer:rotation")
		clip.track_insert_key(track, 0.0, Vector3(deg_to_rad(50.0), 0.0, 0.0))
		clip.track_insert_key(track, MindBells.TOUCH, Vector3.ZERO)
		var library := AnimationLibrary.new()
		library.add_animation(MindBells.CLIP, clip)
		player.add_animation_library("", library)
	return dress


func _hours() -> void:
	var wrong := []
	for k in Face.HOURS.size():
		var hour := MindBells.HOURS if k == 0 else k
		var out := Vector2.RIGHT.rotated(Face.TWELVE_AT + TAU * k / Face.HOURS.size())
		for off in [-14.0, 0.0, 14.0]:
			var way := Vector3(out.x, 0.0, out.y).rotated(Vector3.UP, deg_to_rad(off))
			if MindBells.hour_of(way) != hour:
				wrong.append([hour, off])
	_t.eq("a lane rings the hour painted under it", wrong, [])
	var pitches := []
	for hour in [12, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]:
		pitches.append(MindBells.pitch_of(hour))
	var rising := pitches.duplicate()
	rising.sort()
	_t.check("each bell has a note of its own, XII the deepest", pitches == rising and pitches[0] < pitches[1], str(pitches))
	for id in [MindBells.TAP, MindBells.RING, MindBells.CRACKED]:
		_t.check("%s has a sound of its own" % id, SfxBank.plays_own(id), "")
	_t.check("the two that warn are danger sounds, the lost one is not", MindBells.TAP in SfxBank.DANGER_SOUNDS
		and MindBells.RING in SfxBank.DANGER_SOUNDS and not MindBells.CRACKED in SfxBank.DANGER_SOUNDS, "")


func _counts(hz: float) -> void:
	var ear := Ear.new()
	var bells := MindBells.new()
	var dress := _dress()
	bells.hang(HUB, dress, ear)
	var beat := MindBeat.new()
	beat.seconds = COUNT_S
	beat.jam(0, 0.0)
	var way := Vector3(1.0, 0.0, 0.1)
	var due := {}
	for tick in int(COUNT_S * MindBeat.CYCLE * hz) - 2:
		ear.now += 1.0 / hz
		for count in beat.step(1.0 / hz):
			due[count] = ear.now
			if count == Mind.MARK:
				bells.mark(way, Mind.MARK, Mind.BANG, HUB)
		bells.step(beat.position, beat.seconds, HUB)
	var label := "%d Hz: " % int(hz)
	_t.eq(label + "two touches and the blow", ear.heard.map(func(h): return h["sound"]), [MindBells.TAP, MindBells.TAP, MindBells.RING])
	var counts := [Mind.MARK, Mind.MARK + 1, Mind.BANG]
	var lead := AudioServer.get_output_latency()
	var off := 0.0
	for k in mini(counts.size(), ear.heard.size()):
		var ahead: float = float(due[counts[k]]) - float(ear.heard[k]["now"])
		off = maxf(off, absf(ahead) if k == 0 else maxf(-ahead, ahead - lead))
	_t.check(label + "each on its count", off <= 1.0 / hz + 0.0001, "%.4f s off" % off)
	_t.check(label + "from the side of the bell over IX", ear.heard.all(func(h):
		return HUB.direction_to(h["at"]).is_equal_approx(HUB.direction_to(bells.place(9))) and HUB.distance_to(h["at"]) <= MindBells.HEARD_OUT + 0.01), str(ear.heard))
	dress.free()


func _let_go() -> void:
	var ear := Ear.new()
	var bells := MindBells.new()
	var dress := _dress()
	bells.hang(HUB, dress, ear)
	var hammer: Node3D = dress.get_node("Bells/Bell_12/Hammer")
	bells.mark(Vector3.BACK, 2, 4, HUB)
	bells.step(2.9, COUNT_S, HUB)
	_t.check("the hammer lifts while the lane is marked", hammer.rotation.x > deg_to_rad(20.0), str(hammer.rotation))
	bells.quiet()
	_t.check("a mark that is let go drops its hammer", is_zero_approx(hammer.rotation.x), str(hammer.rotation))
	bells.step(4.0, COUNT_S, HUB)
	_t.eq("and rings no more", ear.heard.size(), 1)
	bells.mark(Vector3.BACK, 2, 4, HUB)
	bells.step(4.0 - (MindBells.TOUCH + 0.02) / COUNT_S, COUNT_S, HUB)
	_t.check("just before the blow the hammer is all the way up", absf(hammer.rotation.x - deg_to_rad(50.0)) < 0.01, str(hammer.rotation))
	var player: AnimationPlayer = dress.get_node("Bells/Bell_12").find_children("*", "AnimationPlayer", true, false)[0]
	_t.check("the clip has not begun", not player.is_playing(), "")
	bells.step(4.0 - MindBells.TOUCH / COUNT_S + 0.001, COUNT_S, HUB)
	_t.check("the clip begins as long before the blow as the hammer falls", player.is_playing(), "")
	dress.free()


func _lost() -> void:
	var ear := Ear.new()
	var bells := MindBells.new()
	bells.hang(HUB, null, ear)
	bells.lose_time(7.0)
	for tick in 90 * 60:
		ear.now += 1.0 / 90.0
		bells.step_lost(1.0 / 90.0, false, HUB)
	var gaps := []
	for k in range(1, ear.heard.size()):
		gaps.append(ear.heard[k]["now"] - ear.heard[k - 1]["now"])
	_t.check("no lost bell before the band has gone", ear.heard[0]["now"] >= 7.0 - AudioServer.get_output_latency() - 0.02, str(ear.heard[0]))
	_t.check("the last phase is never long without a sound", gaps.max() <= MindBells.LOST_GAP.y + 0.05, "%.2f s" % gaps.max())
	_t.check("and holds nothing to count by", gaps.max() - gaps.min() > 1.0, "%s" % [gaps])
	_t.check("every one is the cracked bell", ear.heard.all(func(h): return h["sound"] == MindBells.CRACKED), "")
	var sour: bool = ear.heard.all(func(h):
		return range(1, MindBells.HOURS + 1).all(func(hour): return absf(12.0 * log(h["pitch"] / MindBells.pitch_of(hour)) / log(2.0)) > 0.15))
	_t.check("and out of tune", sour, "")
	var places := {}
	for h in ear.heard:
		places[h["at"]] = true
	_t.check("from all round the hall", places.size() >= 8, "%d places" % places.size())
	var before := ear.heard.size()
	for tick in 90 * 10:
		bells.step_lost(1.0 / 90.0, true, HUB)
	_t.check("none starts while a red mark is shown", ear.heard.size() <= before + 1, "%d" % (ear.heard.size() - before))
	bells.quiet()
	before = ear.heard.size()
	for tick in 90 * 10:
		bells.step_lost(1.0 / 90.0, false, HUB)
	_t.eq("and none after the fight", ear.heard.size(), before)


func _hung() -> void:
	var bells := MindBells.new()
	var dress := _dress()
	bells.hang(HUB, dress, null)
	_t.check("a hung bell is heard from where it hangs", bells.place(3).is_equal_approx(dress.get_node("Bells/Bell_3").global_position), "")
	_t.check("hanging the bells leaves every hammer down", is_zero_approx((dress.get_node("Bells/Bell_3/Hammer") as Node3D).rotation.x), "")
	dress.free()
	bells.hang(HUB, null, null)
	_t.check("a hall without bells still has their places", bells.place(12).is_equal_approx(HUB + Vector3(0.0, MindBells.UP, MindBells.OUT)), str(bells.place(12)))
