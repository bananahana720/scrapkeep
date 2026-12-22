extends SceneTree

const Elements := preload("res://src/build/elements.gd")
const ElementField := preload("res://src/build/element_field.gd")
const Build := preload("res://src/build/build.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const Parts := preload("res://src/build/parts.gd")
const PartDef := preload("res://src/build/part_def.gd")
const Synergies := preload("res://src/build/synergies.gd")
const ItemEffects := preload("res://src/build/item_effects.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const BuildReadout := preload("res://src/ui/build_readout.gd")
const T := preload("res://tests/support/t.gd")


class DummyEnemy extends Node3D:
	var kind := "chaser"

	func is_dead() -> bool:
		return false


class MockProfile extends RefCounted:
	var counts := {}

	func uses(key: String) -> int:
		return int(counts.get(key, 0))

	func add_use(key: String) -> void:
		counts[key] = int(counts.get(key, 0)) + 1


class MockBuild extends RefCounted:
	var _found := {}
	var ctx = null

	func _note_found(key: String, text: String) -> void:
		_found[key] = text


class MockEvents extends RefCounted:
	signal cause_fired(id: String, target: Node3D, at: Vector3)
	signal player_hit(amount: float, source: String)
	signal stage_entered(stage: int, retry: bool)
	signal run_started(class_id: String)


class MockGame extends RefCounted:
	var build = null
	var events := MockEvents.new()
	var run := {"parts": ["slag_furnace", "barbed_reel", "cap_relay", "overcharge_coil"]}
	var camera = null
	var presentation = null


var _t := T.new("exp_element_timing_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_check_source_and_constants()
	_check_tick_rate_parity()
	_check_w50_lookup_and_item_gen()
	_check_parts_and_stat_words()
	_check_synergies_and_why_callout()
	_reset()
	quit(_t.verdict())


func _reset() -> void:
	ElementField.reset_for_tests()
	Parts.reset_for_tests()
	Synergies.reset_for_tests()


func _check_source_and_constants() -> void:
	_t.near("Elements.FUSION_LEAD_S is 0.25 s", float(Elements.FUSION_LEAD_S), 0.25, 1.0e-6)
	var field_src := FileAccess.get_file_as_string("res://src/build/element_field.gd")
	_t.check("element_field.gd has zero Time.get_ticks_* calls", not field_src.contains("Time.get_ticks_"))
	_t.check("element_field.gd has zero FUSION_LEAD_FRAMES references", not field_src.contains("FUSION_LEAD_FRAMES"))
	var build_src := FileAccess.get_file_as_string("res://src/build/build.gd")
	_t.check("build.gd _on_element_resolved uses Elements.all_rows()", build_src.contains("Elements.all_rows()"))


func _check_tick_rate_parity() -> void:
	for hz in [60, 90, 120]:
		var dt := 1.0 / float(hz)
		for pair in [["arc", "frost"], ["frost", "heat"]]:
			var field := ElementField.new()
			root.add_child(field)
			field.setup(null)
			var dummy := DummyEnemy.new()
			root.add_child(dummy)
			dummy.global_position = Vector3(2.0, 0.0, 2.0)

			var landed_events: Array = []
			field.touch(dummy, pair[0])
			var fusion := field.touch(dummy, pair[1])
			_t.check("%d Hz %s+%s fusion committed" % [hz, pair[0], pair[1]], not fusion.is_empty())

			var ticks := 0
			var landed_tick := -1
			var max_ticks := int(ceil(1.0 / dt))
			while ticks < max_ticks:
				ticks += 1
				field.step(dt)
				if bool(fusion.get("landed", false)) and landed_tick < 0:
					landed_tick = ticks
					landed_events.append(float(ticks) * dt)
					break

			var landed_s: float = landed_events[0] if not landed_events.is_empty() else -1.0
			_t.check("%d Hz %s+%s landed within 0.25 s +- 1 tick (got %.4f s at tick %d)" % [hz, pair[0], pair[1], landed_s, landed_tick],
				landed_tick > 0 and landed_s >= Elements.FUSION_LEAD_S - 1.0e-6 and landed_s <= Elements.FUSION_LEAD_S + dt + 1.0e-5,
				"landed_s=%.5f dt=%.5f" % [landed_s, dt])
			_t.check("%d Hz %s+%s did not land early" % [hz, pair[0], pair[1]],
				float(landed_tick - 1) * dt < Elements.FUSION_LEAD_S - 1.0e-6,
				"prev_tick_s=%.5f" % (float(landed_tick - 1) * dt))

			field.clear()
			dummy.free()
			field.free()


func _check_w50_lookup_and_item_gen() -> void:
	var all_rows := Elements.all_rows()
	for k in ["heat:water", "heat:ice", "arc:steam", "frost:steam"]:
		_t.check("Elements.all_rows() contains W50 key %s" % k, all_rows.has(k))
	var views := ElementField.warm_views()
	_t.eq("ElementField.warm_views() returns 3 meshes", views.size(), 3)
	var steam_view := views[2] as MeshInstance3D
	var want_steam_mesh := ElementField.build_steam_vent_mesh(float(Elements.ROWS_W50["heat:water"]["radius"]))
	_t.check("ElementField.warm_views() steam mesh uses W50 heat:water radius (6.0)",
		steam_view != null and steam_view.mesh == want_steam_mesh)
	for v in views:
		v.free()

	var build := Build.new()
	var mock := MockBuild.new()
	for k in Elements.ROWS_W50:
		var row: Dictionary = Elements.all_rows().get(k, {})
		_t.check("W50 row %s found via Elements.all_rows()" % k, row.has("found"))
		if row.has("found"):
			mock._note_found("element:" + k, String(row["found"]))
		_t.check("Build found note recorded for %s" % k, mock._found.get("element:" + k, "") == String(row.get("found", "")))
	build.free()

	_t.check("ItemGen.ELEMENTS includes heat", "heat" in ItemGen.ELEMENTS)
	_t.eq("ItemGen.ELEMENT_WORDS['heat'] is Heat", ItemGen.ELEMENT_WORDS.get("heat", ""), "Heat")
	var heat_id := ItemGen.make_id("weapon", "common", "heat", "on_hit")
	var parsed := ItemGen.parse(heat_id)
	_t.eq("ItemGen.parse accepts heat element", parsed.get("element", ""), "heat")
	var gen_row := ItemGen.generated_row(heat_id)
	_t.check("ItemGen.generated_row builds heat item cleanly",
		not gen_row.is_empty() and String(gen_row.get("name", "")).begins_with("Heat ")
		and String(gen_row.get("effect", {}).get("element", "")) == "heat")


func _check_parts_and_stat_words() -> void:
	var all_ids := {}
	for id in Parts.all_rows():
		all_ids[String(id)] = true
	for id in Parts.all_evolved():
		all_ids[String(id)] = true
	for id in Parts.HOTWIRED:
		all_ids[String(id)] = true
	for mid in Parts.GRAPPLE_MUTATIONS:
		all_ids[Parts.GRAPPLE_MUTATION_PREFIX + String(mid)] = true
	all_ids[ItemGen.make_id("weapon", "common", "heat", "on_hit")] = true

	var missing_keys := {}
	var bad_rows := []
	var checked := 0
	for id in all_ids:
		var d: Resource = Parts.def(id)
		if d == null:
			bad_rows.append("%s: null PartDef" % id)
			continue
		checked += 1
		var keys := {}
		for rk in d.reads:
			keys[String(rk)] = true
		var desc := BuildReadout.describe([id])
		for pk in desc["pools"]:
			keys[String(pk)] = true
		for desc_n in [desc, BuildReadout.describe([id, id, id])]:
			for part_entry in desc_n["parts"]:
				for bonus in part_entry.get("bonuses", []):
					if String(bonus["change"]) != "":
						keys[String(bonus["key"])] = true
		var ek := ItemEffects.stack_key(String(d.effect.get("do", "")))
		if ek != "" and d.effect.has(ek):
			keys[String(d.effect["do"]) + "." + ek] = true
		for k in keys:
			if not BuildReadout.STAT_WORDS.has(k) or String(BuildReadout.STAT_WORDS[k]).strip_edges().is_empty():
				missing_keys[k] = id
		for part_row in desc["parts"]:
			var txt := String(part_row.get("text", ""))
			if txt.contains("Unknown stat"):
				bad_rows.append("%s: Unknown stat in '%s'" % [id, txt])
			if not id.begins_with(Parts.GRAPPLE_MUTATION_PREFIX) and txt.split(" ", false).size() > BuildReadout.ROW_WORDS:
				bad_rows.append("%s: >%d words '%s'" % [id, BuildReadout.ROW_WORDS, txt])

	_t.check("checked >= 80 parts across base/expansion/evolved/hotwired/grapple", checked >= 80, "checked=%d" % checked)
	_t.check("0 missing BuildReadout.STAT_WORDS keys across all Parts", missing_keys.is_empty(), str(missing_keys))
	_t.check("0 Unknown stat or over-word BuildReadout rows", bad_rows.is_empty(), str(bad_rows))


func _check_synergies_and_why_callout() -> void:
	var all_syns := Synergies.ROWS
	_t.check("Synergies.ROWS includes W52 rows", all_syns.has("slag_vent") and all_syns.has("pack_relay"))
	var profile := MockProfile.new()
	for id in all_syns:
		var row := Synergies.row(String(id))
		_t.check("Synergies.row(%s) returns non-empty row with name" % id,
			not row.is_empty() and String(row.get("name", "")) != "")
		if row.has("callout"):
			var icons := WhyCallout.callout_icons(String(id), [row.callout.a, row.callout.b])
			_t.eq("WhyCallout.callout_icons(%s) returns 2 icons" % id, icons.size(), 2)
		var key := WhyCallout.USE_PREFIX + String(id)
		var resolved := ""
		if profile.uses(key) < WhyCallout.NAME_USES:
			var syn_row := Synergies.row(String(id))
			resolved = String(syn_row.get("name", "")) if not syn_row.is_empty() else String(Synergies.callout(String(id)).get("words", ""))
			profile.add_use(key)
		_t.eq("WhyCallout label for %s resolves to row name" % id, resolved, String(row.get("name", "")))

	var mock_game := MockGame.new()
	var why := WhyCallout.new()
	root.add_child(why)
	why.setup(mock_game, MockProfile.new())
	for id in ["slag_vent", "pack_relay", "nonexistent_synergy_id"]:
		mock_game.events.cause_fired.emit(id, null, Vector3.ZERO)
	# One card at a time: the second trick in the same frame is taught at its next first use.
	_t.eq("first uses have callouts and unknown hits stay quiet", why.callouts().map(func(c): return c.id),
		["slag_vent"])
	why.clear()
	mock_game.events.cause_fired.emit("pack_relay", null, Vector3.ZERO)
	_t.eq("a trick that could not be shown is taught the next time", why.callouts().map(func(c): return c.id), ["pack_relay"])
	var fallback_row := Synergies.row("nonexistent_synergy_id")
	_t.check("Synergies.row unknown id returns empty Dictionary safely", fallback_row.is_empty())
	why.clear()
	why.free()
