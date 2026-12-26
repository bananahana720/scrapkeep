extends Resource

# The numbers of the slam breech (src/combat/slam_breech.gd). The values in use are in src/dev/sandbox/slam_breech.tres.

@export_group("The breech")
## A shot charged at least this far throws the breech open. A tap never does.
@export_range(0.0, 1.0) var opens_at := 0.25
## Left alone it cranks itself shut in this time.
@export var crank_s := 0.9
## Pulling the trigger while it hangs open costs this much more, once for each time it opens.
@export var clack_s := 0.35
## A pull this shortly before it shuts still counts.
@export var early_pull_s := 0.12

@export_group("Slamming it shut")
## A landing after at least this long in the air slams a shot home. A jump on the flat is 1.0, so hopping on the spot
## loads nothing. A ram, a slam and a stomp always do.
@export var air_s := 1.15
## How long a shot that was slammed in waits for the trigger.
@export var loaded_s := 1.5

@export_group("The slammed shot")
@export var damage_mult := 1.0
## Machines it goes on through after the first.
@export_range(0, 3) var through := 1
@export var knock_mult := 1.6

@export_group("Recoil")
## A full shot straight behind the ball pushes it on by this many metres a second. To the side or ahead it does nothing.
@export var push_on := 6.0
## How far behind the shot has to point before the push begins: 0 is square to the side, 1 is straight back.
@export_range(0.0, 0.99) var push_from := 0.35

@export_group("Sound")
## How loud the gun is over the rest of the fight.
@export_range(-20.0, 16.0) var loud_db := 4.0
## How far the music steps back when the gun fires or loads: 1.0 is not at all.
@export_range(0.1, 1.0) var music_back := 0.35
