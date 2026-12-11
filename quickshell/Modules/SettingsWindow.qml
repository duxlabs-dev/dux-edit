pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Modules.Dialogs
import qs.Modules.Editor
import qs.Services
import "../DCommon/Common/WindowFit.js" as WindowFit

// Separate settings window, loaded only when SettingsData.settingsWindow === "window" and settings are open.
FloatingWindow {
    id: settingsWindow

    signal closeRequested

    property string page: ""

    function focusPage() {
        view.focusPage();
    }

    function editColor(label, current, apply) {
        inputDialog.acceptLabel = I18n.tr("Apply", "button that applies a color");
        inputDialog.placeholderText = "#rrggbb";
        inputDialog.show(I18n.tr("Color for %1", "dialog title; %1 is a syntax or surface role").arg(label), current, text => {
            const color = text.trim();
            if (!/^#[0-9a-fA-F]{6}$/.test(color)) {
                ToastService.showError(I18n.tr("Use a color like #3366cc.", "error for a malformed color"));
                return;
            }
            apply(color.toLowerCase());
        });
    }

    function confirmResetAll() {
        prompt.ask({
            "title": I18n.tr("Reset All Settings?", "dialog title confirming resetting every setting to defaults"),
            "message": I18n.tr("All preferences and custom colors will be restored to their default values.", "dialog message confirming resetting every setting"),
            "actions": [
                {
                    "label": I18n.tr("Reset All", "destructive button that resets every setting to defaults"),
                    "danger": true,
                    "run": () => SettingsData.resetAllToDefaults()
                }
            ]
        });
    }

    title: I18n.tr("Dux Edit Settings", "settings window title")
    implicitWidth: WindowFit.width(settingsWindow, 960)
    implicitHeight: WindowFit.height(settingsWindow, 720)
    minimumSize: WindowFit.minimumSize(settingsWindow, EditorMetrics.windowMinWidth, EditorMetrics.windowMinHeight)
    color: Style.floatingWindowSurface
    surfaceFormat.opaque: false
    onClosed: settingsWindow.closeRequested()

    Shortcut {
        enabled: !inputDialog.opened && !prompt.opened
        sequence: Shortcuts.hint("settings") || "Ctrl+,"
        onActivated: settingsWindow.closeRequested()
    }

    FloatingWindowControls {
        id: windowControls

        targetWindow: settingsWindow
    }

    Loader {
        active: Style.blurLayersActive

        sourceComponent: WindowBlur {
            targetWindow: settingsWindow
            blurWidth: settingsWindow.width
            blurHeight: settingsWindow.height
        }
    }

    Item {
        readonly property bool isFloatingWindowSurface: true

        anchors.fill: parent

        WindowHandle {
            id: handle

            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            visible: !SettingsData.titleBar
            height: visible ? implicitHeight : 0
            controls: windowControls
        }

        DWindowHeader {
            id: header

            readonly property bool integrated: visible && !compositorDecorated

            anchors.top: handle.bottom
            anchors.right: parent.right
            width: integrated ? buttonsReserve : parent.width
            z: integrated ? 1 : 0
            transform: Translate {
                y: header.integrated ? (view.headerHeight - header.height) / 2 : 0
            }
            visible: SettingsData.titleBar
            height: visible ? implicitHeight : 0
            verticalPadding: collapsed ? Style.spacingS : Style.spacingXS
            controls: windowControls
            title: ""
            onCloseRequested: settingsWindow.closeRequested()
        }

        SettingsView {
            id: view

            anchors.top: header.integrated ? handle.bottom : header.bottom
            anchors.topMargin: handle.visible ? Style.spacingXS + Style.bottomSheetHandleHeight / 2 - handle.height / 2 : 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            poppedOut: true
            page: settingsWindow.page
            onPageChanged: settingsWindow.page = page
            onCloseRequested: settingsWindow.closeRequested()
            windowButtonsReserve: header.integrated ? header.buttonsReserve : 0
            windowControls: header.integrated ? windowControls : null
            onColorEditRequested: (role, label, current) => settingsWindow.editColor(label, current, color => SettingsData.setSyntaxColor(role, color))
            onSurfaceColorEditRequested: (role, label, current) => settingsWindow.editColor(label, current, color => {
                SettingsData[`${role}CustomColor`] = color;
                SettingsData[`${role}Color`] = "custom";
            })
            onResetAllRequested: settingsWindow.confirmResetAll()
        }

        Toast {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Style.windowInset
            height: Style.fieldHeightLarge + Style.spacingL * 2
            z: 1500
        }

        PromptDialog {
            id: prompt

            anchors.fill: parent
            z: 2000
        }

        InputDialog {
            id: inputDialog

            anchors.fill: parent
            z: 2000
        }
    }
}
