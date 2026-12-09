# Vassals C and M

- `scripts/Echos/Vassals/VassalC/vassal_b.gd` gives C 2-, 3- and 4-note melodies, a 0.05-second pause after the last beat and a shorter mistake reset. Listening also clears the player's ping cooldown. C uses a 100 px body with a matching crystal orbit and a one-time chamber reveal in the campaign. The demo keeps its existing introduction and title.
- `scripts/Echos/Vassals/VassalM/vassal_m.gd` gives M a 95 px body, 110 px/s waves and a chamber reveal before the first wave. Every contact stops the player's ping. A matching tone breaks M's wave. The first touch starts the calm approach, and the warm-up takes 2.5 seconds. Changing selected notes during the fight clears the cooldown. The encounter hints and deflect streak display are gone.
- `scripts/Echos/Vassals/VassalM/m_wave_contact.gd` and its Godot UID add the white parry chord, fading ring fragments, and distinct sounds from existing samples.
- `scripts/Ping/ping_wave.gd` adds a radius prediction and a propagation cap. The cap applies before receiver notification and the ping fades at contact.
- `tests/vassal_cm_tests.gd`, its Godot UID and `tests/vassal_cm_tests.tscn` check chamber reveals, melody timing, wave contact, receiver protection beyond the cap, parries, cooldown clearing and the calm approach.
- `tests/world_tests.gd` updates the C and M encounter checks for the chamber reveals and revised progression.
- `tests/demo_tests.gd` checks the faster answer timing on the original melody and its repeat.

## game_world.gd changes

None.
