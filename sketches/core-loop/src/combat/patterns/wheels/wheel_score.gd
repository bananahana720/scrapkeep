extends RefCounted

# What the wheels play, as rows. A figure either comes head on, a row of narrow edges with free floor between them, or
# rolls square across the way, a train of broad sides. Only these two: a fresh reader told edge from side in 19 of 20
# still pictures of them, and in 17 of 20 when wheels came at any angle.
# "abreast" wheels stand "apart" metres from each other. "then" more lots follow, each "every" beats after the one before,
# the odd ones set half a gap aside. "big" ones are joined by an axle that the ball fits under. "turns" come back off a wall.

const FIGURES := {
	"lesson": {"way": "across", "abreast": 1, "aside_m": 10.0},
	"post": {"way": "on", "abreast": 1},
	"pair": {"way": "on", "abreast": 3, "apart": 8.0},
	"train": {"way": "across", "abreast": 1, "then": 3, "every": 1},
	"row": {"way": "on", "abreast": 5, "apart": 7.5},
	"gate": {"way": "on", "abreast": 2, "apart": 6.4, "big": true},
	"stagger": {"way": "on", "abreast": 5, "apart": 9.0, "then": 1, "every": 4},
	"wall_train": {"way": "across", "abreast": 1, "then": 2, "every": 2, "turns": true},
	# Out from a boss to all sides. Who circles him meets sides, who goes straight for him meets edges.
	"spokes": {"way": "out", "abreast": 10},
}
# What a crew plays, by how many of them there are, in this order and then again from the "again" one. Beats between two.
# A train comes just before a row, so the wheel rammed from the side can be thrown through the row.
const SCORES := [
	{"from": 1, "every": 8, "again": 1, "play": ["lesson", "train", "post", "train", "pair"]},
	{"from": 3, "every": 6, "again": 1, "play": ["lesson", "train", "pair", "gate", "train", "row"]},
	{"from": 8, "every": 4, "again": 0, "play": ["train", "row", "gate", "wall_train", "stagger", "row"]},
]
const BOSS := {"every": 6, "again": 0, "play": ["train", "row", "spokes", "train", "gate", "stagger", "spokes"]}


static func of_crew(count: int) -> Dictionary:
	var out := {}
	for row: Dictionary in SCORES:
		if count >= int(row["from"]):
			out = row
	return out


static func figure(row: Dictionary, turn: int) -> String:
	var play: Array = row["play"]
	var again := int(row["again"])
	return play[turn] if turn < play.size() else play[again + (turn - play.size()) % (play.size() - again)]
