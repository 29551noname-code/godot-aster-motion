# Breathing and pose · 呼吸与姿势

[BreathCycle](../addons/aster_motion/breath_cycle.gd) gives one actor a continuous breathing clock. [BreathMount](../addons/aster_motion/breath_mount.gd) adds reversible translations to the animated chest, neck and collarbones. The same `air` value can drive [CoreResponse](../addons/aster_motion/core_response.gd). The outputs are animation controls in metres and radians.

## Bind once, restore every step

Keep a separate cycle and mount for each skeleton. Only the chest is required. Pass `-1` for an omitted neck or for both collarbones. Every additional bone must descend from the chest. Use a right-handed, orthonormal basis to map +Y up and +Z forward into your skeleton and a positive number of skeleton units per metre.

```gdscript
extends RefCounted

const Cycle = preload("res://addons/aster_motion/breath_cycle.gd")
const Mount = preload("res://addons/aster_motion/breath_mount.gd")
const Core = preload("res://addons/aster_motion/core_response.gd")
var cycle := Cycle.new()
var mount := Mount.new()
var core := Core.new()

func bind_actor(rig: Skeleton3D) -> bool:
    return mount.bind(rig, rig.find_bone("chest"), rig.find_bone("neck"),
        rig.find_bone("left_shoulder"), rig.find_bone("right_shoulder"))

# Call before evaluating animation, IK and any other base-pose writers.
func begin_pose() -> bool:
    return mount.restore()

# Call once when the new base pose is ready.
func finish_pose(dt: float, work: float, tension: float, control := -1.) -> bool:
    if not cycle.advance(dt, work, control, tension):
        return false
    if not core.advance(dt, work, 0., 0., tension, Vector3.ZERO, Vector2.ZERO, cycle.air):
        return false
    return mount.apply(cycle)
```

Run `begin_pose()` before the animation writes the next pose. After animation, run `finish_pose()`. Call `mount.restore()` before removing the controller or changing the skeleton. A stale binding rejects writes. Inspect `mount.error` if binding or pose application fails. To drive surface deformation, map `core.offsets` to your own handles. Avoid applying the same motion through two controllers.

Use a simulation interval greater than 0 and at most 0.1 seconds. Subdivide longer frames. Keep `work` and `tension` between 0 and 1. A negative `control` follows the oscillator. A value from 0 to 1 sets a target filling fraction. Set it back to a negative value for a smooth return to the continuing rhythm.

## 中文接入

每个角色各持有一个呼吸时钟和挂载器。将示例中的骨名改成自己骨架的名称。胸骨必填，颈骨可省略，左右锁骨应成对传入。省略时传 `-1`，其余骨骼都要位于胸骨下方的层级中。默认采用右手坐标系，Y 轴向上，Z 轴朝前，长度以米为单位。骨架方向不同时，用 `bind` 的最后两个参数指定正交基和每米单位数。

每步先调用 `begin_pose()` 还原上一帧偏移，再计算动画和逆向运动学，最后调用 `finish_pose()`。将 `cycle.air` 作为最后一个参数传给 `CoreResponse.advance()`，胸廓和躯干表面即可使用同一呼吸信号。表面位移保存在 `core.offsets`，映射到角色的局部控制点后才会显示。停用控制器或改变骨架之前先调用 `mount.restore()`。

每步时长须大于 0 秒且不超过 0.1 秒。较长帧应拆成多个模拟步。运动强度 `work` 和收紧程度 `tension` 的范围为 0 到 1。`control` 为负时自动呼吸，设为 0 到 1 可以模拟主动吸气或呼气。改回负值后会平滑回到当前节奏。控制参数仅用于动画。

## Run the [synthetic test](../tests/test_breath.gd)

```sh
godot --headless --script res://tests/test_breath.gd
```
