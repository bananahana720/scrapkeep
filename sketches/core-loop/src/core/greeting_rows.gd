extends RefCounted
# What a park's people call out to whoever has been there before. LoreRows holds the first greeting of a park; from
# visit to visit these take turns with it, so that an evening of several runs does not open every park with the same words.

const AGAIN := {
	"1-1": [
		{"speaker": "Moss", "text": "Same dam. New leak. I've started packing for two."},
		{"speaker": "Pump crew", "text": "You're back. The leak missed you. Mostly the left side."},
	],
	"1-2": [
		{"speaker": "Flume crew", "text": "More fish from the dam. Grilled, this time. Somebody's improving."},
		{"speaker": "Flume crew", "text": "Water's still hot. We've started bringing tea bags."},
	],
	"2-1": [
		{"speaker": "Dig crew", "text": "It knocked while you were out. We said you'd call back."},
		{"speaker": "Moss", "text": "Asked the dig crew for my lamps back. They'd named them."},
	],
	"2-2": [
		{"speaker": "Moss", "text": "Counted my lamps again. Still seven. I can count."},
		{"speaker": "Caisson crew", "text": "We knocked good night. It knocked back. Politely."},
	],
	"3-1": [
		{"speaker": "Deck crew", "text": "Now the wind's sent a fork. We're nearly a kitchen."},
		{"speaker": "Moss", "text": "That wind's got my washing. If a sock fights you, win."},
	],
	"3-2": [
		{"speaker": "Moss", "text": "Still storming. Supper's still warm. One of those is my doing."},
		{"speaker": "Crown crew", "text": "Lightning's back on the beat. Our kettle's joined in."},
	],
}


# The greeting after so many earlier visits to the park, or an empty one where the park's first greeting is due.
static func again(zone: String, visits: int) -> Dictionary:
	var rows: Array = AGAIN.get(zone, [])
	var turn := posmod(visits, rows.size() + 1)
	return rows[turn - 1] if turn > 0 else {}
