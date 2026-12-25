extends SceneTree

# The page's words come in above the row after the seal has landed, and push the row down. The seal goes with it.

const T := preload("res://tests/support/t.gd")
const VictorySeal := preload("res://src/ui/victory_seal.gd")

var _t := T.new("victory_seal_follows_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var page := VBoxContainer.new()
	var words := Control.new()
	var row := HBoxContainer.new()
	var seal := VictorySeal.new("foremans_iris")
	page.add_child(words)
	page.add_child(row)
	root.add_child(page)
	root.add_child(seal)
	seal.pin(row, false)
	for i in 3:
		await process_frame
	var slot: Control = row.get_node("SealSlot")
	var before := slot.get_global_rect()
	var drawn := [before]
	seal.draw.connect(func(): drawn[0] = slot.get_global_rect())
	words.custom_minimum_size.y = 112.0
	for i in 3:
		await process_frame
	var now := slot.get_global_rect()
	_t.check("the row went down", now.position.y >= before.position.y + 100.0, "%s, before %s" % [now, before])
	_t.check("the seal was drawn again where its row went", drawn[0].is_equal_approx(now), "slot %s, drawn at %s" % [now, drawn[0]])
	seal.free()
	page.free()
	quit(_t.verdict())
