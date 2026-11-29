extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StartPickCard := preload("res://src/ui/start_pick_card.gd")
const T := preload("res://tests/support/t.gd")

const STAGE_TICKS := 6
const DEATH_SOURCE := "rogue_crane"

const WANT_STATES := ["title", "class_select", "stage", "dead", "stage", "title"]
const WANT_BUS := [
	"flow_changed class_select",
	"run_started pylon_engineer",
	"world_entered 1",
	"stage_entered 1 false",
	"flow_changed stage",
	"beacon_charge_changed 0.000",
	"flow_changed dead",
	"stage_entered 1 true",
	"flow_changed stage",
	"beacon_charge_changed 0.000",
	"run_started pylon_engineer",
	"world_entered 1",
	"stage_entered 1 false",
	"beacon_charge_changed 0.000",
	"flow_changed title",
]
const WANT_CARD := [
	"title title false",
	"select class_select false",
	"begun stage true",
	"rolled stage true",
	"died dead false",
	"retried stage true",
	"new_run stage true",
	"titled title true",
]
const WANT_DEATH := "Scrapped by Gate Crane No. 14."

var _t := T.new("flow_sequence_pin_test")
var _game
var _states: Array[String] = []
var _bus: Array[String] = []
var _card: Array[String] = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _listen(events) -> void:
	events.flow_changed.connect(func(state: String):
		_states.append(state)
		_bus.append("flow_changed %s" % state))
	events.run_started.connect(func(class_id: String): _bus.append("run_started %s" % class_id))
	events.world_entered.connect(func(world: int): _bus.append("world_entered %d" % world))
	events.stage_entered.connect(func(stage: int, retry: bool): _bus.append("stage_entered %d %s" % [stage, retry]))
	events.stage_cleared.connect(func(stage: int): _bus.append("stage_cleared %d" % stage))
	events.run_ended.connect(func(won: bool): _bus.append("run_ended %s" % won))
	events.beacon_charge_changed.connect(func(fraction: float): _bus.append("beacon_charge_changed %.3f" % fraction))
	events.beacon_unsealed.connect(func(stage: int): _bus.append("beacon_unsealed %d" % stage))
	events.warden_sighted.connect(func(stage: int): _bus.append("warden_sighted %d" % stage))
	events.warden_engaged.connect(func(stage: int): _bus.append("warden_engaged %d" % stage))
	events.stage_content_cleared.connect(func(reason: String): _bus.append("stage_content_cleared %s" % reason))
	events.cogs_collected.connect(func(amount: int, total: int): _bus.append("cogs_collected %d %d" % [amount, total]))


func _note_card(step: String) -> void:
	var card = _game.flow.start_card
	_card.append("%s %s %s" % [step, _game.flow.state_name(), card.visible])


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await _ticks(2)
	var flow = _game.flow
	_game.ctx.calm = true
	_game.bot_driven = false
	_game.player.source = Intent.Scripted.new()
	_listen(_game.events)
	_states.append(flow.state_name())
	_placement(flow)
	_note_card("title")
	flow.press_start()
	_note_card("select")
	flow.choose_class(0)
	_note_card("begun")
	await _ticks(STAGE_TICKS)
	_note_card("rolled")
	_game.run.damage(9999.0, DEATH_SOURCE)
	_note_card("died")
	var death: String = flow.death_cause
	flow.retry_stage()
	_note_card("retried")
	await _ticks(STAGE_TICKS)
	flow.new_run()
	_note_card("new_run")
	await _ticks(STAGE_TICKS)
	flow.show_title()
	_note_card("titled")
	_t.eq("flow states", _states, WANT_STATES)
	_t.eq("facts the flow put on the bus", _bus, WANT_BUS)
	_t.eq("the start-pick card at each step", _card, WANT_CARD)
	_t.eq("the death line", death, WANT_DEATH)
	_game.free()
	quit(_t.verdict())


func _placement(flow) -> void:
	var card = flow.start_card
	var layer = card.get_parent() if card != null else null
	_t.check("the card is a start-pick card", card != null and card.get_script() == StartPickCard, str(card))
	_t.check("the card's layer is a CanvasLayer", layer is CanvasLayer, str(layer))
	if not (layer is CanvasLayer):
		return
	_t.check("the card's layer hangs off the flow", layer.get_parent() == flow, str(layer.get_path()))
	_t.eq("the card's layer is the flow's first child", layer.get_index(), 0)
	_t.eq("the card's layer draws on layer 5", layer.layer, 5)
	_t.check("the card is its layer's only child", layer.get_child_count() == 1 and layer.get_child(0) == card, str(layer.get_children()))
	_t.eq("the card's three asks reach the flow", [card.pick_requested.get_connections().size(),
		card.reroll_requested.get_connections().size(), card.tier_requested.get_connections().size()], [1, 1, 1])
	_t.check("the card asks the flow whether it is covered", card.covered.is_valid() and card.covered.get_object() == flow, str(card.covered))
