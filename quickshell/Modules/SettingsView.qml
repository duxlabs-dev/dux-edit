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

// Settings view: a sidebar, or a drill-down list when narrow. Hosted inline in MainWindow or inside SettingsWindow.
Rectangle {
    id: root

    signal closeRequested
    signal colorEditRequested(string role, string label, string current)
    signal surfaceColorEditRequested(string role, string label, string current)
    signal resetAllRequested

    property bool poppedOut: false
    // Set while the window buttons sit on the header row, which then also moves the window
    property real windowButtonsReserve: 0
    property FloatingWindowControls windowControls: null
    // Also drags the window above the header, over the band beside a window handle.
    property real dragOverhang: 0
    readonly property real headerHeight: header.height
    // Under the window buttons the search drops to even room above and below it
    readonly property real searchDrop: searchField.visible && windowButtonsReserve > 0 ? Style.spacingXS : 0

    // "" is the category list when narrow; wide shows the first category instead.
    property string page: ""
    readonly property bool wide: width >= Style.mediumBreakpoint
    readonly property bool validPage: pages.some(entry => entry.id === page)
    readonly property string shownPage: validPage ? page : (wide ? pages[0].id : "")
    readonly property bool motion: !Style.reduceMotion && !Style.motionOff
    // Matches the DMS settings app: fade through between pages, shared axis into and out of a category.
    readonly property int pageTransitionDuration: Style.motionMs(450)
    readonly property var pageTransitionCurve: [0.05, 0, 0.133333, 0.06, 0.166666, 0.4, 0.208333, 0.82, 0.25, 1, 1, 1]
    readonly property real pageFadeThreshold: 0.35
    readonly property real pageEnterScale: 0.92
    readonly property real pageSlideDistance: (I18n.isRtl ? -1 : 1) * 30
    readonly property Component shownComponent: pageComponent(shownPage)
    property real pageProgress: 1
    property real slideFrom: 0
    property int activeSlot: 0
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
            "hint": I18n.tr("Theme, surfaces and fonts", "settings category description")
        },
        {
            "id": "interface",
            "icon": "layers",
            "accent": "blue",
            "title": I18n.tr("Interface Style", "settings category"),
            "hint": I18n.tr("Style, corners, window and blur", "settings category description")
        },
        {
            "id": "motion",
            "icon": "animation",
            "accent": "pink",
            "title": I18n.tr("Motion", "settings category"),
            "hint": I18n.tr("Animations, springs and ripples", "settings category description")
        },
        {
            "id": "accessibility",
            "icon": "accessibility_new",
            "accent": "teal",
            "title": I18n.tr("Accessibility", "settings category"),
            "hint": I18n.tr("Motion, density and focus", "settings category description")
        },
        {
            "id": "editor",
            "icon": "edit_note",
            "accent": "blue",
            "title": I18n.tr("Editor", "settings category"),
            "hint": I18n.tr("Font, wrapping and Markdown", "settings category description")
        },
        {
            "id": "files",
            "icon": "folder",
            "accent": "teal",
            "title": I18n.tr("Files", "settings category"),
            "hint": I18n.tr("Autosave, session and closing", "settings category description")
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
            "hint": I18n.tr("Installed plugins and settings", "settings category description")
        },
        {
            "id": "shortcuts",
            "icon": "keyboard",
            "accent": "red",
            "title": I18n.tr("Keyboard Shortcuts", "settings category"),
            "hint": I18n.tr("Every shortcut, searchable", "settings category description")
        },
        {
            "id": "about",
            "icon": "info",
            "accent": "blue",
            "title": I18n.tr("About", "settings sidebar tab label"),
            "hint": I18n.tr("Version, links and runtime", "settings category description")
        }
    ]

    // Row titles and descriptions with the same strings and contexts as the pages below, so searching never builds a page.
    // The QML engine has no Array.flatMap, hence the spread concats.
    readonly property var searchIndex: [].concat(...[
        {
            "page": "appearance",
            "rows": [[I18n.tr("Theme", "setting name"), [I18n.tr("Auto", "theme mode"), I18n.tr("Light", "theme mode"), I18n.tr("Dark", "theme mode")].join("\n")], [I18n.tr("Color Source", "setting name"), [I18n.tr("Follow %1 colors when available", "color source description, %1 is Dux Shell").arg("Dux Shell"), I18n.tr("Auto", "color source"), I18n.tr("Preset", "color source")].join("\n")], [I18n.tr("Preset", "setting name"), I18n.tr("Fallback for Auto", "setting description")], [I18n.tr("Surfaces", "settings section"), [I18n.tr("Host", "surface role"), I18n.tr("Cards", "surface role"), I18n.tr("Chip", "surface role"), I18n.tr("Nested chip", "surface role"), I18n.tr("Tooltip", "surface role")].join("\n")], [I18n.tr("Interface Font", "setting name"), [I18n.tr("Automatic follows Dux Shell fonts", "setting description"), I18n.tr("Automatic", "interface font source"), I18n.tr("System", "interface font source"), I18n.tr("Built-in", "interface font source")].join("\n")], [I18n.tr("Font Weight", "setting name")], [I18n.tr("Font Scale", "setting name")], [I18n.tr("Method", "text rendering setting name"), I18n.tr("Interface text only", "setting description")], [I18n.tr("Quality", "text rendering setting name")]]
        },
        {
            "page": "interface",
            "rows": [[I18n.tr("Style", "interface style setting name"), [I18n.tr("Classic uses uniform corners and simpler controls", "interface style setting description"), I18n.tr("Expressive", "interface style option"), I18n.tr("Classic", "interface style option")].join("\n")], [I18n.tr("Mode", "setting name"), [I18n.tr("Simple hides status details and single tabs", "setting description"), I18n.tr("Advanced", "view mode"), I18n.tr("Simple", "view mode")].join("\n")], [I18n.tr("Corner Rounding", "setting name"), I18n.tr("50 is the %1 default", "corner rounding description, %1 is Material").arg("Material")], [I18n.tr("Settings Window", "setting name"), [I18n.tr("Inline", "settings window option"), I18n.tr("Separate Window", "settings window option")].join("\n")], [I18n.tr("Window Layout", "setting name"), [I18n.tr("Integrated", "window layout: window buttons sit in the top row"), I18n.tr("Handle", "window layout: a thin drag handle replaces the title row"), I18n.tr("Hidden", "window layout: no title area at all")].join("\n")], [I18n.tr("Compositor Title Bars", "setting name; on lets the compositor decorate the window instead of the editor"), I18n.tr("Applies once the window is reopened", "compositor title bars setting description")], [I18n.tr("Toolbar", "setting name"), I18n.tr("Action bar under the tabs", "setting description")], [I18n.tr("Toolbar in Simple Mode", "setting name")], [I18n.tr("Opacity", "window opacity setting name")], [I18n.tr("Foreground Layers", "setting name"), I18n.tr("Keep panels solid over a translucent window", "setting description")], [I18n.tr("Layer Opacity", "foreground layer opacity setting name")], [I18n.tr("Background Blur", "setting name"), I18n.tr("Requires opacity below 100%", "setting description")]]
        },
        {
            "page": "motion",
            "rows": [[I18n.tr("Duration", "animation duration setting name")], [I18n.tr("Spring", "spring bounce setting name"), [I18n.tr("Smooth", "spring bounce"), I18n.tr("Balanced", "spring bounce"), I18n.tr("Playful", "spring bounce")].join("\n")], [I18n.tr("Ripple Effects", "setting name")]]
        },
        {
            "page": "accessibility",
            "rows": [[I18n.tr("Reduce Motion", "setting name")], [I18n.tr("Interface Density", "setting name")], [I18n.tr("Show On/Off Indicators", "accessibility setting name"), I18n.tr("Show check and X icons on toggles", "accessibility setting description")], [I18n.tr("Focus Ring", "setting name"), I18n.tr("Outline the keyboard-focused control", "setting description")], [I18n.tr("Thickness", "focus ring thickness setting name")], [I18n.tr("Color", "focus ring color setting name")], [I18n.tr("Scrollbars", "setting name")], [I18n.tr("Scroll Shadows", "setting name"), I18n.tr("Fade scrollable list edges", "setting description")]]
        },
        {
            "page": "editor",
            "rows": [[I18n.tr("Monospace Font", "setting name")], [I18n.tr("Font Family", "setting name")], [I18n.tr("Font Size", "setting name")], [I18n.tr("Line Numbers", "setting name")], [I18n.tr("Highlight Current Line", "setting name")], [I18n.tr("Minimap", "setting name")], [I18n.tr("Wrap Lines", "setting name"), I18n.tr("Automatic wraps prose and Markdown only", "setting description")], [I18n.tr("Tab Width", "setting name")], [I18n.tr("Insert Spaces", "setting name"), I18n.tr("Use spaces for Tab", "setting description")], [I18n.tr("%1 keys", "toggle label for vim style navigation, %1 is Vim").arg("Vim")], [I18n.tr("Markdown Preview", "setting name"), I18n.tr("Default view for Markdown files", "setting description")], [I18n.tr("Formatting Toolbar", "setting name"), I18n.tr("Formatting buttons for Markdown and drafts", "setting description")], [I18n.tr("Formatting Toolbar in Simple Mode", "setting name")], [I18n.tr("Toolbar Position", "setting name"), [I18n.tr("In Toolbar", "formatting toolbar position"), I18n.tr("Top", "formatting toolbar position"), I18n.tr("Bottom", "formatting toolbar position"), I18n.tr("Left", "formatting toolbar position"), I18n.tr("Right", "formatting toolbar position")].join("\n")], [I18n.tr("Search Button", "setting name"), I18n.tr("Find button on the floating formatting toolbar", "setting description")], [I18n.tr("Reset All Settings", "setting name")]]
        },
        {
            "page": "files",
            "rows": [[I18n.tr("Autosave", "setting name"), I18n.tr("Save 2s after edits", "setting description")], [I18n.tr("Restore Session", "setting name"), I18n.tr("Reopen tabs on start; unsaved work is always kept", "setting description")], [I18n.tr("Closing the Window", "setting name")], [I18n.tr("DMS Notes", "setting name"), I18n.tr("Copy tabs and settings from DMS notepad", "setting description")]]
        },
        {
            "page": "highlight",
            "rows": [[I18n.tr("Syntax Highlighting", "setting name")], [I18n.tr("Custom Colors", "setting name"), I18n.tr("Follows the theme until customized", "setting description")]]
        },
        {
            "page": "spell",
            "rows": [[I18n.tr("Check Spelling", "setting name")], [I18n.tr("Language", "setting name")], [I18n.tr("Check String Literals", "setting name"), I18n.tr("Check quoted strings in code", "setting description")]]
        },
        {
            "page": "about",
            "rows": [[I18n.tr("Docs", "about page resource button"), I18n.tr("documentation help manual", "settings search keywords, space separated, add synonyms in your language")], ["GitHub", I18n.tr("source code repository issues", "settings search keywords, space separated, add synonyms in your language")], ["Discord", I18n.tr("chat server community", "settings search keywords, space separated, add synonyms in your language")], [I18n.tr("Version", "about page daemon version column label"), I18n.tr("daemon release build", "settings search keywords, space separated, add synonyms in your language")], [I18n.tr("Socket", "about page daemon socket row label"), I18n.tr("daemon path unix", "settings search keywords, space separated, add synonyms in your language")]]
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

    function open(id) {
        if (id === shownPage)
            return;
        page = id;
    }

    function slotAt(index) {
        return index === 0 ? slotA : slotB;
    }

    function showPage(component, from) {
        const leaving = slotAt(activeSlot);
        const arriving = slotAt(1 - activeSlot);
        pageMotion.stop();
        arriving.sourceComponent = null;
        if (!motion || !leaving.sourceComponent || !component) {
            leaving.sourceComponent = component;
            pageProgress = 1;
            return;
        }
        leaving.holdPose();
        slideFrom = from;
        activeSlot = 1 - activeSlot;
        pageProgress = 0;
        arriving.sourceComponent = component;
        pageMotion.restart();
    }

    onShownComponentChanged: {
        const leaving = slotAt(activeSlot).sourceComponent;
        let from = 0;
        if (!wide && leaving === pageComponent(""))
            from = pageSlideDistance;
        else if (!wide && shownPage === "")
            from = -pageSlideDistance;
        showPage(shownComponent, from);
    }

    Component.onCompleted: slotA.sourceComponent = shownComponent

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
        case "interface":
            return interfacePage;
        case "motion":
            return motionPage;
        case "accessibility":
            return accessibilityPage;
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
        case "about":
            return aboutPage;
        }
        return expressive ? navigationPage : categoriesPage;
    }

    function openFirstMatch() {
        if (shownPages.length === 0)
            return;
        open(shownPages[0].id);
    }

    onWideChanged: {
        if (motion && wide)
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
    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true
    Keys.onEscapePressed: back()

    Item {
        id: header

        // From the leading edge, which mirrored anchors measure from.
        readonly property real pageInset: (root.LayoutMirroring.enabled ? root.width - host.x - host.width : host.x) + pageArea.x + (pageArea.width - Math.min(pageArea.width, SettingsMetrics.contentMaxWidth)) / 2

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: (root.expressive ? Style.fieldHeightLarge : Style.buttonHeightS) + Style.spacingS * 2

        DWindowDragArea {
            anchors.fill: parent
            anchors.topMargin: -root.dragOverhang
            controls: root.windowControls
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

            anchors.left: parent.left
            // Beside the search field its glyph lines up with the page edge
            anchors.leftMargin: searchField.visible ? header.pageInset - (buttonSize - iconSize) / 2 : Style.spacingS
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.poppedOut || (!root.wide && root.page !== "")
            buttonSize: Style.buttonHeightS
            iconName: "arrow_back"
            tooltipText: root.wide || root.page === "" ? I18n.tr("Close Settings", "tooltip on the button leaving settings") : I18n.tr("Back", "tooltip on the button leaving a settings page")
            onClicked: root.back()
        }

        StyledText {
            anchors.left: backButton.visible ? backButton.right : parent.left
            anchors.leftMargin: backButton.visible ? Style.spacingS : (root.wide ? header.pageInset : Style.spacingL)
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
            from: -root.pageSlideDistance
            to: 0
            duration: root.pageTransitionDuration
            easing.bezierCurve: root.pageTransitionCurve
        }

        DAnim {
            target: sidebar
            property: "opacity"
            from: 0
            to: 1
            duration: root.pageTransitionDuration
            easing.bezierCurve: root.pageTransitionCurve
        }
    }

    // Positions, not anchors: the sidebar comes and goes. x is not mirrored.
    Rectangle {
        id: host

        x: root.LayoutMirroring.enabled ? root.inset : root.width - root.inset - width
        y: header.height + Style.spacingXS + root.searchDrop
        width: Math.max(0, root.width - root.inset * 2 - (root.wide ? sidebar.width + root.inset : 0))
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

        PageSlot {
            id: slotA

            entering: root.activeSlot === 0
        }

        PageSlot {
            id: slotB

            entering: root.activeSlot === 1
        }

        DAnim {
            id: pageMotion

            target: root
            property: "pageProgress"
            from: 0
            to: 1
            duration: root.pageTransitionDuration
            easing.bezierCurve: root.pageTransitionCurve
            onFinished: root.slotAt(1 - root.activeSlot).sourceComponent = null
        }
    }

    component PageSlot: Loader {
        id: slot

        required property bool entering
        property real heldOpacity: 1
        property real heldX: 0
        property real heldScale: 1
        // The curve overshoots; clamp so the page never passes its resting pose.
        readonly property real motionProgress: Math.max(0, Math.min(1, root.pageProgress))
        readonly property real fadeIn: Math.max(0, (motionProgress - root.pageFadeThreshold) / (1 - root.pageFadeThreshold))
        readonly property real fadeOut: Math.max(0, 1 - motionProgress / root.pageFadeThreshold)
        readonly property real slideX: entering ? root.slideFrom * (1 - motionProgress) : heldX - root.slideFrom * motionProgress
        readonly property real dpr: Window.window?.devicePixelRatio ?? 1

        function holdPose() {
            heldOpacity = opacity;
            heldX = slideX;
            heldScale = scale;
        }

        parent: pageArea
        width: pageArea.width
        height: pageArea.height
        visible: sourceComponent !== null && opacity > 0
        enabled: entering
        z: entering ? 1 : 0
        opacity: entering ? fadeIn : heldOpacity * fadeOut
        scale: entering ? (root.slideFrom === 0 ? root.pageEnterScale + (1 - root.pageEnterScale) * motionProgress : 1) : heldScale
        // Scaled text shakes as glyphs snap to pixels, so a scaling page is drawn as one image.
        layer.enabled: motionProgress < 1 && scale !== 1
        layer.smooth: true
        transform: Translate {
            x: Math.round(slot.slideX * slot.dpr) / slot.dpr
        }
        onLoaded: {
            if (entering)
                root.focusPage();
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
                title: I18n.tr("Theme", "settings section")

                SettingsButtonGroupRow {
                    text: I18n.tr("Theme", "setting name")
                    settingKey: "themeMode"
                    description: SettingsData.themeMode === "auto" && PortalService.scheme === "none" ? I18n.tr("System theme unavailable, using dark", "theme mode setting description") : ""
                    model: [I18n.tr("Auto", "theme mode"), I18n.tr("Light", "theme mode"), I18n.tr("Dark", "theme mode")]
                    values: ["auto", "light", "dark"]
                    value: SettingsData.themeMode
                    onValueSelected: value => SettingsData.themeMode = value
                }

                SettingsButtonGroupRow {
                    text: I18n.tr("Color Source", "setting name")
                    settingKey: "colorSource"
                    description: SettingsData.colorSource === "auto" ? I18n.tr("Follow %1 colors when available", "color source description, %1 is Dux Shell").arg("Dux Shell") : ""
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
                    title: shellColors ? I18n.tr("Using %1 colors", "auto color source status, %1 is Dux Shell").arg("Dux Shell") : I18n.tr("%1 not found, using %2", "auto color source status, %1 is Dux Shell, %2 is a preset name").arg("Dux Shell").arg(root.presetLabel(SettingsData.presetTheme))
                }

                SettingsDropdownRow {
                    text: I18n.tr("Preset", "setting name")
                    settingKey: "presetTheme"
                    description: SettingsData.colorSource === "auto" ? I18n.tr("Fallback for Auto", "setting description") : ""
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
                    settingKey: "fontSource"
                    description: I18n.tr("Automatic follows Dux Shell fonts", "setting description")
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
                title: I18n.tr("Text Rendering", "settings section")

                SettingsDropdownRow {
                    text: I18n.tr("Method", "text rendering setting name")
                    settingKey: "textRenderType"
                    description: I18n.tr("Interface text only", "setting description")
                    options: [I18n.tr("Distance Field", "text rendering method"), I18n.tr("Native", "text rendering method"), I18n.tr("Curves", "text rendering method")]
                    optionValues: [String(Style.TextRenderType.Qt), String(Style.TextRenderType.Native), String(Style.TextRenderType.Curve)]
                    currentValue: String(SettingsData.textRenderType)
                    onValueChanged: value => SettingsData.textRenderType = Number(value)
                }

                SettingsDropdownRow {
                    text: I18n.tr("Quality", "text rendering setting name")
                    settingKey: "textRenderQuality"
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
        id: interfacePage

        SettingsPage {
            Component.onCompleted: BlurService.probe()

            SettingsCard {
                title: I18n.tr("Interface", "settings section")

                SettingsButtonGroupRow {
                    text: I18n.tr("Style", "interface style setting name")
                    settingKey: "interfaceStyle"
                    description: I18n.tr("Classic uses uniform corners and simpler controls", "interface style setting description")
                    model: [I18n.tr("Expressive", "interface style option"), I18n.tr("Classic", "interface style option")]
                    values: ["expressive", "classic"]
                    value: SettingsData.interfaceStyle
                    onValueSelected: value => SettingsData.interfaceStyle = value
                }

                SettingsButtonGroupRow {
                    text: I18n.tr("Mode", "setting name")
                    settingKey: "viewMode"
                    description: I18n.tr("Simple hides status details and single tabs", "setting description")
                    model: [I18n.tr("Advanced", "view mode"), I18n.tr("Simple", "view mode")]
                    values: ["advanced", "simple"]
                    value: SettingsData.viewMode
                    onValueSelected: value => SettingsData.viewMode = value
                }

                SettingsSliderRow {
                    text: I18n.tr("Corner Rounding", "setting name")
                    description: I18n.tr("50 is the %1 default", "corner rounding description, %1 is Material").arg("Material")
                    minimum: 0
                    maximum: 100
                    value: SettingsData.radiusStrength
                    settingKey: "radiusStrength"
                    onSliderValueChanged: newValue => SettingsData.radiusStrength = newValue
                }
            }

            SettingsCard {
                title: I18n.tr("Window", "settings section")

                SettingsButtonGroupRow {
                    text: I18n.tr("Settings Window", "setting name")
                    settingKey: "settingsWindow"
                    model: [I18n.tr("Inline", "settings window option"), I18n.tr("Separate Window", "settings window option")]
                    values: ["inline", "window"]
                    value: SettingsData.settingsWindow
                    onValueSelected: value => SettingsData.settingsWindow = value
                }

                SettingsRow {
                    title: I18n.tr("Window Layout", "setting name")
                    settingKey: "windowLayout"
                    subtitle: SettingsData.windowTitleBars ? "" : I18n.tr("Unavailable while compositor title bars are on", "window layout setting, disabled reason")
                    enabled: SettingsData.windowTitleBars

                    body: SettingsWindowLayoutPicker {
                        value: SettingsData.windowLayout
                        hiddenDescription: I18n.tr("No title area, close with Ctrl+Q", "window layout description; Ctrl+Q closes the window")
                        previewSplit: 0
                        onChosen: value => SettingsData.windowLayout = value
                    }
                }

                SettingsToggleRow {
                    text: I18n.tr("Compositor Title Bars", "setting name; on lets the compositor decorate the window instead of the editor")
                    settingKey: "windowTitleBars"
                    description: I18n.tr("Applies once the window is reopened", "compositor title bars setting description")
                    checked: !SettingsData.windowTitleBars
                    onToggled: checked => SettingsData.windowTitleBars = !checked
                }

                SettingsToggleRow {
                    text: I18n.tr("Toolbar", "setting name")
                    settingKey: "actionBarAdvanced"
                    description: I18n.tr("Action bar under the tabs", "setting description")
                    checked: SettingsData.actionBarAdvanced
                    onToggled: checked => SettingsData.actionBarAdvanced = checked
                }

                SettingsToggleRow {
                    text: I18n.tr("Toolbar in Simple Mode", "setting name")
                    settingKey: "actionBarSimple"
                    checked: SettingsData.actionBarSimple
                    onToggled: checked => SettingsData.actionBarSimple = checked
                }
            }

            SettingsCard {
                title: I18n.tr("Translucency and Blur", "settings section")

                SettingsSliderRow {
                    text: I18n.tr("Opacity", "window opacity setting name")
                    minimum: 0
                    maximum: 100
                    unit: "%"
                    value: Math.round(SettingsData.floatingWindowTransparency * 100)
                    settingKey: "floatingWindowTransparency"
                    onSliderValueChanged: newValue => SettingsData.floatingWindowTransparency = newValue / 100
                }

                SettingsToggleRow {
                    text: I18n.tr("Foreground Layers", "setting name")
                    settingKey: "floatingWindowForegroundLayers"
                    description: I18n.tr("Keep panels solid over a translucent window", "setting description")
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
                    settingKey: "blurEnabled"
                    description: I18n.tr("Requires opacity below 100%", "setting description")
                    checked: SettingsData.blurEnabled
                    onToggled: checked => SettingsData.blurEnabled = checked
                }

                SettingsRow {
                    visible: BlurService.probed && !BlurService.available
                    title: I18n.tr("Background Blur", "setting name")
                    subtitle: I18n.tr("Not supported by your compositor", "hint shown instead of the background blur toggle")
                }
            }
        }
    }

    Component {
        id: motionPage

        SettingsPage {
            SettingsCard {
                title: I18n.tr("Animations", "settings section")

                SettingsRow {
                    visible: SettingsData.reduceMotion
                    title: I18n.tr("Disabled while Reduce Motion is on", "motion settings note when reduce motion is active")
                    titleColor: Style.surfaceVariantText
                }

                SettingsRow {
                    visible: !Style.reduceMotion
                    body: Item {
                        id: motionPreview

                        readonly property real trackPadding: Style.spacingS
                        readonly property real pillWidth: Style.iconButtonSize * 2
                        readonly property real travel: Math.max(0, width - pillWidth - trackPadding * 2)
                        readonly property var springParams: Style.springPreset("defaultSpatial")
                        property bool atEnd: false

                        function play() {
                            atEnd = !atEnd;
                            pillSpring.retarget(atEnd ? travel : 0);
                        }

                        width: parent.width
                        height: Style.iconButtonSize + Style.spacingM * 2

                        SpringMotion {
                            id: pillSpring

                            enabled: !Style.reduceMotion
                            stiffness: motionPreview.springParams.stiffness
                            damping: motionPreview.springParams.damping
                            value: 0
                            target: 0
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Style.cornerRadiusM
                            color: SettingsMetrics.controlColor

                            StyledText {
                                x: parent.width - width - Style.spacingL
                                anchors.verticalCenter: parent.verticalCenter
                                text: I18n.tr("Tap to play", "motion spring preview prompt")
                                font.pixelSize: Style.fontSizeSmall
                                color: Style.surfaceVariantText
                                opacity: motionPreview.atEnd ? 0 : 1

                                Behavior on opacity {
                                    DAnim {
                                        duration: Style.expressiveDurations.expressiveFastEffects
                                        easing.bezierCurve: Style.expressiveCurves.expressiveFastEffects
                                    }
                                }
                            }

                            Rectangle {
                                x: motionPreview.trackPadding + pillSpring.value
                                anchors.verticalCenter: parent.verticalCenter
                                width: motionPreview.pillWidth
                                height: Style.iconButtonSize
                                radius: Style.fullRadius(width, height)
                                color: Style.primary

                                DIcon {
                                    anchors.centerIn: parent
                                    name: motionPreview.atEnd ? "arrow_back" : "arrow_forward"
                                    size: Style.iconSizeMedium
                                    color: Style.onPrimary
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: motionPreview.play()
                        }
                    }
                }

                SettingsDropdownRow {
                    text: I18n.tr("Duration", "animation duration setting name")
                    settingKey: "motionDuration"
                    options: [I18n.tr("Off", "animation duration option"), I18n.tr("Shorter", "animation duration option"), I18n.tr("Short", "animation duration option"), I18n.tr("Medium", "animation duration option"), I18n.tr("Long", "animation duration option"), I18n.tr("Longer", "animation duration option")]
                    optionValues: ["-1", "0", "1", "2", "3", "4"]
                    currentValue: String(SettingsData.motionDuration)
                    onValueChanged: value => SettingsData.motionDuration = Number(value)
                }

                SettingsButtonGroupRow {
                    visible: !Style.reduceMotion
                    text: I18n.tr("Spring", "spring bounce setting name")
                    settingKey: "springBounce"
                    model: [I18n.tr("Smooth", "spring bounce"), I18n.tr("Balanced", "spring bounce"), I18n.tr("Playful", "spring bounce")]
                    values: [0, 1, 2]
                    value: SettingsData.springBounce
                    onValueSelected: value => SettingsData.springBounce = value
                }

                SettingsToggleRow {
                    visible: !Style.reduceMotion
                    text: I18n.tr("Ripple Effects", "setting name")
                    settingKey: "enableRippleEffects"
                    checked: SettingsData.enableRippleEffects
                    onToggled: checked => SettingsData.enableRippleEffects = checked
                }
            }
        }
    }

    Component {
        id: accessibilityPage

        SettingsPage {
            SettingsCard {
                title: I18n.tr("General", "settings section")

                SettingsToggleRow {
                    text: I18n.tr("Reduce Motion", "setting name")
                    settingKey: "reduceMotion"
                    checked: SettingsData.reduceMotion
                    onToggled: checked => SettingsData.reduceMotion = checked
                }

                SettingsButtonGroupRow {
                    text: I18n.tr("Interface Density", "setting name")
                    settingKey: "density"
                    model: [I18n.tr("Spacious", "interface density"), I18n.tr("Comfortable", "interface density"), I18n.tr("Compact", "interface density"), I18n.tr("Dense", "interface density")]
                    values: ["spacious", "comfortable", "compact", "dense"]
                    value: SettingsData.density
                    onValueSelected: value => SettingsData.setDensity(value)
                }

                SettingsToggleRow {
                    text: I18n.tr("Show On/Off Indicators", "accessibility setting name")
                    settingKey: "switchStateIcons"
                    description: I18n.tr("Show check and X icons on toggles", "accessibility setting description")
                    checked: SettingsData.switchStateIcons
                    onToggled: checked => SettingsData.switchStateIcons = checked
                }
            }

            SettingsCard {
                title: I18n.tr("Focus Ring", "settings section")

                SettingsToggleRow {
                    text: I18n.tr("Focus Ring", "setting name")
                    settingKey: "focusRingEnabled"
                    description: I18n.tr("Outline the keyboard-focused control", "setting description")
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
                    settingKey: "focusRingColor"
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
                    settingKey: "scrollbarsEnabled"
                    checked: SettingsData.scrollbarsEnabled
                    onToggled: checked => SettingsData.scrollbarsEnabled = checked
                }

                SettingsToggleRow {
                    text: I18n.tr("Scroll Shadows", "setting name")
                    settingKey: "scrollShadowsEnabled"
                    description: I18n.tr("Fade scrollable list edges", "setting description")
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
                    settingKey: "useMonospace"
                    checked: SettingsData.useMonospace
                    onToggled: checked => SettingsData.useMonospace = checked
                }

                SettingsDropdownRow {
                    text: I18n.tr("Font Family", "setting name")
                    settingKey: "fontFamily"
                    enableFuzzySearch: true
                    options: [I18n.tr("Default", "font family entry that follows the theme")].concat(editorSettings.families)
                    optionValues: ["default"].concat(editorSettings.families)
                    currentValue: SettingsData.fontFamily || "default"
                    onValueChanged: value => SettingsData.fontFamily = value === "default" ? "" : value
                }

                SettingsSliderRow {
                    text: I18n.tr("Font Size", "setting name")
                    settingKey: "fontSize"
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
                    settingKey: "showLineNumbers"
                    checked: SettingsData.showLineNumbers
                    onToggled: checked => SettingsData.showLineNumbers = checked
                }

                SettingsToggleRow {
                    text: I18n.tr("Highlight Current Line", "setting name")
                    settingKey: "highlightCurrentLine"
                    checked: SettingsData.highlightCurrentLine
                    onToggled: checked => SettingsData.highlightCurrentLine = checked
                }

                SettingsToggleRow {
                    visible: EditorMetrics.minimapSupported
                    text: I18n.tr("Minimap", "setting name")
                    settingKey: "showMinimap"
                    checked: SettingsData.showMinimap
                    onToggled: checked => SettingsData.showMinimap = checked
                }

                SettingsDropdownRow {
                    text: I18n.tr("Wrap Lines", "setting name")
                    settingKey: "wrapMode"
                    description: I18n.tr("Automatic wraps prose and Markdown only", "setting description")
                    options: [I18n.tr("Automatic", "wrap mode"), I18n.tr("Always", "wrap mode"), I18n.tr("Never", "wrap mode")]
                    optionValues: ["auto", "on", "off"]
                    currentValue: SettingsData.wrapMode
                    onValueChanged: value => SettingsData.wrapMode = value
                }

                SettingsSliderRow {
                    text: I18n.tr("Tab Width", "setting name")
                    settingKey: "tabWidth"
                    minimum: SettingsData.minTabWidth
                    maximum: SettingsData.maxTabWidth
                    value: SettingsData.tabWidth
                    onSliderValueChanged: newValue => SettingsData.tabWidth = newValue
                }

                SettingsToggleRow {
                    text: I18n.tr("Insert Spaces", "setting name")
                    settingKey: "insertSpaces"
                    description: I18n.tr("Use spaces for Tab", "setting description")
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
                    settingKey: "markdownPreviewMode"
                    description: I18n.tr("Default view for Markdown files", "setting description")
                    options: [I18n.tr("Off", "markdown preview mode"), I18n.tr("Side by Side", "markdown preview mode"), I18n.tr("Top and Bottom", "markdown preview mode"), I18n.tr("Preview Only", "markdown preview mode")]
                    optionValues: ["off", "split", "stack", "full"]
                    currentValue: SettingsData.markdownPreviewMode
                    onValueChanged: value => SettingsData.markdownPreviewMode = value
                }

                SettingsToggleRow {
                    text: I18n.tr("Formatting Toolbar", "setting name")
                    settingKey: "formatToolbarAdvanced"
                    description: I18n.tr("Formatting buttons for Markdown and drafts", "setting description")
                    checked: SettingsData.formatToolbarAdvanced
                    onToggled: checked => SettingsData.formatToolbarAdvanced = checked
                }

                SettingsToggleRow {
                    text: I18n.tr("Formatting Toolbar in Simple Mode", "setting name")
                    settingKey: "formatToolbarSimple"
                    checked: SettingsData.formatToolbarSimple
                    onToggled: checked => SettingsData.formatToolbarSimple = checked
                }

                SettingsDropdownRow {
                    text: I18n.tr("Toolbar Position", "setting name")
                    settingKey: "formatToolbar"
                    enabled: SettingsData.formatToolbarAdvanced || SettingsData.formatToolbarSimple
                    options: [I18n.tr("In Toolbar", "formatting toolbar position"), I18n.tr("Top", "formatting toolbar position"), I18n.tr("Bottom", "formatting toolbar position"), I18n.tr("Left", "formatting toolbar position"), I18n.tr("Right", "formatting toolbar position")]
                    optionValues: ["toolbar", "top", "bottom", "left", "right"]
                    currentValue: SettingsData.formatToolbar
                    onValueChanged: value => SettingsData.formatToolbar = value
                }

                SettingsToggleRow {
                    text: I18n.tr("Search Button", "setting name")
                    settingKey: "formatToolbarSearch"
                    description: I18n.tr("Find button on the floating formatting toolbar", "setting description")
                    enabled: (SettingsData.formatToolbarAdvanced || SettingsData.formatToolbarSimple) && SettingsData.formatToolbar !== "toolbar"
                    checked: SettingsData.formatToolbarSearch
                    onToggled: checked => SettingsData.formatToolbarSearch = checked
                }
            }

            SettingsCard {
                title: I18n.tr("Reset", "settings section")

                SettingsRow {
                    title: I18n.tr("Reset All Settings", "setting name")

                    DButton {
                        text: I18n.tr("Reset…", "button that resets every setting to defaults")
                        variant: "tonal"
                        onClicked: root.resetAllRequested()
                    }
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
                    settingKey: "autoSave"
                    description: I18n.tr("Save 2s after edits", "setting description")
                    checked: SettingsData.autoSave
                    onToggled: checked => SettingsData.autoSave = checked
                }

                SettingsToggleRow {
                    text: I18n.tr("Restore Session", "setting name")
                    settingKey: "restoreSession"
                    description: I18n.tr("Reopen tabs on start; unsaved work is always kept", "setting description")
                    checked: SettingsData.restoreSession
                    onToggled: checked => SettingsData.restoreSession = checked
                }

                SettingsDropdownRow {
                    text: I18n.tr("Closing the Window", "setting name")
                    settingKey: "closeBehavior"
                    options: [I18n.tr("Quit", "close behavior"), I18n.tr("Keep Running in Background", "close behavior")]
                    optionValues: ["quit", "background"]
                    currentValue: SettingsData.closeBehavior
                    onValueChanged: value => SettingsData.closeBehavior = value
                }
            }

            SettingsCard {
                title: I18n.tr("Import", "settings section")

                SettingsRow {
                    title: I18n.tr("DMS Notes", "setting name")
                    subtitle: I18n.tr("Copy tabs and settings from DMS notepad", "setting description")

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
                    settingKey: "spellcheckEnabled"
                    description: Spell.available || Spell.unavailableReason === "" ? "" : (Spell.unavailableReason === "NOHUNSPELL" ? I18n.tr("Install hunspell to check spelling", "setting description") : I18n.tr("No dictionary for this language", "setting description"))
                    checked: SettingsData.spellcheckEnabled
                    onToggled: checked => SettingsData.spellcheckEnabled = checked
                }

                SettingsDropdownRow {
                    text: I18n.tr("Language", "setting name")
                    settingKey: "spellcheckLanguage"
                    enabled: SettingsData.spellcheckEnabled
                    enableFuzzySearch: true
                    options: [I18n.tr("Follow System", "spellcheck language")].concat(Spell.languages.map(language => language.code))
                    optionValues: ["auto"].concat(Spell.languages.map(language => language.code))
                    currentValue: SettingsData.spellcheckLanguage
                    onValueChanged: value => SettingsData.spellcheckLanguage = value
                }

                SettingsToggleRow {
                    text: I18n.tr("Check String Literals", "setting name")
                    settingKey: "spellcheckStrings"
                    description: I18n.tr("Check quoted strings in code", "setting description")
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

    Component {
        id: aboutPage

        AboutPage {}
    }
}
