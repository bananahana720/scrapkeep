extends RefCounted

# Who speaks up when several attacks warn at once. The attack that reaches the ball first is heard in full
# (MixRows.WARNINGS.full voices), and with it the next one when that lands near and soon after; the others wait further back, still heard, and come forward when one before
# them has struck or fallen quiet. A Warden's or a boss's attack that lands near leads beside the first from its start, and never waits as low as the others. Warnings of one kind that start together on one side of the ball are one voice for all
# their attacks. From another side the later one speaks too, further back, so no side is hit unannounced.
# Holds no player: audio.gd starts, moves and levels what is said here.
const MixRows := preload("res://src/presentation/mix_rows.gd")

# An attack with `lands` counts down to that time (MixRows.COUNTDOWNS); `silent` is a countdown that waits for its turn.
# One voice: {sound, started, from, attacks, under, beside, back, db, handle}. `under` is a held sound beneath the named warning of its
# own attack: always further back, and it takes nobody's place. `beside` is the voice it started together with, from another side: it stays behind that one.
# `beneath` says that it belongs to another voice in one of these two ways. `near` is set once one of its attacks lands close to the ball's way, `chief` while one of them is a Warden's or a boss's. One attack: {node, id, at, reach, heard, until, left, named, chief}.
# `speaks_at`, `says_until` and `hushed_until` are the breath a second danger is given (MixRows.BREATH). `then` is what starts with it.
var _voices: Array[Dictionary] = []
# When each sound was last heard as a warning.
var _heard := {}

# An attack whose mark goes with more than this left of its warning was called off. With less, it may have struck unseen.
const CALLED_OFF_S := 0.15


# `source` is the mark on the floor, or null for an attack that only has a time.
static func attack(source: Node, at: Vector3, now: float, seconds: float) -> Dictionary:
	return {"node": weakref(source) if source != null else null, "id": source.get_instance_id() if source != null else 0,
		"at": at, "reach": source.threat_reach() if source != null and source.has_method("threat_reach") else 0.0,
		"heard": now, "until": now + seconds, "left": seconds}


# The voice a warning of this kind joins, or an empty one when it has to speak for itself.
func voice_for(sound: String, from: Vector3, ball: Vector3, now: float, under := false, lands := 0.0) -> Dictionary:
	for voice in _together(sound, now, under):
		if absf(float(voice["lands"]) - lands) < float(MixRows.WARNINGS["together_s"]) and _same_side(voice["from"] - ball, from - ball):
			return voice
	return {}


func _together(sound: String, now: float, under: bool) -> Array:
	return _voices.filter(func(voice: Dictionary) -> bool: return voice["sound"] == sound and voice["under"] == under \
		and now - float(voice["started"]) < float(MixRows.WARNINGS["together_s"]))


static func _same_side(a: Vector3, b: Vector3) -> bool:
	var one := Vector2(a.x, a.z)
	var other := Vector2(b.x, b.z)
	# On top of the ball there is no side.
	if one.length() < 1.0 or other.length() < 1.0:
		return true
	return absf(one.angle_to(other)) <= deg_to_rad(float(MixRows.WARNINGS["same_side_deg"]))


# True when a named warning has just spoken for this attack: for its mark, or for its place when the name knew no mark.
# Two attacks on one place are still two.
func spoken_for(source: Node, at: Vector3, now: float) -> bool:
	for voice in _voices:
		for one in voice["attacks"]:
			if not one.get("named", false) or now - float(one["heard"]) >= float(MixRows.WARNINGS["together_s"]):
				continue
			if one["id"] == source.get_instance_id() or (one["id"] == 0 and at.distance_to(one["at"]) < float(MixRows.WARNINGS["same_place_m"])):
				return true
	return false


func open(sound: String, from: Vector3, one: Dictionary, now: float, under := false) -> Dictionary:
	var lands := float(one.get("lands", 0.0))
	var beside := _together(sound, now, under) if lands == 0.0 else []
	var voice := {"sound": sound, "started": now, "from": from, "beside": beside[0] if not beside.is_empty() else {}, "attacks": [one], "under": under, "back": under, "beneath": under, "db": 0.0, "handle": {},
		"near": false, "chief": one.get("chief", false), "arrives": 0.0, "place": 0.0, "lands": lands, "silent": false, "skipped": 0.0,
		"speaks_at": now, "says_until": now, "hushed_until": now, "then": []}
	_voices.append(voice)
	return voice


# This attack has struck or was broken off. Returns the voice that has no attack left to speak for, or an empty one.
func leave(one: Dictionary) -> Dictionary:
	for voice in _voices:
		var attacks: Array = voice["attacks"]
		for i in attacks.size():
			if is_same(attacks[i], one):
				attacks.remove_at(i)
				return voice if attacks.is_empty() else {}
	return {}


# The attacks whose marks have gone before their blow since the last time this was asked. Each has to leave().
func called_off(now: float) -> Array[Dictionary]:
	var off: Array[Dictionary] = []
	for voice in _voices:
		for one in voice["attacks"]:
			if one["node"] == null:
				continue
			var node: Node = one["node"].get_ref()
			if node != null and node.is_inside_tree():
				one["left"] = 0.0 if not _still_coming(one, now) else _left(one, now)
			elif float(one["left"]) > CALLED_OFF_S:
				off.append(one)
	return off


func close(voice: Dictionary) -> void:
	_voices.erase(voice)


func clear() -> void:
	_voices.clear()
	_heard.clear()


func voices() -> Array[Dictionary]:
	return _voices


# Forgets what has struck, then says who stands in front. `sounding` tells whether a voice is still heard. Returns the
# countdowns whose attack was broken off.
func order(now: float, ball: Vector3, velocity: Vector3, sounding: Callable) -> Array[Dictionary]:
	var broken: Array[Dictionary] = []
	for voice in _voices:
		if float(voice["started"]) < now and float(voice["speaks_at"]) <= now and not voice["silent"] and sounding.call(voice):
			_heard[voice["sound"]] = now
	for i in range(_voices.size() - 1, -1, -1):
		var voice: Dictionary = _voices[i]
		voice["attacks"] = voice["attacks"].filter(func(one: Dictionary) -> bool: return _still_coming(one, now))
		var fresh: bool = now - float(voice["started"]) < float(MixRows.WARNINGS["together_s"])
		if voice["attacks"].is_empty() and now < float(voice["lands"]):
			broken.append(voice)
			_voices.remove_at(i)
			continue
		if not sounding.call(voice) or (voice["attacks"].is_empty() and not fresh):
			_voices.remove_at(i)
			continue
		if not voice["attacks"].is_empty():
			voice["chief"] = voice["attacks"].any(func(one: Dictionary) -> bool: return one.get("chief", false))
			# Once near it stays near, so its level does not go up and down at the edge.
			voice["near"] = voice["near"] or voice["attacks"].any(func(one: Dictionary) -> bool: return gap(one, ball, velocity) <= float(MixRows.WARNINGS["near_m"]))
			voice["arrives"] = voice["attacks"].map(func(one: Dictionary) -> float: return arrival(one, now, ball, velocity)).min()
			# The one in front keeps its place against a newcomer that is hardly sooner, so two never trade places.
			voice["place"] = float(voice["arrives"]) - (0.0 if voice["back"] else float(MixRows.WARNINGS["keeps_place_s"]))
	var by_place: Array[Dictionary] = []
	for voice in _voices:
		var waits: bool = voice["under"] or (not _may_lead(voice) and _voices.any(func(other: Dictionary) -> bool: return is_same(other, voice["beside"])))
		voice["beneath"] = waits
		if waits:
			voice["back"] = true
		else:
			by_place.append(voice)
	by_place.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["place"]) < float(b["place"]) if a["place"] != b["place"] else float(a["started"]) < float(b["started"]))
	for i in by_place.size():
		by_place[i]["back"] = i >= int(MixRows.WARNINGS["full"]) and not (i == int(MixRows.WARNINGS["full"]) and _soon_after(by_place[i], by_place[0]))
	var leaders := by_place.filter(_may_lead)
	for i in leaders.size():
		if i == 0 or (i == 1 and _soon_after(leaders[1], leaders[0])):
			leaders[i]["back"] = false
	var counting := {}
	for voice in by_place:
		if float(voice["lands"]) == 0.0:
			continue
		var row: Dictionary = MixRows.COUNTDOWNS[voice["sound"]]
		var ahead := int(counting.get(voice["sound"], 0))
		counting[voice["sound"]] = ahead + 1
		voice["back"] = voice["back"] or (ahead >= int(row["front"]) and not _may_lead(voice))
		voice["silent"] = ahead >= int(row["front"]) + int(row["behind"]) and not voice["chief"]
	return broken


# Gives a voice that has just been opened its breath, when it needs one. To be asked once, after order().
func breathe(voice: Dictionary, now: float) -> void:
	if voice["under"]:
		for other in _voices:
			if float(other["speaks_at"]) > now:
				voice["speaks_at"] = maxf(float(voice["speaks_at"]), float(other["speaks_at"]))
		return
	var row := MixRows.BREATH
	var ahead := func(sound: String) -> bool: return row["leads_to"].get(sound, "") != voice["sound"]
	var before := _voices.filter(func(other: Dictionary) -> bool: return float(other["started"]) < now and not other["silent"])
	if voice["beneath"] or voice["chief"] or before.any(func(other: Dictionary) -> bool: return other["chief"]):
		return
	if not _heard.keys().any(func(sound: String) -> bool: return ahead.call(sound) and now - float(_heard[sound]) <= float(row["just_s"])):
		return
	# Itself among them, so one that lands far off gets none.
	if _voices.any(func(other: Dictionary) -> bool: return not other["beneath"] and not _soon_after(voice, other)):
		return
	var gap := minf(float(row["gap_s"]), _first_blow(voice, now) * float(row["share"]))
	var near := before.filter(func(other: Dictionary) -> bool: return other["near"] and not other["under"])
	var last: float = before.map(func(other: Dictionary) -> float: return other["speaks_at"]).max() if not before.is_empty() else -100.0
	if last > now:
		voice["speaks_at"] = last if last - now <= gap else now
		return
	if now - last < float(row["apart_s"]) or near.size() > int(row["most"]):
		return
	var said := now + gap + float(row["say_s"])
	var hushed := before.filter(func(other: Dictionary) -> bool: return not other["near"] or now + _first_blow(other, now) > said)
	if hushed.is_empty() and not before.is_empty():
		return
	voice["speaks_at"] = now + gap
	voice["says_until"] = said
	for other in hushed:
		other["hushed_until"] = said


# Whether others have the word now, or this is a wind-up in its last moments.
static func hushed(voice: Dictionary, now: float) -> bool:
	return now < float(voice["hushed_until"]) or (MixRows.BREATH["leads_to"].has(voice["sound"]) and not voice["attacks"].is_empty()
		and voice["attacks"].all(func(one: Dictionary) -> bool: return float(one["until"]) - now < float(MixRows.BREATH["gap_s"])))


static func _first_blow(voice: Dictionary, now: float) -> float:
	return voice["attacks"].map(func(one: Dictionary) -> float: return _left(one, now)).min() if not voice["attacks"].is_empty() else 0.0


# A Warden's or a boss's blow near the ball: the one the fight is about, however many small ones land before it.
static func _may_lead(voice: Dictionary) -> bool:
	return voice["chief"] and voice["near"] and bool(MixRows.WARNINGS["chief_leads"])


# The danger right behind the first: near the ball too, and so soon that its warning has no time to wait.
static func _soon_after(voice: Dictionary, first: Dictionary) -> bool:
	return voice["near"] and float(voice["place"]) - float(first["place"]) <= float(MixRows.WARNINGS["soon_s"])


# Seconds until this attack can touch the ball: what is left of its warning, and longer when the ball's way does not
# lead through it.
static func arrival(one: Dictionary, now: float, ball: Vector3, velocity: Vector3) -> float:
	return _left(one, now) + gap(one, ball, velocity) / float(MixRows.WARNINGS["closing_mps"])


# Metres from the ball's way to where this attack can hit.
static func gap(one: Dictionary, ball: Vector3, velocity: Vector3) -> float:
	var way := Geometry3D.get_closest_point_to_segment(one["at"], ball, ball + velocity * float(MixRows.WARNINGS["ahead_s"]))
	return maxf(0.0, way.distance_to(one["at"]) - float(one["reach"]))


static func _left(one: Dictionary, now: float) -> float:
	if one.has("lands"):
		return maxf(0.0, float(one["lands"]) - now)
	var node: Node = one["node"].get_ref() if one["node"] != null else null
	return node.seconds_until_hit(now - float(one["heard"])) if node != null and node.has_method("seconds_until_hit") \
		else maxf(0.0, float(one["until"]) - now)


static func _still_coming(one: Dictionary, now: float) -> bool:
	if one["node"] == null:
		return now < float(one["until"])
	var node: Node = one["node"].get_ref()
	if one.has("lands"):
		return now < float(one["lands"]) and node != null and node.is_inside_tree() and not node.is_queued_for_deletion()
	return node != null and node.is_inside_tree() and (not node.has_method("warn_fraction") or node.warn_fraction() < 1.0)
