extends RefCounted

# The cut of the rim round every floor of the Waking. The floors build it and the last scene foretells by it
# where a ball rolls, so both read it here.

# The level deck ends this far out.
const BANK_IN := 30.0
# The rim is one curve, all of it in the picture: it rises gently, bends over like a wave and sends a fast
# ball back in with its speed. First a wide bend this far, then a tight one until it points inwards. It is
# low, because every metre a ball climbs costs it speed. Above the lip a slope leads up to the wall.
const BANK_BEND := 5.0
const BANK_TURN := deg_to_rad(40.0)
const BANK_CURL := 2.2
const BANK_LIP := deg_to_rad(165.0)
const BANK_STEPS := Vector2i(8, 16)
