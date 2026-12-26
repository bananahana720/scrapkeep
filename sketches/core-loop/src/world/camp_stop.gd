extends Node

# Between the second and the third park the run rolls through Camp: in at the south end, up the road, out through the
# gate. Nothing holds the ball there and nothing asks. Rolling on is the way to the next world, stopping is the player's idea.

# The park whose boss has just fallen.
const AFTER := [2]
# A ball that has come to rest after its win is given this much, or it would lie at the entrance.
const ROLLS_IN_MPS := 16.0

var game
var _comes := false


func setup(game_ref) -> void:
	name = "CampStop"
	game = game_ref
	game.flow.by_camp = _takes
	game.events.flow_changed.connect(_on_flow)
	set_process(false)


func _takes(cleared: int) -> bool:
	return cleared in AFTER and game.camp_hub != null and game.ctx.stages.is_world_last(cleared)


func _on_flow(state: String) -> void:
	_comes = state == "camp"
	set_process(_comes)
	if not _comes:
		game.camp_hub.passed_through()


# The picture may still be covered from the win. Camp comes as soon as it is free.
func _process(_delta: float) -> void:
	if game.launch_take.busy():
		return
	set_process(false)
	_behind_cover({}, _roll_in)


func _roll_in() -> void:
	if not _comes:
		return
	var speed: float = maxf(ROLLS_IN_MPS, game.player.planar_velocity().length())
	game.camp_hub.pass_through(speed, _roll_out)
	var audio = game.audio()
	if audio != null:
		audio.camp_theme(true)


# The next park is on its way since the boss fell. Whoever rolls straight through may be faster than it.
func _roll_out(_thrown: bool) -> void:
	game.camp_hub.set_prompts_visible(false)
	_behind_cover(game.ctx.stages.of(game.run.stage + 1), func():
		var audio = game.audio()
		if audio != null:
			audio.camp_theme(false)
		game.flow.ride_on(), func() -> bool: return game.ctx.terrain.is_ready(game.run.stage))


func _behind_cover(there: Dictionary, what: Callable, ready := Callable()) -> void:
	game.launch_take.live = game.take_live()
	game.launch_take.destination(there)
	game.launch_take.play(what, Callable(), ready)
