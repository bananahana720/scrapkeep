extends SceneTree

const ShopModel := preload("res://tools/shop_model.gd")
const T := preload("res://tests/support/t.gd")

const SEEDS := 20
const STAGES := ShopModel.STAGE_COUNT

var _t := T.new("shop_model_report_test")


func _initialize() -> void:
	var seeds: Array = range(1, SEEDS + 1)
	var rows: Array = ShopModel.stage_rows(seeds)
	_t.check("stage row count", rows.size() == SEEDS * STAGES, "rows=%d want %d" % [rows.size(), SEEDS * STAGES])
	if rows.is_empty():
		quit(_t.verdict())
		return
	_t.check("world row count", ShopModel.world_rows(rows).size() == SEEDS * 3, "rows=%d want %d" % [ShopModel.world_rows(rows).size(), SEEDS * 3])
	var issues: Array = ShopModel.structural_issues(rows, SEEDS * STAGES)
	_t.check("real rows are structurally sound", issues.is_empty(), "issues=%s" % [issues])
	var worlds := {}
	for r in rows:
		worlds[r["world"]] = true
	_t.check("three worlds present", worlds.size() == 3, "worlds=%s" % [worlds.keys()])
	_t.check("deterministic from the seed", ShopModel.stage_rows(seeds) == rows, "second run equals first")
	_t.check("seeds differ", ShopModel.stage_rows([1]) != ShopModel.stage_rows([2]), "seed 1 vs seed 2 rows differ")
	var text: String = ShopModel.render(rows)
	_t.check("report prints the table", text.contains("ratio") and text.contains("stage"), "chars=%d" % text.length())

	var empty_issues: Array = ShopModel.structural_issues([], SEEDS * STAGES)
	_t.check("planted empty log fails", not empty_issues.is_empty(), "issues=%s" % [empty_issues])
	var zeroed: Array = rows.duplicate(true)
	for r in zeroed:
		r["income"] = 0
	_t.check("planted zero income fails", not ShopModel.structural_issues(zeroed, SEEDS * STAGES).is_empty(), "zeroed %d rows" % zeroed.size())
	var nan_rows: Array = rows.duplicate(true)
	nan_rows[0]["ratio"] = NAN
	_t.check("planted NaN ratio fails", not ShopModel.structural_issues(nan_rows, SEEDS * STAGES).is_empty(), "nan injected")

	var planted := [
		_row(1, 1, 1, 100, 100.0), _row(1, 2, 1, 90, 100.0),
		_row(1, 3, 2, 90, 100.0), _row(1, 4, 2, 95, 400.0),
	]
	var flags: Array = ShopModel.flags(planted)
	_t.check("flags a ratio outside 0.5 to 2.0", _has(flags, "outside_band"), "flags=%s" % [flags])
	_t.check("flags a price that falls inside a world", _has(flags, "price_falls"), "flags=%s" % [flags])
	_t.check("flags a flat boundary", _has(flags, "no_boundary_rise"), "flags=%s" % [flags])
	var clean := [_row(1, 1, 1, 100, 100.0), _row(1, 2, 1, 110, 100.0), _row(1, 3, 2, 200, 150.0)]
	_t.check("clean planted rows raise no flag", ShopModel.flags(clean).is_empty(), "flags=%s" % [ShopModel.flags(clean)])

	quit(_t.verdict())


static func _row(seed_value: int, stage: int, world: int, price: int, income: float) -> Dictionary:
	return {"seed": seed_value, "stage": stage, "world": world, "price": price, "income": income, "ratio": float(price) / income}


static func _has(flags: Array, kind: String) -> bool:
	for f in flags:
		if String(f).begins_with(kind):
			return true
	return false
