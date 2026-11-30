pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Modules.Editor

DListView {
    id: root

    property var pages: []
    property string current: ""
    property bool expressive: false
    property var matchCounts: ({})
    property bool showSearch: false
    property string query: ""
    property color rowColor: Style.foregroundColor(Style.hostChipSurface, true)

    signal pageSelected(string id)
    signal queryEdited(string query)
    signal searchAccepted

    function step(delta) {
        const next = Math.max(0, Math.min(count - 1, currentIndex + delta));
        if (next === currentIndex)
            return;
        pageSelected(pages[next].id);
        currentItem?.forceActiveFocus();
    }

    function focusCurrent() {
        currentItem?.forceActiveFocus();
    }

    model: pages
    currentIndex: pages.findIndex(entry => entry.id === current)
    keyNavigationEnabled: false
    spacing: Style.groupedListGap
    Accessible.role: Accessible.List
    Keys.onUpPressed: step(-1)
    Keys.onDownPressed: step(1)
    Keys.onPressed: event => {
        if (!SettingsData.vimKeys || (event.modifiers & ~Qt.KeypadModifier) !== 0)
            return;
        if (event.key === Qt.Key_J)
            step(1);
        else if (event.key === Qt.Key_K)
            step(-1);
        else
            return;
        event.accepted = true;
    }

    header: root.showSearch ? searchHeader : null
    delegate: root.expressive ? expressiveItem : classicItem

    Component {
        id: searchHeader

        Item {
            width: root.width
            height: field.height + Style.spacingM

            SettingsSearchField {
                id: field

                width: parent.width
                query: root.query
                onQueryEdited: text => root.queryEdited(text)
                onAccepted: root.searchAccepted()
            }
        }
    }

    Component {
        id: expressiveItem

        DNavListItem {
            required property int index
            required property var modelData

            width: root.width
            height: Math.max(EditorMetrics.settingsRowMinHeight, implicitHeight)
            isSelected: root.currentIndex === index
            firstInGroup: index === 0
            lastInGroup: index === root.count - 1
            iconName: modelData.icon
            title: modelData.title
            subtitle: modelData.hint
            accent: modelData.accent
            surfaceColor: root.rowColor
            count: root.matchCounts[modelData.id] ?? -1
            onClicked: root.pageSelected(modelData.id)
        }
    }

    Component {
        id: classicItem

        DListItem {
            id: item

            required property int index
            required property var modelData

            width: root.width
            height: EditorMetrics.settingsRowMinHeight
            isSelected: root.currentIndex === index
            firstInGroup: index === 0
            lastInGroup: index === root.count - 1
            tooltipText: modelData.hint
            surfaceColor: root.rowColor
            Accessible.name: modelData.title
            Accessible.description: modelData.hint
            onClicked: root.pageSelected(modelData.id)

            DIcon {
                id: icon

                anchors.left: parent.left
                anchors.leftMargin: Style.spacingL
                anchors.verticalCenter: parent.verticalCenter
                name: item.modelData.icon
                size: Style.iconSize
                color: item.isSelected ? Style.accentOnSelectedContainer : Style.primary
            }

            StyledText {
                anchors.left: icon.right
                anchors.leftMargin: Style.spacingM
                anchors.right: parent.right
                anchors.rightMargin: Style.spacingL
                anchors.verticalCenter: parent.verticalCenter
                text: item.modelData.title
                color: item.contentColor
                font.pixelSize: Style.fontSizeMedium
                font.weight: Style.fontWeightMedium
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignLeft
            }
        }
    }
}
