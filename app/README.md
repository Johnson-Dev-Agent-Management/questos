# QuestOS P2 playground

Point and pinch with either hand, or aim a Touch controller and squeeze the
trigger. The beams point at targets, and tracked palms and fingers show hand
pose. Select the center cube to change its color.

Eight colored sculptures surround the cube. Sample A uses coarse geometry,
and Sample B switches the same sculptures to fine geometry. Each trial settles
for 3 seconds, records for 15 and returns to coarse detail. Select Stop or
Baseline to cancel, Exit or Touch B/Y to quit, or Meta to open the system menu.

On desktop, `python3 scripts/dev.py run` opens the baseline with XR disabled.
Press A/B to sample either preset, press either again to stop, and Escape to quit.
The [P2 guide](../docs/p2-playground.md) explains timing, readings, optional
sample export, controller fallback, and the owner’s physical tests.
