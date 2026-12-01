pragma Singleton

import QtQuick
import Quickshell
import qs.DCommon.Common

Singleton {
    readonly property real padding: Style.spacingM
    readonly property real gutterPadding: Style.spacingS
    readonly property real splitMinWidth: Style.spacingXL * 8
    readonly property real splitMinHeight: Style.spacingXL * 4
    readonly property real splitKeyStep: Style.spacingXL * 2
    readonly property real findBarWidth: Style.spacingXL * 28
    readonly property int spellSuggestions: 6

    // Debounces, each armed by typing or an edit and single-shot.
    readonly property int findDelay: Timing.debounce
    readonly property int previewDelay: Timing.settle
    readonly property int autosaveDelay: Timing.hold
    readonly property int pluginWriteDelay: Timing.debounceSlow
    readonly property int vimPrefixDelay: Timing.settleSlow

    readonly property int windowMinWidth: 360
    readonly property int windowMinHeight: 320
    readonly property real settingsPageWidth: Style.dialogMaxWidth * 1.4
    readonly property real settingsSidebarWidth: Style.sidebarWidth

    readonly property real cardRadius: Style.cornerRadiusL
    function cardInset(width) {
        return width <= Style.smallBreakpoint ? Style.spacingXS : Style.windowInset;
    }

    readonly property real densityStepS: Style.densityLevel * Style.spacingXS
    readonly property real densityStepM: Style.densityLevel * Style.spacingS
    readonly property real settingsRowMinHeight: Style.listItemHeight + densityStepM
    readonly property real settingsRowMinHeightTwoLine: Style.listItemTwoLineHeight + densityStepM

    readonly property real minimapLineHeight: 2
    readonly property real minimapCharWidth: 1
    readonly property real minimapWidth: Style.spacingXL * 4
    // An older dux-qt-base has no TextMinimap, so Minimap.qml does not compile.
    readonly property bool minimapSupported: Qt.createComponent("Minimap.qml").status === Component.Ready

    // Lexers that read as prose: "auto" wraps them and leaves code unwrapped.
    readonly property var proseLexers: ["plaintext", "text", "markdown", "restructuredtext", "rst", "asciidoc", "org", "tex", "latex"]
}
