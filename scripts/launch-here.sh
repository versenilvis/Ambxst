#!/usr/bin/env bash
# Give launches from long-running launchers a fresh Hyprland workspace rule.
if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && command -v hyprctl >/dev/null; then
    printf -v command '%q ' "$@"
    if quoted=$(jq -Rn --arg command "$command" '$command'); then
        hyprctl eval "local ws = hl.get_active_workspace()
            assert(ws and ws.id > 0)
            hl.exec_cmd($quoted, {workspace = ws.id .. ' silent'})" >/dev/null && exit 0
    fi
fi
exec "$@"
