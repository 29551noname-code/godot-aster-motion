# 把接触求解接到另一副骨架

将整个 `addons/aster_motion` 复制到 Godot 项目中。现有的 `AsterMotion3D` 节点仍只读取骨骼。下面三个工具可以按需选用。只有关节求解器会写入骨骼旋转，使用前需要给它接触点和允许的修正量。示例和测试用 Godot 4.8。

| 任务 | 由宿主项目提供 | 返回或写入 |
|---|---|---|
| [手臂或腿避让](../addons/aster_motion/articulated_ik.gd) | 骨名映射、接触点、法向位移、关节转角上限 | 先转动可选的肩带，再协调上臂和肘。腿可省略肩带。保持末端朝向 |
| [摩擦](../addons/aster_motion/friction_anchor.gd) | 同一对表面点的相对位移、法线、接触压缩量 | 切向修正量，超过摩擦限值后允许滑动 |
| [站立平衡](../addons/aster_motion/support_balance.gd) | 分段位置、相对质量、着地状态、左右足底中心和半径 | 左右承重份额、预测重心、支撑范围外的距离和建议平移 |

## 换一副骨架

把下面的代码放在每个角色独有的控制脚本中。使用米、弧度和骨架局部坐标。示例只绑定右臂，骨名替换为模型里实际的名称。肩带可选，链中间可以有扭转骨。骨名映射和原有形变驱动共用相同的键。

```gdscript
const ContactIK = preload("res://addons/aster_motion/articulated_ik.gd")
var ik := ContactIK.new()
var controls := []

func setup(rig: Skeleton3D) -> bool:
    if not ik.bind(rig, {
        "right_upper_arm": "UpperArm.R",
        "right_forearm": "ForeArm.R",
        "right_hand": "Hand.R"
    }):
        push_warning(ik.binding_error)
        return false
    controls.resize(rig.get_bone_count())
    return true

func before_animation(rig: Skeleton3D):
    ik.restore(rig, controls)

func after_animation(rig: Skeleton3D, point: Vector3, push: Vector3):
    for i in rig.get_bone_count():
        controls[i] = rig.get_bone_pose_rotation(i)
    return ik.solve_limb(rig, controls, ContactIK.Limb.RIGHT_ARM,
        point, push, true, false, 0.14)
```

1. 绑定后，每帧先调用 `before_animation` 还原上一帧的增量，再计算动画、步态和手脚目标。若已经有逐骨旋转数组，可直接传入，省去复制。
2. 碰撞检测得到前臂接触点和需要退出的位移后，调用 `after_animation`。`distal=true` 表示接触点在第二段骨骼上。若约束手掌上的点且手腕朝向固定，应传手腕位置作为力臂。传入 `pin=true` 可保持手腕或脚踝位置，只允许整条链绕两端连线转动。
3. 重新测量间隙。单次修正有角度限制，靠近直肘、直膝或锁定端点时可能没有可行方向。返回值仅表示本次是否写入修正。需要重复求解时，用新的接触点和残余位移，并控制每帧总转角。
4. 更换骨架前先在原骨架上调用 `restore`。每个角色单独持有求解器，骨骼拓扑变化后重新 `bind`。根节点非均匀缩放要先在资产端处理。

## 让接触延续到下一帧

对每一对持续接触的表面点分别创建一个 `ContactPair` 和一个 `FrictionAnchor`。法线、相对位置和修正都使用同一个坐标系。法向求解传 `Vector3.ZERO` 作为 separation，可避免旧摩擦量叠加。

```gdscript
var pair = preload("res://addons/aster_motion/contact_pair.gd").new()
var anchor = preload("res://addons/aster_motion/friction_anchor.gd").new()

func patch(dt: float, relative: Vector3, normal: Vector3, gap: float, cap: float) -> Vector3:
    var stop = pair.solve(dt, Vector3.ZERO, normal, 1.0, gap, cap)
    return stop + anchor.solve(dt, relative, normal, pair)
```

`gap` 是带符号间隙，穿透取负。`cap` 是沿法线最多允许靠近的距离。实际接触后固定两侧的局部表面点，每帧用姿势变换得到它们的位置差 `relative`。每帧改选最近点会把切向漂移一起抹掉。松开、瞬移、换装和切换接触对时调用两个实例的 `reset()`。

## 平衡与成本

用 `SupportBalance.center(points, masses)` 估计重心，再调用 `advance(dt, center, left, right, contact, radii)`。位置使用 Y 轴向上的同一坐标系，地面为 XZ 平面。离地时将两脚接触量设为零。读取 `share` 分配承重，把 `shift` 的一小部分转换成受限的腰部转角，重新检查手与衣物的间隙。支撑范围由椭圆足印估算，承重份额不等于实测力。

远处可停用精细求解。模型比例、关节活动范围、服装厚度、碰撞形状和最终蒙皮都由项目提供。首次复用时建议同时检查原动作的偏移量与表面交叉，保留未修正姿势作对照。

## 在独立项目运行检查

在压缩包解压后的项目根目录执行以下命令。测试脚本临时创建合成骨架和接触序列，无需外部模型。

```sh
godot --headless --path . --script res://tests/test_articulated_ik.gd
godot --headless --path . --script res://tests/test_friction_anchor.gd
godot --headless --path . --script res://tests/test_support_balance.gd
```

测试包含不同臂长、旋转父骨、骨名变化、额外扭转骨、重新绑定、固定端点、摩擦滑动与释放、单脚支撑和失去支撑。F5 运行原有分层形变实验台，接触相关检查使用上面的独立脚本。
