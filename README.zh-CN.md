# Aster Motion · Godot 角色动作插件

[English](README.md) · [下载插件](https://github.com/29551noname-code/godot-aster-motion/releases/latest) · [MIT 许可证](LICENSE)

Aster Motion 读取角色当前的骨骼姿势、脚底承重和握力，估计左右各八个部位的肌肉起伏、表层滑移、局部受压和惯性位移。动画和逆向运动学继续控制骨骼。你可以把结果交给着色器、形态键或程序网格。

![实验台左侧是双色骨架，右侧是屈肘、屈膝、脚底承重、握力和位移曲线](docs/preview.png)

## 先试一下

用 Godot 打开仓库根目录的 `project.godot`，按 **F5**。示例用代码生成骨架和模型，已在 Windows 的 Godot 4.8 stable 上验证。

1. 按空格暂停循环。拖动舞台旋转视角，按 **R** 复位。
2. 在右侧两个下拉框中选 **Calf** 和 **Compression**，分别代表小腿和受压位移。
3. 把右边的 **Foot load** 降到零，调高左侧承重。青色曲线应升高，橙色曲线应接近零。

模型预览把位移放大 **8 倍**，方便看出细微变化。曲线和数字仍以毫米显示原始位移。示例中的左右指角色的左右。

## 接入已有角色

将 `addons/aster_motion` 复制到项目，在项目设置的插件页启用 **Aster Motion**。把 **AsterMotion3D** 加到 `Skeleton3D` 下，或设置 `skeleton_path` 指向骨架。自动模式下更新 `contact` 和 `grip`，监听 `sampled` 信号。确认插件读取的是当前帧最终姿势。

手动模式下先设 `automatic = false`，再添加节点，调用 `bind()`。动画和逆向运动学完成后，每帧调用一次 `step()`。完整可运行的用法见 [实验台脚本](demo/main.gd)。下面的函数接收一个手动模式的节点和目标骨架。

```gdscript
func bind_left_arm(motion, rig: Skeleton3D) -> bool:
    return motion.bind(rig, {
        "left_upper_arm": "upper_arm.L",
        "left_forearm": "forearm.L",
        "left_hand": "hand.L",
    })

func update_shape(motion, dt: float, support: Vector2, grip: Vector2) -> float:
    var frame: Dictionary = motion.step(dt, support, grip)
    if frame.is_empty():
        return 0.0
    # 假设当前模型的左侧肱二头肌形态键满幅是 4 毫米
    return clampf(frame.muscle[4] / 0.004, 0.0, 1.0)
```

将映射右边的骨名换成自己骨架上的名字。未填写的映射键会按同名骨骼查找。至少需要一条完整的链，允许中间有扭转骨。发现缺失关节、重复关节或层级错误时，查看 `motion.driver.error`。

| 骨链 | 从父级到子级的映射键 |
| --- | --- |
| 左臂 | `left_upper_arm`、`left_forearm`、`left_hand` |
| 左腿 | `left_thigh`、`left_shin`、`left_foot` |
| 右侧 | 把前缀 `left_` 换成 `right_` |
| 可选参考骨 | `chest`、`left_shoulder`、`right_shoulder` |

脚底承重和握力都用 `Vector2`，x 表示左侧，y 表示右侧。输入范围是 0 到 1。四组输出各有 16 个通道，偶数为左，奇数为右。

| 下标 | 部位 | 下标 | 部位 |
| --- | --- | --- | --- |
| 0–1 | 肩部 | 8–9 | 前臂 |
| 2–3 | 上背 | 10–11 | 股四头肌 |
| 4–5 | 肱二头肌 | 12–13 | 大腿后侧 |
| 6–7 | 肱三头肌 | 14–15 | 小腿 |

`muscle`、`slide`、`compression` 为米制标量。`inertia` 为骨架空间的米制向量。默认 +Y 向上，+Z 向前。各模型需要自行标定蒙皮和形态键权重。位移用于动画表现，不能据此推算人体受力。

每个角色使用独立实例。瞬移、远景停算后恢复时调用 `reset()`，换骨架后重新绑定。输入无效时 `step()` 返回空字典。若无需信号或逐帧快照，可调用 `motion.driver.advance(dt, support, grip)`，成功后直接读取 `motion.driver.response`。

## 能单独使用的模块

- [相位采样](addons/aster_motion/phase_track.gd) 读取按帧排列的浮点数组。至少提供两帧。循环动作去掉重复尾帧。多个角色可共享只读数据，各自保留输出缓冲区。
- [双足承重](addons/aster_motion/foot_support.gd) 平滑处理换脚、急停和落地。调用 `advance(dt, feet, left_share, velocity_y, speed, squat_rate)`，再把 `support` 传给角色节点。垂直速度向下为负，单位为米每秒。双脚着地时可指定左脚承重比例，负值表示按输入比例分配。
- [局部体积代理](addons/aster_motion/volume_patch.gd) 生成两个锚点、四个自由点、十二条边和四个四面体。将外部求解器的结果传给 `measure()` 读取局部平移和半径变化。若由外部求解惯性，设 `motion.driver.response.simulate_inertia = false`，避免叠加。

插件包只包含通用 GDScript 和许可证。角色资产、动作数据、原生物理引擎和布料求解器由项目自行提供。完整仓库另有原创示例和[测试命令](README.md#tests)。
