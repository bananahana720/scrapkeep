extends RefCounted

# Babble: nobody speaks real words, the caption carries them. Each speaker has a sheet of
# syllables made of their own stuff (tools/sound/voices.py), and a line lays them after each other
# to the shape of its caption: as many as the caption has, up to a limit, a rise for a question,
# a fall for a full stop. The same line is always said the same way.
const Harmony := preload("res://src/presentation/harmony.gd")

const DIR := "res://assets/audio/voices/"
const INDEX := DIR + "voices.json"
const REST_LIMIT_S := 2.5
const ROLL_LIMIT_S := 1.5
const VOWELS := "aeiou"
const HUMMED := "mnlrwy"
const BREATHED := "sfhzcxv"
const KEY_S := 0.07
const COMMA_S := 0.12
const STOP_S := 0.22
const WORD_S := 0.02
const TAIL_S := 0.12
const HANDOVER_S := 0.05
const SWALLOWED := 0.45

static var _index := {}
static var _sheets := {}
static var _lock := Mutex.new()


static func reset_for_tests() -> void:
	_lock.lock()
	_sheets = {}
	_index = {}
	_lock.unlock()
	_lock = Mutex.new()


static func _rows() -> Dictionary:
	_lock.lock()
	if _index.is_empty():
		_index = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	var rows := _index
	_lock.unlock()
	return rows


static func has(speaker: String) -> bool:
	return _rows().has(speaker)


static func records(speaker: String, clip: String) -> bool:
	return _rows()[speaker]["clips"].has(clip)


static func speakers() -> Array:
	return _rows().keys()


static func db(speaker: String) -> float:
	return float(_rows()[speaker]["db"])


# The caption as sentences of words of syllables. A syllable is [onset, vowel].
static func syllables(text: String) -> Array:
	var sentences := []
	var words := []
	for raw in text.split(" ", false):
		var word := raw.to_lower()
		var found := []
		var onset := "open"
		var in_vowel := false
		for letter in word:
			if letter in VOWELS:
				if not in_vowel:
					found.append([onset, letter])
				in_vowel = true
				onset = "open"
			elif letter.to_upper() != letter:
				if onset == "open" or in_vowel:
					onset = "hum" if letter in HUMMED else ("breath" if letter in BREATHED else "stop")
				in_vowel = false
		# A silent e at the end of a longer word is not said.
		if found.size() > 1 and word.trim_suffix(".").trim_suffix(",").trim_suffix("?").ends_with("e"):
			found.pop_back()
		if not found.is_empty():
			words.append({"said": found, "comma": word.ends_with(",")})
		if not words.is_empty() and (word.ends_with(".") or word.ends_with("?") or word.ends_with("!")):
			sentences.append({"words": words, "asks": word.ends_with("?")})
			words = []
	if not words.is_empty():
		sentences.append({"words": words, "asks": false})
	return sentences


# What is said when: rows of [seconds, clip, gain, share of the clip that is heard]. A caption too
# long for the limit is said with fewer syllables, then with fewer sentences, until it fits.
static func plan(speaker: String, text: String, limit_s := REST_LIMIT_S) -> Dictionary:
	var row: Dictionary = _rows()[speaker]
	var sentences := syllables(text)
	var room := maxi(2, floori(limit_s * float(row["pace"])))
	# A machine says two to four syllables, whatever its caption says.
	if int(row.get("most", 0)) > 0:
		room = mini(room, int(row["most"]))
	var laid := _plan(speaker, text, sentences, room)
	while float(laid["seconds"]) > limit_s and (room > sentences.size() or sentences.size() > 1):
		if room > sentences.size():
			room -= 1
		else:
			sentences.remove_at((sentences.size() - 1) >> 1)
		laid = _plan(speaker, text, sentences, room)
	return laid


static func _plan(speaker: String, text: String, sentences: Array, room: int) -> Dictionary:
	var row: Dictionary = _rows()[speaker]
	var rng := RandomNumberGenerator.new()
	rng.seed = (speaker + text).hash()
	var beat := 1.0 / float(row["pace"])
	var parts := []
	var at := 0.0
	if row.get("radio", false):
		parts.append([0.0, "key_down", 1.0, 1.0])
		at = KEY_S
	if row.get("front", false):
		parts.append([at, "front/%d" % rng.randi_range(0, 2), 1.0, 1.0])
		at += KEY_S
	var spoken_from := at
	var total := 0
	for sentence: Dictionary in sentences:
		for word: Dictionary in sentence["words"]:
			total += (word["said"] as Array).size()
	var note := 1
	var first := true
	for sentence: Dictionary in sentences:
		var words: Array = sentence["words"]
		var line := []
		for w in words.size():
			for s: Array in words[w]["said"]:
				line.append([s, w, words[w]["comma"] and s == words[w]["said"].back()])
		# A caption too long for the voice loses its middle, never its beginning or its end.
		var keep := line.size()
		if total > room:
			keep = maxi(1, floori(float(line.size()) * room / total))
		if keep < line.size():
			line = line.slice(0, keep - 1) + [line.back()]
		var talker := 0
		for i in line.size():
			var said: Array = line[i][0]
			var last := i == line.size() - 1
			var who := mini(int(row["voices"]) - 1, floori(float(i * int(row["voices"])) / line.size()))
			if who != talker:
				at = maxf(0.0, at - HANDOVER_S)
				talker = who
			if last:
				parts.append([at, "end/%d/%s/%s" % [who, "up" if sentence["asks"] else "down", said[1]], 1.0, 1.0])
				at += beat * 1.6
				continue
			note = rng.randi_range(0, int(row["notes"]) - 1) if row.get("jumps", false) else clampi(note + rng.randi_range(-1, 1), 0, int(row["notes"]) - 1)
			var swallowed: bool = first and row.get("swallow", false)
			parts.append([at, "say/%d/%d/%s/%s" % [who, note, said[0], said[1]], SWALLOWED if swallowed else rng.randf_range(0.8, 1.0), 0.6 if swallowed else 1.0])
			first = false
			at += beat * rng.randf_range(0.88, 1.12) * (0.7 if swallowed else 1.0)
			if line[i + 1][1] != line[i][1]:
				at += WORD_S
			if line[i][2]:
				at += COMMA_S
		at += STOP_S
	at -= STOP_S if not sentences.is_empty() else 0.0
	if int(row.get("beside", 0)) > 0 and at - spoken_from > 0.6:
		parts.append([rng.randf_range(spoken_from, at - 0.5), "beside/%d" % rng.randi_range(0, int(row["beside"]) - 1), 1.0, 1.0])
	if row.get("radio", false):
		parts.append([at, "key_up", 1.0, 1.0])
	return {"parts": parts, "seconds": at + TAIL_S}


static func seconds(speaker: String, text: String, limit_s := REST_LIMIT_S) -> float:
	return plan(speaker, text, limit_s)["seconds"]


# A line as samples, `shift` semitones off the speaker's own notes to sit in the music's key.
static func say(speaker: String, text: String, shift := 0, limit_s := REST_LIMIT_S) -> PackedFloat32Array:
	var row: Dictionary = _rows()[speaker]
	var laid := plan(speaker, text, limit_s)
	var out := PackedFloat32Array()
	out.resize(roundi(float(laid["seconds"]) * Harmony.RATE))
	for part: Array in laid["parts"]:
		_lay(out, _sheet(speaker), row["clips"][part[1]], roundi(float(part[0]) * Harmony.RATE), float(part[2]), float(part[3]), Harmony.ratio(shift))
	return out


# A sound without words: a laugh, a landing.
static func sound(speaker: String, kind: String, take: int, shift := 0) -> PackedFloat32Array:
	var clips: Dictionary = _rows()[speaker]["clips"]
	var takes := 0
	while clips.has("%s/%d" % [kind, takes]):
		takes += 1
	var out := PackedFloat32Array()
	if takes == 0:
		return out
	var span: Array = clips["%s/%d" % [kind, posmod(take, takes)]]
	out.resize(ceili(int(span[1]) / Harmony.ratio(shift)))
	_lay(out, _sheet(speaker), span, 0, 1.0, 1.0, Harmony.ratio(shift))
	return out


static func _lay(out: PackedFloat32Array, sheet: PackedVector2Array, span: Array, at: int, gain: float, share: float, ratio: float) -> void:
	var from := int(span[0])
	var length := int(int(span[1]) * share)
	var count := mini(int(length / ratio), out.size() - at)
	var fade := 220
	var rise := 24
	for i in count:
		var pos := i * ratio
		var k := int(pos)
		var a := sheet[from + k].x
		var level := gain * minf(1.0, minf(float(i) / rise, float(count - i) / fade))
		out[at + i] += (a + (sheet[from + k + 1].x - a) * (pos - k)) * level


static func _sheet(speaker: String) -> PackedVector2Array:
	var length := int(_rows()[speaker]["length"])
	_lock.lock()
	if not _sheets.has(speaker):
		_sheets[speaker] = _decode(DIR + speaker + ".ogg", length)
	var sheet: PackedVector2Array = _sheets[speaker]
	_lock.unlock()
	return sheet


static func _decode(path: String, frames: int) -> PackedVector2Array:
	var stream: AudioStreamOggVorbis = load(path) if ResourceLoader.exists(path) else AudioStreamOggVorbis.load_from_file(path)
	var playback := stream.instantiate_playback()
	playback.start()
	# The playback resamples to the mixer's rate; asked for this rate it hands the file through.
	var sheet := playback.mix_audio(AudioServer.get_mix_rate() / Harmony.RATE, frames + 64)
	return sheet
