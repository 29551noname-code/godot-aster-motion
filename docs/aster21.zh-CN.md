# Aster Motion V21.6 接入与验证

在已有角色上加一套形变骨时，先保存原骨索引和静止姿势。逐个角色生成权重，再把运动、接触和战斗姿势交给同一套关节约束。插件不附带游戏角色、场景、动画素材或角色的权重文件。

## 每帧谁负责什么

| 模块 | 输入和输出 | 测试入口 |
| --- | --- | --- |
| [V21.1 形变骨](../addons/aster_motion/deform_palette.gd) | `deform_weights.split` 按影响数上限拆分已有权重。角色端绑定骨架与蒙皮后，用 `bind` 检查配置，最终姿势确定后调 `step`。 | [权重](../tests/test_deform_weights.gd) 和 [变形](../tests/test_deform_palette.gd) |
| [V21.2 分层响应](../addons/aster_motion/kinetic_layers.gd) | 由各段载荷计算先后不同的深层与表层位移，交给角色骨骼或材质。模型的尺度和载荷要匹配。 | [接触与分层](../tests/test_kinetic_field.gd) |
| [V21.3 接触预测](../addons/aster_motion/kinetic_biped.gd) | 躯干五段、左右肢体各六段。用本帧和前帧的端点估计接近方向，输出风险和修正建议。角色控制器负责改关节，可另用[外壳投影](../addons/aster_motion/kinetic_shell.gd) 检查衣物。 | [外壳](../tests/test_kinetic_shell.gd) |
| [V21.4 移动与支撑](../addons/aster_motion/travel_dynamics.gd) | 用角色根节点速度驱动八向转移、制动和落地。由 `travel_foothold` 处理支撑脚，`travel_pivot` 修正转身。 | [移动](../tests/test_travel_dynamics.gd) |
| [V21.5 战斗](../addons/aster_motion/combat_clock.gd) | 一名角色持有一份时钟。按键按下调 `request`，每个模拟步用 `tick` 更新。用 `sample` 取动作，用 [combat_pose](../addons/aster_motion/combat_pose.gd) 生成手臂、胸腰及武器轨迹。 | [时序与范围](../tests/test_combat.gd) |
| [V21.6 编排与集成](../addons/aster_motion/motion_text.gd) | 在动作播放器中试用“格挡，反击，三连斩，侧闪，重击，施法，受击”。只演练姿势。场景脚本负责目标与遮挡、受击结算和交互提示。 | [口令](../tests/test_motion_text.gd) |

## 在自己的角色上接入

先打开[接触示例](../demo/contact_lab.gd)，从 `sample_pose()` 看一帧数据怎样传递。每名角色持有一份 `kinetic_biped.gd` 实例。初始化时调 `configure()`，提供 17 段的半径和对应端点布局。端点与半径使用同一坐标系，单位为米。

1. 动画更新后调 `begin()`。这一步清空本帧载荷，保留上一帧确认的姿势。跳过本帧预测时，`finish()` 会忽略旧预警。
2. 调 `field.evaluate(dt, a, b)`，成功后读取 `risk` 和 `correction`。控制器按关节限制调整姿势。示例只处理双掌在一条轴上的接近，指尖、衣物及其他接触需要各自的形状和约束。
3. 对受力区域调用 `load_span()`。用 `field.remember(a, b)` 保存修正后的端点。确认返回成功后调 `finish(dt)`，再读取 `layers`。瞬移或长时间停算后调 `reset()`。
4. 需要辅助骨时，给每个角色新建一份 `deform_palette.gd` 实例。它要求 `Skin` 的绑定索引与骨架索引一一对应，并且绑定矩阵与全局静止姿势的逆矩阵一致。只有名称或顺序不同的绑定，先转换并同步重排顶点引用。更换骨架时新建实例。

[双掌回放测试](../tests/test_contact_lab.gd) 检查预警顺序、接触和恢复。[分层回归测试](../tests/test_kinetic_biped.gd) 覆盖跳帧预测，[绑定回归测试](../tests/test_deform_palette.gd) 覆盖骨架释放后的误用。

## 实战接线

1. 把 `light`、`heavy`、`guard`、`cast`、`dodge` 送入输入缓冲。格挡键持续按住的状态需要逐步传入。暂停时停表，离开战斗或重开时清空按键、时钟与运动历史。
2. 移动控制器消费每步的前冲位移，并检查障碍。把目标转换到攻击局部坐标，用 `overlaps` 检查这一小步扫过的区间。遮挡检查通过后调用 `confirm`，只在成功时扣一次生命。防守方根据来袭方向调用 `defend`。
3. 表演时复用相同姿势。为每个角色适配肩膀基准、肘弯方向、手长和衣物轮廓。先处理承重脚和肢体接触，最后写入辅助骨。坐标单位用米，角度用弧度，时间用秒。重生或瞬移时重置接触历史。
4. 回放时同时检查碰撞体和最终蒙皮。代理能预测接近并限制穿透，细褶、发梢和饰件仍要按模型检查。若脚本载荷已经很低，继续分开测场景绘制、阴影和透明物件。

在完整示例项目根目录可用 `godot --headless --path . --script res://tests/test_combat.gd` 运行战斗测试。材质像素测试需要有渲染输出的窗口。
