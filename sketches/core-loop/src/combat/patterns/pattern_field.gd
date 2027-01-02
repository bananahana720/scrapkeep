extends Node3D

# Where a trial of travelling danger meets the game. The dial patterns.system names the trial; with 0 no field is built and
# the game plays as it did. The trial sees the game only through what stands here.

const PatternSystem := preload("res://src/combat/patterns/pattern_system.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")

const TRIALS := ["", "call", "wheels", "march"]
# What travels stands in sight at least this long before it can touch a ball that keeps its speed. Every trial holds to it.
const SEEN_S := 1.4
const DIAL := "patterns.system"

var trial := ""
var system: PatternSystem
var player: PlayerBall
# (x, z) -> height of the ground.
var ground: Callable
# () -> whether blows count now.
var live: Callable
# (amount, shove, source) hurts the ball.
var hurt: Callable
var events: GameEvents


static func wanted() -> String:
	var number := int(ChallengeDials.f(DIAL))
	return String(TRIALS[number]) if number < TRIALS.size() else ""


static func path_of(name_: String) -> String:
	return "res://src/combat/patterns/%s/system.gd" % name_


func open(name_: String) -> void:
	trial = name_
	name = "PatternField"
	if not ResourceLoader.exists(path_of(name_)):
		push_error("patterns: no trial at %s" % path_of(name_))
		return
	var script: GDScript = load(path_of(name_))
	system = script.new()
	system.begin(self)
	SignalLifetime.listen(self, events.stage_entered, _on_stage_entered)


func _on_stage_entered(_stage: int, _again: bool) -> void:
	system.clear()


func _physics_process(delta: float) -> void:
	if system != null and live.call():
		system.step(delta)
