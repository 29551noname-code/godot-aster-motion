# 一句话编排角色动作

用 Godot 4.8 打开工程，选中 [score_preview.tscn](../demo/score_preview.tscn)，按 **F6**。把下句粘进右侧输入框，按 **Ctrl + Enter**。

> 看向镜头，一边向前走三步一边笑着挥两次手，向左转一圈，鼓掌三次，双手提裙行礼，微笑半秒

人偶会按六段时间线表演。预览里的脚步在原地演示，镜头可以绕着角色转。点击时间线跳转。输入框失焦后，空格暂停，左右键逐帧检查，R 重置镜头，Esc 停止。

![原地演示行走与上身动作的同一时间线](score-preview.png)

## 能说哪些动作

引擎在本地把中文句子解析成动作、参数和起止时间。动作有 22 类，表情类包含 15 种情绪或眼部动作。没有网络、模型服务或任意代码执行。遇到未知动作、相互冲突的参数或否定句时，整条指令会被拒绝，原来的表演继续。

| 想控制的部分 | 可用动作 | 可以直接输入 |
|---|---|---|
| 视线与面部 | 看向目标、点头、摇头、微笑、眨眼、表情 | 好奇地向右看，开心地挥手 |
| 手臂与礼节 | 挥手、伸手、展开双臂、交叠双手、抚胸礼、鼓掌、鞠躬、提裙礼 | 向左看，右手抚胸礼，轻轻点头，双手提裙行礼 |
| 全身动作 | 步行、跑步、转身、原地跳、下蹲、轻摆 | 向前走三步，向左转九十度，原地跳一下，蹲下再站起来 |
| 时间和站姿 | 等待、站好 | 双手前伸，保持两秒，站好 |

方向按角色自身计算。用逗号、换行或“然后”分段。步行可叠加挥手、点头或摇头，挥手可以同时点头或摇头。步数和挥手次数可分别指定。没有“边”或“同时”时，两个动作按顺序执行。

每句限 256 字、16 条输入动作、合计 90 秒。次数和步数为 1 到 4，单次停留为 0.2 到 10 秒。伸手、提裙等持续姿势后面的等待会延长姿势中段。面部支持好奇、害羞、开心、欢笑、惊讶、沉思、得意、俏皮、担心、认真、生气、困倦、释然、期待和单眼眨眼。

## 让自己的角色动起来

1. 把 `addons/aster_motion` 复制到工程同名目录，在项目设置中启用 **Aster Motion**。
2. 让骨架以米为单位直立，双手自然垂下。把 **AsterPerformer3D** 添加为 `Skeleton3D` 的子节点。它默认从父节点读骨架，也可指定 `skeleton_path`。
3. 填写检查器中的 `autoplay`，或从角色脚本调用 `say()`。手动绑定时，先等输入动画摆到中立站姿。不要让另一个动画播放器在后面覆盖同一批骨骼。
4. 停止后可以重新绑定。输入新句子时，节点会先验证整句，再让前一个动作收势。每个角色独立创建节点、播放状态和碰撞历史。

```gdscript
extends Node3D

@onready var performer = $Skeleton3D/AsterPerformer3D

func _ready():
    performer.rejected.connect(func(reason): push_warning(reason))
    performer.phrases.remember("迎宾礼", "看向镜头，微笑着挥两次手，双手提裙行礼")
    performer.say("迎宾礼")

func cancel_motion():
    performer.stop(0.32)
```

节点尝试识别常见 Humanoid、VRoid 和 MMD 骨名。会验证层级和骨长。显式 `mapping` 优先。关闭 `detect_names` 后，未配置的键按同名骨查找。缺少某个手指时，只要基础四肢完整，仍可转动手腕。

| 部位 | 从近端到远端的键 |
|---|---|
| 躯干 | `hips`、`chest`、`head` |
| 左右手臂 | `left_upper_arm`、`left_forearm`、`left_hand`，另一侧用 `right_` |
| 左右腿 | `left_thigh`、`left_shin`、`left_foot`，另一侧用 `right_` |
| 可选手指 | `left_middle` 为掌指方向参照。给 `left_fingers` 指定五组三关节骨名，按拇指到小指排列。右手同理 |

15 个主关节会被直接驱动，十指完整时再加入 30 个指节。轴向来自站姿。非等比缩放、退化骨长和错误的父子关系都会导致绑定失败。看到 `bone:left_hand` 就在映射表补左腕，看到 `order:left_forearm` 就检查左腕是否挂在左前臂下。

### 让不同体型的双手贴合

鼓掌时，插件从腕骨到中指根部的距离估算每只手的掌厚和腕宽。缺少中指骨时按这一侧的手臂长度估算。手腕较宽时，掌心会向内倾斜，指尖反向调整。叠手在绑定时检查两掌、手指和前臂的相对位置，找到最先接触的一对。跨身伸手时先绕肩腕连线转肘，让上臂绕开胸前。短臂角色仍然够不到时，手的目标也会向外让开。

默认碰撞形状适合直立人形。如果袖口较厚，或角色手掌特别宽，可以在绑定前把实际测量值写进 `mapping`，单位是米。下例的腕部碰撞半径为 32 毫米，掌部半径为 21 毫米。

```gdscript
performer.mapping["left_contact"] = Vector2(0.032, 0.021)
performer.mapping["right_contact"] = Vector2(0.032, 0.021)
performer.mapping["torso_contact"] = Vector2(0.115, 0.032) # 胸廓、上臂
```

调试时在 `pose_sampled` 回调里读取 `performer.rig.measure_hands()`。返回值中的 `gap` 是两侧胶囊间的最短有符号间距，负值表示相交。`left` 和 `right` 标明接触部位，0 是前臂，1 是手掌，2 到 16 为从拇指开始的五指，每指三段。骨架不可用时返回空字典。这项检查按调用执行，常规更新不逐对扫描全部指节。用角色的蒙皮表面复核手套、指甲和服装边缘。

## 接入游戏循环

预览模式会转动骨架节点，行走保留原地步态。实际游戏将 `preview_turn` 设为 `false`，把 `motor_requested` 的速度输入、跑步标志、转角增量、起跳请求和下蹲比例交给移动控制器。速度输入是归一化意图。每个子步发一次请求，角度增量按弧度累加，起跳只触发一次。飞行轨迹、障碍判定和实际移动距离由游戏掌握。

暂停时，节点会清空前进速度和一次性运动请求，并保留当前下蹲深度。演绎中用 `say()` 替换指令时，角色按手臂伸展程度在 0.36 到 0.46 秒内收势。上一次动作结束时发送一次 `finished(true)`。调用 `stop(0)` 可立即停止。如果时钟异常或骨架结构改变，活动中的表演会先结束，再通过 `rejected` 通知原因。普通解析错误会保留当前动作。

手动更新时设置 `automatic = false`。每帧先采样动画，再调用 `step(dt, feet)`。双脚目标按左、右排列，使用骨架局部坐标。参数留空时使用原地步态。正常运行时控制器按约 60 Hz 细分，超过 250 毫秒的长间隔会中断本次动作。角色瞬移、换装重绑或离开场景时清空自己的接触历史。

[手势采样](../addons/aster_motion/gesture_pose.gd) 与 [表情通道](../addons/aster_motion/facial_cue.gd) 分开输出。监听 `pose_sampled`，把 `player.pose.face`、`eyes`、`smile`、`blink` 映射到角色的面部形态键。结束时在 `finished` 恢复面部控制。提裙礼会给出握持量 `grip`，宿主需要指定裙边握点并更新衣料。

### 处理接触

先在游戏角色上标定形状。几何体尺寸、袖口和手掌厚度会随模型变化。下列接口可以独立使用，预览人偶的亮色碰撞体只用于诊断。

1. [PalmApproach](../addons/aster_motion/palm_approach.gd) 沿墙面重新确定手腕、掌面和肘部方向。[EdgeApproach](../addons/aster_motion/edge_approach.gd) 在手指接近柜体边缘时让整只手提前绕行。
2. [BodySweep](../addons/aster_motion/body_sweep.gd) 用上次接受的姿势、当前胶囊和预测范围筛选接触。按角色分配实例。更新 `begin` 和 `end`，调用 `evaluate(dt)`。若 `invalid`，拒绝该次结果。发现碰撞时，把 `point` 和 `correction` 交给[关节求解器](../addons/aster_motion/articulated_ik.gd)，重算后复查。
3. 最终姿势通过后才调用 `remember()`。预测区域负责提前唤醒，实际表面间距控制位移。只对发生接触的部位做细查，抓握与鼓掌需要单独检查指尖。
4. 由 **AsterMotion3D** 在动作和接触调整之后读取骨骼、承重和握持量，按[接触与平衡](contact-rig.zh-CN.md)输出形变。它和写入姿势的 **AsterPerformer3D** 可以并用。

这些接口不能替代角色实际蒙皮、地面运动控制或布料求解。宽裙、披肩和翅膀需要额外的表面约束。离散检查不能保证任意两帧之间没有穿透。

## 导出

在动作结束后调用下面的函数。动画轨道相对于 `AnimationPlayer.root_node`。如果骨架实际路径为 `Model/Body`，把示例里的 `Skeleton3D` 换为相对路径。

```gdscript
func make_clip(performer) -> Animation:
    return performer.bake("看向镜头，挥两次手，鞠躬", 60, ^"Skeleton3D")
```

返回标准 Godot `Animation`，可加入 `AnimationLibrary` 或用 `ResourceSaver.save()` 存为 `.res`。支持 15–120 帧/秒，按总时长均匀采样并保留末帧。每段动作有一个标记。输出包含局部骨旋转、骨盆位置和可选朝向。服装、场景位移、运行时碰撞和面部形态键留给宿主。换骨架时从原句重新烘焙，不要直接套用另一副骨架的旋转轨道。

## 检查

```sh
godot --headless --script res://tests/test_performer.gd
godot --headless --script res://tests/test_motion_rig.gd
godot --headless --script res://tests/test_hand_fit.gd
godot --headless --script res://tests/test_performer_lifetime.gd
godot --headless --script res://tests/test_motion_spoken.gd
godot --headless --script res://tests/test_body_sweep.gd
godot --headless --script res://tests/test_edge_approach.gd
```
