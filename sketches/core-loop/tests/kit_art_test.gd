extends SceneTree

const AbilityState := preload("res://src/core/ability_state.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ClassKit := preload("res://src/ui/class_kit.gd")
const Icons := preload("res://src/ui/icons.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const Profile := preload("res://src/core/profile.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("kit_art_test")
	var profile := Profile.new()
	var count := 0
	for pilot in ClassDef.all():
		var card := ClassCard.new(pilot)
		root.add_child(card)
		card.bind_profile(profile, true)
		var button := card.find_child("AltLoadoutButton", true, false) as Button
		var stock := Icons.texture("rel_alt_loadout")
		t.check("%s starts with the stock kit mark" % pilot.display_name, button.icon == stock)
		for id in MetaOptions.alt_loadouts_for(pilot.id):
			t.eq("Cycle into " + id, card.cycle_alt_loadout(), id)
			var changed := ClassKit.card_keys_for(pilot, profile, true).filter(func(cell): return cell.get("alt_id") == id)
			t.eq("The pilot can see the changed slot", changed.size(), 1)
			if changed.size() == 1:
				var icon := String(changed[0].icon)
				t.check("The kit button matches the equipped ability for " + id, button.icon == Icons.texture(icon) and Icons.from_file(icon) and button.icon != stock, icon)
			count += 1
		t.check("%s returns to stock" % pilot.display_name, card.cycle_alt_loadout() == "" and button.icon == stock)
		card.free()
	t.eq("Every alternate kit can be inspected", count, MetaOptions.ALT_LOADOUTS.size())
	var kit := AbilityState.new()
	var patch := ClassDef.by_id("line_splicer")
	kit.fit(patch)
	t.eq("Patch matches the pilot in the cockpit", patch.species, "possum")
	var marks := {"weapon": "weapon", "movement": "move", "smash": "smash", "special": "special", "line": "line", "ultimate": "ult"}
	var seen := 0
	for cell in ClassKit.keys(patch):
		if cell.slot not in marks:
			continue
		var icon := "ab_patch_%s" % marks[cell.slot]
		var live: String = kit.ultimate().icon if cell.slot == "ultimate" else kit.slot(cell.slot).icon
		t.check("Patch has a painted " + cell.slot + " mark in the hangar and on shift", cell.icon == icon and live == icon and Icons.from_file(icon), live)
		seen += 1
	t.eq("All six abilities accounted for", seen, marks.size())
	kit.swap("line", "bank_arc")
	t.eq("Return Wire still belongs to Patch", kit.slot("line").icon, "ab_patch_line")
	kit.fit(ClassDef.by_id("pylon_engineer"))
	t.eq("Refitting restores Sable's line", kit.slot("line").icon, "ab_sable_line")
	quit(t.verdict())
