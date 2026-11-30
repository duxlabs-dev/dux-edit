import QtQuick
import qs.Common
import qs.DCommon.Widgets

// Filters the settings categories by name and by the rows they hold.
DSearchField {
    id: root

    property string query: ""

    signal queryEdited(string query)

    placeholderText: I18n.tr("Search settings", "placeholder in the settings search field")
    Component.onCompleted: text = query
    onQueryChanged: {
        if (text !== query)
            text = query;
    }
    onTextChanged: queryEdited(text)
    // The single-line input ignores Up and Down; stop them here so the category list around the field never steps.
    Keys.onUpPressed: event => event.accepted = true
    Keys.onDownPressed: event => event.accepted = true
    Keys.onEscapePressed: event => {
        if (text === "") {
            event.accepted = false;
            return;
        }
        text = "";
    }
}
