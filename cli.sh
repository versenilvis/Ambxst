#!/usr/bin/env bash
# Ambxst CLI - It was needed, so here it is. lol

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# fast path for run command via ipc pipe
if [ "${1:-}" = "run" ]; then
	cmd="${2:-}"
	if [ -z "$cmd" ]; then
		echo "Error: No command specified for run"
		exit 1
	fi

	pipe="/tmp/ambxst_ipc.pipe"
	pid_file="${XDG_RUNTIME_DIR:-/tmp}/ambxst-ipc-listener.pid"

	if [ -p "$pipe" ] && [ -f "$pid_file" ] && kill -0 "$(cat "$pid_file" 2>/dev/null)" 2>/dev/null; then
		printf '%s\n' "$cmd" >"$pipe"
		exit 0
	fi
fi

# auto-detect signature only when unset
if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" && ${1:-} != locked-session ]]; then
	detected_signature=""
	hypr_dir="/run/user/$(id -u)/hypr"
	if [ -d "$hypr_dir" ]; then
		latest_socket=$(find "$hypr_dir" -name ".socket.sock" -type s -printf "%T@ %p\n" 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2-)
		if [ -n "$latest_socket" ]; then
			detected_signature=$(basename "$(dirname "$latest_socket")")
		fi
	fi

	if [ -n "$detected_signature" ]; then
		export HYPRLAND_INSTANCE_SIGNATURE="$detected_signature"
	fi
fi

# Use environment variables if set by flake, otherwise fall back to PATH
QS_BIN="${AMBXST_QS:-qs}"
NIXGL_BIN="${AMBXST_NIXGL:-}"

export MALLOC_ARENA_MAX=2
# export QSG_RENDER_LOOP=basic

if [ -z "${QML2_IMPORT_PATH:-}" ]; then
	if command -v qs >/dev/null 2>&1; then
		true
	fi
fi

# If QML2_IMPORT_PATH is set (by wrapper or dev shell), ensure QML_IMPORT_PATH matches
if [ -n "${QML2_IMPORT_PATH:-}" ] && [ -z "${QML_IMPORT_PATH:-}" ]; then
	export QML_IMPORT_PATH="$QML2_IMPORT_PATH"
fi

show_help() {
	cat <<EOF
Ambxst CLI - Desktop Environment Control

Usage: ambxst [COMMAND]

Commands:
    (none)                            Launch Ambxst
    update                            Update Ambxst
    refresh                           Refresh local/dev profile (for developers)
    lock                              Activate lockscreen
    startup-lock                      Run the standalone Ambxst locker
    locked-session                    Start a new locked Hyprland session
    brightness <percent> [monitor]    Set brightness (0-100)
    brightness +/-<delta> [monitor]   Adjust brightness relatively
    brightness -s [monitor]           Save current brightness
    brightness -r [monitor]           Restore saved brightness
    brightness -l                     List monitors and their brightness
    help                              Show this help message

Examples:
    ambxst brightness 75              Set all monitors to 75%
    ambxst brightness 50 HDMI-A-1     Set HDMI-A-1 to 50%
    ambxst brightness +10             Increase brightness by 10%
    ambxst brightness -5 HDMI-A-1     Decrease HDMI-A-1 brightness by 5%
    ambxst brightness 10 -s           Save current, then set all to 10%
    ambxst brightness -s HDMI-A-1     Save current brightness of HDMI-A-1
    ambxst brightness -r              Restore saved brightness

EOF
}

find_ambxst_pids() {
	local p cmd
	{
		pgrep -x qs 2>/dev/null || true
		pgrep -x quickshell 2>/dev/null || true
	} | sort -u | while read -r p; do
		[ -r "/proc/$p/cmdline" ] || continue
		cmd=$(tr '\0' ' ' <"/proc/$p/cmdline" 2>/dev/null || true)
		if echo "$cmd" | grep -qE "(${SCRIPT_DIR}/shell\.qml|[[:space:]]shell\.qml)"; then
			echo "$p"
		fi
	done
}

find_ambxst_pid() {
	find_ambxst_pids | head -1
}

dispatch_dpms() {
	local state="$1"
	local lock_file="${XDG_RUNTIME_DIR:-/tmp}/ambxst-dpms.lock"
	local stamp_file="${XDG_RUNTIME_DIR:-/tmp}/ambxst-dpms-${state}.stamp"
	local now last

	now=$(date +%s)
	mkdir -p "$(dirname "$lock_file")"

	(
		flock 9
		last=$(cat "$stamp_file" 2>/dev/null || echo 0)
		if [ $((now - last)) -lt 2 ]; then
			exit 0
		fi
		printf '%s\n' "$now" >"$stamp_file"
		if [ "$state" = "on" ]; then
			hyprctl eval 'hl.dsp.dpms(true)' 2>/dev/null || hyprctl dispatch dpms on 2>/dev/null
		else
			hyprctl eval 'hl.dsp.dpms(false)' 2>/dev/null || hyprctl dispatch dpms off 2>/dev/null
		fi
	) 9>"$lock_file"
}

case "${1:-}" in
locked-session)
	if ! Hyprland --help 2>&1 | grep -q -- '--locked-cmd'; then
		echo "This Hyprland version lacks --locked-cmd" >&2
		exit 1
	fi
	# Both startup commands inherit this one-shot gate, regardless of launch order.
	if [[ -n ${XDG_RUNTIME_DIR:-} ]] && gate=$(mktemp -d "$XDG_RUNTIME_DIR/ambxst-startup.XXXXXXXX"); then
		export AMBXST_STARTUP_GATE="$gate"
	fi
	exec start-hyprland -- --locked-cmd "ambxst startup-lock"
	;;
startup-lock)
	exec ${NIXGL_BIN:+"$NIXGL_BIN"} "$QS_BIN" -p "${SCRIPT_DIR}/StartupLock.qml"
	;;
update)
	echo "Updating Ambxst..."
	if [ -d "${SCRIPT_DIR}/.git" ]; then
		git -C "${SCRIPT_DIR}" pull --ff-only
		if command -v cargo >/dev/null 2>&1 && [ -d "${SCRIPT_DIR}/ambxst-daemon" ]; then
			echo "Rebuilding ambxst-daemon..."
			cargo build --release --manifest-path "${SCRIPT_DIR}/ambxst-daemon/Cargo.toml"
			install -m 755 "${SCRIPT_DIR}/ambxst-daemon/target/release/ambxst-daemon" "${SCRIPT_DIR}/bin/ambxst-daemon"
			install -m 755 "${SCRIPT_DIR}/ambxst-daemon/target/release/ambxst-capture" "${SCRIPT_DIR}/bin/ambxst-capture"
			install -m 755 "${SCRIPT_DIR}/ambxst-daemon/target/release/ambxst-services" "${SCRIPT_DIR}/bin/ambxst-services"
		fi
		echo "Ambxst updated successfully."
	else
		exec curl -fsSL https://raw.githubusercontent.com/versenilvis/Ambxst/main/install.sh | bash
	fi
	;;
refresh)
	echo "Refreshing Ambxst profile..."
	exec nix profile upgrade Ambxst --refresh --impure
	;;
run)
	cmd="${2:-}"
	pipe="/tmp/ambxst_ipc.pipe"
	pid_file="${XDG_RUNTIME_DIR:-/tmp}/ambxst-ipc-listener.pid"

	if [ -z "$cmd" ]; then
		echo "Error: No command specified for run"
		exit 1
	fi

	# fast path write directly to pipe
	if [ -p "$pipe" ] && [ -f "$pid_file" ] && kill -0 "$(cat "$pid_file" 2>/dev/null)" 2>/dev/null; then
		printf '%s\n' "$cmd" >"$pipe"
		exit 0
	fi

	# fallback path use native qs ipc directly
	PID=$(find_ambxst_pid)
	if [ -n "$PID" ]; then
		exec qs ipc --pid "$PID" call ambxst run "$cmd"
	fi

	echo "Error: Ambxst is not running"
	exit 1
	;;
lock)
	# Trigger lockscreen via quickshell-ipc
	PID=$(find_ambxst_pid)
	if [ -z "$PID" ]; then
		echo "Error: Ambxst is not running"
		exit 1
	fi
	qs ipc --pid "$PID" call ambxst run lockscreen 2>/dev/null || {
		echo "Error: Could not activate lockscreen"
		exit 1
	}
	;;
reload)
	PIDS=$(find_ambxst_pids)
	if [ -n "$PIDS" ]; then
		echo "Stopping Ambxst (PID $(echo "$PIDS" | tr '\n' ' '))..."
		# shellcheck disable=SC2086
		kill $PIDS 2>/dev/null || true
		# Bounded wait: a wedged instance must not block the restart forever.
		for _ in $(seq 50); do
			[ -z "$(find_ambxst_pids)" ] && break
			sleep 0.1
		done
		LEFT=$(find_ambxst_pids)
		if [ -n "$LEFT" ]; then
			echo "Force killing $(echo "$LEFT" | tr '\n' ' ')..."
			# shellcheck disable=SC2086
			kill -9 $LEFT 2>/dev/null || true
			sleep 0.3
		fi
	fi
	pkill -f ambxst-daemon || true
	pkill -f "ipc_listener.sh" || true
	rm -f "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/ambxst-daemon.sock"
	rm -f /tmp/ambxst_ipc.pipe "${XDG_RUNTIME_DIR:-/tmp}/ambxst-ipc-listener.pid"
	nohup setsid "${SCRIPT_DIR}/cli.sh" </dev/null >/tmp/ambxst_reload_start.log 2>&1 &
	;;
quit)
	pkill -f "ipc_listener.sh" || true
	rm -f /tmp/ambxst_ipc.pipe "${XDG_RUNTIME_DIR:-/tmp}/ambxst-ipc-listener.pid"
	PIDS=$(find_ambxst_pids)
	if [ -n "$PIDS" ]; then
		echo "Stopping Ambxst (PID $(echo "$PIDS" | tr '\n' ' '))..."
		# shellcheck disable=SC2086
		kill $PIDS 2>/dev/null || true
	else
		echo "Ambxst is not running"
	fi
	;;
screen)
	SUB="${2:-}"
	if [ "$SUB" = "off" ]; then
		if command -v wlopm &>/dev/null; then
			wlopm --off '*'
		elif command -v hyprctl &>/dev/null; then
			dispatch_dpms off
		else
			notify-send "Screen Off" "Not supported on this compositor yet"
		fi
	elif [ "$SUB" = "on" ]; then
		if command -v wlopm &>/dev/null; then
			wlopm --on '*'
		elif command -v hyprctl &>/dev/null; then
			dispatch_dpms on
		else
			notify-send "Screen On" "Not supported on this compositor yet"
		fi
	else
		echo "Usage: ambxst screen [on|off]"
		exit 1
	fi
	;;
suspend)
	if command -v systemctl &>/dev/null; then
		systemctl suspend
	elif command -v loginctl &>/dev/null; then
		loginctl suspend
	else
		# Fallback to D-Bus
		dbus-send --system --print-reply --dest=org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager.Suspend boolean:true
	fi
	;;
brightness)
	PID=$(find_ambxst_pid)
	if [ -z "$PID" ]; then
		echo "Error: Ambxst is not running"
		exit 1
	fi

	BRIGHTNESS_SAVE_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/Ambxst/brightness_saved.txt"
	mkdir -p "$(dirname "$BRIGHTNESS_SAVE_FILE")"

	# Parse arguments
	ARG2="${2:-}"
	ARG3="${3:-}"
	ARG4="${4:-}"

	# Handle list flag
	if [ "$ARG2" = "-l" ] || [ "$ARG2" = "--list" ]; then
		echo "Monitors:"
		if command -v hyprctl &>/dev/null; then
			hyprctl monitors -j 2>/dev/null | jq -r '.[] | "  \(.name)"' || {
				echo "Error: Could not list monitors"
				exit 1
			}
		else
			echo "Error: hyprctl not found"
			exit 1
		fi
		exit 0
	fi

	# Handle restore flag
	if [ "$ARG2" = "-r" ] || [ "$ARG2" = "--restore" ]; then
		if [ ! -f "$BRIGHTNESS_SAVE_FILE" ]; then
			echo "Error: No saved brightness found. Use -s to save first."
			exit 1
		fi

		MONITOR="${ARG3:-}"

		if [ -z "$MONITOR" ]; then
			# Restore all monitors
			while IFS=: read -r name value; do
				if [ -n "$name" ] && [ -n "$value" ]; then
					NORMALIZED=$(awk "BEGIN {printf \"%.2f\", $value / 100}")
					qs ipc --pid "$PID" call brightness set "$NORMALIZED" "$name" 2>/dev/null || {
						echo "Warning: Could not restore brightness for $name"
					}
				fi
			done <"$BRIGHTNESS_SAVE_FILE"
			echo "Restored brightness for all monitors"
		else
			# Restore specific monitor
			VALUE=$(grep "^${MONITOR}:" "$BRIGHTNESS_SAVE_FILE" | cut -d: -f2)
			if [ -z "$VALUE" ]; then
				echo "Error: No saved brightness for monitor $MONITOR"
				exit 1
			fi
			NORMALIZED=$(awk "BEGIN {printf \"%.2f\", $VALUE / 100}")
			qs ipc --pid "$PID" call brightness set "$NORMALIZED" "$MONITOR" 2>/dev/null || {
				echo "Error: Could not restore brightness for $MONITOR"
				exit 1
			}
			echo "Restored brightness for $MONITOR to ${VALUE}%"
		fi
		exit 0
	fi

	# Parse value and monitor/flags
	VALUE=""
	MONITOR=""
	SAVE_FLAG=false
	RELATIVE_MODE=false
	RELATIVE_DELTA=0

	if [[ "$ARG2" =~ ^[0-9]+$ ]]; then
		VALUE="$ARG2"
		if [ "$ARG3" = "-s" ] || [ "$ARG3" = "--save" ]; then
			SAVE_FLAG=true
		elif [ -n "$ARG3" ] && [ "$ARG3" != "-s" ] && [ "$ARG3" != "--save" ]; then
			MONITOR="$ARG3"
			if [ "$ARG4" = "-s" ] || [ "$ARG4" = "--save" ]; then
				SAVE_FLAG=true
			fi
		fi
	elif [[ "$ARG2" =~ ^[+-][0-9]+$ ]]; then
		# Relative mode: +10 or -5
		RELATIVE_MODE=true
		RELATIVE_DELTA="$ARG2"
		if [ -n "$ARG3" ] && [ "$ARG3" != "-s" ] && [ "$ARG3" != "--save" ]; then
			MONITOR="$ARG3"
			if [ "$ARG4" = "-s" ] || [ "$ARG4" = "--save" ]; then
				SAVE_FLAG=true
			fi
		elif [ "$ARG3" = "-s" ] || [ "$ARG3" = "--save" ]; then
			SAVE_FLAG=true
		fi
	elif [ "$ARG2" = "-s" ] || [ "$ARG2" = "--save" ]; then
		# Just save, no value change
		MONITOR="${ARG3:-}"
		if [ -z "$MONITOR" ]; then
			# Save all monitors
			bash "${SCRIPT_DIR}/scripts/brightness_list.sh" >"${BRIGHTNESS_SAVE_FILE}.tmp" 2>/dev/null || {
				echo "Warning: Could not query current brightness"
			}
			# Skip saving if brightness is 0 (screen off state) and we already have a save
			if [ -f "${BRIGHTNESS_SAVE_FILE}.tmp" ]; then
				# Check if all values are 0 or very low (screen off state)
				ALL_ZERO=true
				while IFS=: read -r name bright; do
				if [ -n "$bright" ] && [ "$bright" -gt 15 ]; then
						ALL_ZERO=false
						break
					fi
				done <"${BRIGHTNESS_SAVE_FILE}.tmp"
				
				# Only save if not all zero, OR if no previous save exists
				if [ "$ALL_ZERO" = true ] && [ -f "$BRIGHTNESS_SAVE_FILE" ]; then
					echo "Skipped saving - brightness at 0 (keeping previous save)"
					rm -f "${BRIGHTNESS_SAVE_FILE}.tmp"
				else
					while IFS=: read -r name bright; do
						if [ -n "$name" ] && [ -n "$bright" ]; then
							echo "${name}:${bright}"
						fi
					done <"${BRIGHTNESS_SAVE_FILE}.tmp" >"$BRIGHTNESS_SAVE_FILE"
					rm -f "${BRIGHTNESS_SAVE_FILE}.tmp"
					echo "Saved current brightness for all monitors"
				fi
			fi
		else
			# Save specific monitor
			CURRENT_LINE=$(bash "${SCRIPT_DIR}/scripts/brightness_list.sh" 2>/dev/null | grep "^${MONITOR}:")
			if [ -z "$CURRENT_LINE" ]; then
				echo "Error: Monitor $MONITOR not found"
				exit 1
			fi
			CURRENT=$(echo "$CURRENT_LINE" | cut -d: -f2)
			if [ -f "$BRIGHTNESS_SAVE_FILE" ]; then
				grep -v "^${MONITOR}:" "$BRIGHTNESS_SAVE_FILE" >"${BRIGHTNESS_SAVE_FILE}.tmp" 2>/dev/null || true
				echo "${MONITOR}:${CURRENT}" >>"${BRIGHTNESS_SAVE_FILE}.tmp"
				mv "${BRIGHTNESS_SAVE_FILE}.tmp" "$BRIGHTNESS_SAVE_FILE"
			else
				echo "${MONITOR}:${CURRENT}" >"$BRIGHTNESS_SAVE_FILE"
			fi
			echo "Saved current brightness for $MONITOR (${CURRENT}%)"
		fi
		exit 0
	else
		echo "Error: Invalid brightness value. Must be 0-100 or +/-delta."
		echo "Run 'ambxst help' for usage information"
		exit 1
	fi

	# Handle relative mode - use IPC adjust function directly
	if [ "$RELATIVE_MODE" = true ]; then
		# Convert delta to 0-1 range
		NORMALIZED_DELTA=$(awk "BEGIN {printf \"%.2f\", $RELATIVE_DELTA / 100}")

		if [ -z "$MONITOR" ]; then
			qs ipc --pid "$PID" call brightness adjust "$NORMALIZED_DELTA" "" 2>/dev/null || {
				echo "Error: Could not adjust brightness"
				exit 1
			}
			echo "Adjusted brightness by ${RELATIVE_DELTA}% for all monitors"
		else
			qs ipc --pid "$PID" call brightness adjust "$NORMALIZED_DELTA" "$MONITOR" 2>/dev/null || {
				echo "Error: Could not adjust brightness for $MONITOR"
				exit 1
			}
			echo "Adjusted brightness by ${RELATIVE_DELTA}% for $MONITOR"
		fi
		exit 0
	fi

	# Validate brightness range
	if [ "$VALUE" -lt 0 ] || [ "$VALUE" -gt 100 ]; then
		echo "Error: Brightness must be between 0 and 100"
		exit 1
	fi

	# Save current brightness if requested
	if [ "$SAVE_FLAG" = true ]; then
		if [ -z "$MONITOR" ]; then
			# Save all monitors - we need to get current brightness
			# For simplicity, we'll use a helper script to query current brightness
			bash "${SCRIPT_DIR}/scripts/brightness_list.sh" >"${BRIGHTNESS_SAVE_FILE}.tmp" 2>/dev/null || {
				echo "Warning: Could not query current brightness"
			}
			# Convert format from name:brightness:method to name:brightness
			# Skip saving if brightness is 0 (screen off state) and we already have a save
			if [ -f "${BRIGHTNESS_SAVE_FILE}.tmp" ]; then
				# Check if all values are 0 or very low (screen off state)
				ALL_ZERO=true
				while IFS=: read -r name bright; do
					if [ -n "$bright" ] && [ "$bright" -gt 15 ]; then
						ALL_ZERO=false
						break
					fi
				done <"${BRIGHTNESS_SAVE_FILE}.tmp"
				
				# Only save if not all zero, OR if no previous save exists
				if [ "$ALL_ZERO" = true ] && [ -f "$BRIGHTNESS_SAVE_FILE" ]; then
					echo "Skipped saving - brightness at 0 (keeping previous save)"
					rm -f "${BRIGHTNESS_SAVE_FILE}.tmp"
				else
					while IFS=: read -r name bright; do
						if [ -n "$name" ] && [ -n "$bright" ]; then
							echo "${name}:${bright}"
						fi
					done <"${BRIGHTNESS_SAVE_FILE}.tmp" >"$BRIGHTNESS_SAVE_FILE"
					rm -f "${BRIGHTNESS_SAVE_FILE}.tmp"
					echo "Saved current brightness for all monitors"
				fi
			fi
		else
			# Save specific monitor
			CURRENT_LINE=$(bash "${SCRIPT_DIR}/scripts/brightness_list.sh" 2>/dev/null | grep "^${MONITOR}:")
			if [ -z "$CURRENT_LINE" ]; then
				echo "Error: Monitor $MONITOR not found"
				exit 1
			fi
			CURRENT=$(echo "$CURRENT_LINE" | cut -d: -f2)
			# Update or append to save file
			if [ -f "$BRIGHTNESS_SAVE_FILE" ]; then
				grep -v "^${MONITOR}:" "$BRIGHTNESS_SAVE_FILE" >"${BRIGHTNESS_SAVE_FILE}.tmp" 2>/dev/null || true
				echo "${MONITOR}:${CURRENT}" >>"${BRIGHTNESS_SAVE_FILE}.tmp"
				mv "${BRIGHTNESS_SAVE_FILE}.tmp" "$BRIGHTNESS_SAVE_FILE"
			else
				echo "${MONITOR}:${CURRENT}" >"$BRIGHTNESS_SAVE_FILE"
			fi
			echo "Saved current brightness for $MONITOR (${CURRENT}%)"
		fi
	fi

	# Set brightness
	NORMALIZED=$(awk "BEGIN {printf \"%.2f\", $VALUE / 100}")

	if [ -z "$MONITOR" ]; then
		# Set all monitors
		qs ipc --pid "$PID" call brightness set "$NORMALIZED" "" 2>/dev/null || {
			echo "Error: Could not set brightness"
			exit 1
		}
		echo "Set brightness to ${VALUE}% for all monitors"
	else
		# Set specific monitor
		qs ipc --pid "$PID" call brightness set "$NORMALIZED" "$MONITOR" 2>/dev/null || {
			echo "Error: Could not set brightness for $MONITOR"
			exit 1
		}
		echo "Set brightness to ${VALUE}% for $MONITOR"
	fi
	;;
help | --help | -h)
	show_help
	;;
"")
	# Only defer desktop work. Hyprland owns the lock independently of this timeout.
	gate=${AMBXST_STARTUP_GATE:-}
	if [[ -n ${XDG_RUNTIME_DIR:-} && $gate == "$XDG_RUNTIME_DIR"/ambxst-startup.???????? && -d $gate ]]; then
		for ((i = 0; i < 60; i++)); do
			[[ -d $gate ]] || break
			sleep 0.05
		done
		if [[ -d $gate ]]; then
			echo "Timed out waiting for the first lock frame, starting desktop" >&2
			rmdir -- "$gate" 2>/dev/null || true
		fi
	fi
	unset AMBXST_STARTUP_GATE

	# Run daemon priority script (backgrounded to not block startup)
	bash "${SCRIPT_DIR}/scripts/daemon_priority.sh" &

	# restore brightness on startup if a saved file exists
	(sleep 3 && "$0" brightness -r) &

	# Set QS_ICON_THEME environment variable
	if command -v gsettings >/dev/null 2>&1; then
		export QS_ICON_THEME=$(gsettings get org.gnome.desktop.interface icon-theme | tr -d "'")
	else
		echo "DEBUG: gsettings not found in PATH" >&2
	fi

	# Force Qt6CT
	export QT_QPA_PLATFORMTHEME=qt6ct

	# Launch QuickShell with the main shell.qml
	# If NIXGL_BIN is set (NixOS/Nix setup), use it. Otherwise, just run qs directly.
	# --no-duplicate: if one is already up, exit instead of stacking a second
	# shell on top of it.
	if [ -n "$NIXGL_BIN" ]; then
		exec "$NIXGL_BIN" "$QS_BIN" -n -p "${SCRIPT_DIR}/shell.qml"
	else
		exec qs -n -p "${SCRIPT_DIR}/shell.qml"
	fi
	;;
*)
	echo "Error: Unknown command '$1'"
	echo "Run 'ambxst help' for usage information"
	exit 1
	;;
esac
