extends RefCounted

# Counts beats for the marching crowd: the music's, or one of its own while none plays. It never shortens a beat it has
# begun: when a song starts, stops or changes, the next beat falls on the new song's grid, but not sooner than it was due.

const MusicBeat := preload("res://src/core/music_beat.gd")

const OWN_S := 0.47
# A faster song is marched at half time, so that a step can still be read.
const SHORTEST_S := 0.36
# A song may drift this much against the steps without a beat being put off.
const DRIFT_S := 0.03

## Beats since the start.
var count := 0
## Seconds until the next one, and how long this one lasts in all.
var left := OWN_S
var long := OWN_S


## True in the step in which a beat falls.
func step(delta: float) -> bool:
	left -= delta
	var beat := MusicBeat.now()
	if beat != Vector2.ZERO and left > 0.0:
		var ahead := _heard_ahead(beat)
		while ahead < left - DRIFT_S:
			ahead += beat.y
		if ahead - left < beat.y:
			long += ahead - left
			left = ahead
	if left > 0.0:
		return false
	count += 1
	var period := beat.y if beat != Vector2.ZERO else OWN_S
	while period < SHORTEST_S:
		period *= 2.0
	long = period + left
	left = long
	return true


## How much of the running beat is over, 0 to 1.
func share() -> float:
	return clampf(1.0 - left / maxf(long, 0.01), 0.0, 1.0)


## As near to a beat as the game asks of a throw.
func near_beat() -> bool:
	return minf(left, long - left) <= MusicBeat.window()


static func _heard_ahead(beat: Vector2) -> float:
	return beat.y - beat.x
