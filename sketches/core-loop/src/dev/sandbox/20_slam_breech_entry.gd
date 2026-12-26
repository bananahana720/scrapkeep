extends "res://src/dev/sandbox_entry.gd"

# Sable's arc caster, old and new. New: every crash of the ball loads the gun, and every charged shot throws it open.
# The numbers are in slam_breech.tres beside this file. F2 reads them again, so change, save, press F2 twice.

const View := preload("res://src/presentation/slam_breech_view.gd")
const NUMBERS := "res://src/dev/sandbox/slam_breech.tres"

var _view: View


func _init() -> void:
	title = "The ball reloads the gun"
	how = "Ram a machine, slam, or drop from high up: that loads a full shot. One tap fires it. Holding still works, but slower."
	poke_name = "load it"
	machines = [["chaser", -6, 6], ["chaser", 0, 8], ["chaser", 6, 6], ["chaser", -3, 15], ["chaser", 3, 15], ["lobber", 0, 26],
		["chaser", -8, 24], ["chaser", 8, 24]]


func start(room) -> void:
	var combat = room.game.ctx.spawner
	combat.fit_breech(ResourceLoader.load(NUMBERS, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP))
	_view = View.new()
	_view.name = "SlamBreechView"
	room.game.add_child(_view)
	var shown = room.game.presentation
	_view.setup(room.game.ctx, combat, shown.juice, shown.audio)


func stop(room) -> void:
	room.game.ctx.spawner.fit_breech(null)
	if is_instance_valid(_view):
		_view.queue_free()


func poke(room) -> void:
	room.game.ctx.spawner.breech.on_struck("ram")
