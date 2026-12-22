# Aster Motion · Godot 角色动作插件

[English](README.md) · [下载 V24 示例工程](https://github.com/29551noname-code/godot-aster-motion/releases/download/v0.3.0-preview.3/aster-motion-0.3.0-preview.3.zip) · [只下载插件](https://github.com/29551noname-code/godot-aster-motion/releases/download/v0.3.0-preview.3/aster-motion-addon-0.3.0-preview.3.zip) · [版本说明](https://github.com/29551noname-code/godot-aster-motion/releases/tag/v0.3.0-preview.3) · [MIT 许可证](LICENSE)

让角色走三步，边走边挥手，再转身起跳。Aster Motion 把动作口令转成骨骼姿势和移动信号。换一个角色时，可以沿用同一段动作，再按新骨架调整接触位置。

[接入本地 JSON 接口](agent/README.md#中文快速接入) · [不用角色模型运行测试](#测试和贡献)

[《幻想乡巡游》v0.31.0](https://github.com/chengtaoqu97-gif/touhoutravel/releases/tag/v0.31.0) 用 Aster Motion 控制呼吸、待机姿势和视线。[接入代码](https://github.com/chengtaoqu97-gif/touhoutravel/blob/v0.31.0/godot/scripts/player/aster_actor.gd#L225-L255)展示了角色起步时怎样降低待机动作的权重，同时保留呼吸和眼动。项目也公开了[集成测试](https://github.com/chengtaoqu97-gif/touhoutravel/blob/v0.31.0/tests/aster_motion_integration.gd)。

<table>
<tr>
<td width="68%"><a href="https://raw.githubusercontent.com/29551noname-code/godot-aster-motion/main/docs/showcase/aster-v24-punch.mp4"><img src="docs/showcase/aster-v24-punch.webp" alt="左侧是 Aster 02 公模，右侧是蕾米莉亚。两边同步出拳，命中时下方的短条依次亮起。" width="720"></a></td>
<td valign="middle" width="32%">
<strong>让 AI 直接对接公模，用自然语言编排动作。</strong>
<p>拳靶对照 · V24</p>
<p>左边是 Aster 02 公模，右边是蕾米莉亚。看完三拳，再用四分之一速度看重拳触靶和回弹。</p>
<a href="https://raw.githubusercontent.com/29551noname-code/godot-aster-motion/main/docs/showcase/aster-v24-punch.mp4"><strong>下载对比视频</strong></a><br>
<sub>9.8 s · 1440p60 · MP4</sub>
</td>
</tr>
<tr>
<td width="68%"><a href="https://github.com/29551noname-code/godot-aster-motion/releases/download/v0.3.0-preview.3/aster-v24-balcony.mp4"><img src="docs/showcase/aster-v24-balcony.webp" alt="蕾米莉亚在阳台上轻摆身体。镜头推近，展示掌心和手指如何随腰带移动。" width="720"></a></td>
<td valign="middle" width="32%">
<strong>阳台轻摆 · 掌指贴合</strong>
<p>第 4 秒，镜头推近腰带。留意身体转向时，两只手的掌心和指尖怎样跟着衣料移动。</p>
<a href="https://github.com/29551noname-code/godot-aster-motion/releases/download/v0.3.0-preview.3/aster-v24-balcony.mp4"><strong>下载阳台原片</strong></a><br>
<sub>12 s · 1080p72 · MP4</sub>
</td>
</tr>
</table>

拳靶对照使用 V24 工坊的「拳靶训练」预设。阳台片段展示《绯月宫邸》针对角色手型和服装做的适配。公开示例用代码生成骨架和模型，下载后可离线运行。

## 先让角色挥两次手

用 Windows 版 Godot 4.5.1 或 4.8 打开示例工程的 `project.godot`。打开[动作预览](demo/score_preview.tscn)，按 **F6**。

输入 **看向镜头，挥两次手，鞠躬**，按 **Ctrl + Enter** 播放。按空格暂停，用左右键逐帧查看。

<details>
<summary>查看动作口令和时间线界面</summary>

![关节人偶的动作输入框、播放时间线和接触检查](docs/score-preview.png)

</details>

预览窗口能识别[内置口令](docs/motion-score.zh-CN.md)。要用自己的语言模型编排动作，可以让模型按[请求格式](agent/request.schema.json)输出 JSON，用[本地动作接口](agent/README.md)的 `validate` 检查，再由游戏决定是否执行。

## 从自然语言到动作序列

下面的例子使用一份[现成的动作指令](agent/examples/walk.json)。在工程根目录运行命令，以 60 Hz 预览三步行走、左手挥动、右转 90° 和起跳。最后一帧的 `motor.jumps` 应为 1。

```sh
godot --headless --no-header --script res://agent/cli.gd -- --request agent/examples/walk.json
```

Windows 下接收模型输出时请使用[匿名管道示例](agent/README.md)。将普通文件直接重定向给 `--stdin`，可能在文件末尾误报 `too_large`。

## V24 的动作迁移与接触

[0.3.0-preview.3](https://github.com/29551noname-code/godot-aster-motion/releases/tag/v0.3.0-preview.3) 按 54 个标准骨骼部位记录姿势。换骨架时可以保留辅助骨。按照[动作迁移与回放指南](docs/retarget.zh-CN.md)绑定新骨架，再回放原来的动作，检查转向、落脚和手部接触。

- `MotionQueue` 在落地或完成一步时衔接下一段动作，游戏统一推进时间。
- `MotionDigits.relax()` 让空闲手指从食指到小指逐渐弯曲。抓握、触碰和演奏时，由动作控制器接管。
- `FittedPatch` 用三个控制点模拟一小片表面的形变和恢复。`PracticeCues` 提供五组练习输入，`PracticePad` 按实际接触判定拳靶命中。

[版本记录](CHANGELOG.md)列出了测试范围。换上自己的角色后，仍需标定碰撞体、手指和衣料接触点。

## Aster 02 · 第三拳命中

<table>
<tr>
<td width="46%"><a href="docs/preview.png"><img src="docs/preview.png" alt="Aster 02 一手护在面前，另一拳压住靶垫，靶架向后滑动。" width="460"></a></td>
<td width="54%" valign="middle">

第 237 帧，第三拳把靶垫压到最深。继续看慢放，靶架还在后退，靶垫已经开始回弹。

[拳靶脚本](addons/aster_motion/practice_pad.gd)分别计算靶垫压缩量和靶架位移。你可以用[接触测试](tests/test_fitted_patch.gd)检查命中和打空。

</td>
</tr>
</table>

## 把动作接到自己的角色上

把 [`addons/aster_motion`](addons/aster_motion) 和其中的许可证复制到自己的项目，在项目设置中启用 **Aster Motion**。将 **AsterPerformer3D** 添加到 `Skeleton3D` 下，填写 `autoplay` 或调用 `say()`。动画和逆向运动学完成后，用 **AsterMotion3D** 读取最终姿势，估计肌肉起伏、表层滑移、受压和惯性位移。

| 要调整的动作 | 对应指南 |
| --- | --- |
| 转身、注视、指腹贴住衣缘 | [手指与衣缘接触](docs/seam-turn.zh-CN.md) |
| 双手接触、站姿、表情与动作中断 | [站姿表演与双手接触](docs/performance-rig.zh-CN.md) |
| 约束手脚滑动、换支撑脚、急停 | [接触与平衡](docs/contact-rig.zh-CN.md) · [连续动作](docs/locomotion.zh-CN.md) · [足底支撑](docs/sole_support.md) |
| 胸廓起伏、运动后呼吸恢复、屏息 | [呼吸与姿势](docs/breath.md) |
| 辅助骨、战斗动作、接触预测 | [角色接入与验证](docs/aster21.zh-CN.md) · [局部形变](docs/local_deformation.md) |

<details>
<summary>骨骼映射、GDScript 接入示例和 16 个输出通道</summary>

把 **AsterMotion3D** 加到 `Skeleton3D` 下，或设置 `skeleton_path` 指向骨架。自动模式下更新 `contact` 和 `grip`，监听 `sampled` 信号。确认插件读取的是当前帧最终姿势。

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

</details>

<details>
<summary>可单独使用的相位采样、双足承重和体积代理</summary>

- [相位采样](addons/aster_motion/phase_track.gd) 读取按帧排列的浮点数组。至少提供两帧。循环动作去掉重复尾帧。多个角色可共享只读数据，各自保留输出缓冲区。
- [双足承重](addons/aster_motion/foot_support.gd) 平滑处理换脚、急停和落地。调用 `advance(dt, feet, left_share, velocity_y, speed, squat_rate)`，再把 `support` 传给角色节点。垂直速度向下为负，单位为米每秒。双脚着地时可指定左脚承重比例，负值表示按输入比例分配。
- [局部体积代理](addons/aster_motion/volume_patch.gd) 生成两个锚点、四个自由点、十二条边和四个四面体。将外部求解器的结果传给 `measure()` 读取局部平移和半径变化。若由外部求解惯性，设 `motion.driver.response.simulate_inertia = false`，避免叠加。

插件目录包含通用脚本、材质辅助函数和 MIT 许可证。接入游戏时需要自备角色、骨骼映射和碰撞标定。布带约束只处理一维带状结构。完整项目另有原创示例和[测试命令](README.md#tests)。

</details>

## 逐帧检查接触与形变

在完整工程中打开[双掌接触](demo/contact_lab.tscn)，按 **F6**。双掌靠近时先看蓝色预警线，接触时看橙色载荷线，分开后看绿色曲线怎样回到零。按 **空格**暂停，用 **←** 和 **→** 逐帧查看，也可以直接拖动时间线。

![掌面剖面和预警、载荷、表层受压曲线](docs/contact-preview.png)

[场景脚本](demo/contact_lab.gd) 配置了 17 段碰撞体，在一条轴线上对称修正双掌位置，传入载荷，再读出肌肉、筋膜和表层响应。曲线使用归一化数值。示例以 60 Hz 预计算 150 帧，用四分之一速度回放。

<details>
<summary>按 F5 观察左右脚承重和位移曲线</summary>

用 Godot 打开仓库根目录的 `project.godot`，按 **F5**。示例用代码生成骨架和模型，可使用 Windows 版 Godot 4.5.1 或 4.8。

1. 按空格暂停循环。拖动舞台旋转视角，按 **R** 复位。
2. 在右侧两个下拉框中选 **Calf** 和 **Compression**，分别代表小腿和受压位移。
3. 把右边的 **Foot load** 降到零，调高左侧承重。青色曲线应升高，橙色曲线应接近零。

模型预览把位移放大 **8 倍**，方便看出细微变化。曲线和数字仍以毫米显示原始位移。示例中的左右指角色的左右。

</details>

<details>
<summary>在 Soft Lab 里观察局部受压和回弹</summary>

打开 [Soft Lab 试验台](docs/soft_lab.md)，按住空格让压头前进，按 V 切换保体积约束。观察样块的直径、压缩量和压头退让量如何变化。试验台里的几何体都由代码生成。

![弹性试样的压缩、回弹和位移曲线](docs/press-sample.png)

[局部形变指南](docs/local_deformation.md) 介绍辅助骨挂载、躯干响应、体积约束、接触与布带。[足底支撑指南](docs/sole_support.md) 说明如何换用其他骨架。压缩包包含通用代码、合成测试与程序化示例。接入角色时需要自备网格、骨架和标定数据。示例参数用于动画调试，未做真实材料标定。

</details>

## 测试和贡献

从 GitHub 获取仓库源码后，在根目录运行下面的命令。需要 Python 3.9 或更新版本和 Godot 4.5.1 或 4.8。[检查脚本](tools/check_release.py)只用 Python 标准库和程序生成的测试数据。

```sh
python tools/check_release.py
python tools/check_release.py --all
```

第一条命令检查本地接口、骨架迁移、动作回放和局部接触，再通过命令行运行行走示例。看到 `5/5 checks passed` 表示五项都通过。示例在第 266 帧结束，累计跳跃一次，向右转了 90 度（约 −1.570796 弧度）。

第二条命令运行所有无界面测试和行走示例。[像素测试](tests/test_material_response.gd)需要显示环境，请单独运行 `godot --script res://tests/test_material_response.gd`。如果系统找不到 Godot，在命令末尾加上 `--godot "Godot 可执行文件的完整路径"`。每项默认最多运行 90 秒，较慢的机器可以加 `--timeout 180`。

发布前可以从对应版本的源码目录检查插件包和示例包。把下面两个路径换成本机 ZIP 文件的路径。脚本直接读取压缩包，逐个比对 `addons/aster_motion/` 下的文件，包括许可证。示例工程中这个目录以外的文件不参与比对。

```sh
python tools/check_release.py --archive path/to/addon.zip --archive path/to/demo.zip
```

使用 V24 示例工程压缩包或只装了 Godot 时，可以在工程根目录逐项运行。更多命令见[完整测试说明](README.md#tests)。

```sh
godot --headless --script res://tests/test_motion_retarget.gd
godot --headless --script res://tests/test_action_catalog.gd
godot --headless --script res://tests/test_fitted_patch.gd
```

欢迎提 [Issue](https://github.com/29551noname-code/godot-aster-motion/issues) 或 [Pull Request](https://github.com/29551noname-code/godot-aster-motion/pulls)。碰到穿模或动作跳变时，请写明 Godot 版本、重现步骤和出错帧。用简化骨架复现就能帮助排查。提交修复时请附上相关测试结果，把角色模型和私人素材留在本地。

## 许可与演示画面

代码、程序化示例和文档采用 [MIT 许可证](LICENSE)。拳靶截图、演示视频和动图取自 Aster 02 公模工坊和《绯月宫邸》V24，单独展示，不在 MIT 许可范围内。《绯月宫邸》是《东方 Project》的非官方同人作品，原作 ZUN／上海爱丽丝幻乐团。仓库未附带角色模型和私有训练工程。
