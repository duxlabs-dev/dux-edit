pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// The desktop light/dark preference, watched by the core over the portal.
Singleton {
    id: root

    // org.freedesktop.appearance color-scheme: 0 no preference, 1 dark, 2 light
    property int colorScheme: 0
    property bool available: false
    // DMS writes "no preference" for light mode, so only an explicit dark stays dark. No portal stays dark.
    readonly property bool prefersLight: available && colorScheme !== 1

    function apply(data) {
        root.available = data.available === true;
        root.colorScheme = data.colorScheme || 0;
    }

    function refresh() {
        Backend.call("system.colorScheme.get", null, result => {
            if (result.error)
                return;
            root.apply(result);
        });
    }

    Component.onCompleted: {
        Backend.subscribe("colorScheme", data => root.apply(data));
        if (Backend.connected)
            refresh();
    }

    Connections {
        target: Backend

        function onConnectedChanged() {
            if (Backend.connected)
                root.refresh();
        }
    }
}
