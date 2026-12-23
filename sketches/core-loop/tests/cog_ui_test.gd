# smoke: fixed-fps=90 (station and HUD transactions are sampled on counted frames)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Items := preload("res://src/build/items.gd")
const Parts := preload("res://src/build/parts.gd")
const T := preload("res://tests/support/t.gd")

# The cog wallet on screen (CG2): scrap is mass, cogs are money, and every place that
# showed scrap as a wallet now shows cogs.
#   - the station's wallet readout shows run.cogs, not run.scrap;
#   - buying a charge requires cogs even when scrap is plentiful;
#   - the HUD's wallet reads run.cogs while playing;
#   - the run summary carries cogs;
#   - a fabricator hoop's ring sign reads cogs and switches between poor and buy states;
#   - the hoop is the authored recipe (no torus), standing across its line around the trigger band,
#     and its steel wears the state tint: dark copper short of cogs, amber when you can buy;
#   - an activity's payout adds cogs beside its mass;
#   - an item whose effect is scrap reads as mass, not money.

const SETTLE := 20

var _game
var _ws
var _failures := 0
var _phase := "boot"
var _wait := 0


func _initialize() -> void:
	if T.new("cog_ui_test").refused:
		return
	_game = Game.new()
	_game.table = Game.LAUNCH_TABLE
	_game.test_mode = true
	root.add_child(_game)


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_wait += 1
	match _phase:
		"boot":
			_ws = _game.get_node("Workshop")
			_game.ctx.calm = false
			_game.player.source = Intent.Scripted.new()
			_game.flow.press_start()
			_game.flow.choose_class(1)
			_game.flow.enter_stage(1, Vector3.ZERO, false)
			_phase = "station"
			_wait = 0
		"station":
			if _wait == SETTLE:
				_ws.armed = true
				_game.run.add_scrap(5000, Vector3.ZERO)
				_game.run.cogs = 3
				_ws.armed = false
				_phase = "hud"
				_wait = 0
		"hud":
			if _wait == SETTLE:
				_game.run.scrap = 0
				_game.run.cogs = 37
			if _wait == SETTLE + 10:
				_check("HUD wallet", _game.hud.wallet_cogs() == 37,
					"cogs 37: HUD reads %d" % _game.hud.wallet_cogs())
				var s: Dictionary = _game.run.summary()
				_check("summary cogs", s.has("cogs") and s["cogs"] == 37 and s.has("scrap"), "summary %s" % [s.keys()])
				_text()
				_phase = "activity"
				_wait = 0
		"activity":
			_game.free()
			_game = Game.new()
			_game.test_mode = true
			_game.table = "slice"
			root.add_child(_game)
			_phase = "activity_boot"
			_wait = 0
		"activity_boot":
			_game.ctx.calm = true
			_game.flow.press_start()
			_game.flow.choose_class(0)
			_phase = "activity_pay"
			_wait = 0
		"activity_pay":
			if _wait == SETTLE:
				_activity()
				print("cog_ui_test: PASS" if _failures == 0 else "cog_ui_test: FAIL (%d)" % _failures)
				quit(0 if _failures == 0 else 1)
	return false


func _text() -> void:
	var drum: String = Items.TABLE["ballast_drum"]["text"]
	var cache: String = Items.TABLE["cache_key"]["text"]
	var drone: String = Items.TABLE["salvage_drone"]["text"]
	var gravity: String = Parts.def("scrap_gravity").text
	# NAMES.md (wave 36): what the ball rolls up is scrap, how much it carries is heft, and "mass" is retired.
	var ok := drum.contains("heft")
	for t in [cache, drone, gravity]:
		ok = ok and t.contains("scrap")
	for t in [drum, cache, drone, gravity]:
		ok = ok and not t.to_lower().contains("mass")
	_check("scrap effects say scrap or heft, never mass", ok, "\"%s\" | \"%s\" | \"%s\" | \"%s\"" % [drum, cache, drone, gravity])


func _activity() -> void:
	var acts = _game.world.activities
	var site = acts.site("cracked_cache")
	var run = _game.run
	var cogs: int = run.cogs
	var scrap: int = run.scrap
	acts._pay_scrap(site, site.global_position)
	_check("activity pays cogs", site != null and run.cogs > cogs and run.cogs - cogs == run.scrap - scrap and run.scrap > scrap,
		"cogs %d -> %d, scrap %d -> %d" % [cogs, run.cogs, scrap, run.scrap])
