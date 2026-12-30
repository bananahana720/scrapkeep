extends "res://src/dev/sandbox_entry.gd"

# The game as it is: something to compare every prototype with.


func _init() -> void:
	title = "The game as it is"
	how = "Ram the pack. Nothing new is on."
	machines = [["chaser", -6, 8], ["chaser", 0, 8], ["chaser", 6, 8], ["chaser", -3, 13], ["chaser", 3, 13], ["lobber", 0, 20]]
