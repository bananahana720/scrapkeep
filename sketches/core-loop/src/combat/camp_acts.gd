extends RefCounted

# What a pack does while nobody is watching. Data only: camp_work.gd plays it.
#
# An act is a loop of `loop` seconds in a small stage of its own, x to the right
# and z towards the back. `cast` is one track per machine, `solo` replaces it
# when only one turned up. A track is a list of keys
#   [seconds, x, z, up, yaw, pitch, roll]   metres and degrees, yaw 0 looks to -z
# or an oval that is driven round and round:
#   {"oval": half length, "wide": radius, "lap": s, "duel": how far the lead swings}
# `props` are things on the stage with the same keys. `kick` ones can be knocked
# away by the ball. `beat` is the second of the loop where the joke lands.
const ACTS := {
	# Two of them race round two barrels. The lead changes every lap. One alone
	# races as well: round the barrels, a jump over the line, and then a look
	# back for the one it has beaten. Nobody there. Once more.
	"race": {"loop": 9.6, "beat": 4.8,
		"cast": [{"oval": 4.6, "wide": 2.1, "lap": 3.2, "duel": 0.09}, {"oval": 4.6, "wide": 3.9, "lap": 3.2, "duel": -0.09}],
		"solo": [
			[[0.0, -4.6, 2.3, 0, -90, 0, 0], [0.4, -4.9, 2.3, 0, -90, 8, 0], [0.8, -4.9, 2.3, 0, -90, 8, 0], [1.7, 4.4, 2.3, 0, -90, -6, 0], [2.0, 6.5, 1.0, 0, -35, 0, 14], [2.3, 6.5, -1.0, 0, 35, 0, 14],
			[2.6, 4.4, -2.3, 0, 90, -4, 0], [3.5, -4.4, -2.3, 0, 90, -6, 0], [3.8, -6.5, -1.0, 0, 145, 0, 14], [4.1, -6.5, 1.0, 0, 215, 0, 14], [4.4, -4.4, 2.3, 0, 270, -4, 0],
			[4.8, 0.0, 2.3, 0.9, 270, -14, 0], [5.2, 3.6, 2.3, 0, 270, 10, 0], [5.6, 3.8, 2.3, 0, 270, 0, 0], [6.1, 3.8, 2.3, 0, 95, 0, 0], [7.0, 3.8, 2.3, 0, 95, 0, -13], [7.7, 3.8, 2.3, 0, 95, 0, 13],
			[8.1, 3.8, 2.3, 0, 95, 0, 0], [8.6, 0.0, 3.2, 0, 90, 0, 0], [9.2, -4.6, 2.3, 0, 270, 0, 0], [9.6, -4.6, 2.3, 0, 270, 0, 0]]],
		"props": [
			{"mesh": "barrel", "kick": true, "keys": [[0.0, -4.6, 0.0, 0.0, 0, 0, 0]]},
			{"mesh": "barrel", "kick": true, "keys": [[0.0, 4.6, 0.0, 0.0, 40, 0, 0]]}]},
	# The prop is straight; a plumb line hangs beside it to prove it. They push
	# it out of true and back again, agree, and then one of them has a doubt.
	"argue": {"loop": 11.0, "beat": 8.0,
		"cast": [
			[[0.0, -2.9, 0.2, 0, -90, 0, 0], [0.7, -2.9, 0.2, 0, -90, 0, -17], [1.7, -2.9, 0.2, 0, -90, 0, -17], [2.1, -1.9, 0.1, 0, -90, 9, 0],
			[2.5, -2.8, 0.2, 0, -90, 0, 0], [4.7, -2.9, 0.2, 0, -90, 0, 0], [4.95, -2.9, 0.2, 0.5, -90, -6, 0], [5.2, -2.9, 0.2, 0, -90, 0, 0],
			[5.45, -2.9, 0.2, 0.5, -90, -6, 0], [5.7, -2.9, 0.2, 0, -90, 0, 0], [6.1, -1.9, 0.1, 0, -90, 9, 0], [6.6, -3.5, 0.4, 0, -90, -5, 0],
			[7.4, -3.5, 0.4, 0, -90, -5, 0], [7.7, -3.5, 0.4, 0, -90, 13, 0], [8.0, -3.5, 0.4, 0, -90, -3, 0], [8.3, -3.5, 0.4, 0, -90, 13, 0],
			[8.7, -3.5, 0.4, 0, -90, 0, 0], [9.6, -3.5, 0.4, 0, -90, 0, 0], [10.1, -2.9, 0.2, 0, -90, 0, -17], [11.0, -2.9, 0.2, 0, -90, 0, 0]],
			[[0.0, 2.9, 0.2, 0, 90, 0, 0], [2.3, 2.9, 0.2, 0, 90, 0, 0], [2.55, 2.9, 0.2, 0.5, 90, -6, 0], [2.8, 2.9, 0.2, 0, 90, 0, 0],
			[3.05, 2.9, 0.2, 0.5, 90, -6, 0], [3.3, 2.9, 0.2, 0, 90, 0, 0], [3.7, 1.9, 0.1, 0, 90, 9, 0], [4.2, 2.8, 0.2, 0, 90, 0, 0],
			[5.6, 2.8, 0.2, 0, 90, 0, 16], [6.4, 3.5, 0.4, 0, 90, -5, 0], [7.4, 3.5, 0.4, 0, 90, -5, 0], [7.7, 3.5, 0.4, 0, 90, 13, 0],
			[8.0, 3.5, 0.4, 0, 90, -3, 0], [8.3, 3.5, 0.4, 0, 90, 13, 0], [8.7, 3.5, 0.4, 0, 90, 0, 0], [9.4, 3.5, 0.4, 0, 180, 0, 0],
			[10.3, 3.5, 0.4, 0, 180, 0, 0], [10.8, 2.9, 0.2, 0, 90, 0, 0], [11.0, 2.9, 0.2, 0, 90, 0, 0]]],
		"solo": [
			[[0.0, -2.9, 0.2, 0, -90, 0, 0], [0.7, -2.9, 0.2, 0, -90, 0, -17], [1.7, -2.9, 0.2, 0, -90, 0, -17], [2.1, -1.9, 0.1, 0, -90, 9, 0],
			[2.6, -2.8, 0.2, 0, -90, 0, 0], [3.1, 0.0, 2.9, 0, 0, 0, 0], [3.35, 2.6, 0.2, 0, 90, 0, 0], [3.7, 1.9, 0.1, 0, 90, 9, 0],
			[4.2, 2.9, 0.2, 0, 90, 0, 0], [5.0, 2.9, 0.2, 0, 90, 0, 17], [5.4, 0.0, 3.2, 0, 0, 0, 0], [5.8, -2.6, 0.2, 0, -90, 0, 0], [6.1, -1.9, 0.1, 0, -90, 9, 0],
			[6.6, -3.5, 0.4, 0, -90, -5, 0], [7.4, -3.5, 0.4, 0, -90, -5, 0], [7.7, -3.5, 0.4, 0, -90, 13, 0], [8.0, -3.5, 0.4, 0, -90, -3, 0],
			[8.3, -3.5, 0.4, 0, -90, 13, 0], [8.7, -3.5, 0.4, 0, -90, 0, 0], [9.6, -3.5, 0.4, 0, -90, 0, 0], [10.1, -2.9, 0.2, 0, -90, 0, -17], [11.0, -2.9, 0.2, 0, -90, 0, 0]]],
		"props": [
			{"mesh": "prop", "kick": true, "keys": [[0.0, 0, 0, 0, 0, 0, 0], [2.0, 0, 0, 0, 0, 0, 0], [2.15, 0, 0, 0, 0, 0, -7], [3.6, 0, 0, 0, 0, 0, -7], [3.75, 0, 0, 0, 0, 0, 7],
				[6.0, 0, 0, 0, 0, 0, 7], [6.15, 0, 0, 0, 0, 0, 0], [11.0, 0, 0, 0, 0, 0, 0]]},
			{"mesh": "plumb", "keys": [[0.0, 0, -0.9, 0, 0, 0, 0]]}]},
	# Lanterns on a line, small to big, and two in the middle the wrong way
	# round. It swaps them, stands back, and swaps them back.
	"sort": {"loop": 10.0, "beat": 9.0,
		"cast": [
			[[0.0, 0.0, 3.4, 0, 0, 0, 0], [1.0, 0.0, 3.4, 0, 0, 0, 14], [1.6, 0.0, 1.8, 0, 0, -10, 0], [3.0, 0.0, 1.8, 0, 0, -10, 0], [3.7, 0.0, 3.6, 0, 0, 0, 0],
			[4.6, 0.0, 3.6, 0, 0, 0, -14], [5.6, 0.0, 3.6, 0, 0, 0, 14], [6.3, 0.0, 1.8, 0, 0, -10, 0], [7.7, 0.0, 1.8, 0, 0, -10, 0], [8.4, 0.0, 3.4, 0, 0, 0, 0],
			[8.7, 0.0, 3.4, 0, 0, 12, 0], [9.0, 0.0, 3.4, 0, 0, 0, 0], [9.3, 0.0, 3.4, 0, 0, 12, 0], [10.0, 0.0, 3.4, 0, 0, 0, 0]],
			[[0.0, 3.6, 3.0, 0, 35, 0, 0], [3.9, 3.6, 3.0, 0, 35, 0, 0], [4.3, 3.6, 3.0, 0.4, 35, 0, 0], [4.7, 3.6, 3.0, 0, 35, 0, 0], [8.5, 3.6, 3.0, 0, 35, 0, 0], [8.9, 3.6, 3.0, 0, 35, 0, -16], [10.0, 3.6, 3.0, 0, 35, 0, 0]],
			[[0.0, -3.6, 3.0, 0, -35, 0, 0], [4.1, -3.6, 3.0, 0, -35, 0, 0], [4.5, -3.6, 3.0, 0.4, -35, 0, 0], [4.9, -3.6, 3.0, 0, -35, 0, 0], [8.6, -3.6, 3.0, 0, -35, 0, 0], [9.0, -3.6, 3.0, 0, -35, 0, 16], [10.0, -3.6, 3.0, 0, -35, 0, 0]]],
		"props": [
			{"mesh": "line", "keys": [[0.0, 0, 0, 0, 0, 0, 0]]},
			{"mesh": "lantern", "size": 0.62, "keys": [[0.0, -3.0, 0, 2.9, 0, 0, 0]]},
			{"mesh": "lantern", "size": 0.86, "keys": [[0.0, -1.8, 0, 2.9, 0, 0, 0]]},
			{"mesh": "lantern", "size": 1.36, "keys": [[0.0, -0.6, 0, 2.9, 0, 0, 0], [1.7, -0.6, 0, 2.9, 0, 0, 0], [2.3, 0.0, 0.7, 3.4, 0, 0, 0], [2.9, 0.75, 0, 2.9, 0, 0, 0],
				[6.4, 0.75, 0, 2.9, 0, 0, 0], [7.0, 0.0, 0.7, 3.4, 0, 0, 0], [7.6, -0.6, 0, 2.9, 0, 0, 0], [10.0, -0.6, 0, 2.9, 0, 0, 0]]},
			{"mesh": "lantern", "size": 1.1, "keys": [[0.0, 0.75, 0, 2.9, 0, 0, 0], [1.7, 0.75, 0, 2.9, 0, 0, 0], [2.3, 0.0, -0.7, 2.5, 0, 0, 0], [2.9, -0.6, 0, 2.9, 0, 0, 0],
				[6.4, -0.6, 0, 2.9, 0, 0, 0], [7.0, 0.0, -0.7, 2.5, 0, 0, 0], [7.6, 0.75, 0, 2.9, 0, 0, 0], [10.0, 0.75, 0, 2.9, 0, 0, 0]]},
			{"mesh": "lantern", "size": 1.65, "keys": [[0.0, 2.3, 0, 2.9, 0, 0, 0]]}]},
	# Round and round up the warm air with the scraps, and a dive back down.
	"soar": {"loop": 8.0, "beat": 6.2, "smooth": true,
		"cast": [
			[[0.0, 3.4, 0, 2.5, 0, 0, 20], [0.8, 0, -3.4, 3.8, 90, 0, 24], [1.6, -3.4, 0, 5.1, 180, 0, 24], [2.4, 0, 3.4, 6.4, 270, 0, 24], [3.2, 3.4, 0, 7.6, 360, 0, 24],
			[4.0, 0, -3.4, 8.8, 450, 0, 20], [4.9, -1.5, 0, 9.4, 540, 10, 0], [5.6, 0, 3.0, 8.4, 540, -40, 0], [6.2, 1.0, 5.2, 4.0, 540, -48, 180], [6.8, 2.2, 4.6, 1.9, 470, 0, 360], [8.0, 3.4, 0, 2.5, 360, 0, 380]],
			[[0.0, -3.4, 0, 6.4, 180, 0, 24], [0.8, 0, 3.4, 7.6, 270, 0, 24], [1.6, 3.4, 0, 8.8, 360, 0, 20], [2.5, 1.5, 0, 9.4, 450, 10, 0], [3.2, 0, -3.0, 8.4, 360, -40, 0],
			[3.8, -1.0, -5.2, 4.0, 360, -48, 180], [4.4, -2.2, -4.6, 1.9, 290, 0, 360], [5.6, -3.4, 0, 2.6, 180, 0, 380], [6.4, 0, 3.4, 3.8, 270, 0, 384], [7.2, 3.4, 0, 5.1, 360, 0, 384], [8.0, -3.4, 0, 6.4, 540, 0, 384]]],
		"props": [
			{"mesh": "scrap", "keys": [[0.0, 1.2, 0, 0.4, 0, 10, 0], [2.6, -1.2, 0.4, 3.6, 300, 30, 30], [5.2, 1.0, -0.4, 6.8, 600, 0, 60], [7.9, -0.8, 0.2, 9.8, 900, 40, 20], [8.0, 1.2, 0, 0.0, 1080, 10, 0]]},
			{"mesh": "scrap", "size": 0.7, "keys": [[0.0, 0.8, 0.6, 5.0, 0, 20, 0], [3.0, -0.9, -0.7, 8.8, 360, 50, 40], [4.4, 0.3, 0.8, 10.4, 540, 10, 10], [4.5, -0.6, 0.6, 0.2, 540, 10, 10], [8.0, 0.8, 0.6, 5.0, 1080, 20, 0]]}]},
	# Two of them beside their barrels at the top of a slope, hopping from foot to
	# foot, and one false start each. Whoever comes past starts the race.
	"line_up": {"loop": 6.0, "beat": 3.4,
		"cast": [
			[[0.0, -5.2, 0.6, 0, 0, 0, 0], [0.5, -5.2, 0.6, 0.35, 0, 0, 6], [1.0, -5.2, 0.6, 0, 0, 0, 0], [1.5, -5.2, 0.6, 0.35, 0, 0, -6], [2.0, -5.2, 0.6, 0, 0, 0, 0],
			[2.6, -5.2, 0.9, 0, 0, 10, 0], [3.0, -5.2, -1.9, 0, 0, -12, 0], [3.4, -5.2, -1.9, 0, -90, 0, 0], [4.4, -5.2, -1.9, 0, -90, 0, 0], [5.2, -5.2, 0.6, 0, -40, 0, 0], [6.0, -5.2, 0.6, 0, 0, 0, 0]],
			[[0.0, 5.2, 0.6, 0.35, 0, 0, 6], [0.5, 5.2, 0.6, 0, 0, 0, 0], [1.0, 5.2, 0.6, 0.35, 0, 0, -6], [1.5, 5.2, 0.6, 0, 0, 0, 0], [3.1, 5.2, 0.6, 0, 0, 0, 0],
			[3.4, 5.2, 0.6, 0, 90, 0, 0], [3.7, 5.2, 0.6, 0.7, 90, 0, 0], [4.0, 5.2, 0.6, 0, 90, 0, 0], [4.3, 5.2, 0.6, 0.7, 90, 0, 0], [4.6, 5.2, 0.6, 0, 90, 0, 0], [5.4, 5.2, 0.6, 0, 0, 0, 0], [6.0, 5.2, 0.6, 0.35, 0, 0, 6]]],
		"props": [
			{"mesh": "keg", "size": 1.9, "kick": true, "spins": true, "keys": [[0.0, -2.4, 0, 1.18, 0, 0, 0]]},
			{"mesh": "keg", "size": 1.9, "kick": true, "spins": true, "keys": [[0.0, 2.4, 0, 1.18, 0, 0, 0]]},
			{"mesh": "chequers", "keys": [[0.0, 0, -2.6, 0.0, 0, 0, 0]], "stays": true}]},
	# On top of the barrels and down the slope, first one ahead and then the other.
	"derby": {"loop": 3.0, "beat": 1.5,
		"cast": [
			[[0.0, -2.4, 0, 2.36, 0, -8, 8], [0.75, -2.4, -3.6, 2.36, 0, -14, -10], [1.5, -2.4, 0, 2.36, 0, 6, 10], [2.25, -2.4, 3.6, 2.36, 0, 12, -10], [3.0, -2.4, 0, 2.36, 0, -8, 8]],
			[[0.0, 2.4, 0, 2.36, 0, 6, -10], [0.75, 2.4, 3.6, 2.36, 0, 12, 10], [1.5, 2.4, 0, 2.36, 0, -8, -8], [2.25, 2.4, -3.6, 2.36, 0, -14, 10], [3.0, 2.4, 0, 2.36, 0, 6, -10]]],
		"props": [
			{"mesh": "keg", "keys": [[0.0, -2.4, 0, 1.18, 0, 0, 0], [0.75, -2.4, -3.6, 1.18, 0, 0, 0], [1.5, -2.4, 0, 1.18, 0, 0, 0], [2.25, -2.4, 3.6, 1.18, 0, 0, 0], [3.0, -2.4, 0, 1.18, 0, 0, 0]]},
			{"mesh": "keg", "keys": [[0.0, 2.4, 0, 1.18, 0, 0, 0], [0.75, 2.4, 3.6, 1.18, 0, 0, 0], [1.5, 2.4, 0, 1.18, 0, 0, 0], [2.25, 2.4, -3.6, 1.18, 0, 0, 0], [3.0, 2.4, 0, 1.18, 0, 0, 0]]}]},
}
# Two of a crew race each other down a slope, once, when the ball comes by.
# Free ground all the way from `from` to `to`, five metres to either side.
const RACES := {
	"park_dam": {"from": Vector2(107.0, 285.0), "to": Vector2(107.0, 400.0), "kinds": ["chaser", "chaser"], "waits": "line_up", "act": "derby", "sound": "field_pump_relay_active", "starts_m": 48.0, "sets_up_m": 190.0},
}
# Everybody the act has no part for stands by and bobs.
const BYSTANDER := [[0.0, 0, 0, 0, 0, 0, 0], [0.5, 0, 0, 0.12, 0, 0, 5], [1.0, 0, 0, 0, 0, 0, 0], [1.5, 0, 0, 0.12, 0, 0, -5], [2.0, 0, 0, 0, 0, 0, 0]]


static func cast_of(act: Dictionary, players: int) -> Array:
	return act.solo if players == 1 and act.has("solo") else act.cast


# Position, then yaw, pitch and roll in radians.
static func pose(track, seconds: float, loop: float, smooth := false) -> Array:
	if track is Dictionary:
		return _oval(track, seconds, loop)
	var last: Array = track[track.size() - 1]
	var t := fposmod(seconds, loop if loop > 0.0 else maxf(0.01, last[0]))
	var next := 0
	while next < track.size() and track[next][0] <= t:
		next += 1
	if next == 0 or next == track.size():
		return _split(track[maxi(0, next - 1)])
	var a: Array = track[next - 1]
	var b: Array = track[next]
	var share := inverse_lerp(float(a[0]), float(b[0]), t)
	var mixed := [t]
	var before: Array = track[maxi(0, next - 2)]
	var after: Array = track[mini(track.size() - 1, next + 1)]
	for i in range(1, 7):
		mixed.append(cubic_interpolate(float(a[i]), float(b[i]), float(before[i]), float(after[i]), share) if smooth
			else lerpf(float(a[i]), float(b[i]), smoothstep(0.0, 1.0, share)))
	return _split(mixed)


static func _split(key: Array) -> Array:
	return [Vector3(key[1], key[3], key[2]), Vector3(deg_to_rad(key[5]), deg_to_rad(key[4]), deg_to_rad(key[6]))]


# Two straights and two half circles at one speed. The body leans into the bend.
static func _oval(track: Dictionary, seconds: float, loop: float) -> Array:
	var half: float = track.oval
	var wide: float = track.wide
	var turns := loop / float(track.lap)
	var lap := fposmod(seconds / loop * turns + float(track.duel) * sin(TAU * seconds / loop), 1.0)
	var bend := PI * wide
	var way := lap * (4.0 * half + 2.0 * bend)
	if way < 2.0 * half:
		return [Vector3(-half + way, 0.0, wide), Vector3(0.0, -PI * 0.5, 0.0)]
	way -= 2.0 * half
	if way < bend:
		var a := way / wide
		return [Vector3(half + sin(a) * wide, 0.0, cos(a) * wide), Vector3(0.0, -PI * 0.5 + a, 0.24 * sin(a))]
	way -= bend
	if way < 2.0 * half:
		return [Vector3(half - way, 0.0, -wide), Vector3(0.0, PI * 0.5, 0.0)]
	var b := (way - 2.0 * half) / wide
	return [Vector3(-half - sin(b) * wide, 0.0, -cos(b) * wide), Vector3(0.0, PI * 0.5 + b, 0.24 * sin(b))]
