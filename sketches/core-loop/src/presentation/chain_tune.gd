extends RefCounted

# A long chain of the ball's hits is answered by the band: it plays the pilot's own tune on a saxophone, on the beat, once the
# hits are over.

const Harmony := preload("res://src/presentation/harmony.gd")

const SOLO := "sax_lounge"
# Where a saxophone speaks: the lowest note of a tune comes to lie at or above this.
const FLOOR := 60


# The tune as [sixteenths from its start, note], before the music's key is laid on it.
static func tune(motif: String) -> Array:
	var cells: Array = Harmony.motif_or_first(motif)["cells"]
	var low := 127
	for cell: Array in cells:
		low = mini(low, int(cell[1]))
	var lift := ceili(maxf(0.0, FLOOR - low) / 12.0) * 12
	var out := []
	for cell: Array in cells:
		out.append([int(cell[0]) - int(cells[0][0]), int(cell[1]) + lift])
	return out


# Each of its notes once, so that all are made before one is due.
static func notes(motif: String) -> Array[int]:
	var out: Array[int] = []
	for cell: Array in tune(motif):
		if int(cell[1]) not in out:
			out.append(int(cell[1]))
	return out
