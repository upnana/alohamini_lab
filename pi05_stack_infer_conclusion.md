# π0.5 Stack 真机推理结论

单臂 SO-101 任务：**白 → 蓝 → 黑** 三块积木堆叠。  
模型、本地数据集、相机配置已对齐；在 `lerobot_alohamini` 中用 **`lerobot-rollout`** 做真机推理。

---

## 1. 路径一览（绝对 / 相对）

仓库根目录：`/home/rxn/lerobot_alohamini`  
相对路径均相对于该根目录。

| 用途 | 绝对路径 | 相对路径（相对仓库根） |
| --- | --- | --- |
| 仓库根 | `/home/rxn/lerobot_alohamini` | `.` |
| 推理脚本 | `/home/rxn/lerobot_alohamini/infer_pi05_stack_white_blue_black.sh` | `./infer_pi05_stack_white_blue_black.sh` |
| 策略权重目录 | `/home/rxn/lerobot_alohamini/pretrained_models/pi05_stack_white_blue_black` | `./pretrained_models/pi05_stack_white_blue_black` |
| 主权重文件 | `/home/rxn/lerobot_alohamini/pretrained_models/pi05_stack_white_blue_black/model.safetensors` | `./pretrained_models/pi05_stack_white_blue_black/model.safetensors` |
| 策略配置 | `/home/rxn/lerobot_alohamini/pretrained_models/pi05_stack_white_blue_black/config.json` | `./pretrained_models/pi05_stack_white_blue_black/config.json` |
| Preprocessor（含本地 tokenizer 路径） | `/home/rxn/lerobot_alohamini/pretrained_models/pi05_stack_white_blue_black/policy_preprocessor.json` | `./pretrained_models/pi05_stack_white_blue_black/policy_preprocessor.json` |
| 训练用数据集 | `/home/rxn/datasets/stack_3blocks_white_blue_black` | （仓库外）`../datasets/stack_3blocks_white_blue_black` |
| 推理评测落盘根目录 | `/home/rxn/datasets/eval_pi05_stack_white_blue_black` | （仓库外）`../datasets/eval_pi05_stack_white_blue_black` |
| PaliGemma tokenizer（本地） | `/home/rxn/models/paligemma-3b-pt-224` | （仓库外）`../models/paligemma-3b-pt-224` |
| 机械臂标定 | `/home/rxn/.cache/huggingface/lerobot/calibration/robots/so101_follower/so101_follower.json` | — |
| Conda 环境 | `/home/rxn/miniconda3/envs/lerobot_alohamini` | — |
| 临时目录建议 | `/home/rxn/tmp` | — |
| Hub 模型来源 | `https://huggingface.co/upna/pi05_stack_white_blue_black` | — |

Hub 下载时直连易超时，可用镜像：`HF_ENDPOINT=https://hf-mirror.com`。

---

## 2. 兼容性结论

| 项 | 模型 | 数据集 |
| --- | --- | --- |
| 机器人 | SO-101，6 维 state / action | `so101_follower`，同名 6 关节 |
| 相机 | `observation.images.front` + `wrist`，480×640 | 一致（UGREEN front + Sonix wrist） |
| 任务 | stack white → blue → black | `Stack the blocks from bottom to top: white, blue, black.` |
| 策略类型 | `pi05` | — |

**结论：可以真机推理。** 训练数据集路径仅用于特征对齐核对；跑 policy 时不需要再加载该数据集。

---

## 3. 硬件相对位置 / 设备映射

| 角色 | 稳定路径（推荐） | 当前常见映射 |
| --- | --- | --- |
| Follower 串口 | `/dev/serial/by-id/usb-1a86_USB_Single_Serial_5AE6083854-if00` | → `/dev/ttyACM2`（可能变） |
| Front 相机（UGREEN） | `/dev/v4l/by-id/usb-UGREEN_Camera_2K_UGREEN_Camera_2K_SN0001-video-index0` | → `/dev/video0` |
| Wrist 相机（Sonix） | `/dev/v4l/by-id/usb-Sonix_Technology_Co.__Ltd._USB2.0_CAM1_USB2.0_CAM1-video-index0` | → `/dev/video2` |
| Robot id（标定） | `so101_follower` | 对应上表标定 json |

场景约定（相对桌面工作区）：三块积木平铺在约 A4 范围内，间距 ≥ 5 cm；自下而上堆叠顺序为 **白 → 蓝 → 黑**。

真机推理需要：**follower 上电 + 两路相机**。不需要 leader / teleop（除非使用 DAgger 等人机协同 strategy）。

---

## 4. CLI 结论（重要）

在 **`lerobot_alohamini`** 中：

- `lerobot-record`：**只做数据采集**，**不接受** `--policy.path`
- `lerobot-rollout`：**策略真机部署**（正确入口）

旧仓库 `/home/rxn/lerobot` 的 `lerobot-record` 仍可能支持 `--policy.path`；本仓库请统一用 `lerobot-rollout`。

π0.5 推荐 `--inference.type=rtc`（脚本默认）。

---

## 5. 一键运行

```bash
# 默认：episodic，多 episode 并落盘
bash /home/rxn/lerobot_alohamini/infer_pi05_stack_white_blue_black.sh

# 相对路径（在仓库根下）
bash ./infer_pi05_stack_white_blue_black.sh

# 快速试跑（不落盘）
STRATEGY=base DURATION=60 bash ./infer_pi05_stack_white_blue_black.sh

# 自定义 episode
NUM_EPISODES=5 EPISODE_TIME_S=90 bash ./infer_pi05_stack_white_blue_black.sh
```

脚本默认：

- Conda：`lerobot_alohamini`
- Policy：`./pretrained_models/pi05_stack_white_blue_black`
- 落盘：`/home/rxn/datasets/eval_pi05_stack_white_blue_black/<时间戳>/`
- `TMPDIR=/home/rxn/tmp`
- `TRANSFORMERS_OFFLINE=0` / `HF_HUB_OFFLINE=0`

---

## 6. 已处理的问题

1. **Hub 直连超时** → 用 `hf-mirror.com` 下载权重  
2. **`pretrained_revision` 与本地 `PI05Config` 不兼容** → 已从本地 `config.json` 去掉  
3. **缺 `transformers` / `lerobot[pi]`** → 已装入 `lerobot_alohamini`  
4. **Tokenizer 离线失败** → preprocessor 已改为本地  
   `tokenizer_name: /home/rxn/models/paligemma-3b-pt-224`  
5. **`lerobot-record` 不认 `--policy.*`** → 改为 `lerobot-rollout`  
6. **根分区 `/` 易满** → 临时文件放到 `/home/rxn/tmp`

---

## 7. 最短 checklist

1. Follower 上电，确认 `--robot.port` 存在  
2. Front / Wrist 相机已插（优先用 `by-id` 路径）  
3. `conda activate lerobot_alohamini`  
4. `export TMPDIR=/home/rxn/tmp`（脚本已设）  
5. 摆好积木后执行 `./infer_pi05_stack_white_blue_black.sh`
