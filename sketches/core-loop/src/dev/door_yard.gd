extends Node
# The last door as a run goes through it: `agent-play.mjs start --beyond --ground door`. Goes to the last stage and through its
# way out into the fight. Key 7 goes on to the next phase, key 5 to the end of the climb, 0 to the start of the phase.

const FightHand := preload("res://src/dev/fight_hand.gd")

const STAGE := 8
const SETTLE_TICKS := 120

var game
var _wait := 60
var _hand: FightHand


func _physics_process(_delta: float) -> void:
	var flow = game.flow
	if flow == null or game.player == null or get_tree().paused:
		return
	if flow.in_stage():
		_wait -= 1
		if _wait <= 0:
			_wait = SETTLE_TICKS
			if game.ctx.run.stage != STAGE:
				flow.enter_stage(STAGE, Vector3.ZERO, false)
			else:
				flow.enter_boss(game.player.state.velocity)
		return
	if _hand != null and is_instance_valid(_hand.fight):
		_hand.step()
	elif flow.state == flow.BOSS:
		_hand = FightHand.new(game, game.ctx.boss.fight)
