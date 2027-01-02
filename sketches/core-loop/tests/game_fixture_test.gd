# guards: tests/support/game_fixture.gd validate_options boot_node start_run step_frames teardown
# guards: tests/opening_line_test.gd _find_share _run_all_shares
# PLANT --plant-skip-teardown -> [teardown removes and frees the node cleanly]
extends SceneTree

const GameFixture := preload("res://tests/support/game_fixture.gd")
const T := preload("res://tests/support/t.gd")


class StubCtx extends RefCounted:
	var calm: bool = false


class StubFlow extends RefCounted:
	var started: bool = false
	var chosen_class: int = -1

	func press_start() -> void:
		started = true

	func choose_class(index: int) -> void:
		chosen_class = index


class StubGame extends Node:
	var test_mode: bool = false
	var table: String = ""
	var music_leads: bool = false
	var bot_driven: bool = true
	var flow: StubFlow = null
	var ctx: StubCtx = StubCtx.new()
	var boot_delay_frames: int = 2
	var frames_lived: int = 0

	func _process(_delta: float) -> void:
		frames_lived += 1
		if frames_lived >= boot_delay_frames and flow == null:
			flow = StubFlow.new()


func _initialize() -> void:
	_run.call_deferred()


func _parse_opening_line_shares() -> Array[Dictionary]:
	var src: String = FileAccess.get_file_as_string("res://tests/opening_line_test.gd")
	var re := RegEx.new()
	@warning_ignore("return_value_discarded")
	re.compile('\\{"id":\\s*"([^"]+)",\\s*"pilots":\\s*\\[([^\\]]+)\\],\\s*"parts":\\s*\\[([^\\]]+)\\]\\}')
	var quote_re := RegEx.new()
	@warning_ignore("return_value_discarded")
	quote_re.compile('"([^"]+)"')
	var shares: Array[Dictionary] = []
	for hit: RegExMatch in re.search_all(src):
		var pilots: Array[String] = []
		for p: RegExMatch in quote_re.search_all(hit.get_string(2)):
			pilots.append(p.get_string(1))
		var parts: Array[String] = []
		for part: RegExMatch in quote_re.search_all(hit.get_string(3)):
			parts.append(part.get_string(1))
		shares.append({
			"id": hit.get_string(1),
			"pilots": pilots,
			"parts": parts,
		})
	return shares


func _run() -> void:
	var t := T.new("game_fixture_test")

	@warning_ignore("return_value_discarded")
	t.eq("validate_options accepts defaults and park table", [
		GameFixture.validate_options({}),
		GameFixture.validate_options({"table": "park", "settle_frames": 2}),
	], ["", ""])
	@warning_ignore("return_value_discarded")
	t.check("validate_options rejects empty table", GameFixture.validate_options({"table": "   "}) != "")
	for legacy: String in GameFixture.LEGACY_TABLES:
		@warning_ignore("return_value_discarded")
		t.check("validate_options rejects legacy table %s" % legacy, GameFixture.validate_options({"table": legacy}) != "")
	@warning_ignore("return_value_discarded")
	t.check("validate_options rejects negative settle_frames", GameFixture.validate_options({"settle_frames": -1}) != "")

	var stub := StubGame.new()
	var booted: Node = await GameFixture.boot_node(self, stub, {
		"table": "park",
		"music_leads": true,
		"settle_frames": 2,
		"calm": true,
		"bot_driven": false,
		"class_index": 2,
	})
	@warning_ignore("return_value_discarded")
	t.check("boot_node attaches node and waits for flow readiness", booted == stub and stub.get_parent() == root and stub.flow != null)
	@warning_ignore("return_value_discarded")
	t.eq("boot_node applies options and starts run", [
		stub.test_mode,
		stub.table,
		stub.music_leads,
		stub.ctx.calm,
		stub.bot_driven,
		stub.flow.started,
		stub.flow.chosen_class,
	], [true, "park", true, true, false, true, 2])
	@warning_ignore("return_value_discarded")
	t.check("boot_node steps through boot delay, settle, and run start", stub.frames_lived >= 4)

	var before: int = Engine.get_process_frames()
	await GameFixture.step_frames(self, 3)
	@warning_ignore("return_value_discarded")
	t.check("step_frames advances process frames", Engine.get_process_frames() >= before + 3)

	if not T.plant_active("--plant-skip-teardown"):
		await GameFixture.teardown(self, stub)
	@warning_ignore("return_value_discarded")
	t.check("teardown removes and frees the node cleanly", not is_instance_valid(stub))
	if is_instance_valid(stub):
		await GameFixture.teardown(self, stub)
	await GameFixture.teardown(self, null)
	@warning_ignore("return_value_discarded")
	t.check("teardown on null is idempotent", true)

	var shares: Array[Dictionary] = _parse_opening_line_shares()
	var ids: Dictionary = {}
	var pairs: Dictionary = {}
	for entry: Dictionary in shares:
		ids[String(entry["id"])] = true
		var pilots: Array = entry["pilots"]
		var parts: Array = entry["parts"]
		for pilot_v: Variant in pilots:
			for part_v: Variant in parts:
				pairs["%s:%s" % [String(pilot_v), String(part_v)]] = true
	@warning_ignore("return_value_discarded")
	t.eq("opening_line_test declares all 17 unique shares", [shares.size(), ids.size()], [17, 17])
	var required_pairs: Array[String] = [
		"Sable:open", "Sable:ride", "Sable:attack", "Sable:scene", "Sable:early", "Sable:under",
		"Sable:fight", "Sable:told", "Sable:found", "Sable:crew",
		"Rivet:open", "Rivet:ride", "Rivet:attack", "Rivet:early",
		"Rivet:fight", "Rivet:told", "Rivet:found", "Rivet:crew",
		"Cannon:open", "Cannon:ride", "Cannon:attack", "Cannon:early",
		"Cannon:fight", "Cannon:told", "Cannon:found", "Cannon:crew",
	]
	var missing: Array[String] = []
	for pair: String in required_pairs:
		if not pairs.has(pair):
			missing.append(pair)
	@warning_ignore("return_value_discarded")
	t.eq("opening_line_test covers all 26 pilot/part pairs", [missing, pairs.size()], [[], required_pairs.size()])

	quit(t.verdict())
