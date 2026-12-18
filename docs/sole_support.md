<!-- SPDX-License-Identifier: MIT -->
# Sole support

[SoleSupport](../addons/aster_motion/sole_support.gd) estimates how much each heel, arch and ball compresses under load. It reads a posed `Skeleton3D` and a `Skin`. Use its six signals for a shader, your own deformation solver or the optional translation handles. The script never reads the render mesh.

## Bind one instance per actor

Supply left then right. Specify bones by name or index. Skin slots may use names or indices in any order. The example uses five independent digits on the left and one forefoot hinge on the right.

```gdscript
const SoleSupport = preload("res://addons/aster_motion/sole_support.gd")
var sole := SoleSupport.new()

func setup(rig: Skeleton3D, skin: Skin) -> bool:
    var feet := [
        {"ankle": "left_joint", "forefoot": "left_hinge",
         "toes": ["l_big", "l_second", "l_middle", "l_fourth", "l_small"],
         "pads": ["l_heel", "l_arch", "l_ball"]},
        {"ankle": "right_joint", "forefoot": "right_hinge",
         "pads": ["r_heel", "r_arch", "r_ball"]},
    ]
    if not sole.bind(rig, skin, feet):
        push_error(sole.error)
        return false
    return true
```

Both ankles require a forefoot descendant. Each optional `toes` array lists five independent descendants of that forefoot, from big to small. Omit the array for a grouped hinge. Each optional `pads` array lists heel and arch handles under the ankle, then a ball handle under the forefoot. Unmapped helpers may sit between these bones. All mapped bones must be distinct and have exactly one inverse rest bind in skeleton space.

Use `ankle(side)`, `forefoot(side)`, `toe(side, digit)` and `pad(side, zone)` to look up bone indices. The left side is 0. Digits run from 0 to 4. Zones use `SoleSupport.HEEL`, `ARCH` and `BALL`. Absent or out-of-range slots return −1. The script leaves digit animation to the host.

## Step after animation and leg IK

```gdscript
# Example strokes in each pad's neutral local frame, in metres.
var strokes := PackedVector3Array([
    Vector3.DOWN * .001, Vector3.DOWN * .0015, Vector3.DOWN * .001,
    Vector3.DOWN * .001, Vector3.DOWN * .0015, Vector3.DOWN * .001
])

func update_feet(dt: float, clearance: Vector2, pelvis: Vector2) -> bool:
    if not sole.advance(dt, clearance, pelvis):
        push_error(sole.error)
        return false
    return sole.apply_pads(strokes)  # Omit this call for signal-only use.
```

- Supply `dt` in seconds from 0.000001 to 0.1. Pass each foot's **clearance above its planned contact height** in metres. Zero means planted. Clearance at or above 5.5 mm releases the load.
- `pelvis.x` is lateral displacement from the stance centre in metres, positive toward the left foot. `pelvis.y` is height in metres. Use a common local rest frame with +Y up and +Z forward. The ankle and forefoot carriers must be rigid. Positive pitch points the toes down.
- The optional fourth argument overrides each foot's load in multiples of body weight. Negative entries select automatic estimation. Clearance still gates an override. The estimate uses pelvis acceleration, lateral balance, landing speed and pitch. It cannot measure actual force.
- Read `load_cue` for load estimates and `compression` for six dimensionless values in [0, 1], ordered left heel, arch, ball, then right heel, arch, ball. `pitch(side)` returns radians. `carrier(side)` and `carrier(side, true)` return the ankle and forefoot skin transforms from the last successful step.
- `apply_pads()` writes only mapped pad positions. It scales each full-load stroke by compression. The host must limit strokes against the floor and check toe separation if needed. Keep stepping in flight for elastic recovery. Call `reset()` on a teleport or before putting the solver to sleep.
- Check return values before applying outputs. Hierarchy and skin edits trigger revalidation. If a mapped bone or its rest frame changes, create a new instance with the new map.

## Reproduce the checks

Run the [synthetic linkage test](../tests/test_sole_support.gd) from the project root. It creates all bones and binds in memory, including shuffled skin slots and a grouped forefoot.

```sh
godot --headless --path . --script res://tests/test_sole_support.gd
```
