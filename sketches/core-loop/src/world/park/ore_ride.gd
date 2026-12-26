extends RefCounted

# The way out of the Pit: down an ore chute into the Sinkhole. The mouth is a timbered bin in front of the wall behind
# the arches, as wide as their row, so every arch leads into it. The ball rolls in on its own and the picture goes dark;
# it comes out at the top of the chute, which stands in the next park, with the speed it had. From there gravity alone
# leads it. Nothing here pushes, slows or turns a ball.

const ExitNet := preload("res://src/world/park/exit_net.gd")
const AppShell := preload("res://src/core/app_shell.gd")

# net_reach_m: how far to either side of the arches a ball that lies still is taken out (exit_net.gd).
# at: the middle of the mouth's front, facing: the way in, in degrees. half_m, high_m, deep_m: its inside.
const MOUTHS := {
	"park_pit": {"at": [-10.0, 338.0], "facing_deg": 0.0, "half_m": 25.0, "high_m": 15.0, "deep_m": 22.0, "crosses_m": 9.0, "net_reach_m": 170.0},
}
# The chute in the park it leads to. The line runs in metres along the way the player sets off there, measured from the
# place where that park starts, and how high it lies. The covered part ends at dark_m of it, then it is open.
const CHUTES := {
	"park_sinkhole": {"line": [[-142.0, 19.0], [-112.0, 9.0], [-86.0, -1.4], [-78.0, -4.4], [-66.0, -10.5], [-52.0, -24.0], [-39.0, -40.5], [-25.0, -51.5], [-9.0, -57.0], [8.0, -58.4]],
		"covered": 3, "starts_m": 10.0},
}
const OBJECTIVE := "Roll down the ore chute"
const SLOW_MPS := 5.0
const DARK_FROM_M := -1.0
# The gauges and the lantern go dark with the picture, a card or a menu does not.
const OVER_THE_GAUGES := 2

var reveal_in := 1.5
var still := 0.0
var profile := "mouth"
var spill: float
var objective := OBJECTIVE
var veil := 0.0
var gives := -1
# Every way out is told whether the player turns the view by hand. This one carries nobody off who waits, so it never asks.
var looks := Callable()
var _at: Vector3
var _way: Vector3
var _row: Dictionary
var _carrying := false
var _dark: ColorRect


static func leads_out(map) -> bool:
	return MOUTHS.has(map.title)


static func out_of(map, cruise: float, ground: Callable) -> RefCounted:
	return (load("res://src/world/park/ore_ride.gd") as Script).new(mouth_of(map.title), cruise * float(map.park["exit"]["speed_cruise"]), ground)


static func net_of(map) -> ExitNet:
	return null if map.gate_slots.is_empty() else ExitNet.new({"reach_m": mouth_of(map.title)["net_reach_m"]}, map.gate_slots)


static func mouth_of(map_id: String) -> Dictionary:
	return MOUTHS.get(map_id, {})


static func chute_of(map_id: String) -> Dictionary:
	return CHUTES.get(map_id, {})


func _init(row: Dictionary, speed: float, ground: Callable) -> void:
	_row = row
	spill = speed
	var x := float(row["at"][0])
	var z := float(row["at"][1])
	_at = Vector3(x, float(ground.call(x, z)) if ground.is_valid() else 0.0, z)
	var turn := deg_to_rad(float(row["facing_deg"]))
	_way = Vector3(sin(turn), 0.0, cos(turn))


func way_out() -> Vector3:
	return _at + Vector3.UP * 5.0


func carrying() -> bool:
	return _carrying


# True once, when the ball with its card is in the dark. One without a card gets the nearest arch's at the mouth.
func step(delta: float, player, offers: Array, chosen: bool) -> bool:
	reveal_in = maxf(0.0, reveal_in - delta)
	var from: Vector3 = player.shown_position() - _at
	var along := from.dot(_way)
	var aside := absf(from.dot(_way.cross(Vector3.UP)))
	_carrying = along > 0.0 and aside <= float(_row["half_m"]) + 1.0 and from.y < float(_row["high_m"])
	gives = -1
	if _carrying and not chosen and not offers.is_empty() and reveal_in <= 0.0:
		gives = 0
		for i in offers.size():
			if player.shown_position().distance_squared_to(offers[i].at) < player.shown_position().distance_squared_to(offers[gives].at):
				gives = i
	var crosses := float(_row["crosses_m"])
	_shade(player, maxf(veil, smoothstep(DARK_FROM_M, crosses - 1.0, along) if _carrying else 0.0))
	return chosen and _carrying and along >= crosses


func leaving(velocity: Vector3, _player) -> Vector3:
	return velocity if Vector2(velocity.x, velocity.z).length() >= SLOW_MPS else _way * spill


func clear() -> void:
	if is_instance_valid(_dark):
		var fade := _dark.create_tween()
		fade.tween_interval(0.1)
		fade.tween_property(_dark, "color:a", 0.0, 0.5)
		fade.tween_callback(_dark.get_parent().queue_free)
	_dark = null


func _shade(player, share: float) -> void:
	if AppShell.headless() or share <= 0.0 and _dark == null:
		return
	if _dark == null:
		_dark = ColorRect.new()
		_dark.name = "ChuteDark"
		_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var layer := CanvasLayer.new()
		layer.layer = OVER_THE_GAUGES
		player.add_child(layer)
		layer.add_child(_dark)
	_dark.color = Color(0.012, 0.010, 0.009, share)


# The chute's floor line in the world: `spawn` and `heading` are the park's own start.
static func line_of(row: Dictionary, spawn: Vector2, heading: Vector3) -> Array:
	return (row["line"] as Array).map(func(p: Array) -> Array:
		return [spawn.x + heading.x * float(p[0]), float(p[1]), spawn.y + heading.z * float(p[0])])
