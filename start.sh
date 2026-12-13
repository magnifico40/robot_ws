#!/bin/bash
SESSION=chwast
WS_DIR="/home/radxa/Projects/robot_ws"
SRC="export ROS_DOMAIN_ID=0 RMW_IMPLEMENTATION=rmw_fastrtps_cpp ROS_AUTOMATIC_DISCOVERY_RANGE=SUBNET ROS_STATIC_PEERS=100.119.4.28 && source /opt/ros/jazzy/setup.bash && source $WS_DIR/install/setup.bash"


echo "=== CZYSZCZENIE STARYCH PROCESÓW ROS ==="


fuser -k 8000/tcp 2>/dev/null || true


pkill -9 -f \
  "ros2|ekf_node|slam_toolbox|navsat|nmea|static_transform|serial_node|camera_node|recognition_node|rplidar|sllidar|pose_map|ros_api|thermo_rgb_fusion_node|scan_to_scan_filter_chain|controller_server|planner_server|bt_navigator|lifecycle_manager" \
  2>/dev/null || true


ros2 daemon stop 2>/dev/null || true
sleep 1

echo "starting C.H.W.A.S.T"
tmux kill-session -t $SESSION 2>/dev/null || true
tmux new-session -d -s $SESSION
tmux set-window-option -t $SESSION pane-border-status top

run() {
  tmux split-window -t $SESSION
  tmux select-layout -t $SESSION tiled
  tmux select-pane -t $SESSION -T "$1"
  tmux send-keys -t $SESSION "bash -c '$SRC && $2'" C-m
  sleep "${3:-2}"
}

run "serial"  "ros2 run my_robot_system serial_node" 1
run "lidar"   "ros2 launch rplidar_ros rplidar_a3_launch.py" 2
run "robot"   "ros2 launch my_robot_system robot_launch.py" 1
run "pose"    "ros2 run my_robot_system pose_map" 1
run "camera"  "ros2 run my_robot_system recognition_node" 1
run "thermal" "ros2 run my_robot_system thermo_rgb_fusion_node" 1
run "api"     "ros2 run my_robot_system ros_api" 1


tmux select-pane -t $SESSION:0.0
#tmux a -t $SESSION
