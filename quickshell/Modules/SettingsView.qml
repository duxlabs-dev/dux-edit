pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Modules.Editor
import qs.Modules.Plugins
import qs.Modules.Settings
import qs.DCommon.Settings
import qs.Services
import "../DCommon/Common/StockTheme.js" as StockTheme
import "../Common/SettingsDefaults.js" as Defaults

// In-window settings: a sidebar, or a drill-down list when narrow. Loaded only while open.
Rectangle {
    id: root

    signal closeRequested
    signal colorEditRequested(string role, string label, string current)
    signal surfaceColorEditRequested(string role, string label, string current)

    // Set while the window buttons sit on the header row, which then also moves the window
    property real windowButtonsReserve: 0
    property FloatingWindowControls windowControls: null
    readonly property real headerHeight: header.height
    // Under the window buttons the search drops to even room above and below it
    readonly property real searchDrop: searchField.visible && windowButtonsReserve > 0 ? Style.spacingXS : 0

    // "" is the category list when narrow; wide shows the first category instead.
    property string page: ""
    property bool forward: true
    readonly property bool wide: width >= Style.mediumBreakpoint
    readonly property string shownPage: page !== "" || !wide ? page : pages[0].id
    readonly property bool motion: !Style.reduceMotion
    readonly property bool expressive: SettingsData.interfaceStyle !== "classic"
    readonly property real sidebarWidth: EditorMetrics.settingsSidebarWidth + (expressive ? Style.avatarSize + Style.spacingM : 0)
    readonly property real inset: EditorMetrics.cardInset(width)

    property string query: ""
    readonly property string needle: query.trim().toLowerCase()
    readonly property bool searching: expressive && needle !== ""
    readonly property var matchCounts: {
        const counts = {};
        if (!searching)
            return counts;
        for (const entry of pages)
            counts[entry.id] = 0;
        for (const entry of searchIndex) {
            if (!`${entry.label}\n${entry.keywords}`.toLowerCase().includes(needle))
                continue;
            counts[entry.page] += 1;
        }
        return counts;
    }
    readonly property var shownPages: searching ? pages.filter(entry => matchCounts[entry.id] > 0 || entry.title.toLowerCase().includes(needle) || entry.hint.toLowerCase().includes(needle)) : pages

    readonly property var pages: [
        {
            "id": "appearance",
            "icon": "palette",
            "accent": "purple",
            "title": I18n.tr("Appearance", "settings category"),
            "hint": I18n.tr("Style, theme, fonts and density", "settings category description")
        },
        {
            "id": "window",
            "icon": "animation",
            "accent": "pink",
            "title": I18n.tr("Window and Motion", "settings category"),
            "hint": I18n.tr("Opacity, blur, animations and focus ring", "settings category description")
        },
        {
            "id": "editor",
            "icon": "edit_note",
            "accent": "blue",
            "title": I18n.tr("Editor", "settings category"),
            "hint": I18n.tr("Font, line numbers, wrapping and indentation", "settings category description")
        },
        {
            "id": "files",
            "icon": "folder",
            "accent": "teal",
            "title": I18n.tr("Files", "settings category"),
            "hint": I18n.tr("Autosave, session and closing the window", "settings category description")
        },
        {
            "id": "highlight",
            "icon": "format_color_text",
            "accent": "orange",
            "title": I18n.tr("Highlighting", "settings category"),
            "hint": I18n.tr("Syntax highlighting and its colors", "settings category description")
        },
        {
            "id": "spell",
            "icon": "spellcheck",
            "accent": "green",
            "title": I18n.tr("Spellcheck", "settings category"),
            "hint": I18n.tr("Language and what gets checked", "settings category description")
        },
        {
            "id": "plugins",
            "icon": "extension",
            "accent": "yellow",
            "title": I18n.tr("Plugins", "settings category"),
            "hint": I18n.tr("Installed plugins and their settings", "settings category description")
        },
        {
            "id": "shortcuts",
            "icon": "keyboard",
            "accent": "red",
            "title": I18n.tr("Keyboard Shortcuts", "settings category"),
            "hint": I18n.tr("Every shortcut, searchable", "settings category description")
        }
    ]

    // Row titles and descriptions with the same strings and contexts as the pages below, so searching never builds a page.
    // The QML engine has no Array.flatMap, hence the spread concats.
    readonly property var searchIndex: [].concat(...[
        {
            "page": "appearance",
            "rows": [[I18n.tr("Style", "interface style setting name"), [I18n.tr("Classic keeps one corner radius on controls, drops the change of shape on press and uses plain settings categories.", "interface style setting description"), I18n.tr("Expressive", "interface style option"), I18n.tr("Classic", "interface style option")].join("\n")], [I18n.tr("Mode", "setting name"), [I18n.tr("Simple hides the status details and a lone tab.", "setting description"), I18n.tr("Advanced", "view mode"), I18n.tr("Simple", "view mode")].join("\n")], [I18n.tr("Theme", "setting name"), [I18n.tr("Auto", "theme mode"), I18n.tr("Light", "theme mode"), I18n.tr("Dark", "theme mode")].join("\n")], [I18n.tr("Color Source", "setting name"), [I18n.tr("Follow %1 colors, falling back to a preset.", "color source description, %1 is Dux Shell").arg("Dux Shell"), I18n.tr("Use a bundled color palette.", "color source description"), I18n.tr("Auto", "color source"), I18n.tr("Preset", "color source")].join("\n")], [I18n.tr("Preset", "setting name"), I18n.tr("Also used when Dux Shell colors are not available.", "setting description")], [I18n.tr("Surfaces", "settings section"), [I18n.tr("Host", "surface role"), I18n.tr("Cards", "surface role"), I18n.tr("Chip", "surface role"), I18n.tr("Nested chip", "surface role"), I18n.tr("Tooltip", "surface role")].join("\n")], [I18n.tr("Interface Font", "setting name"), [I18n.tr("Automatic follows the Dux Shell fonts when it publishes them.", "setting description"), I18n.tr("Automatic", "interface font source"), I18n.tr("System", "interface font source"), I18n.tr("Built-in", "interface font source")].join("\n")], [I18n.tr("Font Weight", "setting name")], [I18n.tr("Font Scale", "setting name")], [I18n.tr("Corner Rounding", "setting name"), I18n.tr("50 is the %1 default.", "corner rounding description, %1 is Material").arg("Material")], [I18n.tr("Interface Density", "setting name"), I18n.tr("Room around controls and rows.", "setting description")], [I18n.tr("Method", "text rendering setting name"), I18n.tr("How interface text is drawn. Document text is not affected.", "setting description")], [I18n.tr("Quality", "text rendering setting name")]]
        },
        {
            "page": "window",
            "rows": [[I18n.tr("Title Bar", "setting name"), I18n.tr("Off shows a slim handle instead. Drag it to move the window; hold or right-click it for the menu.", "setting description")], [I18n.tr("Title", "title bar text setting name"), [I18n.tr("What the title bar shows beside its buttons.", "setting description"), I18n.tr("Document", "title bar text option"), I18n.tr("App Name", "title bar text option"), I18n.tr("Off", "title bar text option")].join("\n")], [I18n.tr("Toolbar", "setting name"), I18n.tr("Undo, files, word wrap and the window menu under the tabs.", "setting description")], [I18n.tr("Toolbar in Simple Mode", "setting name")], [I18n.tr("Opacity", "window opacity setting name"), I18n.tr("Lets the desktop show through the window.", "setting description")], [I18n.tr("Foreground Layers", "setting name"), I18n.tr("Keeps the document and panels solid when the window is see-through.", "setting description")], [I18n.tr("Layer Opacity", "foreground layer opacity setting name")], [I18n.tr("Background Blur", "setting name"), I18n.tr("Blurs what shows through the window. Needs an opacity below 100%.", "setting description")], [I18n.tr("Duration", "animation duration setting name")], [I18n.tr("Spring", "spring bounce setting name")], [I18n.tr("Ripple Effects", "setting name")], [I18n.tr("Reduce Motion", "setting name")], [I18n.tr("Focus Ring", "setting name"), I18n.tr("Outlines the control that has keyboard focus.", "setting description")], [I18n.tr("Thickness", "focus ring thickness setting name")], [I18n.tr("Color", "focus ring color setting name")], [I18n.tr("Scrollbars", "setting name")], [I18n.tr("Scroll Shadows", "setting name"), I18n.tr("Fades the edges of lists that scroll.", "setting description")]]
        },
        {
            "page": "editor",
            "rows": [[I18n.tr("Monospace Font", "setting name")], [I18n.tr("Font Family", "setting name")], [I18n.tr("Font Size", "setting name")], [I18n.tr("Line Numbers", "setting name")], [I18n.tr("Highlight Current Line", "setting name")], [I18n.tr("Minimap", "setting name"), I18n.tr("A scaled overview of the text beside the editor.", "setting description")], [I18n.tr("Wrap Lines", "setting name"), I18n.tr("Automatic wraps prose and Markdown and leaves code unwrapped.", "setting description")], [I18n.tr("Tab Width", "setting name")], [I18n.tr("Insert Spaces", "setting name"), I18n.tr("The Tab key inserts spaces instead of a tab.", "setting description")], [I18n.tr("%1 keys", "toggle label for vim style navigation, %1 is Vim").arg("Vim")], [I18n.tr("Markdown Preview", "setting name"), I18n.tr("How a Markdown document opens.", "setting description")], [I18n.tr("Formatting Toolbar", "setting name"), I18n.tr("Buttons for bold, lists, links and more in Markdown and new documents.", "setting description")], [I18n.tr("Formatting Toolbar in Simple Mode", "setting name")], [I18n.tr("Toolbar Position", "setting name"), [I18n.tr("Top", "formatting toolbar position"), I18n.tr("Bottom", "formatting toolbar position"), I18n.tr("Left", "formatting toolbar position"), I18n.tr("Right", "formatting toolbar position")].join("\n")], [I18n.tr("Search Button", "setting name"), I18n.tr("Shows a find button beside the formatting toolbar.", "setting description")]]
        },
        {
            "page": "files",
            "rows": [[I18n.tr("Autosave", "setting name"), I18n.tr("Save files two seconds after the last edit.", "setting description")], [I18n.tr("Restore Session", "setting name"), I18n.tr("Reopen the last tabs on start. Unsaved work is always kept.", "setting description")], [I18n.tr("Closing the Window", "setting name")], [I18n.tr("DMS Notes", "setting name"), I18n.tr("Copy the tabs and settings of the DMS notepad.", "setting description")]]
        },
        {
            "page": "highlight",
            "rows": [[I18n.tr("Syntax Highlighting", "setting name")], [I18n.tr("Custom Colors", "setting name"), I18n.tr("Colors follow the theme until you change them.", "setting description")]]
        },
        {
            "page": "spell",
            "rows": [[I18n.tr("Check Spelling", "setting name")], [I18n.tr("Language", "setting name")], [I18n.tr("Check String Literals", "setting name"), I18n.tr("Also check text inside quotes in code.", "setting description")]]
        },
        {
            "page": "shortcuts",
            "rows": [[I18n.tr("%1 keys", "toggle label for vim style navigation, %1 is Vim").arg("Vim")]].concat([].concat(...Array.from(Shortcuts.groups).map(group => Shortcuts.inGroup(group.id, SettingsData.vimKeys))).map(entry => [entry.label]), Array.from(PluginService.commands).filter(command => !!command.shortcut).map(command => [command.title]))
        }
    ].map(group => group.rows.map(row => ({
                "page": group.page,
                "label": row[0],
                "keywords": row[1] ?? ""
            }))))

    function pageIndex(id) {
        return pages.findIndex(entry => entry.id === id);
    }

    function open(id) {
        if (id === shownPage)
            return;
        forward = pageIndex(id) > pageIndex(shownPage);
        page = id;
    }

    function back() {
        if (wide || page === "") {
            closeRequested();
            return;
        }
        open("");
    }

    function focusPage() {
        if (wide) {
            sidebar.focusCurrent();
            return;
        }
        forceActiveFocus();
    }

    function pageComponent(id) {
        switch (id) {
        case "appearance":
            return appearancePage;
        case "window":
            return windowPage;
        case "editor":
            return editorPage;
        case "files":
            return filesPage;
        case "highlight":
            return highlightPage;
        case "spell":
            return spellPage;
        case "plugins":
            return pluginsPage;
        case "shortcuts":
            return shortcutsPage;
        }
        return expressive ? navigationPage : categoriesPage;
    }

    function openFirstMatch() {
        if (shownPages.length === 0)
            return;
        open(shownPages[0].id);
    }

    onWideChanged: {
        if (!motion)
            return;
        enter.restart();
        if (wide)
            sidebarEnter.restart();
    }

    function presetLabel(name) {
        switch (name) {
        case "purple":
            return I18n.tr("Purple", "color palette name");
        case "blue":
            return I18n.tr("Blue", "color palette name");
        case "green":
            return I18n.tr("Green", "color palette name");
        case "orange":
            return I18n.tr("Orange", "color palette name");
        case "red":
            return I18n.tr("Red", "color palette name");
        case "cyan":
            return I18n.tr("Cyan", "color palette name");
        case "pink":
            return I18n.tr("Pink", "color palette name");
        case "amber":
            return I18n.tr("Amber", "color palette name");
        case "coral":
            return I18n.tr("Coral", "color palette name");
        case "monochrome":
            return I18n.tr("Monochrome", "color palette name");
        }
        return StockTheme.presetLabel(name);
    }

    readonly property var surfaceRoles: [
        {
            "role": "hostSurface",
            "label": I18n.tr("Host", "surface role")
        },
        {
            "role": "cardSurface",
            "label": I18n.tr("Cards", "surface role")
        },
        {
            "role": "chipSurface",
            "label": I18n.tr("Chip", "surface role")
        },
        {
            "role": "chipSurfaceNested",
            "label": I18n.tr("Nested chip", "surface role")
        },
        {
            "role": "tooltipSurface",
            "label": I18n.tr("Tooltip", "surface role")
        }
    ]

    color: "transparent"
    Keys.onEscapePressed: back()

    Item {
        id: header

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: (root.expressive ? Style.fieldHeightLarge : Style.buttonHeightS) + Style.spacingS * 2

        MouseArea {
            anchors.fill: parent
            enabled: root.windowControls !== null
            onPressed: root.windowControls.tryStartMove()
            onDoubleClicked: root.windowControls.tryToggleMaximize()
        }

        SettingsSearchField {
            id: searchField

            anchors.left: parent.left
            anchors.leftMargin: sidebar.anchors.leftMargin
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: root.searchDrop
            width: sidebar.width
            visible: root.expressive && root.wide
            query: root.query
            onQueryEdited: text => root.query = text
            onAccepted: root.openFirstMatch()
        }

        DActionButton {
            id: backButton

            readonly property real pageInset: host.x + pageArea.x + (pageArea.width - Math.min(pageArea.width, SettingsMetrics.contentMaxWidth)) / 2

            anchors.left: parent.left
            // Beside the search field its glyph lines up with the page edge
            anchors.leftMargin: searchField.visible ? pageInset - (buttonSize - iconSize) / 2 : Style.spacingS
            anchors.verticalCenter: parent.verticalCenter
            buttonSize: Style.buttonHeightS
            iconName: "arrow_back"
            tooltipText: root.wide || root.page === "" ? I18n.tr("Close Settings", "tooltip on the button leaving settings") : I18n.tr("Back", "tooltip on the button leaving a settings page")
            onClicked: root.back()
        }

        StyledText {
            anchors.left: backButton.right
            anchors.leftMargin: Style.spacingS
            anchors.right: parent.right
            anchors.rightMargin: Math.max(Style.spacingL, root.windowButtonsReserve)
            anchors.verticalCenter: parent.verticalCenter
            text: root.pages.find(entry => entry.id === root.shownPage)?.title ?? I18n.tr("Settings", "settings page title")
            color: Style.surfaceText
            font.pixelSize: root.expressive ? Style.fontSizeXXLarge : Style.fontSizeXLarge
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignLeft
        }
    }

    SettingsSidebar {
        id: sidebar

        anchors.left: parent.left
        anchors.top: host.top
        anchors.bottom: host.bottom
        anchors.leftMargin: root.inset
        width: root.sidebarWidth
        visible: root.wide
        transform: Translate {
            id: sidebarShift
        }
        expressive: root.expressive
        pages: root.shownPages
        matchCounts: root.matchCounts
        current: root.shownPage
        onPageSelected: id => root.open(id)
    }

    ParallelAnimation {
        id: sidebarEnter

        DAnim {
            target: sidebarShift
            property: "x"
            from: (I18n.isRtl ? 1 : -1) * Style.spacingXL * 2
            to: 0
            duration: Style.expressiveDurations.expressiveFastSpatial
            easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
        }

        DAnim {
            target: sidebar
            property: "opacity"
            from: 0
            to: 1
            duration: Style.expressiveDurations.expressiveEffects
            easing.bezierCurve: Style.expressiveCurves.expressiveEffects
        }
    }

    // Positions, not switched anchors: the sidebar comes and goes with the width.
    Rectangle {
        id: host

        x: root.wide ? sidebar.x + sidebar.width + root.inset : root.inset
        y: header.height + Style.spacingXS + root.searchDrop
        width: Math.max(0, root.width - x - root.inset)
        height: Math.max(0, root.height - y - root.inset)
        radius: EditorMetrics.cardRadius
        // Light rows are the brightest tier, so the pane keeps the host tone under them
        color: Style.lightSurfaces ? "transparent" : Style.foregroundColor(Style.cardSurface, true)
        clip: true

        // Pages bleed a focus gutter past their bounds, so the padding lives here.
        Item {
            id: pageArea

            anchors.fill: parent
            anchors.leftMargin: Style.spacingL
            anchors.rightMargin: Style.spacingL
        }

        Loader {
            id: pageLoader

            parent: pageArea
            width: pageArea.width
            height: pageArea.height
            sourceComponent: root.pageComponent(root.shownPage)
            onLoaded: {
                root.focusPage();
                if (root.motion)
                    enter.restart();
            }
        }

        ParallelAnimation {
            id: enter

            DAnim {
                target: pageLoader
                property: "x"
                from: (root.forward === I18n.isRtl ? -1 : 1) * Style.spacingXL * 2
                to: 0
                duration: Style.expressiveDurations.expressiveFastSpatial
                easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
            }

            DAnim {
                target: pageLoader
                property: "opacity"
                from: 0
                to: 1
                duration: Style.expressiveDurations.expressiveEffects
                easing.bezierCurve: Style.expressiveCurves.expressiveEffects
            }
        }
    }

    Component {
        id: navigationPage

        Item {
            SettingsSidebar {
                anchors.fill: parent
                anchors.topMargin: Style.spacingXS
                expressive: true
                showSearch: true
                query: root.query
                pages: root.shownPages
                matchCounts: root.matchCounts
                onQueryEdited: text => root.query = text
                onSearchAccepted: root.openFirstMatch()
                onPageSelected: id => root.open(id)
            }
        }
    }

    Component {
        id: categoriesPage

        SettingsPage {
            SettingsCard {
                Repeater {
                    model: root.pages

                    SettingsRow {
                        required property var modelData

                        iconName: modelData.icon
                        title: modelData.title
                        subtitle: modelData.hint
                        clickable: true
                        showChevron: true
                        onClicked: root.open(modelData.id)
                    }
                }
            }
        }
    }

    Component {
        id: appearancePage

        SettingsPage {
            SettingsCard {
                title: I18n.tr("Interface", "settings section")

                SettingsButtonGroupRow {
                    text: I18n.tr("Style", "interface style setting name")
                    description: I18n.tr("Classic keeps one corner radius on controls, drops the change of shape on press and uses plain settings categories.", "interface style setting description")
                    model: [I18n.tr("Expressive", "interface style option"), I18n.tr("Classic", "interface style option")]
                    values: ["expressive", "classic"]
                    value: SettingsData.interfaceStyle
                    onValueSelected: value => SettingsData.interfaceStyle = value
                }

                SettingsButtonGroupRow {
                    text: I18n.tr("Mode", "setting name")
                    description: I18n.tr("Simple hides the status details and a lone tab.", "setting description")
                    model: [I18n.tr("Advanced", "view mode"), I18n.tr("Simple", "view mode")]
                    values: ["advanced", "simple"]
                    value: SettingsData.viewMode
                    onValueSelected: value => SettingsData.viewMode = value
                }
            }

            SettingsCard {
                title: I18n.tr("Theme", "settings section")

                SettingsButtonGroupRow {
                    text: I18n.tr("Theme", "setting name")
                    description: {
                        switch (SettingsData.themeMode) {
                        case "light":
                            return I18n.tr("Always use the light theme.", "theme mode setting description");
                        case "dark":
                            return I18n.tr("Always use the dark theme.", "theme mode setting description");
                        }
                        if (PortalService.scheme === "none")
                            return I18n.tr("System preference unavailable, using dark.", "theme mode setting description");
                        return I18n.tr("Following the system color scheme (currently %1).", "theme mode setting description, %1 is light or dark").arg(Style.isLightMode ? I18n.tr("light", "current color scheme in the theme mode description") : I18n.tr("dark", "current color scheme in the theme mode description"));
                    }
                    model: [I18n.tr("Auto", "theme mode"), I18n.tr("Light", "theme mode"), I18n.tr("Dark", "theme mode")]
                    values: ["auto", "light", "dark"]
                    value: SettingsData.themeMode
                    onValueSelected: value => SettingsData.themeMode = value
                }

                SettingsButtonGroupRow {
                    text: I18n.tr("Color Source", "setting name")
                    description: SettingsData.colorSource === "preset" ? I18n.tr("Use a bundled color palette.", "color source description") : I18n.tr("Follow %1 colors, falling back to a preset.", "color source description, %1 is Dux Shell").arg("Dux Shell")
                    model: [I18n.tr("Auto", "color source"), I18n.tr("Preset", "color source")]
                    values: ["auto", "preset"]
                    value: SettingsData.colorSource
                    onValueSelected: value => SettingsData.colorSource = value
                }

                SettingsRow {
                    // Style does not forward whether the Dux Shell colors loaded.
                    readonly property bool shellColors: Style.theme?.colorsLoaded === true

                    visible: SettingsData.colorSource === "auto"
                    iconName: shellColors ? "check_circle" : "info"
                    iconColor: shellColors ? Style.primary : Style.surfaceVariantText
                    title: shellColors ? I18n.tr("Using %1 dynamic colors.", "auto color source status, %1 is Dux Shell").arg("Dux Shell") : I18n.tr("%1 not detected, using the %2 preset.", "auto color source status, %1 is Dux Shell, %2 is a preset name").arg("Dux Shell").arg(root.presetLabel(SettingsData.presetTheme))
                }

                SettingsDropdownRow {
                    text: I18n.tr("Preset", "setting name")
                    description: SettingsData.colorSource === "auto" ? I18n.tr("Also used when Dux Shell colors are not available.", "setting description") : ""
                    options: StockTheme.presetNames().map(name => root.presetLabel(name))
                    optionValues: StockTheme.presetNames()
                    currentValue: SettingsData.presetTheme
                    onValueChanged: value => SettingsData.presetTheme = value
                }
            }

            SettingsCard {
                title: I18n.tr("Surfaces", "settings section")

                SettingsRow {
                    body: SettingsSurfacePreview {
                        width: parent.width
                    }
                }

                Repeater {
                    model: root.surfaceRoles

                    SettingsSurfaceColorRow {
                        required property var modelData

                        text: modelData.label
                        resetKeys: [`${modelData.role}Color`, `${modelData.role}CustomColor`]
                        defaultColor: Defaults.surfaceFallback(modelData.role, Style, Style.lightSurfaces)
                        currentMode: SettingsData[`${modelData.role}Color`]
                        customColor: SettingsData[`${modelData.role}CustomColor`]
                        onModeSelected: mode => SettingsData[`${modelData.role}Color`] = mode
                        onCustomColorRequested: root.surfaceColorEditRequested(modelData.role, modelData.label, customColor || defaultColor.toString())
                    }
                }
            }

            SettingsCard {
                title: I18n.tr("Typography", "settings section")

                SettingsButtonGroupRow {
                    text: I18n.tr("Interface Font", "setting name")
                    description: I18n.tr("Automatic follows the Dux Shell fonts when it publishes them.", "setting description")
                    model: [I18n.tr("Automatic", "interface font source"), I18n.tr("System", "interface font source"), I18n.tr("Built-in", "interface font source")]
                    values: ["auto", "system", "custom"]
                    value: SettingsData.fontSource
                    onValueSelected: value => SettingsData.fontSource = value
                }

                SettingsSliderRow {
                    visible: SettingsData.fontSource !== "auto"
                    text: I18n.tr("Font Weight", "setting name")
                    minimum: Font.Thin
                    maximum: Font.Black
                    step: 100
                    value: SettingsData.fontWeight
                    settingKey: "fontWeight"
                    onSliderValueChanged: newValue => SettingsData.fontWeight = newValue
                }

                SettingsSliderRow {
                    visible: SettingsData.fontSource !== "auto"
                    text: I18n.tr("Font Scale", "setting name")
                    minimum: 75
                    maximum: 150
                    unit: "%"
                    value: Math.round(SettingsData.fontScale * 100)
                    settingKey: "fontScale"
                    onSliderValueChanged: newValue => SettingsData.fontScale = newValue / 100
                }
            }

            SettingsCard {
                title: I18n.tr("Shape", "settings section")

                SettingsSliderRow {
                    text: I18n.tr("Corner Rounding", "setting name")
                    description: I18n.tr("50 is the %1 default.", "corner rounding description, %1 is Material").arg("Material")
                    minimum: 0
                    maximum: 100
                    value: SettingsData.radiusStrength
                    settingKey: "radiusStrength"
                    onSliderValueChanged: newValue => SettingsData.radiusStrength = newValue
                }
            }

            SettingsCard {
                title: I18n.tr("Density", "settings section")

                SettingsDropdownRow {
                    text: I18n.tr("Interface Density", "setting name")
                    description: I18n.tr("Room around controls and rows.", "setting description")
                    options: [I18n.tr("Spacious", "interface density"), I18n.tr("Comfortable", "interface density"), I18n.tr("Compact", "interface density"), I18n.tr("Dense", "interface density")]
                    optionValues: ["spacious", "comfortable", "compact", "dense"]
                    currentValue: SettingsData.density
                    onValueChanged: value => SettingsData.setDensity(value)
                }
            }

            SettingsCard {
                title: I18n.tr("Text Rendering", "settings section")

                SettingsDropdownRow {
                    text: I18n.tr("Method", "text rendering setting name")
                    description: I18n.tr("How interface text is drawn. Document text is not affected.", "setting description")
                    options: [I18n.tr("Distance Field", "text rendering method"), I18n.tr("Native", "text rendering method"), I18n.tr("Curves", "text rendering method")]
                    optionValues: [String(Style.TextRenderType.Qt), String(Style.TextRenderType.Native), String(Style.TextRenderType.Curve)]
                    currentValue: String(SettingsData.textRenderType)
                    onValueChanged: value => SettingsData.textRenderType = Number(value)
                }

                SettingsDropdownRow {
                    text: I18n.tr("Quality", "text rendering setting name")
                    enabled: SettingsData.textRenderType === Style.TextRenderType.Qt
                    options: [I18n.tr("Default", "text rendering quality"), I18n.tr("Low", "text rendering quality"), I18n.tr("Normal", "text rendering quality"), I18n.tr("High", "text rendering quality"), I18n.tr("Very High", "text rendering quality")]
                    optionValues: [String(Style.TextRenderQuality.Default), String(Style.TextRenderQuality.Low), String(Style.TextRenderQuality.Normal), String(Style.TextRenderQuality.High), String(Style.TextRenderQuality.VeryHigh)]
                    currentValue: String(SettingsData.textRenderQuality)
                    onValueChanged: value => SettingsData.textRenderQuality = Number(value)
                }
            }
        }
    }

    Component {
        id: windowPage

        SettingsPage {
            Component.onCompleted: BlurService.probe()

            SettingsCard {
                title: I18n.tr("Window", "settings section")

                SettingsToggleRow {
                    text: I18n.tr("Title Bar", "setting name")
                    description: I18n.tr("Off shows a slim handle instead. Drag it to move the window; hold or right-click it for the menu.", "setting description")
                    checked: SettingsData.titleBar
                    onToggled: checked => SettingsData.titleBar = checked
                }

                SettingsButtonGroupRow {
                    text: I18n.tr("Title", "title bar text setting name")
                    description: I18n.tr("What the title bar shows beside its buttons.", "setting description")
                    visible: SettingsData.titleBar
                    model: [I18n.tr("Document", "title bar text option"), I18n.tr("App Name", "title bar text option"), I18n.tr("Off", "title bar text option")]
                    values: ["document", "app", "off"]
                    value: SettingsData.titleBarText
                    onValueSelected: value => SettingsData.titleBarText = value
                }

                SettingsToggleRow {
                    text: I18n.tr("Toolbar", "setting name")
                    description: I18n.tr("Undo, files, word wrap and the window menu under the tabs.", "setting description")
                    checked: SettingsData.actionBarAdvanced
                    onToggled: checked => SettingsData.actionBarAdvanced = checked
                }

                SettingsToggleRow {
                    text: I18n.tr("Toolbar in Simple Mode", "setting name")
                    checked: SettingsData.actionBarSimple
                    onToggled: checked => SettingsData.actionBarSimple = checked
                }

                SettingsSliderRow {
                    text: I18n.tr("Opacity", "window opacity setting name")
                    description: I18n.tr("Lets the desktop show through the window.", "setting description")
                    minimum: 0
                    maximum: 100
                    unit: "%"
                    value: Math.round(SettingsData.floatingWindowTransparency * 100)
                    settingKey: "floatingWindowTransparency"
                    onSliderValueChanged: newValue => SettingsData.floatingWindowTransparency = newValue / 100
                }

                SettingsToggleRow {
                    text: I18n.tr("Foreground Layers", "setting name")
                    description: I18n.tr("Keeps the document and panels solid when the window is see-through.", "setting description")
                    checked: SettingsData.floatingWindowForegroundLayers
                    onToggled: checked => SettingsData.floatingWindowForegroundLayers = checked
                }

                SettingsSliderRow {
                    text: I18n.tr("Layer Opacity", "foreground layer opacity setting name")
                    enabled: SettingsData.floatingWindowForegroundLayers
                    minimum: 0
                    maximum: 100
                    unit: "%"
                    value: Math.round(SettingsData.floatingWindowForegroundTransparency * 100)
                    settingKey: "floatingWindowForegroundTransparency"
                    onSliderValueChanged: newValue => SettingsData.floatingWindowForegroundTransparency = newValue / 100
                }

                SettingsToggleRow {
                    visible: BlurService.available
                    text: I18n.tr("Background Blur", "setting name")
                    description: I18n.tr("Blurs what shows through the window. Needs an opacity below 100%.", "setting description")
                    checked: SettingsData.blurEnabled
                    onToggled: checked => SettingsData.blurEnabled = checked
                }

                SettingsRow {
                    visible: BlurService.probed && !BlurService.available
                    title: I18n.tr("Background Blur", "setting name")
                    subtitle: I18n.tr("Your compositor does not support background blur.", "hint shown instead of the background blur toggle")
                }
            }

            SettingsCard {
                title: I18n.tr("Motion", "settings section")

                SettingsDropdownRow {
                    text: I18n.tr("Duration", "animation duration setting name")
                    options: [I18n.tr("Off", "animation duration option"), I18n.tr("Shorter", "animation duration option"), I18n.tr("Short", "animation duration option"), I18n.tr("Medium", "animation duration option"), I18n.tr("Long", "animation duration option"), I18n.tr("Longer", "animation duration option")]
                    optionValues: ["-1", "0", "1", "2", "3", "4"]
                    currentValue: String(SettingsData.motionDuration)
                    onValueChanged: value => SettingsData.motionDuration = Number(value)
                }

                SettingsDropdownRow {
                    visible: !Style.motionOff
                    text: I18n.tr("Spring", "spring bounce setting name")
                    options: [I18n.tr("Smooth", "spring bounce"), I18n.tr("Balanced", "spring bounce"), I18n.tr("Playful", "spring bounce")]
                    optionValues: ["0", "1", "2"]
                    currentValue: String(SettingsData.springBounce)
                    onValueChanged: value => SettingsData.springBounce = Number(value)
                }

                SettingsToggleRow {
                    visible: !Style.motionOff
                    text: I18n.tr("Ripple Effects", "setting name")
                    checked: SettingsData.enableRippleEffects
                    onToggled: checked => SettingsData.enableRippleEffects = checked
                }

                SettingsToggleRow {
                    visible: !Style.motionOff
                    text: I18n.tr("Reduce Motion", "setting name")
                    checked: SettingsData.reduceMotion
                    onToggled: checked => SettingsData.reduceMotion = checked
                }
            }

            SettingsCard {
                title: I18n.tr("Focus Ring", "settings section")

                SettingsToggleRow {
                    text: I18n.tr("Focus Ring", "setting name")
                    description: I18n.tr("Outlines the control that has keyboard focus.", "setting description")
                    checked: SettingsData.focusRingEnabled
                    onToggled: checked => SettingsData.focusRingEnabled = checked
                }

                SettingsSliderRow {
                    text: I18n.tr("Thickness", "focus ring thickness setting name")
                    enabled: SettingsData.focusRingEnabled
                    minimum: 10
                    maximum: 40
                    step: 5
                    decimals: 1
                    unit: "px"
                    value: Math.round(SettingsData.focusRingWidth * 10)
                    settingKey: "focusRingWidth"
                    onSliderValueChanged: newValue => SettingsData.focusRingWidth = newValue / 10
                }

                SettingsDropdownRow {
                    text: I18n.tr("Color", "focus ring color setting name")
                    enabled: SettingsData.focusRingEnabled
                    options: [I18n.tr("Primary", "focus ring color"), I18n.tr("Secondary", "focus ring color"), I18n.tr("Outline", "focus ring color"), I18n.tr("Text", "focus ring color")]
                    optionValues: ["primary", "secondary", "outline", "surfaceText"]
                    currentValue: SettingsData.focusRingColor
                    onValueChanged: value => SettingsData.focusRingColor = value
                }
            }

            SettingsCard {
                title: I18n.tr("Scrolling", "settings section")

                SettingsToggleRow {
                    text: I18n.tr("Scrollbars", "setting name")
                    checked: SettingsData.scrollbarsEnabled
                    onToggled: checked => SettingsData.scrollbarsEnabled = checked
                }

                SettingsToggleRow {
                    text: I18n.tr("Scroll Shadows", "setting name")
                    description: I18n.tr("Fades the edges of lists that scroll.", "setting description")
                    checked: SettingsData.scrollShadowsEnabled
                    onToggled: checked => SettingsData.scrollShadowsEnabled = checked
                }
            }
        }
    }

    Component {
        id: editorPage

        SettingsPage {
            id: editorSettings

            readonly property var families: Qt.fontFamilies()

            SettingsCard {
                title: I18n.tr("Font", "settings section")

                SettingsToggleRow {
                    text: I18n.tr("Monospace Font", "setting name")
                    checked: SettingsData.useMonospace
                    onToggled: checked => SettingsData.useMonospace = checked
                }

                SettingsDropdownRow {
                    text: I18n.tr("Font Family", "setting name")
                    enableFuzzySearch: true
                    options: [I18n.tr("Default", "font family entry that follows the theme")].concat(editorSettings.families)
                    optionValues: ["default"].concat(editorSettings.families)
                    currentValue: SettingsData.fontFamily || "default"
                    onValueChanged: value => SettingsData.fontFamily = value === "default" ? "" : value
                }

                SettingsSliderRow {
                    text: I18n.tr("Font Size", "setting name")
                    minimum: SettingsData.minFontSize
                    maximum: SettingsData.maxFontSize
                    value: SettingsData.fontSize
                    onSliderValueChanged: newValue => SettingsData.setFontSize(newValue)
                }
            }

            SettingsCard {
                title: I18n.tr("Text", "settings section")

                SettingsToggleRow {
                    text: I18n.tr("Line Numbers", "setting name")
                    checked: SettingsData.showLineNumbers
                    onToggled: checked => SettingsData.showLineNumbers = checked
                }

                SettingsToggleRow {
                    text: I18n.tr("Highlight Current Line", "setting name")
                    checked: SettingsData.highlightCurrentLine
                    onToggled: checked => SettingsData.highlightCurrentLine = checked
                }

                SettingsToggleRow {
                    visible: EditorMetrics.minimapSupported
                    text: I18n.tr("Minimap", "setting name")
                    description: I18n.tr("A scaled overview of the text beside the editor.", "setting description")
                    checked: SettingsData.showMinimap
                    onToggled: checked => SettingsData.showMinimap = checked
                }

                SettingsDropdownRow {
                    text: I18n.tr("Wrap Lines", "setting name")
                    description: I18n.tr("Automatic wraps prose and Markdown and leaves code unwrapped.", "setting description")
                    options: [I18n.tr("Automatic", "wrap mode"), I18n.tr("Always", "wrap mode"), I18n.tr("Never", "wrap mode")]
                    optionValues: ["auto", "on", "off"]
                    currentValue: SettingsData.wrapMode
                    onValueChanged: value => SettingsData.wrapMode = value
                }

                SettingsSliderRow {
                    text: I18n.tr("Tab Width", "setting name")
                    minimum: SettingsData.minTabWidth
                    maximum: SettingsData.maxTabWidth
                    value: SettingsData.tabWidth
                    onSliderValueChanged: newValue => SettingsData.tabWidth = newValue
                }

                SettingsToggleRow {
                    text: I18n.tr("Insert Spaces", "setting name")
                    description: I18n.tr("The Tab key inserts spaces instead of a tab.", "setting description")
                    checked: SettingsData.insertSpaces
                    onToggled: checked => SettingsData.insertSpaces = checked
                }
            }

            SettingsCard {
                title: I18n.tr("Keyboard", "settings section")

                VimKeysToggle {}
            }

            SettingsCard {
                title: I18n.tr("Markdown", "settings section")

                SettingsDropdownRow {
                    text: I18n.tr("Markdown Preview", "setting name")
                    description: I18n.tr("How a Markdown document opens.", "setting description")
                    options: [I18n.tr("Off", "markdown preview mode"), I18n.tr("Side by Side", "markdown preview mode"), I18n.tr("Top and Bottom", "markdown preview mode"), I18n.tr("Preview Only", "markdown preview mode")]
                    optionValues: ["off", "split", "stack", "full"]
                    currentValue: SettingsData.markdownPreviewMode
                    onValueChanged: value => SettingsData.markdownPreviewMode = value
                }

                SettingsToggleRow {
                    text: I18n.tr("Formatting Toolbar", "setting name")
                    description: I18n.tr("Buttons for bold, lists, links and more in Markdown and new documents.", "setting description")
                    checked: SettingsData.formatToolbarAdvanced
                    onToggled: checked => SettingsData.formatToolbarAdvanced = checked
                }

                SettingsToggleRow {
                    text: I18n.tr("Formatting Toolbar in Simple Mode", "setting name")
                    checked: SettingsData.formatToolbarSimple
                    onToggled: checked => SettingsData.formatToolbarSimple = checked
                }

                SettingsDropdownRow {
                    text: I18n.tr("Toolbar Position", "setting name")
                    enabled: SettingsData.formatToolbarAdvanced || SettingsData.formatToolbarSimple
                    options: [I18n.tr("Top", "formatting toolbar position"), I18n.tr("Bottom", "formatting toolbar position"), I18n.tr("Left", "formatting toolbar position"), I18n.tr("Right", "formatting toolbar position")]
                    optionValues: ["top", "bottom", "left", "right"]
                    currentValue: SettingsData.formatToolbar
                    onValueChanged: value => SettingsData.formatToolbar = value
                }

                SettingsToggleRow {
                    text: I18n.tr("Search Button", "setting name")
                    description: I18n.tr("Shows a find button beside the formatting toolbar.", "setting description")
                    enabled: SettingsData.formatToolbarAdvanced || SettingsData.formatToolbarSimple
                    checked: SettingsData.formatToolbarSearch
                    onToggled: checked => SettingsData.formatToolbarSearch = checked
                }
            }
        }
    }

    Component {
        id: filesPage

        SettingsPage {
            SettingsCard {
                SettingsToggleRow {
                    text: I18n.tr("Autosave", "setting name")
                    description: I18n.tr("Save files two seconds after the last edit.", "setting description")
                    checked: SettingsData.autoSave
                    onToggled: checked => SettingsData.autoSave = checked
                }

                SettingsToggleRow {
                    text: I18n.tr("Restore Session", "setting name")
                    description: I18n.tr("Reopen the last tabs on start. Unsaved work is always kept.", "setting description")
                    checked: SettingsData.restoreSession
                    onToggled: checked => SettingsData.restoreSession = checked
                }

                SettingsDropdownRow {
                    text: I18n.tr("Closing the Window", "setting name")
                    options: [I18n.tr("Quits Dux Edit", "close behavior"), I18n.tr("Keeps It Running in the Background", "close behavior")]
                    optionValues: ["quit", "background"]
                    currentValue: SettingsData.closeBehavior
                    onValueChanged: value => SettingsData.closeBehavior = value
                }
            }

            SettingsCard {
                title: I18n.tr("Import", "settings section")

                SettingsRow {
                    title: I18n.tr("DMS Notes", "setting name")
                    subtitle: I18n.tr("Copy the tabs and settings of the DMS notepad.", "setting description")

                    DButton {
                        text: I18n.tr("Import", "button that imports DMS notes")
                        variant: "tonal"
                        onClicked: Documents.importDms()
                    }
                }
            }
        }
    }

    Component {
        id: highlightPage

        HighlightPage {
            onColorEditRequested: (role, label, current) => root.colorEditRequested(role, label, current)
        }
    }

    Component {
        id: spellPage

        SettingsPage {
            Component.onCompleted: Spell.loadLanguages()

            SettingsCard {
                SettingsToggleRow {
                    text: I18n.tr("Check Spelling", "setting name")
                    description: Spell.available || Spell.unavailableReason === "" ? "" : (Spell.unavailableReason === "NOHUNSPELL" ? I18n.tr("Install hunspell to check spelling.", "setting description") : I18n.tr("No dictionary is installed for this language.", "setting description"))
                    checked: SettingsData.spellcheckEnabled
                    onToggled: checked => SettingsData.spellcheckEnabled = checked
                }

                SettingsDropdownRow {
                    text: I18n.tr("Language", "setting name")
                    enabled: SettingsData.spellcheckEnabled
                    enableFuzzySearch: true
                    options: [I18n.tr("Follow System", "spellcheck language")].concat(Spell.languages.map(language => language.code))
                    optionValues: ["auto"].concat(Spell.languages.map(language => language.code))
                    currentValue: SettingsData.spellcheckLanguage
                    onValueChanged: value => SettingsData.spellcheckLanguage = value
                }

                SettingsToggleRow {
                    text: I18n.tr("Check String Literals", "setting name")
                    description: I18n.tr("Also check text inside quotes in code.", "setting description")
                    enabled: SettingsData.spellcheckEnabled
                    checked: SettingsData.spellcheckStrings
                    onToggled: checked => SettingsData.spellcheckStrings = checked
                }
            }
        }
    }

    Component {
        id: pluginsPage

        SettingsPage {
            PluginsSettings {
                width: parent.width
            }
        }
    }

    Component {
        id: shortcutsPage

        ShortcutsPage {}
    }
}
