extends SceneTree

const Audio := preload("res://src/presentation/audio.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")
const T := preload("res://tests/support/t.gd")

# The game loads assets/audio/baked_sfx/<id>.wav before it looks at a recording or a recipe, so a new recording or a changed
# recipe is not heard until its copy is baked again. Every copy must hold what its source gives today.
# Repair a red one with: godot --headless --path sketches/core-loop -s res://tools/bake_sfx_bank.gd -- --only=ID,ID

# In steps of 16 bit: a recipe adds up floats, and their last digits may fall either way on another machine.
const NEAR := 8
const THREADS := 4

var t := T.new("baked_sounds_fresh_test")
var _jobs: Array = []
var _found: Array = []


func _initialize() -> void:
	SfxBank.load_events()
	var ids := {}
	for id in Audio.sound_ids() + SfxBank.FILE_SOUNDS.keys() + SfxBank.EVENT_CUES + SfxBank.STINGER_BEATS.keys():
		ids[SfxBank.baked_name(String(id))] = String(id)
	var variant := RegEx.create_from_string("^(.+)__s(\\d+)_k(\\d+)_t(\\d+)$")
	var orphans: Array = []
	for file in DirAccess.get_files_at(SfxBank.BAKED_DIR):
		if not file.ends_with(".wav"):
			continue
		var name := file.get_basename()
		var hit := variant.search(name)
		var base := hit.get_string(1) if hit != null else name
		if not ids.has(base):
			orphans.append(name)
			continue
		_jobs.append([name, ids[base], int(hit.get_string(2)) if hit != null else Harmony.STEP, int(hit.get_string(3)) if hit != null else 0, int(hit.get_string(4)) if hit != null else 0])
	_found.resize(_jobs.size())
	var group := WorkerThreadPool.add_group_task(_compare, _jobs.size(), THREADS)
	WorkerThreadPool.wait_for_group_task_completion(group)
	print("baked copies %d, without an id %d %s" % [_jobs.size(), orphans.size(), orphans])
	t.check("the baked copies are there", _jobs.size() > 400, "%d" % _jobs.size())
	var missing: Array = Audio.sound_ids().filter(_has_no_copy)
	var _baked_all := t.check("each sound of the game is baked, so no start computes it", missing.is_empty(), ",".join(missing))
	for i in _jobs.size():
		t.check("%s holds what its source gives today" % _jobs[i][0], _found[i] == "", _found[i])
	_planted()
	quit(t.verdict())


func _compare(i: int) -> void:
	var job: Array = _jobs[i]
	_found[i] = differs(_copy(job[0]), Synth.to_wav(SfxBank.from_source(job[1], job[2], job[3], job[4])).data)


func _has_no_copy(id: String) -> bool:
	return not FileAccess.file_exists(SfxBank.BAKED_DIR + SfxBank.baked_name(id) + ".wav")


func _copy(name: String) -> PackedByteArray:
	var bytes := FileAccess.get_file_as_bytes(SfxBank.BAKED_DIR + name + ".wav")
	return bytes.slice(44)


# Empty when both are the same sound, else what is wrong.
static func differs(copy: PackedByteArray, source: PackedByteArray) -> String:
	if copy.size() != source.size():
		return "%d samples baked, %d from the source" % [copy.size() / 2, source.size() / 2]
	if copy == source:
		return ""
	var most := 0
	for i in range(0, copy.size() - 1, 2):
		most = maxi(most, absi(copy.decode_s16(i) - source.decode_s16(i)))
	return "" if most <= NEAR else "off by up to %d of 32767" % most


func _planted() -> void:
	var hurt := Synth.to_wav(SfxBank.from_source("hurt")).data
	t.check("a copy of another length is found", differs(hurt.slice(0, hurt.size() - 2), hurt) != "")
	var other := hurt.duplicate()
	other.encode_s16(400, clampi(other.decode_s16(400) + (NEAR + 1) * (-1 if other.decode_s16(400) > 0 else 1), -32768, 32767))
	t.check("a copy with one changed sample is found", differs(other, hurt) != "")
	t.check("the same sound passes", differs(hurt.duplicate(), hurt) == "")
