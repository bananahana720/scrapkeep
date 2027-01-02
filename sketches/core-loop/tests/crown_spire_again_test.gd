extends "res://tests/crown_spire_left_test.gd"
# smoke: solo fixed-fps=90 timeout=300s
# slow: its parts play one after another in the whole game
# guards: src/world/events/perch_relay.gd _take_place stand_won
# guards: src/world/events/perch_rig.gd hold let_go raise_posts
# guards: src/world/events/strike_field.gd release

# A share of crown_spire_left_test: a new try finds the spire whole, and a run continued after the win finds it open.
