pragma Singleton

import QtQuick
import Quickshell

/**
 * Centralized state management service
 * Handles persistent state storage for all services
 */
Singleton {
    id: root

    property var state: ({})
    property bool initialized: false

    signal stateLoaded()

    Connections {
        target: ShellServices
        function onReply(service, data) {
            if (service !== "state") return;
            if (data.error) {
                console.warn("StateService:", data.error);
                return;
            }
            if (data.state !== undefined) {
                root.state = data.state;
                root.initialized = true;
                root.stateLoaded();
            }
        }
        function onStopped() {
            if (!root.initialized) root.load();
        }
    }

    /**
     * Get a value from state
     * @param key - The state key
     * @param defaultValue - Default value if key doesn't exist
     * @return The stored value or defaultValue
     */
    function get(key, defaultValue) {
        if (root.state[key] !== undefined) {
            return root.state[key];
        }
        return defaultValue;
    }

    /**
     * Set a value in state and persist it
     * @param key - The state key
     * @param value - The value to store
     */
    function set(key, value) {
        if (!root.initialized) {
            console.warn("StateService: Attempted to set state before initialization");
            return;
        }

        root.state[key] = value;
        save();
    }

    /**
     * Save current state to disk
     */
    function save() {
        if (!root.initialized) {
            return;
        }

        ShellServices.send({service: "state", op: "save", state: root.state});
    }

    /**
     * Load state from disk
     */
    function load() {
        ShellServices.send({service: "state", op: "load"});
    }

    /**
     * Clear all state
     */
    function clear() {
        root.state = {};
        save();
    }

    // Auto-load on creation
    Timer {
        interval: 50
        running: true
        repeat: false
        onTriggered: {
            if (!root.initialized) {
                root.load();
            }
        }
    }
}
