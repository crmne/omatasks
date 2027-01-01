import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui as UI
import "../Model.js" as Model

Item {
    id: root
    required property var task
    required property var service
    readonly property string fontFamily: service.fontFamily
    property string view: "today"
    property string grouping: "none"
    property bool reorderEnabled: false
    property bool dragging: false
    property bool listDragging: false
    property bool selected: false
    // Under the keyboard cursor: drawn like the cursor in Omarchy's panels,
    // the hover fill and the hover-cursor border.
    property bool current: false
    signal activated(var task)
    signal editRequested(var task)
    signal selectionToggled(var task)
    signal contextRequested(var task, real x, real y)
    signal dragStarted(real x, real y)
    signal dragMoved(real x, real y)
    signal dragEnded()
    signal dragCancelled()
    readonly property string dueText: Model.dueLabel(task, service.now, view, grouping, service.timeFormat)
    readonly property string projectText: Model.projectPath(task.project_id, service.projectMap, task.section_id, service.sectionMap)
    readonly property int childCount: service.tasks.filter(function(t) { return String(t.parent_id) === String(root.task.id); }).length
    readonly property int completedChildren: {
        var info = service.completedInfo.filter(function(x) { return String(x.item_id) === String(root.task.id); })[0];
        return info ? Number(info.completed_items) || 0 : 0;
    }
    readonly property bool hasReminder: service.reminders.some(function(r) { return String(r.item_id) === String(root.task.id); })
    readonly property var person: Model.byId(service.collaborators)[Model.assigned(task)]
    readonly property var metadata: {
        var parts = [];
        if (childCount + completedChildren) parts.push({text: "⑂ " + completedChildren + "/" + (childCount + completedChildren), color: Commons.Color.popups.text});
        if (dueText) parts.push({text: "▣ " + dueText, color: Model.overdue(task, service.now) ? "#ef615b" : "#4baf63"});
        if ((task.due || {}).is_recurring) parts.push({text: "↻", color: "#4baf63"});
        if (hasReminder) parts.push({text: "◷", color: Commons.Color.popups.text});
        if (task.deadline) parts.push({text: "⚑ " + Model.dayLabel(task.deadline.date, Model.dateKey(service.now)), color: "#b58ce8"});
        (task.labels || []).forEach(function(label) { parts.push({text: "♢ " + label, color: "#5297ff"}); });
        if (person) parts.push({text: person.full_name || person.name, color: Commons.Color.popups.text});
        return parts;
    }
    implicitHeight: content.implicitHeight + Style.space(18)

    Rectangle { anchors.fill: parent; color: root.selected ? Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent) : Style.hoverFillFor(Commons.Color.popups.text, Commons.Color.accent); visible: root.selected || root.current || hover.hovered; opacity: root.selected || root.current ? 1 : 0.5; radius: Style.cornerRadius }
    UI.BorderSurface { objectName: "taskCursor"; anchors.fill: parent; visible: root.current; color: "transparent"; radius: Style.cornerRadius; borderSpec: Border.controlSpec("hover-cursor", Commons.Color.popups.text, Commons.Color.accent) }
    Rectangle { anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom; width: Style.space(2); color: Commons.Color.accent; visible: root.selected }
    HoverHandler { id: hover }
    MouseArea {
        id: pointer
        objectName: "taskPointer_" + root.task.id
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        preventStealing: root.reorderEnabled
        cursorShape: root.listDragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        property real pressX: 0
        property real pressY: 0
        property bool moved: false
        property bool canDrag: false
        onPressed: function(mouse) { pressX = mouse.x; pressY = mouse.y; moved = false; canDrag = mouse.button === Qt.LeftButton && !(mouse.modifiers & Qt.ControlModifier); }
        onPositionChanged: function(mouse) {
            if (!pressed || !canDrag || !root.reorderEnabled) return;
            if (!moved && Math.hypot(mouse.x - pressX, mouse.y - pressY) >= Qt.styleHints.startDragDistance) {
                moved = true; root.dragStarted(mouse.x, mouse.y);
            }
            if (moved) root.dragMoved(mouse.x, mouse.y);
        }
        onReleased: { if (moved) root.dragEnded(); }
        onCanceled: { if (moved) root.dragCancelled(); }
        onClicked: function(mouse) {
            if (moved || root.task._optimistic) return;
            if (mouse.button === Qt.RightButton) root.contextRequested(root.task, mouse.x, mouse.y);
            else if (mouse.modifiers & Qt.ControlModifier) root.selectionToggled(root.task);
            else if (editTag.visible && editTag.contains(mapToItem(editTag, mouse.x, mouse.y))) root.editRequested(root.task);
            else if (idTag.contains(mapToItem(idTag, mouse.x, mouse.y))) idTag.copy();
            else root.activated(root.task);
        }
    }
    TaskCheck { fontFamily: root.fontFamily;
        x: 0; y: Style.space(5)
        task: root.task
        enabled: !root.listDragging && !root.task._optimistic
        onClicked: root.service.completeTask(root.task)
    }
    MouseArea {
        // Modified clicks on the completion circle select instead of completing.
        x: 0; y: Style.space(5); width: Style.space(26); height: Style.space(28)
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: function(mouse) { if (mouse.button === Qt.LeftButton && !(mouse.modifiers & Qt.ControlModifier)) mouse.accepted = false; }
        onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton) root.contextRequested(root.task, x + mouse.x, y + mouse.y);
            else root.selectionToggled(root.task);
        }
    }
    Column {
        id: content
        anchors.left: parent.left; anchors.leftMargin: Style.space(31)
        anchors.right: parent.right; anchors.rightMargin: Style.space(3)
        y: Style.space(9)
        spacing: Style.space(4)
        Item {
            width: parent.width
            height: titleLabel.implicitHeight
            Label { font.family: root.fontFamily;
                id: titleLabel
                anchors.left: parent.left
                anchors.right: editTag.visible ? editTag.left : parent.right
                anchors.rightMargin: editTag.visible ? Style.space(6) : 0
                text: Model.plain(root.task.content)
                wrapMode: Text.WordWrap
                maximumLineCount: 2
            }
            Label { font.family: root.fontFamily;
                id: editTag
                objectName: "taskEdit_" + root.task.id
                visible: hover.hovered && !root.listDragging && !root.selected && !root.task._optimistic
                anchors.right: parent.right
                anchors.top: parent.top
                text: "✎"
                font.pixelSize: Style.font.body
                opacity: editHover.hovered ? 1 : 0.55
                HoverHandler { id: editHover; cursorShape: Qt.PointingHandCursor }
                Tip { fontFamily: root.fontFamily; visible: editHover.hovered; text: "Edit task" }
            }
        }
        Label { font.family: root.fontFamily;
            visible: text !== ""
            width: parent.width
            text: Model.plain(root.task.description)
            font.pixelSize: Style.font.body
            opacity: 0.6
        }
        Item {
            width: parent.width
            height: Style.space(16)
            Row {
                anchors.left: parent.left
                anchors.right: idTag.left
                anchors.rightMargin: Style.space(8)
                height: parent.height
                spacing: Style.space(6)
                clip: true
                Repeater {
                    model: root.metadata
                    Label { font.family: root.fontFamily; required property var modelData; text: modelData.text; color: modelData.color; font.pixelSize: Style.font.bodySmall; anchors.verticalCenter: parent.verticalCenter }
                }
            }
            CopyId { font.family: root.fontFamily;
                id: idTag
                objectName: "taskId_" + root.task.id
                anchors.right: project.left
                anchors.rightMargin: Style.space(8)
                height: parent.height
                taskId: String(root.task.id)
                shortened: true
                font.pixelSize: Style.font.bodySmall
                opacity: hovered || copied ? 1 : 0.55
            }
            Label { font.family: root.fontFamily;
                id: project
                anchors.right: parent.right
                width: Math.min(implicitWidth, root.metadata.length ? parent.width * 0.4 : parent.width - idTag.width - Style.space(8))
                text: root.projectText + "  #"
                horizontalAlignment: Text.AlignRight
                font.pixelSize: Style.font.bodySmall
                opacity: 0.55
            }
        }
    }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Commons.Color.popups.text; opacity: 0.09 }
    Tip { fontFamily: root.fontFamily; visible: hover.hovered && !idTag.hovered && !editHover.hovered && !root.listDragging && !root.selected; text: root.projectText + (root.task.description ? "\n" + Model.plain(root.task.description) : ""); delay: 1200 }
}
