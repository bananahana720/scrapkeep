extends RefCounted


const ID := "lore.prologue"
const LINE_WORD_CAP := 14

const ROWS := [
	{"speaker": "Moss", "text": "Our runner vanished. Their card still punches in every morning."},
	{"speaker": "Pump crew", "text": "Last we saw, they were checking the Spillway seals."},
	{"speaker": "Moss", "text": "I packed two lunches. Bring them back for the other one."},
]

# The first park says this to whoever has not read the three above.
const FIRST_WORDS := {"speaker": "Moss", "text": "Our runner's missing. I packed them lunch anyway. Bring them home hungry."}

const ACT_NOTES := {
	2: [
		{"speaker": "Dig crew", "text": "Something under the benches knocks twice before we drill. Go ask what it wants."},
	],
	3: [
		{"speaker": "Roost crew", "text": "Every bearing on our chart ends at the Crown Spire. Even north. Fix north."},
		{"speaker": "Moss", "text": "Supper's at the usual time. Bring our runner with you."},
	],
}


static func for_world(world: int) -> Array:
	if world <= 1:
		return ROWS
	return ACT_NOTES.get(world, ROWS)


static func words(text: String) -> int:
	return text.split(" ", false).size()
