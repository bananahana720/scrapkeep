extends "res://src/dev/sandbox/twist_call.gd"


func _init() -> void:
	title = "Short Fuse, no extra time"
	how = "Roll through the frame: the charge is yours and it burns. Each machine you beat adds a stick, and the fuse burns faster at once. Hop and slam pays every machine in the ring once per stick. Too late, and half your scrap is gone."
	poke_name = "hang the charge"
	twist = "quick_fuse"
	machines = [["chaser", -6, 22], ["chaser", 0, 22], ["chaser", 6, 22], ["chaser", -10, 30], ["chaser", 10, 30], ["chaser", -4, 38], ["chaser", 4, 38], ["chaser", 0, 44], ["lobber", 0, 50]]
