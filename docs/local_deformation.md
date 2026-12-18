# Local deformation and contact

Use these scripts separately or combine them in a physics tick. Each actor needs its own mutable state. Positions and offsets use metres in a common local frame. Time uses seconds.

## Set up once

1. [AuxiliaryMount](../addons/aster_motion/auxiliary_mount.gd) appends translation handles to a neutral skeleton. Give `mount()` a dedicated skin, a single indexed `ArrayMesh` surface with eight weight slots per vertex and no blend shapes, a selection box, and channels with `name`, `parent`, `center`, and `sigma`. Supply centres in skeleton rest space and radii in metres. Each channel needs a donor and an available slot on at least one selected vertex. Mount before generating mesh LODs or binding IK. Colour masking is optional.
2. If a [DeformPalette](../addons/aster_motion/deform_palette.gd) already owns the rig, call `palette.accept_appended(actor.skin)` after each extension. It checks the old hierarchy, rest transforms, and inverse binds before accepting new children. Stop on failure.
3. Configure one [PatchVolume](../addons/aster_motion/patch_volume.gd) per patch. Supply the signed volume polynomial for your geometry as linear rows of three numbers, ordered index triples, and determinant coefficients. Set translation mobility in metres and scale mobility as a fraction. Zero locks an axis.
4. Bind [PatchSupport](../addons/aster_motion/patch_support.gd) to that projector, a plane origin, a unit normal, and sample rows. Each row holds an ID, rest point, column indices, and weights. The rest point sets the reference plane and pressure distribution. Live positions use `origin + sum(weight * basis[column])`. Include any static offset in the input columns. Reconfiguring the projector invalidates its support.

## Advance one tick

1. Apply animation and IK. Advance [CoreResponse](../addons/aster_motion/core_response.gd) with local acceleration in m/s², signed flexion and turn in [−1, 1], and work, brace, and explicit left/right contact in [0, 1]. Use +Y up and +Z forward. Negative air override selects automatic breathing. The eight offsets alternate left and right for the lower wall, central wall, flanks, and lower ribs. Use substeps of at most 0.1 s.
2. Fill the projector with the **fresh free pose** each tick. Each control has four columns, one translation and three axis changes from identity. Fill any extra carrier columns. Call `project()`, then `support.advance(dt, command, compliance)`. A positive command presses inward. Keep its magnitude at or below 0.1 m. The solver squares `compliance` like a translation mobility in metres. Support modifies the same projector. Keep stepping during release until `sleeping()`.
3. Check return values before writing a pose. Pass the final translations to `mount.apply()` in channel order. Apply any relative axis scales separately. Read `evaluate(false)` for the full signed volume error in profile units. `estimated` is a linear approximation. A successful bounded step can leave a residual. The support models one local plane and only the supplied samples.

## Optional ribbon

[DrapeStrip](../addons/aster_motion/drape_strip.gd) simulates a narrow ribbon independently of the skin. Call `configure(sections, length, width)` with 3–64 sections and dimensions in metres. Each tick, call `set_colliders(anchor, starts, ends, radii)` with up to 256 capsules in the same frame. Pass empty arrays to release all contacts. Supply raw radii without a margin.

Call `advance(dt, anchor, direction, width_axis, wind, ground, angular_tip)` with 0 < dt ≤ 0.1 s. Use a nonzero direction and a transverse width axis. Wind contributes acceleration in m/s². Ground is a Y coordinate in metres. Tip twist uses radians. Anchor jumps exceeding 60% of the length reset the curve. Build each of the `sections + 1` mesh rows from `points[i] ± across[i] * half_width(i)`. The solver samples rows against the floor and capsules. It does not check every triangle or model self-contact.

## Run the synthetic examples

Run each command from the project root with Godot on your path. The support example checks a 9 mm push shared between a 6 mm surface displacement and 3 mm support deflection.

```sh
godot --headless --path . --script res://tests/test_patch_volume.gd
godot --headless --path . --script res://tests/test_patch_support.gd
godot --headless --path . --script res://tests/test_core_response.gd
godot --headless --path . --script res://tests/test_auxiliary_mount.gd
godot --headless --path . --script res://tests/test_drape_strip.gd
```


## Blend the edge of a selection

An isolated rectangular selection can leave a sharp line in the skin. To fade the transfer over the last 30 mm on X and Z and 50 mm on Y, pass `Vector3(0.03, 0.05, 0.03)` as the sixth argument of `mount()`. A zero component keeps that axis unchanged. The optional seventh argument, `balanced`, scales overlapping kernels together when they ask for more weight than a donor can spare. It keeps at least 30% of the donor and still respects the slot limit. Default arguments preserve the original ranked allocation. A full vertex has no room for another handle.

[Soft Lab](soft_lab.md) shows the projection, support and ribbon scripts together. See [sole support](sole_support.md) for the optional foot mapping and load response.
