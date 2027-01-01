import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "../Model.js" as Model
import "EditModel.js" as Edit

Item {
    id: root
    required property var service
    readonly property string fontFamily: service.fontFamily
    required property var task
    property bool editing: false
    property bool completing: false
    property string message: ""
    readonly property bool busy: completing || (editor.item ? editor.item.submitting : false)
    readonly property var subtasks: service.tasks.filter(function(t) { return String(t.parent_id) === String(root.task.id); })
    readonly property var taskReminders: service.reminders.filter(function(r) { return String(r.item_id) === String(root.task.id); })
    readonly property var parentTask: service.tasks.find(function(t) { return String(t.id) === String(root.task.parent_id); }) || null
    readonly property var person: Model.byId(service.collaborators)[Model.assigned(task)]
    readonly property int completedChildren: {
        var record = service.completedInfo.find(function(x) { return String(x.item_id) === String(root.task.id); });
        return record ? Number(record.completed_items) || 0 : 0;
    }
    readonly property var information: [
        {name: "Project", value: Model.projectPath(task.project_id, service.projectMap, task.section_id, service.sectionMap), picker: "project"},
        {name: "Date", value: task.due ? Model.dueLabel(task, service.now, "details", "none", service.timeFormat) + (task.due.timezone ? " · " + task.due.timezone : "") : "No date", picker: "due"},
        {name: "Repeat", value: task.due && task.due.is_recurring ? Edit.localizeTimeText(task.due.string || "", service.timeFormat) || "Recurring" : "", picker: "due"},
        {name: "Duration", value: task.duration ? task.duration.amount + " " + (task.duration.unit === "day" ? "days" : "minutes") : "", picker: ""},
        {name: "Deadline", value: task.deadline ? task.deadline.date : "", picker: "deadline"},
        {name: "Priority", value: "P" + (5 - Number(task.priority || 1)), color: ["#999999", "#999999", "#5297ff", "#eb9700", "#ef615b"][task.priority || 1], picker: "priority"},
        {name: "Labels", value: (task.labels || []).join(" · ") || "None", picker: "label"},
        {name: "Assignee", value: person ? person.full_name || person.name || person.email : Model.assigned(task) === String(service.user.id) ? "Me" : Model.assigned(task) ? "Assigned user" : "Unassigned", picker: "assignee"}
    ].filter(function(row) { return row.value; })
    implicitHeight: body.implicitHeight + footer.implicitHeight + Style.space(14)
    signal closeRequested()
    signal taskRequested(var task)

    function startEditing(picker) {
        editing = true; message = ""; scroll.contentItem.contentY = 0;
        Qt.callLater(function() {
            if (!editor.item) return;
            if (picker === "description") editor.item.focusDescription();
            else if (picker) editor.item.openPicker(picker);
            else editor.item.focusInput();
        });
    }
    function quickAction(action, value) {
        message = "";
        if (!service.applyTaskAction([String(task.id)], action, value)) {
            message = service.error || "Please wait for the current request to finish.";
        }
    }
    function complete() { message = ""; completing = service.completeTask(task); if (!completing) message = service.error || "Please wait for the current request to finish."; }
    function dismissEditor() { if (busy) return; if (editing) editing = false; else closeRequested(); }

    C.ScrollView {
        id: scroll
        objectName: "taskDetailScroll"
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.bottom: footer.top; anchors.bottomMargin: Style.space(12)
        clip: true
        contentWidth: availableWidth
        C.ScrollBar.horizontal.policy: C.ScrollBar.AlwaysOff
        ColumnLayout {
            id: body
            width: scroll.availableWidth
            spacing: Style.space(12)
            ColumnLayout {
                visible: !root.editing
                Layout.fillWidth: true; Layout.minimumWidth: 0
                spacing: Style.space(12)
                RowLayout {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    spacing: Style.space(5)
                    TaskCheck { fontFamily: root.fontFamily; Layout.alignment: Qt.AlignTop; task: root.task; enabled: !root.completing; onClicked: root.complete() }
                    Item {
                        Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.alignment: Qt.AlignTop; Layout.topMargin: Style.space(5)
                        implicitHeight: detailTitle.implicitHeight
                        Label { id: detailTitle; width: parent.width; font.family: root.fontFamily; text: Model.plain(root.task.content); wrapMode: Text.Wrap; elide: Text.ElideNone; font.bold: true }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.startEditing("") }
                    }
                }
                Item {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    visible: (root.task.description || "") !== ""
                    implicitHeight: detailDescription.implicitHeight
                    Label { id: detailDescription; width: parent.width; font.family: root.fontFamily; text: root.task.description || ""; wrapMode: Text.Wrap; elide: Text.ElideNone; opacity: 0.7 }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.startEditing("description") }
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: Style.space(4)
                    Repeater {
                        model: [
                            {value: "today", text: "Today", color: "#4baf63"},
                            {value: "tomorrow", text: "Tomorrow", color: "#eb9700"},
                            {value: "nextweek", text: "Next wk", color: "#b58ce8"},
                            {value: "", text: "No date", color: Commons.Color.popups.text}
                        ]
                        Action {
                            required property var modelData
                            objectName: "detailDate_" + (modelData.value || "none")
                            fontFamily: root.fontFamily
                            text: modelData.text
                            foreground: modelData.color
                            onClicked: root.quickAction("date", modelData.value)
                        }
                    }
                    Repeater {
                        model: [4, 3, 2, 1]
                        Action {
                            required property int modelData
                            objectName: "detailPriority_" + modelData
                            fontFamily: root.fontFamily
                            text: "P" + (5 - modelData)
                            foreground: ["", "#999999", "#5297ff", "#eb9700", "#ef615b"][modelData]
                            selected: (root.task.priority || 1) === modelData
                            onClicked: root.quickAction("priority", modelData)
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: Commons.Color.popups.text; opacity: 0.12 }
                Repeater {
                    model: root.information
                    Item {
                        required property var modelData
                        objectName: "detailRow_" + modelData.name.toLowerCase()
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        implicitHeight: infoRow.implicitHeight + Style.space(4)
                        Rectangle { anchors.fill: parent; radius: Style.cornerRadius; color: Style.hoverFillFor(Commons.Color.popups.text, Commons.Color.accent); visible: rowHover.hovered; opacity: 0.5 }
                        RowLayout {
                            id: infoRow
                            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            spacing: Style.space(10)
                            Label { font.family: root.fontFamily; Layout.preferredWidth: Style.space(70); Layout.alignment: Qt.AlignTop; text: modelData.name; opacity: 0.5; font.pixelSize: Style.font.body }
                            Label { font.family: root.fontFamily; Layout.fillWidth: true; Layout.minimumWidth: 0; text: modelData.value; color: modelData.color || Commons.Color.popups.text; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: Style.font.body }
                        }
                        HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.startEditing(modelData.picker) }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    spacing: Style.space(10)
                    Label { font.family: root.fontFamily; Layout.preferredWidth: Style.space(70); text: "ID"; opacity: 0.5; font.pixelSize: Style.font.body }
                    CopyId { id: idTag; objectName: "detailTaskId"; font.family: root.fontFamily; taskId: String(root.task.id); font.pixelSize: Style.font.body; TapHandler { onTapped: idTag.copy() } }
                    Item { Layout.fillWidth: true }
                }
                Repeater {
                    model: root.taskReminders
                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        spacing: Style.space(10)
                        Label { font.family: root.fontFamily; Layout.preferredWidth: Style.space(70); Layout.alignment: Qt.AlignTop; text: "Reminder"; opacity: 0.5; font.pixelSize: Style.font.body }
                        Label { font.family: root.fontFamily; Layout.fillWidth: true; Layout.minimumWidth: 0; text: Edit.reminderText(modelData, service.timeFormat); wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: Style.font.body }
                    }
                }
                Action { fontFamily: root.fontFamily; visible: root.parentTask !== null; text: "↑ " + Model.plain((root.parentTask || {}).content); maximumWidth: root.width; tip: "Parent task"; onClicked: root.taskRequested(root.parentTask) }
                Label { font.family: root.fontFamily; visible: root.subtasks.length + root.completedChildren > 0; text: "Subtasks · " + root.completedChildren + "/" + (root.completedChildren + root.subtasks.length); font.bold: true }
                Repeater {
                    model: root.subtasks
                    TaskRow { required property var modelData; Layout.fillWidth: true; Layout.minimumWidth: 0; task: modelData; service: root.service; view: "details"; onActivated: function(task) { root.taskRequested(task); } }
                }
                Action { fontFamily: root.fontFamily; visible: Number(root.task.note_count || root.task.comment_count || 0) > 0; text: (root.task.note_count || root.task.comment_count || 0) + " comments · Open in Todoist ↗"; maximumWidth: root.width; onClicked: Qt.openUrlExternally("https://app.todoist.com/app/task/" + encodeURIComponent(root.task.id)) }
                Label { font.family: root.fontFamily; visible: !!root.task.added_at; Layout.fillWidth: true; Layout.minimumWidth: 0; text: root.task.added_at ? "Added " + Qt.formatDate(new Date(root.task.added_at), "d MMM yyyy") + ", " + Model.clockText(new Date(root.task.added_at), service.timeFormat) : ""; opacity: 0.4; font.pixelSize: Style.font.bodySmall; wrapMode: Text.Wrap; elide: Text.ElideNone }
            }
            Loader {
                id: editor
                active: root.editing
                Layout.fillWidth: true; Layout.minimumWidth: 0
                sourceComponent: Composer {
                    service: root.service
                    editingTask: root.task
                    onFinished: root.editing = false
                    onCancelled: root.editing = false
                }
            }
            Label { font.family: root.fontFamily; Layout.fillWidth: true; Layout.minimumWidth: 0; visible: text !== ""; text: root.message; wrapMode: Text.Wrap; elide: Text.ElideNone; color: Commons.Color.urgent }
        }
    }
    ColumnLayout {
        id: footer
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        spacing: Style.space(6)
        RowLayout {
            Layout.fillWidth: true
            Action { fontFamily: root.fontFamily; objectName: "editTaskButton"; visible: !root.editing; text: "Edit"; bordered: true; enabled: !root.completing; onClicked: root.startEditing("") }
            Action { fontFamily: root.fontFamily; text: "Open in Todoist ↗"; onClicked: Qt.openUrlExternally("https://app.todoist.com/app/task/" + encodeURIComponent(root.task.id)) }
            Action { fontFamily: root.fontFamily; objectName: "copyTaskIdButton"; text: idTag.copied ? "✓ Copied" : "Copy ID"; tip: "Copy the task ID"; onClicked: idTag.copy() }
            Item { Layout.fillWidth: true }
            Action { fontFamily: root.fontFamily; visible: !root.editing; text: "Close"; enabled: !root.busy; onClicked: root.dismissEditor() }
        }
    }
    Connections {
        target: root.service
        function onTaskCompleted(taskId) { if (taskId === String(root.task.id)) { root.completing = false; root.closeRequested(); } }
        function onOperationFailed(message) { if (root.completing) { root.completing = false; root.message = message; } }
    }
}
