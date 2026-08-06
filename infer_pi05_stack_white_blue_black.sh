#!/bin/bash
# =============================================================================
# π0.5 真机推理：stack white → blue → black
#
# 注意：lerobot_alohamini 新版用 lerobot-rollout 部署策略
#       （lerobot-record 只负责采集，不再接受 --policy.path）
#
# Usage:
#   bash infer_pi05_stack_white_blue_black.sh
#   NUM_EPISODES=5 EPISODE_TIME_S=90 bash infer_pi05_stack_white_blue_black.sh
#   STRATEGY=base DURATION=60 bash infer_pi05_stack_white_blue_black.sh   # 不落盘，快速试跑
# =============================================================================
set -euo pipefail

CONDA_ENV="${CONDA_ENV:-lerobot_alohamini}"
CUDA_VISIBLE_DEVICES="${CUDA_VISIBLE_DEVICES:-0}"

POLICY_PATH="${POLICY_PATH:-/home/rxn/lerobot_alohamini/pretrained_models/pi05_stack_white_blue_black}"
EVAL_ROOT="${EVAL_ROOT:-/home/rxn/datasets/eval_pi05_stack_white_blue_black}"
REPO_ID="${REPO_ID:-local/rollout_pi05_stack_white_blue_black}"
SINGLE_TASK="${SINGLE_TASK:-Stack the blocks from bottom to top: white, blue, black.}"

ROBOT_PORT="${ROBOT_PORT:-/dev/serial/by-id/usb-1a86_USB_Single_Serial_5AE6083854-if00}"
ROBOT_ID="${ROBOT_ID:-so101_follower}"
FRONT_CAM="${FRONT_CAM:-/dev/v4l/by-id/usb-UGREEN_Camera_2K_UGREEN_Camera_2K_SN0001-video-index0}"
WRIST_CAM="${WRIST_CAM:-/dev/v4l/by-id/usb-Sonix_Technology_Co.__Ltd._USB2.0_CAM1_USB2.0_CAM1-video-index0}"

# strategy: episodic (多 episode + 落盘) | base (单段 duration，可不落盘)
STRATEGY="${STRATEGY:-episodic}"
FPS="${FPS:-30}"
NUM_EPISODES="${NUM_EPISODES:-10}"
EPISODE_TIME_S="${EPISODE_TIME_S:-60}"
RESET_TIME_S="${RESET_TIME_S:-15}"
DURATION="${DURATION:-$((NUM_EPISODES * (EPISODE_TIME_S + RESET_TIME_S)))}"
MAX_RELATIVE_TARGET="${MAX_RELATIVE_TARGET:-10}"
INFERENCE_TYPE="${INFERENCE_TYPE:-rtc}"  # pi05 推荐 rtc；也可 sync

export TMPDIR="${TMPDIR:-/home/rxn/tmp}"
export TRANSFORMERS_OFFLINE="${TRANSFORMERS_OFFLINE:-0}"
export HF_HUB_OFFLINE="${HF_HUB_OFFLINE:-0}"
export TOKENIZERS_PARALLELISM=false
export CUDA_VISIBLE_DEVICES
mkdir -p "$TMPDIR"

source /home/rxn/miniconda3/etc/profile.d/conda.sh
conda activate "${CONDA_ENV}"

if [ ! -f "${POLICY_PATH}/config.json" ]; then
  echo "ERROR: policy not found: ${POLICY_PATH}"
  exit 1
fi

if [ ! -e "${ROBOT_PORT}" ]; then
  echo "ERROR: robot port not found: ${ROBOT_PORT}"
  ls /dev/ttyACM* /dev/serial/by-id/ 2>/dev/null || true
  exit 1
fi

if ! command -v lerobot-rollout >/dev/null 2>&1; then
  echo "ERROR: lerobot-rollout not found in env '${CONDA_ENV}'."
  echo "Use: CONDA_ENV=lerobot_alohamini bash $0"
  exit 1
fi

CAMERAS="{ front: {type: opencv, index_or_path: \"${FRONT_CAM}\", width: 640, height: 480, fps: ${FPS}, fourcc: \"MJPG\"}, wrist: {type: opencv, index_or_path: \"${WRIST_CAM}\", width: 640, height: 480, fps: ${FPS}, fourcc: \"MJPG\"} }"

# LeRobotDataset.create requires root to not exist yet
mkdir -p "${EVAL_ROOT}"
EVAL_DATA_ROOT="${EVAL_ROOT}/$(date +%Y%m%d_%H%M%S)"

echo "=============================="
echo "π0.5 stack inference (lerobot-rollout)"
echo "Policy:    ${POLICY_PATH}"
echo "Robot:     ${ROBOT_PORT} (id=${ROBOT_ID})"
echo "Front:     ${FRONT_CAM}"
echo "Wrist:     ${WRIST_CAM}"
echo "Task:      ${SINGLE_TASK}"
echo "Strategy:  ${STRATEGY} | inference=${INFERENCE_TYPE}"
echo "Save:      ${EVAL_DATA_ROOT}"
echo "GPU:       CUDA_VISIBLE_DEVICES=${CUDA_VISIBLE_DEVICES}"
echo "=============================="
echo "Starting in 3s (Ctrl+C to abort)..."
sleep 3

COMMON_ARGS=(
  --policy.path="${POLICY_PATH}"
  --policy.device=cuda
  --policy.compile_model=false
  --inference.type="${INFERENCE_TYPE}"
  --robot.type=so101_follower
  --robot.port="${ROBOT_PORT}"
  --robot.id="${ROBOT_ID}"
  --robot.calibration_dir="${HOME}/.cache/huggingface/lerobot/calibration/robots/so101_follower"
  --robot.max_relative_target="${MAX_RELATIVE_TARGET}"
  --robot.cameras="${CAMERAS}"
  --display_data=true
  --fps="${FPS}"
  --task="${SINGLE_TASK}"
)

if [ "${STRATEGY}" = "base" ]; then
  echo "Mode: base | duration=${DURATION}s"
  lerobot-rollout \
    --strategy.type=base \
    --duration="${DURATION}" \
    "${COMMON_ARGS[@]}"
else
  echo "Mode: episodic | ${NUM_EPISODES} ep × ${EPISODE_TIME_S}s (+ ${RESET_TIME_S}s reset)"
  lerobot-rollout \
    --strategy.type=episodic \
    --dataset.repo_id="${REPO_ID}" \
    --dataset.root="${EVAL_DATA_ROOT}" \
    --dataset.single_task="${SINGLE_TASK}" \
    --dataset.num_episodes="${NUM_EPISODES}" \
    --dataset.episode_time_s="${EPISODE_TIME_S}" \
    --dataset.reset_time_s="${RESET_TIME_S}" \
    --dataset.push_to_hub=false \
    "${COMMON_ARGS[@]}"
fi
