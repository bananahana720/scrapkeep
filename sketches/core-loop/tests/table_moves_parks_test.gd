# smoke: fixed-fps=60 (data and rules only, no game start)
# guards: src/world/table_rows.gd counts_moves
# guards: src/world/table_moves.json
extends SceneTree

# Only the first park counts the moves of the ball in its chain (docs/DESIGN.md, "The park as a table"). Every other
# park with a table has none. table_moves_test plays the first park alone.
# A second map id in src/world/table_moves.json turns it red.

const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")
const TableRows := preload("res://src/world/table_rows.gd")


func _initialize() -> void:
	var t := T.new("table_moves_parks_test")
	var first := String(ParkDefs.DEFS[0]["map"])
	var maps: Array = TableRows.tables().keys()
	var _ok := t.check("there are tables besides the first park's", first in maps and maps.size() > 1, str(maps))
	for row: Dictionary in ParkDefs.DEFS:
		var map := String(row["map"])
		_ok = t.eq("%s counts moves" % map, TableRows.counts_moves(map), map == first)
	quit(t.verdict())
