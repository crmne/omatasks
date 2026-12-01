// Synthetic projects and tasks: this test never contacts Todoist.
import QtQuick
import QtTest
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "plugin" as Plugin
import "plugin/ui" as Tasks

ShellRoot {
    Plugin.Service {
        id: service
        enableShortcuts: false
        stateDir: Quickshell.env("TODOIST_TEST_DIR") + "/state"
        property var saved: []
        function applyToken(value) {}
        function refresh() {}
        function request(method, path, body, credential, callback, requestId) { throw new Error("Unexpected request"); }
    }
    FloatingWindow {
        id: window
        visible: true
        implicitWidth: 456; implicitHeight: 540
        color: Commons.Color.popups.background
        Tasks.TaskList { id: taskList; anchors.fill: parent; anchors.margins: 18; service: service }
    }
    TestCase {
        id: checks
        name: "TodoistPinnedTabs"
        when: window.visible
        function cleanupTestCase() { console.log("PINNED UI RESULTS", qtest_results.passCount, "passed", qtest_results.failCount, "failed"); Qt.callLater(Qt.quit); }
        function cleanup() { console.log("TEST", qtest_results.functionName, qtest_results.failed ? "FAILED" : "PASSED"); }
        function init() {
            service.token = "fixture"; service.loaded = true; service.error = "";
            service.now = new Date(2026, 8, 15, 12);
            service.user = {id: "me"}; service.preferences = {};
            service.projects = [{id: "inbox", name: "Inbox", inbox_project: true}, {id: "work", name: "Work", child_order: 1}, {id: "groceries", name: "Groceries", child_order: 2}];
            service.tasks = [
                {id: "milk", content: "Milk", priority: 1, project_id: "groceries", order_key: "a0"},
                {id: "eggs", content: "Eggs", priority: 1, project_id: "groceries", order_key: "a1", due: {date: "2026-09-20"}},
                {id: "report", content: "Report", priority: 1, project_id: "work", order_key: "a0", due: {date: "2026-09-15"}},
                {id: "bought", content: "Bought", priority: 1, project_id: "groceries", order_key: "a2", checked: true}
            ];
            taskList.reset(); wait(50);
        }
        function tab(id) { return findChild(taskList, "viewTab_" + id); }
        function taskIds() { return taskList.rows.filter(function(r) { return r.kind === "task"; }).map(function(r) { return r.task.id; }); }
        function openDisplay() { mouseClick(findChild(taskList, "displayButton")); tryCompare(findChild(taskList, "displayPopup"), "opened", true); }
        function pinFromDisplay(id) {
            openDisplay();
            var trigger = findChild(taskList, "pinTrigger");
            mouseClick(trigger); var list = findChild(taskList, "pinList");
            tryVerify(function() { return findChild(list, "pinRow_" + id) !== null; });
            var row = findChild(list, "pinRow_" + id); mouseClick(row, row.width / 2, row.height / 2); wait(30);
            keyClick(Qt.Key_Escape); keyClick(Qt.Key_Escape); wait(30);
        }
        function test_no_pins_shows_only_the_fixed_tabs() {
            verify(!findChild(taskList, "pinnedTabs").visible);
            compare(JSON.stringify(taskList.viewTabs), JSON.stringify(["today", "inbox", "upcoming", "all"]));
        }
        function test_pinning_from_the_display_menu_adds_a_tab_with_all_its_tasks() {
            pinFromDisplay("groceries");
            compare(JSON.stringify(service.preferences.pinnedProjects), JSON.stringify(["groceries"]));
            verify(findChild(taskList, "pinnedTabs").visible);
            verify(tab("project:groceries") !== null);
            mouseClick(tab("project:groceries")); tryCompare(taskList, "view", "project:groceries");
            compare(service.preferences.panelTab, "project:groceries");
            compare(JSON.stringify(taskIds()), JSON.stringify(["eggs", "milk"]));
        }
        function test_pins_keep_their_order_and_ctrl_tab_reaches_them() {
            service.preferences = {pinnedProjects: ["work", "groceries"]}; wait(50);
            compare(JSON.stringify(taskList.viewTabs), JSON.stringify(["today", "inbox", "upcoming", "all", "project:work", "project:groceries"]));
            verify(tab("project:work").x < tab("project:groceries").x);
            taskList.forceActiveFocus();
            for (var i = 0; i < 5; i++) keyClick(Qt.Key_Tab, Qt.ControlModifier);
            compare(taskList.view, "project:groceries");
            keyClick(Qt.Key_Tab, Qt.ControlModifier); compare(taskList.view, "today");
        }
        function test_add_task_on_a_pinned_tab_starts_in_that_project_without_a_date() {
            service.preferences = {pinnedProjects: ["groceries"]}; wait(50);
            mouseClick(tab("project:groceries")); tryCompare(taskList, "view", "project:groceries");
            var add = taskList.rows[taskList.rows.length - 1];
            compare(add.kind, "add"); compare(add.projectId, "groceries");
            taskList.addAt(add.key, add.projectId); wait(50);
            var composer = findChild(taskList, "taskName").parent;
            while (composer && composer.initialProjectId === undefined) composer = composer.parent;
            verify(composer !== null);
            compare(composer.project.id, "groceries");
            compare(composer.due, "");
        }
        function test_unpinning_the_open_tab_returns_to_today() {
            service.preferences = {pinnedProjects: ["groceries"], panelTab: "project:groceries"};
            taskList.reset(); compare(taskList.view, "project:groceries");
            openDisplay();
            verify(!findChild(taskList, "folderTrigger").visible, "a project tab has no folder filter");
            mouseClick(findChild(taskList, "unpinTab"));
            tryCompare(taskList, "view", "today");
            compare(JSON.stringify(service.preferences.pinnedProjects), JSON.stringify([]));
            verify(tab("project:groceries") === null);
        }
        function test_a_deleted_project_loses_its_tab_but_keeps_its_pin() {
            service.preferences = {pinnedProjects: ["groceries"], panelTab: "project:groceries"};
            taskList.reset(); compare(taskList.view, "project:groceries");
            service.projects = service.projects.filter(function(p) { return p.id !== "groceries"; });
            tryCompare(taskList, "view", "today");
            compare(JSON.stringify(service.preferences.pinnedProjects), JSON.stringify(["groceries"]));
        }
    }
}
