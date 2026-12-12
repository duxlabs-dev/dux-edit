pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Common
import qs.DCommon.Settings
import qs.DCommon.Widgets
import qs.Services

SettingsPage {
    id: root

    readonly property string githubUrl: "https://github.com/duxlabs-dev/dux-edit"
    readonly property string docsUrl: "https://duxlabs.dev/docs/dedit/"
    readonly property string kofiUrl: "https://ko-fi.com/duxlabs"
    readonly property string discordUrl: "https://discord.gg/ppWTpKmPgT"
    readonly property string licenseUrl: githubUrl + "/blob/master/LICENSE"

    property string coreVersion: ""
    property int apiVersion: 0
    readonly property string shortVersion: coreVersion.match(/^v?(\d+\.\d+)/)?.[1] ?? ""

    readonly property string runtimeLibrary: runtimeValue("LIBRARY")
    readonly property string runtimeVersion: runtimeValue("VERSION") || Qt.application.version
    readonly property string runtimeRevision: runtimeValue("REVISION")

    // The launcher exports these only to the process it started, so a stale copy in the environment is ignored.
    function runtimeValue(field) {
        if (Quickshell.env("QTBASE_RUNTIME_PID") !== String(Quickshell.processId))
            return "";
        return Quickshell.env("QTBASE_RUNTIME_" + field) || "";
    }

    function host(url) {
        return url.replace(/^https?:\/\//, "").replace(/\/$/, "");
    }

    Component.onCompleted: Backend.call("version", null, reply => {
        if (reply.error)
            return;
        root.coreVersion = reply.version ?? "";
        root.apiVersion = reply.apiVersion ?? 0;
    })

    DHeroCard {
        brand: I18n.tr("Editor", "main window title")
        caption: root.shortVersion ? `dedit ${root.shortVersion}` : "dedit"

        DButton {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.tr("Support %1", "about page hero button, opens the Ko-fi donation page, %1 is Dux Labs").arg("Dux Labs")
            iconName: "favorite"
            onClicked: Qt.openUrlExternally(root.kofiUrl)
        }
    }

    SettingsGroup {
        SettingsLinkRow {
            iconName: "menu_book"
            title: I18n.tr("Docs", "about page resource button")
            keywords: I18n.tr("documentation help manual", "settings search keywords, space separated, add synonyms in your language")
            subtitle: root.host(root.docsUrl)
            url: root.docsUrl
        }

        SettingsLinkRow {
            iconName: "code"
            title: "GitHub"
            keywords: I18n.tr("source code repository issues", "settings search keywords, space separated, add synonyms in your language")
            subtitle: root.host(root.githubUrl)
            url: root.githubUrl
        }
    }

    SettingsCard {
        title: I18n.tr("Community", "about page card title, chat and community links")

        SettingsLinkRow {
            iconName: "forum"
            title: "Discord"
            keywords: I18n.tr("chat server community", "settings search keywords, space separated, add synonyms in your language")
            subtitle: root.host(root.discordUrl)
            url: root.discordUrl
        }
    }

    SettingsCard {
        title: I18n.tr("Runtime", "about page runtime section header")

        SettingsRow {
            title: root.runtimeLibrary ? "dux-qt-base" : "Quickshell"
            trailingBadge: root.runtimeVersion
        }

        SettingsRow {
            visible: root.runtimeRevision !== ""
            title: I18n.tr("Revision", "about page runtime build revision")
            subtitle: root.runtimeRevision
        }

        SettingsRow {
            visible: root.runtimeLibrary !== ""
            title: I18n.tr("Library", "about page runtime library path")
            body: StyledText {
                width: parent.width
                text: root.runtimeLibrary
                textFormat: Text.PlainText
                font.pixelSize: Style.fontSizeSmall
                color: Style.surfaceVariantText
                wrapMode: Text.WrapAnywhere
            }
        }
    }

    SettingsCard {
        title: I18n.tr("Core", "about page section header for the backend process")

        SettingsRow {
            title: I18n.tr("Version", "about page daemon version column label")
            keywords: I18n.tr("daemon release build", "settings search keywords, space separated, add synonyms in your language")
            trailingBadge: root.coreVersion || "—"
        }

        SettingsRow {
            title: I18n.tr("API", "about page daemon api version column label")
            keywords: I18n.tr("daemon protocol", "settings search keywords, space separated, add synonyms in your language")
            trailingBadge: root.apiVersion > 0 ? `v${root.apiVersion}` : "—"
        }

        SettingsRow {
            title: I18n.tr("Status", "about page daemon status column label")
            keywords: I18n.tr("daemon connected offline socket", "settings search keywords, space separated, add synonyms in your language")
            trailingBadge: Backend.connected ? I18n.tr("Connected", "about page daemon status value") : I18n.tr("Offline", "about page daemon status value")
            trailingBadgeColor: Backend.connected ? Style.primary : Style.error
        }

        SettingsRow {
            title: I18n.tr("Socket", "about page daemon socket row label")
            keywords: I18n.tr("daemon path unix", "settings search keywords, space separated, add synonyms in your language")
            subtitle: Backend.socketPath || "—"
        }
    }

    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        text: I18n.tr("MIT License", "about page license footer link")
        font.pixelSize: Style.fontSizeMedium
        color: Style.primary

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: Qt.openUrlExternally(root.licenseUrl)
        }
    }
}
