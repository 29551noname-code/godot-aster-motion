# Aster Motion · local agent API v1

Give your model the [request schema](request.schema.json) and the `describe` result. Ask for one JSON object. The host can then validate a score or preview its motor and pose channels. No account, network connection, character assets or editor plugin are required.

## Try it

From the project root, run Godot 4.5.1 or 4.8 with the executable on your PATH.

```sh
godot --headless --no-header --script res://agent/cli.gd -- --request agent/examples/describe.json
godot --headless --no-header --script res://agent/cli.gd -- --request agent/examples/validate.json
godot --headless --no-header --script res://agent/cli.gd -- --request agent/examples/walk.json
godot --headless --no-header --script res://tests/test_agent.gd
```

The [walk example](examples/walk.json) combines three strides with a left-hand wave, turns right by 90° and jumps once. Its final sample at 4.43 s reports `motor.yaw_rad` ≈ −1.571 and `motor.jumps` = 1. Use `--no-header` for a single JSON line. `--quiet` suppresses the reply.

For model output, use a fixed argument list and send the object over stdin. Close the pipe after one document. This example needs only Python's standard library.

```python
import json, subprocess
command = ["godot", "--headless", "--no-header", "--script", "res://agent/cli.gd", "--", "--stdin"]
request = {"version": 1, "op": "sample", "steps": [{"id": "jump"}], "frames": [13, 14, 15]}
proc = subprocess.run(command, input=json.dumps(request).encode("ascii"), capture_output=True, timeout=15)
reply = json.loads(proc.stdout)
if reply["ok"]:
    print([s["motor"]["jump"] for s in reply["samples"]])  # [False, True, False]
else:
    print(reply["error"])
```

`--request` accepts only the three bundled paths above. `--json` takes one literal argument. Keep the executable, project and flags under host control. Never interpolate model text into a shell command. The CLI exits with 0 on success, 1 for invalid data or 2 for usage, transport or internal errors. Check the process status and treat missing or malformed output as a host failure.

## In a running game

Copy `addons/aster_motion` with its license. The API is a stateless GDScript library. The separate CLI, schema and examples live under `agent/`.

```gdscript
const Agent = preload("res://addons/aster_motion/agent/motion_agent.gd")
const Player = preload("res://addons/aster_motion/motion_player.gd")
var player := Player.new()

func stage_action(text: String) -> bool:
    var result := Agent.request_json(text)
    if not result.ok or result.op != "validate":
        return false
    # Apply your own gameplay permissions here before starting the score.
    return player.play(result.steps)
```

Use `Agent.request(dictionary)` for in-process data, `request_json(text)` or `request_bytes(bytes)` for a model reply. Advance your player once per physics substep, for example `player.tick(dt)`, then use `MotionRig.apply(player)` on your bound rig. The host handles locomotion, collisions, hit detection and permissions. Preview requests only touch a temporary player.

| Operation | Result |
| --- | --- |
| `describe` | Supported IDs, moods, field ranges, overlay combinations and an example. |
| `validate` | Checked `steps`, expanded `cues`, duration and inclusive `last_frame`. A wait after a sustained cue extends its hold. |
| `sample` | The same score plus `samples`. Pass 1–64 ascending, distinct frame indices or omit `frames` for seven samples. |

Samples use a 60 Hz clock, starting at frame 0. The last tick ends exactly at the duration and returns to neutral. Every intermediate tick runs, even for sparse output. `jump` and `turn_rad` belong to the current tick. `jumps` and `yaw_rad` accumulate from the start. `forward` is a normalized motor request. Angles use radians. Hand offsets are fractions of arm reach in the chest frame (+X left, +Y up, +Z forward). Paired channels list left first. These values describe movement intent before IK, skinning and scene physics.

## Limits and errors

A request uses version 1, an `op`, and up to 16 steps lasting at most 90 seconds. Only `sample` accepts `frames`. See the schema for combinations. Side −1 means left and 1 means right. For a single hand or turn the default is right. Pitch 1 means up. `seconds` adds a hold or sets a wait. Omit optional fields for defaults.

The wire format accepts at most 8192 ASCII bytes, three container levels, unescaped lowercase identifiers with underscores (1–32 characters), and finite JSON numbers up to 24 characters. The runtime checks these lexical rules, duplicates, total duration and frame order or range in addition to schema checks. The Dictionary entry point checks values and structure directly. No file path, code, callback, arbitrary method or free-text action can appear in a step.

A rejection returns no partial score. For example, an unknown action returns `{"version":1,"ok":false,"error":{"code":"value","path":"$.steps[0].id"}}`. Use the path to correct a field. `syntax`, `duplicate`, `depth` and `too_large` describe the wire input. `unknown_field`, `combination`, `too_long` and `frame` describe the request. Frame and step indices start at zero. Send corrected data as a fresh request.

## 中文快速接入

将 [JSON Schema](request.schema.json) 和 `describe` 的输出交给大模型，要求只返回一个 JSON 对象。用上面的命令运行示例。接收模型结果时，固定 Godot 的启动参数，通过 `--stdin` 传入一份 JSON 后关闭管道。不要把模型输出拼进命令行。

先用 `validate` 检查动作，再用 `sample` 预览。游戏内可直接调用 `Agent.request_json(text)`。只有通过校验且符合游戏权限的动作，才交给已绑定角色的播放器。命令行成功返回 0，输入错误返回 1，用法、传输或内部错误返回 2。失败时按 `error.path` 和 `error.code` 修正请求，原动作不会被中断。

每份请求最多 8192 字节、16 个动作、90 秒。动作名使用表内小写英文标识符。采样固定为 60 Hz，每次最多返回 64 帧。帧号从 0 开始，省略 `frames` 时默认取 7 帧。最后一帧回到中立姿态。右转 90 度后，累计转角约为 −1.571 弧度。跳跃触发只持续一帧，稀疏采样时查看累计次数 `motor.jumps`。采样反映播放器的动作意图，角色骨骼、碰撞和场景位移由游戏处理。
