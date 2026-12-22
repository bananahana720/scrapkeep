extends SceneTree

const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const T := preload("res://tests/support/t.gd")

# The crown's place layers: a park row's music_layer is published by its ride sensor beside its ride fact, and a row
# with no recipe (a canopy deck, a raft) gets a sensor that publishes the layer alone. The two rafts beside the road and
# the yard each change the music, so a detour is heard. The summit carries none: the ball crosses it all through the
# Warden fight, and each layer change moves the on-bar telegraphs. The ball entering is driven by emitting the sensor's
# body_entered by hand; whether the music thread's render plays is not checked here.

const CROWN := "res://src/world/park/park_crown.json"
const LAYERS := {"yard": "layer_crown_hoodoos", "storm_raft": "layer_crown_alcove", "drum_raft": "layer_crown_toppled"}
const IN_ARENA := ["crown_bowl", "crown_bowl_rim", "crown_collector"]

var _t := T.new("park_music_layers_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var read := ParkSchema.load_park(CROWN)
	_t.eq("the crown loads", read["errors"], [])
	var park: Dictionary = read["data"]
	var rows := {}
	for row in park["park_rows"]:
		rows[row["id"]] = row
	for id in LAYERS:
		_t.eq("%s names its layer" % id, String(rows[id].get("music_layer", "")), LAYERS[id])
		_t.check("%s's layer is a WORLD_ROWS kind" % id, EventKinds.WORLD_ROWS.has(LAYERS[id]), LAYERS[id])
	_t.eq("the layer-only rows are the recipe-less ones", ParkRecipes.layer_rows(park).map(func(r): return r["id"]), LAYERS.keys())
	for id in IN_ARENA:
		_t.check("%s, inside the Warden's arena, carries no layer" % id, not rows[id].has("music_layer"))

	var parent := Node3D.new()
	root.add_child(parent)
	var ball := Node3D.new()
	parent.add_child(ball)
	var heard: Array = []
	var publish := func(fact: String, _at: Vector3) -> void: heard.append(fact)

	var deck: Dictionary = rows["storm_raft"].duplicate(true)
	deck["ride_fact"] = "ride_ledge"
	var raft := ParkRecipes.place_layer(deck, parent, Callable(), publish)
	(raft.get_node("Ride") as Area3D).body_entered.emit(ball)
	_t.eq("a raft's sensor publishes its layer alone, not its ride fact", heard, ["layer_crown_alcove"])
	_t.eq("a raft's sensor places no view and no collider", raft.get_child_count(), 1)

	heard.clear()
	var ledge := Node3D.new()
	parent.add_child(ledge)
	ParkRecipes._sensor(ledge, deck, publish)
	(ledge.get_node("Ride") as Area3D).body_entered.emit(ball)
	_t.eq("a placed row's sensor publishes its ride fact then its layer", heard, ["ride_ledge", "layer_crown_alcove"])

	heard.clear()
	var plain := Node3D.new()
	parent.add_child(plain)
	var silent: Dictionary = rows["crown_bowl"].duplicate(true)
	silent["ride_fact"] = "ride_bowl"
	ParkRecipes._sensor(plain, silent, publish)
	(plain.get_node("Ride") as Area3D).body_entered.emit(ball)
	_t.eq("a row with no layer publishes its ride fact only", heard, ["ride_bowl"])
	parent.free()
	quit(_t.verdict())
