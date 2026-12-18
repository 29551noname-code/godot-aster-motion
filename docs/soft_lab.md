<!-- SPDX-License-Identifier: MIT -->
# Soft Lab

Open [soft_lab.tscn](../demo/soft_lab/soft_lab.tscn) in Godot and press **F6**. The press starts cycling automatically. The sample, press and ribbon use built-in geometry, so the scene needs no imported assets. You can also launch it from the project root.

```sh
godot --path . res://demo/soft_lab/soft_lab.tscn
```

## Try the comparison

1. Hold **Space** or press anywhere on the bench. Watch the teal sample widen as the orange pad yields. Release to see the rebound.
2. Drag **Head travel** to the far right. Press **V** to switch volume conservation on and off at the same head position. The comparison runs both samples continuously with identical displacement, mobility and pad compliance.
3. Press **P** to pause for inspection. Press **A** to resume automatic cycling. The left and right arrows also change the target travel in 5% steps.

The white tick marks the initial 3 mm gap. At full travel, the remaining 12 mm is shared between the gel and the pad. After settling, the readouts should be close to these values.

| Volume lock | Gel compression | Pad deflection | Diameter | Volume retained |
| --- | ---: | ---: | ---: | ---: |
| On | 8.34 mm | 3.66 mm | 69.06 mm | 100.00% |
| Off | 10.81 mm | 1.19 mm | 60.00 mm | 68.20% |

## Follow the data

[The simulation](../demo/soft_lab/simulation.gd) advances at 120 Hz. The scope stores four seconds of solved measurements, sampled at 60 Hz. It starts with a full cycle of history.

- [PatchVolume](../addons/aster_motion/patch_volume.gd) expresses the volume change of an elliptical cylinder using two diameters and a height. With the lock on, the solver refines both diameters while holding the contact height fixed. The display computes volume from the resulting dimensions.
- [PatchSupport](../addons/aster_motion/patch_support.gd) splits inward travel between sample compression and pad deflection. The surface can briefly overshoot its rest position during release.
- [DrapeStrip](../addons/aster_motion/drape_strip.gd) drives the orange travel marker. Its anchor follows the head. A small lateral impulse makes changes in head speed visible. The strip can fold onto the bench and lift away.

This is a reduced mechanical illustration. The dimensions and response settings are illustrative. The model does not predict measured material properties or simulate a dense three-dimensional gel.

Run [the synthetic test](../tests/test_soft_lab.gd) without a display.

```sh
godot --headless --path . --script res://tests/test_soft_lab.gd
```
