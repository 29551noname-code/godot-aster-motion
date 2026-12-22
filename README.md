# Aster Motion for Godot

[中文说明](README.zh-CN.md) · [V24 demo project](https://github.com/29551noname-code/godot-aster-motion/releases/download/v0.3.0-preview.3/aster-motion-0.3.0-preview.3.zip) · [Add-on only](https://github.com/29551noname-code/godot-aster-motion/releases/download/v0.3.0-preview.3/aster-motion-addon-0.3.0-preview.3.zip) · [Release notes](https://github.com/29551noname-code/godot-aster-motion/releases/tag/v0.3.0-preview.3) · [MIT license](LICENSE)

Walk three steps while waving, turn and jump. Aster Motion turns cues into skeletal poses and movement signals. Reuse the sequence on another rig, then fit the contact points to the new character.

[Try the local JSON API](agent/README.md) · [Run the tests without a character model](#tests)

[TouhouTravel v0.31.0](https://github.com/chengtaoqu97-gif/touhoutravel/releases/tag/v0.31.0) uses Aster Motion for breathing, idle poses and gaze. Its [runtime adapter](https://github.com/chengtaoqu97-gif/touhoutravel/blob/v0.31.0/godot/scripts/player/aster_actor.gd#L225-L255) shows how to blend those signals as a character starts moving. The project also publishes an [integration test](https://github.com/chengtaoqu97-gif/touhoutravel/blob/v0.31.0/tests/aster_motion_integration.gd).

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
<tr>
<td width="68%"><a href="https://github.com/29551noname-code/godot-aster-motion/releases/download/v0.3.0-preview.3/aster-v24-balcony.mp4"><img src="docs/showcase/aster-v24-balcony.webp" alt="Remilia sways on a balcony. A close-up shows both palms and fingertips moving with her sash." width="720"></a></td>
<td valign="middle" width="32%">
<strong>Balcony sway · Hands on fabric</strong>
<p>At four seconds the camera moves in. Watch how both palms and fingertips follow the sash as Remilia turns.</p>
<a href="https://github.com/29551noname-code/godot-aster-motion/releases/download/v0.3.0-preview.3/aster-v24-balcony.mp4"><strong>Download the original video</strong></a><br>
<sub>12 s · 1080p72 · MP4</sub>
</td>
</tr>
</table>

The punch comparison uses the V24 workshop’s training preset. The balcony scene includes hand and clothing adjustments specific to this character. The public demos run offline with procedural rigs and meshes.

## Make the character wave twice

Open the demo’s `project.godot` in Godot 4.5.1 or 4.8 on Windows. Open [Motion preview](demo/score_preview.tscn) and press **F6**.

Paste **看向镜头，挥两次手，鞠躬** and press **Ctrl + Enter**. The character faces the camera, waves twice and bows. Press **Space** to pause, then use **←** and **→** to step through the motion.

<details>
<summary>Show the cue editor and timeline</summary>

![Procedural character preview with a command field and a timeline](docs/score-preview.png)

</details>

The preview understands a [built-in set of Chinese cues](docs/motion-score.zh-CN.md). For free-form input, give your own language model the [JSON request schema](agent/request.schema.json). Run `validate` in the [local API](agent/README.md) and let your game decide which actions to play.

## Preview a sequence from the command line

Run this [example request](agent/examples/walk.json) from the project root. It previews three strides with a left-hand wave, a 90° right turn and one jump at 60 Hz. The final sample should report `motor.jumps` equal to 1.

```sh
godot --headless --no-header --script res://agent/cli.gd -- --request agent/examples/walk.json
```

On Windows, use the [stdin pipe example](agent/README.md) for model output. Redirecting a regular file into `--stdin` can report `too_large` at end of file.

## Reuse motion across rigs in V24

[0.3.0-preview.3](https://github.com/29551noname-code/godot-aster-motion/releases/tag/v0.3.0-preview.3) records poses using 54 anatomical roles. Your rig can keep its extra helper bones. [Bind the new skeleton and replay a sequence](docs/retarget.md) to check turns, foot placement and hand contact.

- `MotionQueue` waits for a landing or stride boundary before switching actions. The game sets the clock.
- `MotionDigits.relax()` gives idle fingers a gentle curl. Your controller takes over for gestures, grips and contact.
- `FittedPatch` models a small surface with three control points. `PracticeCues` supplies five sets of training inputs. `PracticePad` registers hits from contact with the target.

See the [changelog](CHANGELOG.md) for test coverage. Adjust collision shapes and fingertip contact points to fit your character and clothing.

## Aster 02 · The third punch

<table>
<tr>
<td width="46%"><a href="docs/preview.png"><img src="docs/preview.png" alt="Aster 02 holds one hand up and drives the other into a padded target on sliding rails." width="460"></a></td>
<td width="54%" valign="middle">

At frame 237 the pad reaches peak compression. Watch the slow replay. The foam starts to spring back while the carriage is still moving away.

[PracticePad](addons/aster_motion/practice_pad.gd) tracks foam compression and carriage travel separately. The [contact test](tests/test_fitted_patch.gd) checks hits and misses.

</td>
</tr>
</table>

## Connect your character

Copy [`addons/aster_motion`](addons/aster_motion) and its license into your project. Enable **Aster Motion** in Project Settings → Plugins. Add **AsterPerformer3D** under `Skeleton3D` and set `autoplay` or call `say()`. After animation and inverse kinematics run, **AsterMotion3D** can sample the final pose to estimate muscle displacement, sliding, compression and inertia.

| Task | Guide |
| --- | --- |
| Coordinate turns, gaze and fingertips on a garment edge | [Hands and seams (中文)](docs/seam-turn.zh-CN.md) |
| Mix expressions with two-hand contact and standing poses | [Performance rig (中文)](docs/performance-rig.zh-CN.md) |
| Limit sliding, transfer weight and brake | [Contact IK (中文)](docs/contact-rig.zh-CN.md) · [Locomotion (中文)](docs/locomotion.zh-CN.md) · [Foot support](docs/sole_support.md) |
| Share a breathing cycle across the chest, neck and collarbones | [Breathing and pose](docs/breath.md) |
| Fit helper bones, predict contact and apply surface offsets | [Rig integration (中文)](docs/aster21.zh-CN.md) · [Local deformation](docs/local_deformation.md) |

<details>
<summary>Bone mapping, GDScript example and 16 output channels</summary>

The default path for **AsterMotion3D** points to the parent. In automatic mode, set `contact` and `grip` and connect the `sampled` signal. Adjust process order so the node sees the final pose.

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

Each array has 16 slots. Each pair is **left, right** in this order.

| Indices | Region | Indices | Region |
| --- | --- | --- | --- |
| 0–1 | Shoulder | 8–9 | Forearm |
| 2–3 | Upper back | 10–11 | Quadriceps |
| 4–5 | Biceps | 12–13 | Hamstrings |
| 6–7 | Triceps | 14–15 | Calf |

`muscle`, `slide` and `compression` contain scalars in metres. `inertia` contains skeleton-space vectors in metres. The reference frame assumes +Y up and +Z forward. Map the values to a masked shader, blend shapes or a procedural mesh. For example, drive a shape with 4 mm of travel using `clampf(frame.muscle[4] / 0.004, 0.0, 1.0)`. Calibrate each mesh. The signals estimate motion and do not measure biological force.

Use one driver per character. Call `reset()` after teleporting or resuming a suspended character. Rebind after changing the rig. Invalid inputs return an empty frame. Call `motion.driver.advance(dt, feet, hands)` and read `motion.driver.response` directly when you do not need signal delivery or a copied snapshot.

</details>

<details>
<summary>Standalone modules for phase sampling, foot support and volume</summary>

- [Phase track](addons/aster_motion/phase_track.gd) interpolates your own row-major control data. Configure with at least two rows. Omit a duplicate terminal frame for loops. Share read-only tracks and keep a separate output buffer per actor.
- [Foot support](addons/aster_motion/foot_support.gd) smooths load transfer, braking and landing. Call `advance(dt, feet, left_share, vertical_speed, horizontal_speed, squat_rate)` and pass its `support` to the motion driver. Speeds use metres per second. Negative vertical speed means descent. A negative share uses the input ratio.
- [Volume patch](addons/aster_motion/volume_patch.gd) builds a cage with two anchors, four free points, twelve edges and four tetrahedra. `measure()` converts solved positions to translation and radial change. Supply your own constraint solver and set `motion.driver.response.simulate_inertia = false` to avoid applying inertia twice.

Supply your own character mesh, bone map and collision calibration. The ribbon constraints model a strip of cloth. See [the demo](demo/main.gd) for a complete visual consumer.

</details>

## Inspect contact frame by frame

Open [Palm contact](demo/contact_lab.tscn) in the full project and press **F6**. The blue trace rises before the palms touch. The orange trace shows applied load. Follow the green trace after release to see the surface recover. Press **Space** to pause, step with **←** and **→**, or drag the timeline.

![Two palm sections meet above a timeline of predicted risk, load and surface compression](docs/contact-preview.png)

The [scene script](demo/contact_lab.gd) sets up 17 body segments and resolves one symmetric contact along a single axis. It passes the load to the add-on and plots three response layers. Values use a normalized scale. The demo precomputes 150 samples at 60 Hz and replays them at quarter speed.

<details>
<summary>Press F5 to compare left and right foot loads</summary>

Open `project.godot` in Godot and press **F5**. Use Godot 4.5.1 or 4.8 stable on Windows. The demo builds its own skeleton and geometry in GDScript.

- Press **Space** to pause, drag the stage to orbit and press **R** to reset.
- Choose **Calf** and **Compression**. Raise the left foot load and leave the right at zero. Only the left trace should rise.
- The preview amplifies displacement **8×**. The graph shows the original values in millimetres.

</details>

<details>
<summary>Press and release a sample in Soft Lab</summary>

Press a spring-loaded cylinder in [Soft Lab](docs/soft_lab.md). Hold **Space**, toggle volume preservation with **V**, and watch the diameter and the two displacement traces. All sample geometry is generated locally. The [local deformation guide](docs/local_deformation.md) covers adding translation handles, cue-driven torso motion, signed volume projection, contact sharing and ribbon constraints. The [sole guide](docs/sole_support.md) explains how to adapt the support signal to a different skeleton.

![Soft Lab shows a compressed test cylinder, a hanging indicator and the displacement traces](docs/press-sample.png)

The example uses animation parameters. Calibrate them for your own assets.

</details>

## Tests

From a source checkout, use Python 3.9+ and Godot 4.5.1 or 4.8 to check the local API, rig transfer, action playback and contact. The [runner](tools/check_release.py) also sends the walking example through the CLI. It uses only the Python standard library and procedural fixtures.

```sh
python tools/check_release.py
python tools/check_release.py --all
```

The first command should print `5/5 checks passed`. Look for one jump and a yaw of −1.570796 radians at frame 266. Use `--all` for every headless test plus the CLI example. Run the [pixel test](tests/test_material_response.gd) separately with a display. If Godot is outside your PATH, add `--godot "/path/to/godot"`. Each check times out after 90 seconds by default. Use `--timeout 180` on slower machines.

To check a release before publishing, run the command below from the matching source checkout. Replace the two paths with your local ZIPs. Each `--archive` compares the files under `addons/aster_motion/` with the checkout, including the license. It reads the ZIP in place and ignores the demo project outside that directory.

```sh
python tools/check_release.py --archive path/to/addon.zip --archive path/to/demo.zip
```

For the V24 demo ZIP or a Godot-only setup, run individual tests from the project root.

```sh
godot --headless --script res://tests/test_motion_retarget.gd
godot --headless --script res://tests/test_action_catalog.gd
godot --headless --script res://tests/test_fitted_patch.gd
```

<details>
<summary>More headless tests and the display-dependent pixel test</summary>

Run these commands from the repository root with Godot on your path.

```sh
godot --headless --editor --quit
godot --headless --script res://tests/test_agent.gd
godot --headless --script res://tests/test_breath.gd
godot --headless --script res://tests/test_binding.gd
godot --headless --script res://tests/test_contact_lab.gd
godot --headless --script res://tests/test_kinetic_biped.gd
godot --headless --script res://tests/test_deform_palette.gd
godot --headless --script res://tests/test_performer.gd
godot --headless --script res://tests/test_motion_rig.gd
godot --headless --script res://tests/test_layers.gd
godot --headless --script res://tests/test_volume.gd
godot --headless --script res://tests/test_articulated_ik.gd
godot --headless --script res://tests/test_friction_anchor.gd
godot --headless --script res://tests/test_support_balance.gd
godot --headless --script res://tests/test_whole_body_reach.gd
godot --headless --script res://tests/test_momentum_balance.gd
godot --headless --quit-after 36
```

The tests cover agent requests, breathing and pose restoration, two rig layouts, state isolation, replay, contact, landing at 30/60/120 Hz, interpolation, cage winding and displacement recovery. The pixel test requires a display. Run `godot --script res://tests/test_material_response.gd` with rendering enabled.

</details>

## Contribute

[Open an issue](https://github.com/29551noname-code/godot-aster-motion/issues) or [send a pull request](https://github.com/29551noname-code/godot-aster-motion/pulls). For clipping or sudden pose changes, include the Godot version, steps to reproduce and the first affected frame. A small procedural rig helps others reproduce the problem. Include the relevant test results with a fix and keep private character assets local.

## License and footage

The [MIT license](LICENSE) covers the code, procedural examples and documentation. The punch still, videos and animated previews show the Aster 02 workshop and *绯月宫邸* V24, an unofficial Touhou Project fan work. Original work by ZUN / Team Shanghai Alice. The MIT license excludes these images and videos. The character models and training project remain private.
