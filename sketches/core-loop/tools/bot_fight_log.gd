extends RefCounted

# One fight in a bot's record: the lowest health inside it, and for each attack how often it was started, how often it
# landed, what it dealt, what health it really cost and what the ball was doing. `row` is live: whoever starts a fight may keep it at once.

var row := {}
var _open := false


# Every record says which fight it is: against whom, and in which place.
func start(against: String, place: String, hp: float, max_hp: float) -> Dictionary:
	row = {"against": against, "place": place, "min_hp": hp, "max_hp": max_hp, "attacks": {}}
	_open = true
	return row


func stop() -> void:
	_open = false


# At every tick and at every hit: a run ends on the hit that kills, before another tick.
func read(hp: float) -> void:
	if _open:
		row["min_hp"] = snappedf(minf(row["min_hp"], hp), 0.1)


func started(attack: String) -> void:
	if _open:
		_attack(attack)["started"] += 1


func landed(attack: String, amount: float, health: float, hp: float, doing := "") -> void:
	if not _open:
		return
	read(hp)
	var into := _attack(attack)
	into["landed"] += 1
	into["dealt"] = snappedf(into["dealt"] + amount, 0.1)
	into["health"] = snappedf(into["health"] + health, 0.1)
	if doing != "":
		var by: Dictionary = into.get_or_add("doing", {})
		by[doing] = int(by.get(doing, 0)) + 1


# The one word for a ball's move, the strongest first. `wish` is the way the keys ask for, in the world.
static func doing(travel: Vector3, wish: Vector3, grounded: bool, brake: bool, boosted: bool) -> String:
	if not grounded:
		return "in the air"
	var along := travel.normalized().dot(wish.normalized())
	if brake or along < -0.3:
		return "braking"
	if boosted:
		return "boosting"
	return "turning" if wish.length() > 0.1 and travel.length() > 1.0 and along < 0.9 else "rolling on"


func _attack(attack: String) -> Dictionary:
	if not row["attacks"].has(attack):
		row["attacks"][attack] = {"started": 0, "landed": 0, "dealt": 0.0, "health": 0.0}
	return row["attacks"][attack]
