# Aster Motion release notes

## 0.3.0-preview.3

- Sample a 39.4-second [standing performance](docs/retarget.md#add-variation-to-a-standing-pose) at a given time. The host maps separate head, gaze, arm, and weight tracks to its rig and contact targets.

- Bind a skeleton to 54 stable roles, capture body-frame rotations and transfer normalized root and hip travel between characters. Strict binding checks the nearest mapped parent and the rest transforms. The sparse rig API remains available.
- Check historical actions with analytic rigs, a pinned catalogue and negative cases. Run the [local test commands](docs/retarget.md#run-the-regression-tests) after changing a rig or motion writer.
- Queue an incoming action across a landing or a stride, and add a gentle curl to free fingers.
- Fit a three-control surface patch to calibrated support samples. A translation-only projector skips locked axes when the profile permits it.
- Test a virtual pressure pad and five practice cues without importing a character. Hosts provide collision geometry, skin weights, contact targets, a single clock and their own visual checks.

The public tests use procedural fixtures. They do not certify a particular mesh or wardrobe. [中文接入说明](docs/retarget.zh-CN.md)

## 0.3.0-preview.2

Introduced the offline score CLI and shared breathing controls.
