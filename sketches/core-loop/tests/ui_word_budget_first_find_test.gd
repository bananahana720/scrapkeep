extends SceneTree

const Fight := preload("res://tests/support/word_budget_fight.gd")

var _fight


func _initialize() -> void:
	_fight = Fight.new(self, "ui_word_budget_first_find_test", false)


func _physics_process(_delta: float) -> bool:
	return _fight.tick()
