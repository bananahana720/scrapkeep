extends RefCounted

# A discovery's clue names its two halves, "a chaser's wind-up + a ram". This finds the picture of
# each half, so the plate can show cause and cause without a sentence.

# The first word found wins, so the thing done stands before the thing it was done to.
const WORDS := [
	["ultimate", "star"], ["full ring", "star"], ["pick 3", "bolt"],
	["hook", "hook"], ["line", "hook"], ["cable", "hook"], ["reel", "hook"], ["tether", "hook"], ["splice", "hook"],
	["slam", "smash"], ["smash", "smash"], ["above", "smash"], ["landing", "smash"], ["fall", "smash"],
	["jump", "launch"], ["glide", "launch"], ["air", "launch"], ["ramp", "launch"], ["lob", "launch"], ["slingshot", "launch"],
	["boost", "double_chevron"], ["speed", "double_chevron"], ["sprint", "double_chevron"], ["carv", "double_chevron"], ["heft", "ball"],
	["ram", "ball"], ["roll", "ball"], ["through", "ball"], ["pass", "ball"],
	["arc", "bolt"], ["frost", "double_chevron"], ["water", "wave"], ["vent", "wave"], ["slag", "wave"], ["shot", "target"], ["shell", "target"],
	["plate", "shield"], ["guard", "shield"], ["posture", "shield"], ["core", "target"], ["wall", "wall"], ["face", "wall"], ["timber", "wall"], ["floor", "wall"], ["roof", "wall"],
]
const MET := "machine"


static func glyph(half: String) -> String:
	var said := " " + half.to_lower()
	for pair: Array in WORDS:
		if said.contains(" " + pair[0]):
			return pair[1]
	return MET


# Two pictures at most: a plate that comes up at speed is read in one look.
static func pair(clue: String) -> Array[String]:
	var out: Array[String] = []
	for half in clue.split(" + ", false):
		var found := glyph(half)
		if found not in out:
			out.append(found)
		if out.size() == 2:
			break
	return out
