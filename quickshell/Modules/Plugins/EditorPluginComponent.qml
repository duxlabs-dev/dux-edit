import QtQml

// Root type of an editor plugin's main component. The host sets pluginId, pluginService and editor.
// A QtObject, not an Item: it has no place in a window, and children are helpers such as Process or Timer.
QtObject {
    id: root

    default property list<QtObject> resources

    property string pluginId: ""
    property var pluginService: null
    property var editor: null

    // [{id, title, icon, shortcut, menu, run}], shown in the window menu unless menu is false.
    property var commands: []
    property Component statusItem: null
    property Component sidePanel: null
    readonly property bool sidePanelShown: pluginService?.openPanel === pluginId

    function showSidePanel() {
        pluginService?.showSidePanel(pluginId);
    }

    function hideSidePanel() {
        pluginService?.hideSidePanel(pluginId);
    }

    function toggleSidePanel() {
        pluginService?.toggleSidePanel(pluginId);
    }

    onCommandsChanged: pluginService?.collectContributions()
    onStatusItemChanged: pluginService?.collectContributions()
    onSidePanelChanged: pluginService?.collectContributions()
}
