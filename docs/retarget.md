# Keep a motion library across rig revisions

A clip stores one rotation per **anatomical role**, plus travel for the root and hips. The target rig supplies its rest pose, proportions and bone names. A character may use extra deformers, facial bones, cloth or hair controls. Keep these out of the recorded base pose.

## Bind both rest poses once

Attach the two skeletons, finish adding all helper bones and then call `configure()`. Use aliases when a role has a different name on a rig. Every key must occur in [the 54-role contract](../addons/aster_motion/skeleton_contract.gd). Metres, radians, +X to the subject's left, +Y up and +Z forward are the reference conventions.

```gdscript
extends RefCounted

const Contract = preload("res://addons/aster_motion/skeleton_contract.gd")
const Transfer = preload("res://addons/aster_motion/motion_retarget.gd")
var source = Contract.new()
var target = Contract.new()
var reader = Transfer.new()
var writer = Transfer.new()

func configure(old_rig: Skeleton3D, new_rig: Skeleton3D, aliases: Dictionary) -> bool:
    if not source.bind(old_rig) or not target.bind(new_rig, aliases):
        push_error(source.error + " " + target.error)
        return false
    return reader.bind(source) and writer.bind(target)

func sample() -> bool:
    var frame = reader.capture()
    return not frame.is_empty() and writer.apply(frame)
```

An example alias is `{"left_hand":"Hand.L"}`. Missing or duplicated mappings, crossed sides and broken ancestry fail at bind time. The role count stays at 54 for `aster.skeleton/1`. Store `aster.pose/1` data by role with normalized XYZW quaternions. Both travel vectors use the reference body frame and the source leg length as the scale. Keep the time and duration of a clip in the caller.

Rebind after any rest, name or hierarchy change. `unchanged()` checks the mapped nodes and the parent chains. The player can sample a score on the destination via `MotionRig.bind_contract()`. To replay recorded poses call `writer.apply()` instead. Pick one base-pose writer per frame.

## Resolve physical targets after transfer

1. Advance the score exactly once. For interruptible input, call `MotionQueue.request(player, steps)`, then `before_tick(player, dt, grounded)` before each tick, including a pending step after the player goes idle. A new valid request replaces the pending one. Inspect `started`, `route` and `wait_seconds`.
2. Apply the base pose. A changed rotation centre may need a landmark correction. `contract.landmark()` locates a point between roles in a chosen parent frame. `Transfer.pivot_delta()` computes a correction between two semantic pins.
3. For a planted foot or a hand touching a fixed prop, resolve the goal and elbow or knee pole in skeleton coordinates. Check the return value of `writer.pin(end_role, goal, pole)`. Copying rotations alone cannot keep every contact fixed when the limb lengths change.
4. Update secondary motion, deformation and clothes. Use `motion_digits.gd`'s `relax()` only for a free hand. Play the final result back against the actual surfaces.

## Add variation to a standing pose

`rest_performance.gd` schedules weight shifts, looks, gestures and releases over 39.4 seconds. It changes sides halfway through. Sample it at an absolute time in seconds. Bind the shoulders, elbows, wrists and feet once on the target character.

```gdscript
const Rest = preload("res://addons/aster_motion/rest_performance.gd")
var rest = Rest.new()

func idle_sample(seconds: float, weight: float, hip_height_m: float) -> Dictionary:
    if not rest.sample(seconds, weight):
        return {}
    return {"shift_m": rest.shift * hip_height_m, "chest": rest.chest,
            "neck": rest.head, "hip": rest.hip, "wrist": rest.wrist,
            "reach": rest.reach, "gaze": rest.face.gaze, "blink": rest.blink}
```

Use chest and hip rotations relative to rest and apply the neck rotation relative to the chest. Angles are in radians. Send the gaze signal to the eyes only. Use the arm envelopes to approach a prop or garment landmark on the destination character. Fade the contribution during interruptions, then resolve planted feet and contacts. Physics and hair keep separate histories. Check both pose and velocity across the seam before exporting a loop.

Run `godot --headless --path . --script res://tests/test_rest_performance.gd` to check timing, the period boundary, repeated samples and zero influence.

## Surface and impact fixtures

[FittedPatch](../addons/aster_motion/fitted_patch.gd) uses three translating controls. Bind three distinct local centres, a unit surface normal, an origin, a swept-volume polynomial and a list of support witnesses. The polynomial has 12 linear vectors and ordered determinant triples with coefficients. Slots 0, 4 and 8 translate the controls. Slots 12–14 are the fixed coordinate basis. Each witness stores the vertex index, rest point, column indices and weights. [The synthetic test](../tests/test_fitted_patch.gd) provides a minimal working profile. Recalibrate the profile after a mesh or weight change.

`advance()` accepts seconds, activation, local contraction in metres, the change in gravity direction, local acceleration in m/s² and the signed plane travel in metres. Negative travel retracts the plane. Read `offsets`, `compress` and `residual`. Map the offsets to bound controls relative to rest. A fitted patch conserves an approximation of swept volume in a small region. Adjacent patches, full mesh contact and clothing still need host-side collision tests.

`PracticeCues.sample()` produces inputs for boxing, digits, toes, core and pads. A host maps them to its skeleton. `PracticePad.advance()` needs signed overtravel from two measured hand support points relative to the resting target plane. Reject points outside its footprint. Apply retreat through arm IK and verify the final surface. The response coefficients describe a virtual prop.

## Run the regression tests

Run from the project root. A nonzero exit code indicates failure.

```sh
godot --headless --path . --script res://tests/test_motion_retarget.gd
godot --headless --path . --script res://tests/test_action_catalog.gd
godot --headless --path . --script res://tests/test_fitted_patch.gd
```

The first test changes axes, proportions, names, helper hierarchy and pivot. The second replays the checked-in catalogue against its independent reference. The third checks a small simulated surface, loaded and unloaded targets, interruptions and the relaxed finger pose. Add a separate replay of your own dressed character. Include a clip with both hands near clothing and a clip with individual fingertips on a moving prop. Keep comparable timing, test the collision pairs you care about, and save the worst frames alongside any summary.
