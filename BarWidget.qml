import QtQuick
import qs.Commons
import qs.Ui
import "ui" as Tasks
import "ui/BarModel.js" as Bar
import "Bridge.js" as Bridge

Panel {
    id: root
    moduleName: "crmne.todoist"
    ipcTarget: ""
    readonly property var directService: bar && bar.shell && typeof bar.shell.serviceFor === "function" ? bar.shell.serviceFor(moduleName) : null
    // A replacement bar's shell answers serviceFor with null, so read the
    // service it published instead. Assigned only when it changes, so the
    // bar does not re-evaluate every second.
    property var bridgedService: null
    readonly property var service: directService || bridgedService
    Timer {
        interval: 1000; running: !root.directService; repeat: true; triggeredOnStart: true
        onTriggered: { var current = Bridge.current(); if (current !== root.bridgedService) root.bridgedService = current; }
    }
    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight
    onServiceChanged: if (service) service.registerWidget(root)
    Component.onCompleted: if (service) service.registerWidget(root)
    Component.onDestruction: if (service) service.unregisterWidget(root)
    // The bar gives each section no limit, so a long task name would run into
    // the next section. `textRoom` is how wide the text may grow: its width now
    // plus the gap to that section, less a margin.
    property real textRoom: Infinity
    function measureRoom() {
        if (button.vertical || !root.service || root.service.barText === "") { textRoom = Infinity; return; }
        var top = root, region = "";
        for (var p = root; p; p = p.parent) {
            if (!region && typeof p.region === "string") region = p.region;
            top = p;
        }
        var boxes = [];
        function walk(item) {
            if (!item || !item.visible) return;
            // The bar's module lists and the centre anchor slot name their section.
            if (typeof item.region === "string" && item.region !== "" && (item.entries !== undefined || item.entry !== undefined)) {
                if (item.width > 0) {
                    var at = item.mapToItem(top, 0, 0);
                    boxes.push({region: item.region, left: at.x, right: at.x + item.width});
                }
                return;
            }
            for (var i = 0; i < item.children.length; i++) walk(item.children[i]);
        }
        walk(top);
        textRoom = Math.max(0, label.width + Bar.sectionGap(region, boxes) - Style.space(16));
    }
    Timer { interval: 2000; running: root.service !== null && root.service.barText !== "" && !button.vertical; repeat: true; triggeredOnStart: true; onTriggered: root.measureRoom() }
    onOpenedChanged: if (opened && service) { if (taskList.item) taskList.item.reset(); if (Date.now() - service.lastSync > 15000) service.refresh(); }

    WidgetButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        labelVisible: false
        hasVisualContent: true
        fixedWidth: vertical ? barSize : readout.implicitWidth + scaledHorizontalMargin * 2
        fixedHeight: vertical ? readout.implicitHeight + scaledVerticalPadding * 2 : barSize
        tooltipText: !root.service ? "" : root.service.error ? root.service.error
            : (root.service.barTasks.length ? Bar.tooltip(root.service.barTasks, root.service.now.getTime(), root.service.timeFormat) + "\n\n" : "") + "Todoist · Today\nRight-click: quick add"
        onPressed: function(mouseButton) {
            if (mouseButton === Qt.RightButton && root.bar && root.bar.shell) { root.close(); root.bar.shell.summon(root.moduleName, "{}"); }
            else if (mouseButton === Qt.MiddleButton && root.service) root.service.refresh();
            else root.toggle();
        }
        Grid {
            id: readout
            anchors.centerIn: parent
            columns: button.vertical ? 1 : 2
            spacing: Style.space(5)
            // Centred on the text beside it rather than hung from the top of
            // its line box, and the size of Omarchy's other bar icons.
            verticalItemAlignment: Grid.AlignVCenter
            horizontalItemAlignment: Grid.AlignHCenter
            Text {
                textFormat: Text.PlainText
                visible: text !== ""
                text: Bar.icon(root.service && root.service.barIcon).glyph
                font.family: Style.font.family
                font.pixelSize: Style.bar.iconFont
                color: button.foreground
            }
            Tasks.TodoistIcon { objectName: "barIcon"; visible: !Bar.icon(root.service && root.service.barIcon).glyph; color: button.foreground; width: Style.bar.iconSize; height: width }
            Row {
                id: label
                objectName: "barReadout"
                visible: root.service && root.service.loaded && root.service.barMode !== "icon"
                onWidthChanged: Qt.callLater(root.measureRoom)
                // A vertical bar has no room for a task name. When the name
                // does not fit, it is shortened, then dropped, then the count shows.
                readonly property bool hasDetail: root.service !== null && root.service.barDetail !== ""
                readonly property string stage: {
                    if (!root.service || root.service.barText === "" || button.vertical) return "count";
                    var detail = hasDetail ? detailMetrics.advanceWidth : 0;
                    var sep = hasDetail ? separatorMetrics.advanceWidth : 0;
                    if (root.textRoom >= titleMetrics.advanceWidth + sep + detail) return "full";
                    if (root.textRoom >= shortMetrics.advanceWidth + sep + detail) return "short";
                    return hasDetail && root.textRoom >= detail ? "detail" : "count";
                }
                Text {
                    objectName: "barTitle"
                    visible: label.stage === "full" || label.stage === "short"
                    width: label.stage === "full" ? Math.ceil(titleMetrics.advanceWidth) : Math.max(0, root.textRoom - (label.hasDetail ? separatorMetrics.advanceWidth + detailMetrics.advanceWidth : 0))
                    text: root.service ? root.service.barTitle : ""
                    // A task name is someone's text, not markup: Qt's default
                    // AutoText would fetch the image in a name like <img src=...>.
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: button.fontFamily; font.pixelSize: button.fontSize
                    color: button.foreground
                }
                Text {
                    objectName: "barDetail"
                    visible: text !== ""
                    textFormat: Text.PlainText
                    text: !root.service ? "" : label.stage === "count" ? root.service.todayCount
                        : !label.hasDetail ? ""
                        : (label.stage === "detail" ? "" : separatorMetrics.text) + root.service.barDetail
                    font.family: button.fontFamily; font.pixelSize: button.fontSize
                    color: button.foreground
                }
                TextMetrics { id: titleMetrics; font.family: button.fontFamily; font.pixelSize: button.fontSize; text: root.service ? root.service.barTitle : "" }
                TextMetrics { id: shortMetrics; font: titleMetrics.font; text: "Abc…" }
                TextMetrics { id: separatorMetrics; font: titleMetrics.font; text: " · " }
                TextMetrics { id: detailMetrics; font: titleMetrics.font; text: root.service ? root.service.barDetail : "" }
            }
        }
    }
    KeyboardPanel {
        id: panel
        objectName: "taskPanel"
        anchorItem: root; owner: root; bar: root.bar
        open: root.opened && root.service !== null
        focusTarget: taskList.item
        contentWidth: fittedContentWidth(Style.space(root.service ? root.service.panelWidth : 460))
        contentHeight: fittedContentHeight(taskList.item ? taskList.item.preferredHeight : 0, Style.space(root.service ? root.service.panelHeight : 560))
        Loader {
            id: taskList
            anchors.fill: parent
            active: !!root.service
            sourceComponent: Tasks.TaskList {
                service: root.service
                onCloseRequested: root.close()
            }
        }
    }
}
