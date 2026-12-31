pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Wayland
import "../notifications" as Notif

Singleton {
    id: root

    readonly property int maxStoredNotifications: 50

    property bool historyReady: false
    property var earlyNotifications: []

    component NotifTimer: Timer {
        required property int id
        property int originalInterval: 5000
        property bool isPaused: false
        property real startTime: Date.now()

        interval: originalInterval
        running: !isPaused
        repeat: false

        Component.onCompleted: {
            if (running) {
                restart();
            }
        }

        function pause() {
            if (!isPaused) {
                isPaused = true;
                stop();
            }
        }

        function resume() {
            if (isPaused) {
                isPaused = false;
                interval = originalInterval;
                startTime = Date.now();
                start();
            }
        }

        function triggerTimeout() {
            root.timeoutNotification(id);
        }

        onTriggered: triggerTimeout()

        onRunningChanged: {
            if (running) {
                startTime = Date.now();
            }
        }
    }

    property bool silent: false
    property var list: []
    property var popupList: list.filter(notif => notif.popup)
    property bool popupInhibited: silent
    property var latestTimeForApp: ({})
    property var totalCounts: ({})  // Conteo total independiente del almacenamiento: {appName: {summary: count}}
    property var timersById: ({})
    property var pendingTimeoutIds: []

    Component {
        id: notifTimerComponent
        NotifTimer {}
    }

    function jsonToNotif(json) {
        return {
            "id": json.id,
            "actions": json.actions || [],
            "appIcon": json.appIcon || "",
            "appName": json.appName,
            "body": json.body,
            "image": json.image || "",
            "summary": json.summary,
            "time": json.time,
            "urgency": json.urgency,
            // Restored entries have no live D-Bus action target in this session.
            "isCached": true,
            "popup": false  // No popup para notificaciones cargadas
        };
    }

    // Match each local completion to at most one desktop notification, in either order.
    property var codexEvents: []
    property int nextLocalId: -1

    function matchCodex(title, native) {
        const now = Date.now();
        codexEvents = codexEvents.filter(event => now - event.time < 5000);
        const index = codexEvents.findIndex(event => native !== event.native
            && (event.title === title || event.title === "Codex" || title === "Codex"));
        if (index >= 0)
            return codexEvents.splice(index, 1)[0];
        const event = {title, native, time: now, popupId: 0};
        codexEvents.push(event);
        return null;
    }

    function codexFinished(title) {
        if (popupInhibited || matchCodex(title, false)) return;
        codexDelay.start();
    }

    Timer {
        id: codexDelay
        interval: 900
        onTriggered: {
            for (const event of root.codexEvents) {
                if (event.native || event.popupId || root.popupInhibited) continue;
                event.popupId = root.nextLocalId--;
                const popup = {
                    id: event.popupId, time: Date.now(), appName: "Codex",
                    summary: event.title, body: "", completionAgent: "Codex",
                    actions: [], appIcon: LiveActivities.codexIcon, image: "", urgency: "1"
                };
                root.showPopup(popup, 5000);
                root.list = root.trimStoredNotifications([...root.list, popup]);
            }
        }
    }

    function completionAgent(notification) {
        if (!notification.summary || notification.urgency === NotificationUrgency.Critical)
            return "";
        const actions = notification.actions || [];
        if (actions.length > 1 || (actions.length && actions[0].identifier !== "default"))
            return "";
        if (/^antigravity(-ide)?$/i.test(notification.appName)
                && /^Agent finished:\s*\S/i.test(notification.body))
            return "Antigravity";

        // Some Codex builds send their desktop notifications under the ChatGPT name.
        if (/^codex(-desktop)?$/i.test(notification.appName)
                || /^codex(-desktop)?(\.desktop)?$/i.test(notification.desktopEntry))
            return "Codex";
        if (/^chatgpt$/i.test(notification.appName) && actions.length === 1
                && (LiveActivities.codexTasks > 0 || Date.now() - LiveActivities.lastCodexCompletion < 5000))
            return "Codex";
        return "";
    }

    function notificationToObject(notification) {
        const id = notification.id + root.idOffset;
        notification.closed.connect(function (reason) {
            if (reason === 1 || reason === 3) {
                root.timeoutNotification(id);
            }
        });
        return {
            "id": id,
            "actions": notification.actions ? notification.actions.map(action => ({
                        "identifier": action.identifier,
                        "text": action.text
                    })) : [],
            "appIcon": notification.appIcon || "",
            "appName": notification.appName || "",
            "desktopEntry": notification.desktopEntry || "",
            "completionAgent": root.completionAgent(notification),
            "body": notification.body || "",
            "image": notification.image || "",
            "summary": notification.summary || "",
            "time": Date.now(),
            "urgency": notification.urgency !== undefined ? notification.urgency.toString() : "normal",
            "isCached": false,
            "popup": false
        };
    }

    Component {
        id: imageCache
        Notif.NotificationImageCache {}
    }

    function cacheImages(notif) {
        const fields = ["image", "appIcon"];
        for (const field of fields) {
            const url = String(notif[field] || "");
            if (field === "appIcon" && url === String(notif.image)) continue;
            if (!url.startsWith("image://") && !url.startsWith("file:///") && !url.startsWith("/")) continue;
            imageCache.createObject(root, {
                sourceUrl: url.startsWith("/") ? "file://" + url : url,
                onCached: png => {
                    if (!root.list.includes(notif)) return;
                    for (const key of fields) {
                        if (String(notif[key]) === url) notif[key] = png;
                    }
                    root.saveNotifications(notif);
                }
            });
        }
    }

    function saveNotifications(changed) {
        if (!historyReady) return;
        const stored = root.list.filter(n => n.id >= 0);
        ShellServices.send({service: "history", op: "sync", ids: stored.map(n => n.id),
            updates: changed ? [changed] : stored});
    }

    Connections {
        target: ShellServices
        function onStopped() {
            if (root.historyReady) root.saveNotifications();
            else ShellServices.send({service: "history", op: "load"});
        }
        function onReply(service, data) {
            if (service !== "history") return;
            if (data.error) {
                console.warn("Notification history:", data.error);
                if (!root.historyReady) root.finishLoading([], 0, false);
            } else if (data.items) {
                root.finishLoading(data.items, data.offset, true);
            }
        }
    }

    function finishLoading(items, offset, writable) {
        root.idOffset = offset;
        root.list = items.map(jsonToNotif).concat(root.list);
        historyReady = writable;
        const pending = earlyNotifications || [];
        earlyNotifications = null;
        for (const notification of pending) {
            if (notification) root.acceptNotification(notification);
        }
        root.initDone();
    }

    onListChanged: {
        // Update latest time for each app
        root.list.forEach(notif => {
            if (!root.latestTimeForApp[notif.appName] || notif.time > root.latestTimeForApp[notif.appName]) {
                root.latestTimeForApp[notif.appName] = Math.max(root.latestTimeForApp[notif.appName] || 0, notif.time);
            }
        });
        // Remove apps that no longer have notifications
        Object.keys(root.latestTimeForApp).forEach(appName => {
            if (!root.list.some(notif => notif.appName === appName)) {
                delete root.latestTimeForApp[appName];
            }
        });
    }

    function appNameListForGroups(groups) {
        return Object.keys(groups).sort((a, b) => {
            // Sort by time, descending
            return groups[b].time - groups[a].time;
        });
    }

    function groupsForList(list) {
        const groups = {};
        list.forEach((notif, index) => {
            // Verificar que la notificación es válida antes de agruparla
            if (!notif || !notif.appName || (!notif.summary && !notif.body)) {
                return;
            }

            if (!groups[notif.appName]) {
                groups[notif.appName] = {
                    appName: notif.appName,
                    appIcon: notif.appIcon,
                    notifications: [],
                    time: 0,
                    totalCount: 0  // Conteo independiente del almacenamiento
                };
            }
            groups[notif.appName].notifications.push(notif);
            groups[notif.appName].totalCount++;
            // Always set to the latest time in the group
            groups[notif.appName].time = latestTimeForApp[notif.appName] || notif.time;
        });

        return groups;
    }

    property var groupsByAppName: groupsForList(root.list)
    property var popupGroupsByAppName: groupsForList(root.popupList)
    property var appNameList: appNameListForGroups(root.groupsByAppName)
    property var popupAppNameList: appNameListForGroups(root.popupGroupsByAppName)

    // Quickshell's notification IDs starts at 1 on each run, while saved notifications
    // can already contain higher IDs. This is for avoiding id collisions
    property int idOffset
    signal initDone
    signal notify(notification: var)
    signal discard(id: var)
    signal discardAll
    signal timeout(id: var)

    function showPopup(notif, timeout) {
        notif.popup = true;
        timersById[notif.id] = notifTimerComponent.createObject(root, {
            id: notif.id,
            interval: timeout <= 0 ? 5000 : timeout
        });
    }

    NotificationServer {
        id: notifServer
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        bodySupported: true
        imageSupported: true
        keepOnReload: false
        persistenceSupported: true

        onNotification: notification => {
            // Verificar que la notificación tiene contenido válido antes de procesarla
            if (!notification || (!notification.summary && !notification.body)) {
                return;
            }

            notification.tracked = true;
            if (root.earlyNotifications !== null)
                root.earlyNotifications.push(notification);
            else
                root.acceptNotification(notification);
        }
    }

    function acceptNotification(notification) {
        const newNotifObject = notificationToObject(notification);

        const match = newNotifObject.completionAgent === "Codex"
            ? root.matchCodex(newNotifObject.summary, true) : null;
        const timeout = notification.expireTimeout;
        if (!root.popupInhibited && !match?.popupId)
            root.showPopup(newNotifObject, timeout);

        // Upgrade a visible fallback in place. Never reopen an already dismissed banner.
        Qt.callLater(() => {
            const index = match?.popupId
                ? root.list.findIndex(n => n.id === match.popupId && n.popup) : -1;
            const next = root.list.slice();
            if (index >= 0) {
                root.destroyTimer(match.popupId);
                newNotifObject.replacesPopupId = match.popupId;
                if (!root.popupInhibited) root.showPopup(newNotifObject, timeout);
                next[index] = newNotifObject;
            } else {
                next.push(newNotifObject);
            }
            root.list = trimStoredNotifications(next);
            root.cacheImages(newNotifObject);
            saveNotifications(newNotifObject);
        });

        root.notify(newNotifObject);
    }

    function trimStoredNotifications(notifications) {
        if (notifications.length <= root.maxStoredNotifications)
            return notifications;

        const sorted = notifications.slice(0).sort((a, b) => b.time - a.time);
        const keepById = {};
        sorted.slice(0, root.maxStoredNotifications).forEach(notif => {
            keepById[notif.id] = true;
        });
        return notifications.filter(notif => keepById[notif.id]);
    }

    function discardNotification(id) {
        const index = root.list.findIndex(notif => notif.id === id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex(notif => notif.id + root.idOffset === id);
        if (index !== -1) {
            root.list.splice(index, 1);
            destroyTimer(id);
            triggerListChange();
            saveNotifications();
        }
        if (notifServerIndex !== -1) {
            notifServer.trackedNotifications.values[notifServerIndex].dismiss();
        }
        root.discard(id);
    }

    function discardNotifications(ids) {
        if (!ids || ids.length === 0)
            return;

        var idsMap = {};
        ids.forEach(id => {
            idsMap[id] = true;
        });

        const newList = root.list.filter(notif => !idsMap[notif.id]);
        const removedCount = root.list.length - newList.length;

        if (removedCount > 0) {
            root.list = newList;
            ids.forEach(id => destroyTimer(id));
            triggerListChange();
            saveNotifications();
        }

        ids.forEach(id => {
            const notifServerIndex = notifServer.trackedNotifications.values.findIndex(notif => notif.id + root.idOffset === id);
            if (notifServerIndex !== -1) {
                notifServer.trackedNotifications.values[notifServerIndex].dismiss();
            }
            root.discard(id);
        });
    }

    function discardAllNotifications() {
        Object.keys(root.timersById).forEach(id => destroyTimer(id));
        root.list = [];
        triggerListChange();
        saveNotifications();
        notifServer.trackedNotifications.values.forEach(notif => {
            notif.dismiss();
        });
        root.discardAll();
    }

    signal timeoutWithAnimation(id: var)

    Timer {
        id: timeoutAnimationTimer
        interval: 350
        running: false
        repeat: false
        onTriggered: {
            const ids = root.pendingTimeoutIds.slice(0);
            root.pendingTimeoutIds = [];
            ids.forEach(notifId => {
                const index = root.list.findIndex(notif => notif.id === notifId);
                if (index !== -1 && root.list[index] != null) {
                    root.list[index].popup = false;
                }
                root.timeout(notifId);
            });
            if (ids.length > 0) {
                triggerListChange();
            }
        }
    }

    function timeoutNotification(id) {
        destroyTimer(id);
        root.timeoutWithAnimation(id);
        const newIds = root.pendingTimeoutIds.slice(0);
        if (newIds.indexOf(id) === -1) {
            newIds.push(id);
        }
        root.pendingTimeoutIds = newIds;
        timeoutAnimationTimer.restart();
    }

    function timeoutAll() {
        root.popupList.forEach(notif => {
            root.timeout(notif.id);
        });
        root.popupList.forEach(notif => {
            notif.popup = false;
            destroyTimer(notif.id);
        });
        triggerListChange();
    }

    function attemptInvokeAction(id, notifIdentifier, autoDiscard = true) {
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex(notif => notif.id + root.idOffset === id);
        if (notifServerIndex === -1) return false;
        const notif = notifServer.trackedNotifications.values[notifServerIndex];
        const action = notif.actions.find(action => action.identifier === notifIdentifier);
        if (!action) return false;
        action.invoke();
        if (autoDiscard) root.discardNotification(id);
        return true;
    }

    function pauseGroupTimers(appName) {
        root.popupList.forEach(notif => {
            const timer = root.timersById[notif.id];
            if (notif.appName === appName && timer) {
                timer.pause();
            }
        });
    }

    function resumeGroupTimers(appName) {
        root.popupList.forEach(notif => {
            const timer = root.timersById[notif.id];
            if (notif.appName === appName && timer) {
                timer.resume();
            }
        });
    }

    function pauseAllTimers() {
        root.popupList.forEach(notif => {
            const timer = root.timersById[notif.id];
            if (timer) {
                timer.pause();
            }
        });
    }

    function resumeAllTimers() {
        root.popupList.forEach(notif => {
            const timer = root.timersById[notif.id];
            if (timer) {
                timer.resume();
            }
        });
    }

    function hideBanner(message) {
        if (!message?.popup)
            return;
        destroyTimer(message.id);
        message.popup = false;
        triggerListChange();
    }

    function openBanner(message) {
        if (!message?.popup)
            return false;
        if (attemptInvokeAction(message.id, "default"))
            return true;

        // A custom action such as Reply is never a substitute for opening the app.
        const target = message.completionAgent === "Antigravity" ? "antigravity-ide"
            : message.desktopEntry || message.appName;
        const window = ToplevelManager.toplevels.values.find(
            item => TaskbarApps.isSameApp(item.appId, target));
        hideBanner(message);
        if (!window)
            return false;
        window.activate();
        return true;
    }

    function hideAllPopups() {
        root.popupList.forEach(notif => {
            notif.popup = false;
            destroyTimer(notif.id);
        });
        triggerListChange();
    }

    function triggerListChange() {
        root.list = root.list.filter(n => n.id >= 0 || n.popup);
    }

    function destroyTimer(id) {
        const timer = root.timersById[id];
        if (!timer)
            return;
        timer.stop();
        timer.destroy();
        delete root.timersById[id];
    }

    Component.onCompleted: {
        ShellServices.send({service: "history", op: "load"});
    }
}
