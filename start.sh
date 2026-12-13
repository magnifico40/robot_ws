#!/bin/bash
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$SCRIPT_DIR/install/setup.bash" ]; then
  DEFAULT_WS="$SCRIPT_DIR"
elif [ -f "$SCRIPT_DIR/../install/setup.bash" ]; then
  DEFAULT_WS="$(cd "$SCRIPT_DIR/.." && pwd)"
else
  DEFAULT_WS="$HOME/Projects/robot_ws"
fi

WS_DIR="${WS_DIR:-$DEFAULT_WS}"
SESSION="${SESSION:-inspector}"
ROS_DISTRO="${ROS_DISTRO:-jazzy}"
ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-0}"
API_PORT="${API_PORT:-8000}"

if ! command -v tmux >/dev/null 2>&1; then
  echo "Error: tmux is not installed." >&2
  exit 1
fi

if [ ! -f "/opt/ros/$ROS_DISTRO/setup.bash" ]; then
  echo "Error: ROS 2 ($ROS_DISTRO) not found in /opt/ros/$ROS_DISTRO." >&2
  exit 1
fi

if [ ! -f "$WS_DIR/install/setup.bash" ]; then
  echo "Error: Workspace not built. Missing $WS_DIR/install/setup.bash." >&2
  exit 1
fi

ENV_CMD="export ROS_DOMAIN_ID=$ROS_DOMAIN_ID RMW_IMPLEMENTATION=rmw_fastrtps_cpp ROS_AUTOMATIC_DISCOVERY_RANGE=SUBNET"
if [ -n "${ROS_STATIC_PEERS:-}" ]; then
  ENV_CMD="$ENV_CMD ROS_STATIC_PEERS=$ROS_STATIC_PEERS"
fi
SRC="$ENV_CMD && source /opt/ros/$ROS_DISTRO/setup.bash && source \"$WS_DIR/install/setup.bash\""

echo "Cleaning up previous processes..."
tmux kill-session -t "$SESSION" 2>/dev/null || true
fuser -k "${API_PORT}/tcp" 2>/dev/null || true

NODES_PATTERN="ekf_node|slam_toolbox|static_transform|serial_node|recognition_node|rplidar|sllidar|pose_map|ros_api|thermo_rgb_fusion_node|controller_server|planner_server|bt_navigator|lifecycle_manager"
pkill -2 -f "$NODES_PATTERN" 2>/dev/null || true
sleep 1
pkill -9 -f "$NODES_PATTERN" 2>/dev/null || true

bash -c "source /opt/ros/$ROS_DISTRO/setup.bash && ros2 daemon stop" >/dev/null 2>&1 || true

echo "Starting autonomous inspection system in tmux session: $SESSION"
tmux new-session -d -s "$SESSION" -n "robot"
tmux set-window-option -t "$SESSION" pane-border-status top

FIRST_PANE=1
run() {
  if [ "$FIRST_PANE" -eq 1 ]; then
    FIRST_PANE=0
  else
    tmux split-window -t "$SESSION"
    tmux select-layout -t "$SESSION" tiled
  fi
  tmux select-pane -t "$SESSION" -T "$1"
  tmux send-keys -t "$SESSION" "$SRC && $2" C-m
  sleep "${3:-1}"
}

run "serial"  "ros2 run my_robot_system serial_node" 1
run "lidar"   "ros2 launch rplidar_ros rplidar_a3_launch.py" 2
run "robot"   "ros2 launch my_robot_system robot_launch.py" 1
run "pose"    "ros2 run my_robot_system pose_map" 1
run "camera"  "ros2 run my_robot_system recognition_node" 1
run "thermal" "ros2 run my_robot_system thermo_rgb_fusion_node" 1
run "api"     "ros2 run my_robot_system ros_api" 1

tmux select-pane -t "$SESSION:0.0"

if [[ "${1:-}" == "-a" || "${1:-}" == "--attach" ]]; then
  tmux attach-session -t "$SESSION"
else
  echo "Started. Attach with: tmux attach -t $SESSION"
fi
