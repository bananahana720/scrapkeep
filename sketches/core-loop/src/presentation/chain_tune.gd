extends RefCounted

# A hook chain plays the pilot's own tune. Every link after the first is its next note, on a saxophone, at once; the slam
# that cashes the chain in lets the band play the rest of it, on the beat. A chain that is longer than the tune goes
# round again an octave up.

const Harmony := preload("res://src/presentation/harmony.gd")

const SOLO := "sax_lounge"
# Where a saxophone speaks: the lowest note of a tune comes to lie at or above this.
const FLOOR := 60
const CEILING := 89
# The links a full tune is counted from: the first bite is an ordinary one and says nothing.
const FIRST := 2


static func _cells(motif: String) -> Array:
	return Harmony.motif_or_first(motif)["cells"]


static func _lift(cells: Array) -> int:
	var low := 127
	for cell: Array in cells:
		low = mini(low, int(cell[1]))
	return ceili(maxf(0.0, FLOOR - low) / 12.0) * 12


# The note of link `links` before the music's key is laid on it, -1 for a link that says nothing.
static func note(motif: String, links: int) -> int:
	var cells := _cells(motif)
	if links < FIRST or cells.is_empty():
		return -1
	var i := links - FIRST
	@warning_ignore("integer_division")
	var midi := int(cells[i % cells.size()][1]) + _lift(cells) + 12 * (i / cells.size())
	while midi > CEILING:
		midi -= 12
	return midi


# What the band answers after `links`: [sixteenths from its start, note], the last one held back to the end. A tune played to its
# end is answered whole, an octave down.
static func answer(motif: String, links: int) -> Array:
	var cells := _cells(motif)
	if links < FIRST or cells.is_empty():
		return []
	var played := links - FIRST + 1
	var rest := cells.slice(played) if played < cells.size() else cells
	var lift := _lift(cells) - (0 if played < cells.size() else 12)
	var out := []
	for cell: Array in rest:
		out.append([int(cell[0]) - int(rest[0][0]), int(cell[1]) + lift])
	return out


# Every note a link or the answer can ask for, so that all are made before one is due.
static func notes(motif: String, most := 12) -> Array[int]:
	var out: Array[int] = []
	for links in range(FIRST, most + 1):
		var midi := note(motif, links)
		if midi >= 0 and midi not in out:
			out.append(midi)
		for cell: Array in answer(motif, links):
			if int(cell[1]) not in out:
				out.append(int(cell[1]))
	return out
