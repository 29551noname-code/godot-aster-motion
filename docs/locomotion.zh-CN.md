# 在急停、转身和站姿动作间保持接触

这三个模块由角色脚本调用。每个角色各建一组实例。长度单位为米，时间用秒，角度用弧度。涉及地面的计算使用 Y 轴向上的参考系。示例节点 `AsterMotion3D` 仍只读骨骼。

## 同一帧的处理顺序

1. 动画前撤销上帧的附加姿势，更新移动、接触和动作目标。记录支撑脚和自由脚。遇到瞬移、切换骨架、浮空或长帧时清除旧接触。
2. 根据当前姿势和目标更新脚步。承重脚先保持原落点，摆动脚落下后再移动另一只。用 [WholeBodyReach](../addons/aster_motion/whole_body_reach.gd) 检查四肢是否能到达目标。将根部偏移和躯干倾斜写到自己的骨架，再执行两条腿和两条手臂的逆向运动学。
3. 在切换时调用 [PoseTransition](../addons/aster_motion/pose_transition.gd) 混合局部旋转，传入接触修正前的姿势。每帧使用相同的骨骼顺序。排除固定的脚和握点。切换开始的那一帧传 true，后续传 false。过渡完成后直接用当前目标，避免产生持续滞后。
4. 从世界位置和速度求[动态平衡](../addons/aster_motion/momentum_balance.gd)。把已有俯仰和侧倾作为输入，只应用还需要补的部分。最后执行固定握点、表面防穿透、衣料以及[接触和形变](contact-rig.zh-CN.md)。

## 用四个端点检查可达性

四个起点依次是左髋、右髋、左肩、右肩。目标顺序是左踝、右踝、左腕、右腕。每条链的可达长度取静止时两段骨骼的长度之和，减去少量屈曲余量。所有点使用同一参考系。

```gdscript
var reach = preload("res://addons/aster_motion/whole_body_reach.gd").new()

func evaluate(roots: PackedVector3Array, targets: PackedVector3Array,
        lengths: PackedFloat32Array, spine: Vector3, desired: Vector3) -> Vector3:
    var weights = Vector4(1, 1, 0.8, 0.8)
    if not reach.solve(roots, targets, lengths, weights,
            spine, desired, 0.015, 0.026, true):
        return Vector3.ZERO
    if reach.foot_residual > 0.0002:
        return Vector3.ZERO
    return reach.offset
```

最后的 true 表示手部目标与骨盆一起平移，例如手提随身携带的织物。固定扶手等世界目标传 false。脚部权重大于零表示该踝受可达范围约束，双足均为零时跳过。手部权重连续变化。输出的 `offset` 是根部平移量，`lean` 是脊柱旋转向量，`foot_residual` 和 `hand_residual` 分别给出单条链剩余超伸的最大值。达到角度上限仍够不到时，宿主可以先放松手部目标。

`plant` 接收起止变换、时间、启动延迟、持续时间和抬脚高度。`swing_clearance` 估计直线摆步是否靠近支撑脚，返回建议的绕行向量。乘上起止为零的平滑权重后加到脚部目标。`keep_pivot` 根据鞋底实际接触点抵消脚踝偏航引起的水平滑动。鞋底厚度、接触点和服装厚度需按资产测量。

## 验证

在解压的项目根目录执行以下命令。合成检查覆盖四肢可达范围、端点优先级、切换中断、支撑点、绕行、身体比例、转弯和停止。

```sh
godot --headless --path . --script res://tests/test_whole_body_reach.gd
godot --headless --path . --script res://tests/test_momentum_balance.gd
```

换模型后仍需检查实际蒙皮、落脚和抓握。可达性求解只使用骨长和目标约束，不会自动读取碰撞网格或生成衣料。