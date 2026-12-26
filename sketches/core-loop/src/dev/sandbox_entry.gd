extends RefCounted

# One prototype in the test room (src/dev/sandbox_room.gd). To add yours, put a script that extends this one into
# src/dev/sandbox/ with a name that ends in _entry.gd. Nothing else has to change: the room finds it by itself and
# sorts by file name. The room calls these; every one is optional.

# Shown on the card.
var title := ""
# One plain line: what to do to see it.
var how := ""
# What F11 does, in two or three words. Empty: F11 does nothing.
var poke_name := ""
# The machines F5 puts out: [kind, x, z] on the test ground. The ball starts at (0, -30) and faces +z.
var machines: Array = []


# It comes on: hand out the item, put furniture into room.stand, swap the weapon.
func start(_room) -> void:
	pass


# It goes off again: take back everything that start() gave. The furniture goes by itself.
func stop(_room) -> void:
	pass


# F11: make it happen now.
func poke(_room) -> void:
	pass


# Every physics tick while it is on.
func step(_room, _delta: float) -> void:
	pass
