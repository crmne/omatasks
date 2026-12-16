import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui as UI
import "ProjectModel.js" as ProjectModel

// New project: a name, and optionally a color and a parent project.
ColumnLayout {
    id: root
    required property var service
    readonly property string fontFamily: service ? service.fontFamily : Style.font.family
    property string chosenColor: ""
    property string parentId: ""
    property string message: ""
    property bool pending: false
    readonly property bool busy: pending || !service || service.saving
    readonly property var parentOptions: ProjectModel.parentOptions(service ? service.projects : [])
    signal finished(string projectId)
    signal cancelled()
    spacing: Style.space(10)

    function reset() { name.text = ""; chosenColor = ""; parentId = ""; message = ""; pending = false; }
    function focusName() { name.forceActiveFocus(); }
    function submit() {
        if (busy || !name.text.trim()) return;
        pending = true; message = "";
        if (!service.addProject(name.text, chosenColor, parentId)) {
            pending = false;
            message = service.error || "Please wait for the current request to finish.";
        }
    }

    Label { font.family: root.fontFamily; text: "New project"; font.bold: true }
    KeyField {
        id: name
        objectName: "projectName"
        Layout.fillWidth: true
        font.family: root.fontFamily
        placeholderText: "Project name"
        maximumLength: ProjectModel.NAME_LIMIT
        enabled: !root.busy
        onAccepted: root.submit()
    }
    RowLayout {
        Layout.fillWidth: true
        // The swatch sits in the label column, so both dropdowns line up.
        Item {
            Layout.preferredWidth: Style.space(80); Layout.fillHeight: true
            Label { font.family: root.fontFamily; text: "Color"; anchors.verticalCenter: parent.verticalCenter }
            Rectangle {
                objectName: "projectColorSwatch"
                visible: root.chosenColor !== ""
                anchors.right: parent.right; anchors.rightMargin: Style.space(10); anchors.verticalCenter: parent.verticalCenter
                width: Style.space(12); height: width; radius: width / 2
                color: ProjectModel.colorHex(root.chosenColor) || "transparent"
            }
        }
        UI.Dropdown { objectName: "projectColor"; Layout.fillWidth: true; showLabel: false; fontFamily: root.fontFamily; enabled: !root.busy; value: root.chosenColor; options: ProjectModel.colorOptions(); onChanged: function(value) { root.chosenColor = value; } }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { font.family: root.fontFamily; text: "Parent"; Layout.preferredWidth: Style.space(80) }
        UI.Dropdown { objectName: "projectParent"; Layout.fillWidth: true; showLabel: false; fontFamily: root.fontFamily; enabled: !root.busy; value: root.parentId; options: root.parentOptions; onChanged: function(value) { root.parentId = value; } }
    }
    Label { font.family: root.fontFamily; visible: text !== ""; text: root.message; color: Commons.Color.urgent; Layout.fillWidth: true; wrapMode: Text.Wrap; elide: Text.ElideNone }
    RowLayout {
        Item { Layout.fillWidth: true }
        Action { fontFamily: root.fontFamily; text: "Cancel"; enabled: !root.pending; onClicked: root.cancelled() }
        Action { fontFamily: root.fontFamily; objectName: "addProject"; text: root.pending ? "Adding…" : "Add project"; bordered: true; enabled: !root.busy && name.text.trim() !== ""; onClicked: root.submit() }
    }
    Connections {
        target: root.service
        function onProjectAdded(projectId) { if (root.pending) { root.pending = false; root.finished(projectId); } }
        function onOperationFailed(message) { if (root.pending) { root.pending = false; root.message = message; } }
        // A parent removed by a sync is no longer offered.
        function onProjectsChanged() { if (root.parentId && !root.parentOptions.some(function(o) { return o.value === root.parentId; })) root.parentId = ""; }
    }
}
