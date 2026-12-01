// Renders the README's close-ups of the real UI offscreen, with the sample
// service. No account access or network requests. Run by tools/render-preview.
import QtQuick
import QtTest
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "plugin/ui" as Tasks

ShellRoot {
    SampleService { id: service }
    FloatingWindow {
        id: quickWindow
        visible: false
        implicitWidth: 460; implicitHeight: 400
        color: Commons.Color.popups.background
        Rectangle {
            id: quickCard
            width: 460; height: composer.implicitHeight + 36
            color: Commons.Color.popups.background; radius: Style.cornerRadius
            border.color: Commons.Color.popups.border; border.width: 1
            Tasks.Composer {
                id: composer
                x: 18; y: 18; width: parent.width - 36
                service: service
                text: "Review the launch plan tomorrow at 10am p2 #Studio @next"
            }
        }
    }
    FloatingWindow {
        id: extrasWindow
        visible: false
        implicitWidth: 520; implicitHeight: 1000
        color: Commons.Color.popups.background
        // The bar: the next task named beside the Todoist icon.
        Rectangle {
            id: barStrip
            width: 420; height: 30
            color: Commons.Color.background
            Row {
                anchors.centerIn: parent
                spacing: 7
                Tasks.TodoistIcon { width: 15; height: 15; color: Commons.Color.foreground; anchors.verticalCenter: parent.verticalCenter }
                Text { textFormat: Text.PlainText; text: service.barText; color: Commons.Color.foreground; font.family: Style.font.family; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
            }
        }
        Rectangle {
            id: settingsCard
            y: 40
            width: 456; height: notificationSettings.implicitHeight + 36
            color: Commons.Color.popups.background; radius: Style.cornerRadius
            border.color: Commons.Color.popups.border; border.width: 1
            Tasks.Settings { id: notificationSettings; x: 18; y: 18; width: parent.width - 36; service: service }
        }
    }
    FloatingWindow {
        id: selectionWindow
        visible: false
        implicitWidth: 456; implicitHeight: 620
        color: Commons.Color.popups.background
        Rectangle {
            id: selectionCanvas
            anchors.fill: parent; color: Commons.Color.popups.background
            Tasks.TaskList { id: selectionList; anchors.fill: parent; anchors.margins: 18; service: service }
        }
    }
    TestCase { id: capture; when: false }
    Timer {
        interval: 400; running: true; repeat: true
        property int phase: 0
        onTriggered: {
            phase++;
            var dir = Quickshell.env("TODOIST_PREVIEW_OUT");
            if (phase === 1) { quickWindow.visible = true; composer.closePicker(); }
            if (phase === 3) quickCard.grabToImage(function(result) { result.saveToFile(dir + "/screenshots/quick-add.png"); });
            if (phase === 4) composer.openPicker("project");
            if (phase === 5) quickCard.grabToImage(function(result) { result.saveToFile(dir + "/screenshots/quick-add-picker.png"); });
            if (phase === 6) {
                quickWindow.visible = false;
                selectionWindow.visible = true;
                selectionList.showTask(service.tasks[0]);
            }
            if (phase === 7) {
                var popup = capture.findChild(selectionList, "taskDetailsPopup");
                popup.contentItem.parent.grabToImage(function(result) { result.saveToFile(dir + "/screenshots/task-details.png"); });
            }
            if (phase === 8) {
                capture.findChild(selectionList, "taskDetailsPopup").close();
                capture.findChild(selectionList, "displayPopup").open();
            }
            if (phase === 9) {
                var menu = capture.findChild(selectionList, "displayPopup");
                menu.contentItem.parent.grabToImage(function(result) { result.saveToFile(dir + "/screenshots/display.png"); });
            }
            if (phase === 10) capture.findChild(selectionList, "displayPopup").close();
            if (phase === 11) {
                selectionList.selectedIds = ["1", "2"];
                selectionList.openTaskMenu(service.tasks[0], Qt.point(85, 80));
            }
            if (phase === 12) {
                // Include the popup in this sample canvas for a full-resolution capture.
                capture.findChild(selectionList, "taskContextMenu").contentItem.parent.parent = selectionCanvas;
            }
            if (phase === 13) selectionCanvas.grabToImage(function(result) { result.saveToFile(dir + "/screenshots/multi-selection.png"); });
            if (phase === 14) { selectionWindow.visible = false; extrasWindow.visible = true; }
            if (phase === 15) {
                barStrip.grabToImage(function(result) { result.saveToFile(dir + "/screenshots/bar.png"); });
                settingsCard.grabToImage(function(result) { result.saveToFile(dir + "/screenshots/notification-settings.png"); });
            }
            if (phase === 16) Qt.quit();
        }
    }
}
