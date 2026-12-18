# 升级角色时怎样保留旧动作

把动作存成每个解剖位置的旋转，以及根节点和骨盆的平移。每个角色只要说明自己的骨骼名称、静止姿势和肢体比例，就能共用这批动作。手腕辅助骨、表情骨、衣摆和发束控制骨可以继续增加。

## 绑定骨架

先安装全部辅助骨，再给源骨架和目标骨架绑定 [54 个固定位置](../addons/aster_motion/skeleton_contract.gd)。下面的代码假设源骨架使用标准名称。目标骨架可以用 `{"left_hand":"Hand.L"}` 这样的字典声明别名。左右以角色自身为准，参考坐标的 +X 指向角色左侧，+Y 向上，+Z 向前。长度单位为米，角度单位为弧度。

```gdscript
extends RefCounted

const Contract = preload("res://addons/aster_motion/skeleton_contract.gd")
const Transfer = preload("res://addons/aster_motion/motion_retarget.gd")
var source = Contract.new()
var target = Contract.new()
var reader = Transfer.new()
var writer = Transfer.new()

func configure(old_rig: Skeleton3D, new_rig: Skeleton3D, aliases: Dictionary) -> bool:
    if not source.bind(old_rig) or not target.bind(new_rig, aliases):
        push_error(source.error + " " + target.error)
        return false
    return reader.bind(source) and writer.bind(target)

func sample() -> bool:
    var frame = reader.capture()
    return not frame.is_empty() and writer.apply(frame)
```

`aster.skeleton/1` 固定这 54 个位置及其上下级关系。映射缺失、重复、左右交叉或父级错位会导致绑定失败。骨架改名、静止姿势变化或节点换父级后要重新绑定，可以用 `unchanged()` 检查。录制的 `aster.pose/1` 按位置保存 XYZW 单位四元数。根节点和骨盆的位移会换算到统一的身体坐标，再除以源骨架的腿长。时间戳、帧率和片段时长由调用方保存。

## 每帧的执行顺序

1. 游戏只推进一次动作时间。中途切换时，先调用 `MotionQueue.request(player, steps)`。每帧在播放前调用 `before_tick(player, dt, grounded)`。旧动作已经结束但还在排队时也要继续调用。新请求能替换尚未开始的动作，`started`、`route` 和 `wait_seconds` 可供宿主检查。
2. 生成基础姿势。实时动作可以让 `MotionRig.bind_contract()` 绑定的驱动器写入。录好的姿势则用 `writer.apply()` 还原。同一帧只保留一个基础姿势来源，避免后一次写入覆盖前一次结果。
3. 处理接触。旋转中心改变时，`contract.landmark()` 可以定位两根骨骼之间的参考点，`Transfer.pivot_delta()` 计算两套支点间的补偿。脚要踩在地面或手要搭住道具时，把目标和肘膝弯曲方向转到骨架坐标，调用 `writer.pin(end_role, goal, pole)` 并检查返回值。手脚长度变化后，腕踝角度相同仍可能出现悬空。
4. 在最终姿势上计算局部形变和衣物。空闲时可用 `motion_digits.gd` 的 `relax()` 逐指放松。实际接触时由触碰动作接管。用变形后的表面检查指尖、鞋底和衣料。

## 让站姿随时间变化

`rest_performance.gd` 用同一个时钟编排 39.4 秒的重心转移、抬手、抬眼、转头和收势。后半段会换侧。`sample` 按秒取样，可以倒回任意时刻。先绑定真实的肩、肘、手腕和双脚，再根据角色比例把信号转换到骨架空间。

```gdscript
const Rest = preload("res://addons/aster_motion/rest_performance.gd")
var rest = Rest.new()

func idle_sample(seconds: float, weight: float, hip_height_m: float) -> Dictionary:
    if not rest.sample(seconds, weight):
        return {}
    return {"shift_m": rest.shift * hip_height_m, "chest": rest.chest,
            "neck": rest.head, "hip": rest.hip, "wrist": rest.wrist,
            "reach": rest.reach, "gaze": rest.face.gaze, "blink": rest.blink}
```

胸和骨盆角度相对静止姿势，颈部角度相对胸部，单位为弧度。眼神信号只给眼睛。手臂曲线表示动作进度，目标点由角色按领结或道具的位置提供。进入其他动作时用短过渡逐渐收回站姿影响，最末执行落脚与接触检查。脚步、发束和布料有各自的历史状态。要导出无缝循环，需要另外核对首尾两帧的位置与速度。

运行 `godot --headless --path . --script res://tests/test_rest_performance.gd` 可检查站姿时序、周期边界、同一时刻的重复采样和零权重行为。

## 校准局部受力

[FittedPatch](../addons/aster_motion/fitted_patch.gd) 用三个可平移的控制点描述局部表面。绑定时需要三个不同的局部中心、原点、单位法线、扫过体积的多项式，以及参与接触检测的表面采样点。多项式含 12 个线性向量和按升序排列的三元组及其系数。第 0、4、8 列控制平移，第 12 至 14 列为固定坐标轴。每个接触采样点保存顶点索引、静止位置、列索引和权重。[合成样片测试](../tests/test_fitted_patch.gd) 给出最小可用示例。换网格或重刷权重后需重新校准。

`advance()` 的输入依次为秒数、激活程度、局部收缩位移、重力方向的变化、局部加速度和接触面的有符号行程。位移用米，加速度用米每二次方秒，行程为负表示接触面撤回。把 `offsets` 加到控制点静止位置上，再读取 `compress` 和 `residual` 检查压缩与残差。这个约束近似维持一小片表面扫过的体积，相邻区域、整件衣物与身体之间的接触仍由宿主检测。

`PracticeCues.sample()` 提供拳靶、手指、足趾、呼吸和受压五组练习输入。宿主负责把这些输入映射到自己的模型。`PracticePad.advance()` 接收左右手支撑点相对静止靶面的有符号越界量。先剔除落在靶面范围外的点，再用手臂逆运动学回退，最后复核拳面。力学参数用于模拟虚拟道具。

## 升级后怎样验证

在项目根目录执行以下命令。任何一项返回非零退出码，都要先保留失败记录并查明原因。

```sh
godot --headless --path . --script res://tests/test_motion_retarget.gd
godot --headless --path . --script res://tests/test_action_catalog.gd
godot --headless --path . --script res://tests/test_fitted_patch.gd
```

第一项改变骨轴、比例、名称、辅助骨和支点，第二项按固定参考值回放动作库，第三项测试受力回弹、击空、动作衔接和放松手势。项目还要用自己的穿衣角色回放至少两类片段，一段让双手贴近服装，一段让各指独立接触移动道具。保持时序一致，记录受检面、最差帧和接触误差，便于定位是哪一次骨架变化导致了退步。
