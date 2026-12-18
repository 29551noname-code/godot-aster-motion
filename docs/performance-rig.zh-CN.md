# 站姿表演中的承重与双手接触

同一角色可以在说话、眨眼的同时换重心、抬手和搭住衣料。接入点是 [performance_rig.gd](../addons/aster_motion/performance_rig.gd)。每个角色各建一个实例，更新时使用骨架局部空间，以米为单位，Y 轴向上。手指表面、服装骨骼、骨名映射、落脚点及动画曲线由宿主提供。

## 一帧分两次求解

1. 绑定时向 `bind` 传入 Skeleton3D、左右四肢的骨名表、负责平移的中心骨和负责倾斜的腰椎骨。换骨架前先还原写入的变换。绑定失败时保留原动画。
2. 每帧先用 `restore_contact` 恢复手臂及衣料，再按相反顺序撤销宿主中间写入的变换，最后调用 `restore_base`。新一帧从干净的动画姿势开始。中途打断也要还原两组变换，再调用 `reset`。
3. 调用 `body.configure` 分别设置身体、表情和两只手的状态。站姿选 STANDING。手离开时选 FREE，只允许推开选 FOLLOW，动作要求搭住时选 HOLD。单独改变表情开关不应改变身体状态。
4. 在腿部逆向运动学之前，用 `body.contacts` 输入鞋底至各自地面目标的有符号高度、可用支撑权重和体型倍率。标准体型的离地、落地阈值分别是 4.5 和 2 毫米。接着用 `body.support` 传入帧间隔、估计重心和两只脚的目标位置。它返回是否有可用支撑，`body.share` 给出两脚归一化的载荷分配。腾空时两个权重都为零。
5. 有支撑时，调用 `place` 传入脚和手的目标，协调骨盆与腰椎，再由宿主完成腿、手臂和布料的基础姿势。目标随身体一起移动时将 relative 设为 true。如果腿部无法触及目标，保留原姿势并记录失败。
6. 算出当前手面与衣料表面的匹配点和朝外法线。每侧调用一次 `settle`，传入稳定的接触点编号。编号改变时会清掉旧摩擦状态。硬表面传入 -1，活动衣料传入辅助骨索引、该骨对接触点的影响权重和允许的最大位移。找不到候选时调用 `release`，避免沿用旧接触。
7. 手臂解算会保持腕部方向，最近点仍可能换到另一根手指。复查真实间距，只对剩余穿透调用 `separate`。两侧完成后每帧只调一次 `finish`，肩部、腰椎和骨盆在下一帧接收反应量。

[performance_body.gd](../addons/aster_motion/performance_body.gd) 的重心和反应量用于动画控制。[surface_constraint.gd](../addons/aster_motion/surface_constraint.gd) 的压力是归一化信号。输出为当前帧的总修正量，不能再逐帧累加。衣料位移上限按辅助骨限制，多层衣服还需要宿主选择接触面。该模块不负责搜索全身三角网格。

## 如何复测

[可运行的骨架示例](../tests/test_performance_rig.gd) 包含角色缩放、不同更新频率、姿势还原和重新绑定。[承重测试](../tests/test_performance_body.gd) 覆盖换脚、腾空和无效输入。[接触测试](../tests/test_surface_constraint.gd) 检查拉近、推开、摩擦、滑动和释放。在插件项目根目录用 Godot 控制台程序分别运行以下命令。

~~~sh
godot --headless --path . --script tests/test_performance_body.gd
godot --headless --path . --script tests/test_surface_constraint.gd
godot --headless --path . --script tests/test_performance_rig.gd
~~~
