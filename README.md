# Aster Motion for Godot

[中文说明](README.zh-CN.md) · [Install the add-on](https://github.com/29551noname-code/godot-aster-motion/releases/latest) · [MIT license](LICENSE)

<table>
<tr>
<td width="68%"><a href="https://raw.githubusercontent.com/29551noname-code/godot-aster-motion/main/docs/showcase/aster-v24-punch.mp4"><img src="docs/showcase/aster-v24-punch.webp" alt="Aster 02 on the left and Remilia Scarlet on the right strike their pads in sync. Each hit lights up a bar." width="720"></a></td>
<td valign="middle" width="32%">
<strong>Connect AI directly to the base rig and choreograph motion in plain language.</strong>
<p>Punch pad comparison · V24</p>
<p>Aster 02 on the left, Remilia Scarlet on the right. Watch three punches, then see the final impact and rebound at quarter speed.</p>
<a href="https://raw.githubusercontent.com/29551noname-code/godot-aster-motion/main/docs/showcase/aster-v24-punch.mp4"><strong>Download the comparison</strong></a><br>
<sub>9.8 s · 1440p60 · MP4</sub>
</td>
</tr>
</table>

This recording uses the V24 workshop’s punch-pad preset. AI and natural language input require a separate integration in the host project.

Aster Motion reads a posed `Skeleton3D` and estimates local surface motion for eight regions on each side of the body. Bend an elbow, change grip or shift weight onto a foot. The add-on returns muscle displacement, sliding, compression and inertial offset. Your rig and animation keep control of the bones.

![A split-color articulated rig with elbow, knee, foot and grip controls next to a live displacement graph](docs/preview.png)

## Try the lab

Open `project.godot` in Godot and press **F5**. Tested with Godot 4.8 stable on Windows. The demo builds its own skeleton and geometry in GDScript.

- Press **Space** to pause, drag the stage to orbit and press **R** to reset.
- Choose **Calf** and **Compression**. Raise the left foot load and leave the right at zero. Only the left trace should rise.
- The preview amplifies displacement **8×**. The graph shows the original values in millimetres.

## Add a character

Copy `addons/aster_motion` into your project. Enable **Aster Motion** in Project Settings → Plugins to add an **AsterMotion3D** node under a skeleton. Its default path points to the parent. In automatic mode, set `contact` and `grip` and connect the `sampled` signal. Adjust process order so the node sees the final pose.

For manual control, preload the script. Call `step()` once after animation and inverse kinematics. This example works on a character with a child named `Skeleton3D`. Replace the three bone names with the ones on your rig.

```gdscript
extends Node3D

const Motion = preload("res://addons/aster_motion/aster_motion_3d.gd")
var motion := Motion.new()
var ready_to_sample := false

func _ready() -> void:
    motion.automatic = false
    add_child(motion)
    ready_to_sample = motion.bind($Skeleton3D, {
        "left_upper_arm": "upper_arm.L",
        "left_forearm": "forearm.L",
        "left_hand": "hand.L",
    })
    if not ready_to_sample:
        push_error(motion.driver.error)

func sample_pose(dt: float, feet: Vector2, hands: Vector2) -> float:
    if not ready_to_sample:
        return 0.0
    var frame := motion.step(dt, feet, hands)
    if frame.is_empty():
        return 0.0
    return frame.muscle[4]  # Left biceps displacement in metres.
```

`feet` and `hands` are normalized inputs in [0, 1]. X is left and Y is right. A missing mapping falls back to a bone with the role's exact name. Provide at least one complete chain. Twist bones between landmarks are fine. A partially matched chain, a reused joint or an invalid hierarchy fails the bind.

| Chain | Roles in parent-to-child order |
| --- | --- |
| Arm | `left_upper_arm`, `left_forearm`, `left_hand` |
| Leg | `left_thigh`, `left_shin`, `left_foot` |
| Right side | Replace `left_` with `right_` |
| Optional references | `chest`, `left_shoulder`, `right_shoulder` |

## Use the output

Each array has 16 slots. Each pair is **left, right** in this order.

| Indices | Region | Indices | Region |
| --- | --- | --- | --- |
| 0–1 | Shoulder | 8–9 | Forearm |
| 2–3 | Upper back | 10–11 | Quadriceps |
| 4–5 | Biceps | 12–13 | Hamstrings |
| 6–7 | Triceps | 14–15 | Calf |

`muscle`, `slide` and `compression` contain scalars in metres. `inertia` contains skeleton-space vectors in metres. The reference frame assumes +Y up and +Z forward. Map the values to a masked shader, blend shapes or a procedural mesh. For example, drive a shape with 4 mm of travel using `clampf(frame.muscle[4] / 0.004, 0.0, 1.0)`. Calibrate each mesh. The signals estimate motion and do not measure biological force.

Use one driver per character. Call `reset()` after teleporting or resuming a suspended character. Rebind after changing the rig. Invalid inputs return an empty frame. Call `motion.driver.advance(dt, feet, hands)` and read `motion.driver.response` directly when you do not need signal delivery or a copied snapshot.

## Reusable modules

- [Phase track](addons/aster_motion/phase_track.gd) interpolates your own row-major control data. Configure with at least two rows. Omit a duplicate terminal frame for loops. Share read-only tracks and keep a separate output buffer per actor.
- [Foot support](addons/aster_motion/foot_support.gd) smooths load transfer, braking and landing. Call `advance(dt, feet, left_share, vertical_speed, horizontal_speed, squat_rate)` and pass its `support` to the motion driver. Speeds use metres per second. Negative vertical speed means descent. A negative share uses the input ratio.
- [Volume patch](addons/aster_motion/volume_patch.gd) builds a cage with two anchors, four free points, twelve edges and four tetrahedra. `measure()` converts solved positions to translation and radial change. Supply your own constraint solver and set `motion.driver.response.simulate_inertia = false` to avoid applying inertia twice.

The add-on ships without character meshes, captured motion, native libraries or a cloth solver. See [the demo](demo/main.gd) for a complete visual consumer.

## Tests

Run these commands from the repository root with Godot on your path.

```sh
godot --headless --editor --quit
godot --headless --script res://tests/test_binding.gd
godot --headless --script res://tests/test_layers.gd
godot --headless --script res://tests/test_volume.gd
godot --headless --quit-after 36
```

The tests cover two rig layouts, state isolation, replay, contact, landing at 30/60/120 Hz, interpolation, cage winding and displacement recovery. The [MIT license](LICENSE) covers this repository's code, procedural example and documentation.

The punch-pad clip and preview show the Aster 02 workshop and the V24 character demo from *绯月宫邸*, an unofficial Touhou Project fan work. Original work by ZUN / Team Shanghai Alice. The MIT license does not cover this footage. The character models and private training project are not included.
