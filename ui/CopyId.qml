import QtQuick
import Quickshell
import "../Model.js" as Model

Label {
    id: root
    required property string taskId
    property bool shortened: false
    property bool copied: false
    readonly property bool hovered: hover.hovered

    function copy() {
        Quickshell.clipboardText = taskId;
        copied = true;
        reset.restart();
    }

    onTaskIdChanged: copied = false
    text: copied ? "✓ Copied" : "⧉ " + (shortened ? Model.shortId(taskId) : taskId)
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    Timer { id: reset; interval: 1500; onTriggered: root.copied = false }
    Tip { fontFamily: root.font.family; visible: root.hovered; text: root.copied ? "Copied " + root.taskId : "Click to copy the task ID\n" + root.taskId }
}
