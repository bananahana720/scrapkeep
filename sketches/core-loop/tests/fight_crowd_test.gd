extends SceneTree

# A fight can hold its crowd down: one big machine near the ball, and few that strike at once.
# PLANT --plant-one-row -> [a phase of the fight can have a number of its own, the rest stays]
const Director := preload("res://src/world/director.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("fight_crowd_test")


class Machine extends Node3D:
	var world_root: Node


class Site extends Node:
	var director


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_crown.json"))
	var rule: Dictionary = park.landmark.warden.crowd
	t.check("the summit names the drum crew's crane as a big machine", "ballast_heavy" in rule.large)
	var free := Director.new()
	t.check("planted: without the rule three cranes come", free.request_arrivals("ballast_heavy", 3, Vector2.ZERO, Vector2.DOWN) == 3)
	var held := Director.new()
	held.near_warden(park.landmark.warden, 400.0)
	t.check("far from the Warden the park keeps its own crowd", held.crowd.is_empty())
	held.near_warden(park.landmark.warden, 250.0)
	held.near_warden({}, 0.0)
	t.check("the limit holds from the approach on, and a Warden without one leaves it alone", held.crowd == rule)
	t.check("with it one comes", held.request_arrivals("ballast_heavy", 3, Vector2.ZERO, Vector2.DOWN) == 1)
	t.check("and no other big one while it is on its way", held.request_arrivals("anchor_crew", 1, Vector2.ZERO, Vector2.DOWN) == 0)
	t.check("nor a kite, as wide as the ball", held.request_arrivals("kite_drone", 3, Vector2.ZERO, Vector2.DOWN) == 0)
	t.check("small ones still come", held.request_arrivals("chaser", 3, Vector2.ZERO, Vector2.DOWN) == 3)
	held.arrivals.clear()
	held.large_near = 1
	t.check("nor while one is near", held.request_arrivals("ballast_heavy", 1, Vector2.ZERO, Vector2.DOWN) == 0)
	held.large_near = 0
	t.check("when it is gone the next may come", held.request_arrivals("ballast_heavy", 1, Vector2.ZERO, Vector2.DOWN) == 1)

	var phased := Director.new()
	var spec := {"crowd": rule if T.plant_active("--plant-one-row") else rule.merged({"by_phase": [{"attackers": 5}, {}]})}
	var told := []
	for phase in [1, 2, 3, 1]:
		phased.near_warden(spec, 0.0, phase)
		told.append([int(phased.crowd.attackers), int(phased.crowd.large_max)])
	var own := [int(rule.attackers), int(rule.large_max)]
	t.check("a phase of the fight can have a number of its own, the rest stays", told == [[5, own[1]], own, own, [5, own[1]]], str(told))

	var place := Node.new()
	root.add_child(place)
	var world := Site.new()
	world.name = "World"
	place.add_child(world)
	var machine := Machine.new()
	place.add_child(machine)
	machine.world_root = place
	world.director = free
	var usual := AttackBudget.cap_for(machine)
	world.director = held
	t.check("few strike at once", AttackBudget.cap_for(machine) == int(rule.attackers) and usual > int(rule.attackers), "usual %d" % usual)
	held.use_row({"world": 3, "map": ""})
	t.check("the next stage has no limit of its own", held.crowd.is_empty())
	place.free()
	quit(t.verdict())
