// Synthetic projects: this test never contacts Todoist. Requests are
// captured and answered here with Sync API shaped responses.
import QtQuick
import QtTest
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "plugin" as Plugin
import "plugin/ui" as Tasks
import "plugin/Model.js" as Model
import "plugin/ui/ComposerModel.js" as ComposerModel

ShellRoot {
    Plugin.Service {
        id: service
        enableShortcuts: false
        stateDir: Quickshell.env("TODOIST_TEST_DIR") + "/state"
        property var sent: []
        function applyToken(value) {}
        function refresh() {}
        function request(method, path, body, credential, callback, requestId) {
            if (path !== "/sync" || !body.commands) throw new Error("Unexpected request");
            sent = sent.concat([{body: body, callback: callback}]);
        }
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
        name: "TodoistNewProject"
        when: window.visible
        function cleanupTestCase() { console.log("PROJECT UI RESULTS", qtest_results.passCount, "passed", qtest_results.failCount, "failed"); Qt.callLater(Qt.quit); }
        function cleanup() { console.log("TEST", qtest_results.functionName, qtest_results.failed ? "FAILED" : "PASSED"); }
        function init() {
            service.token = "fixture"; service.loaded = true; service.error = ""; service.saving = false;
            service.sent = []; service.projectRetry = null;
            service.user = {id: "me"}; service.preferences = {}; service.tasks = [];
            service.projects = [{id: "inbox", name: "Inbox", inbox_project: true}, {id: "pro", name: "Pro", child_order: 1}, {id: "perso", name: "Perso", child_order: 2}];
            popup().close(); form().reset(); taskList.reset(); wait(50);
        }
        function popup() { return findChild(taskList, "projectPopup"); }
        function form() { return popup().contentItem; }
        function openForm() { mouseClick(findChild(taskList, "newProjectButton")); tryCompare(popup(), "opened", true); }
        function type(text) { for (var i = 0; i < text.length; i++) keyClick(text[i]); wait(20); }
        function nameField() { return findChild(form(), "projectName"); }
        function test_the_header_offers_new_project_once_tasks_load() {
            var button = findChild(taskList, "newProjectButton");
            verify(button !== null); verify(button.visible); verify(button.enabled);
            service.loaded = false; verify(!button.enabled); service.loaded = true;
        }
        function test_typing_a_name_and_pressing_enter_adds_the_project_everywhere() {
            openForm();
            tryVerify(function() { return nameField().activeFocus; });
            type("Groceries");
            compare(nameField().text, "Groceries");
            keyClick(Qt.Key_Return);
            compare(service.sent.length, 1);
            var command = service.sent[0].body.commands[0];
            compare(command.type, "project_add");
            compare(JSON.stringify(command.args), JSON.stringify({name: "Groceries"}));
            verify(form().pending); verify(popup().opened);
            var status = {}, mapping = {};
            status[command.uuid] = "ok"; mapping[command.temp_id] = "groceries";
            service.sent[0].callback({sync_token: "next", sync_status: status, temp_id_mapping: mapping, projects: [{id: "groceries", name: "Groceries", child_order: 3}]}, "", 200);
            tryCompare(popup(), "opened", false);
            verify(Model.folderTree(service.projects).some(function(n) { return n.id === "groceries"; }), "folder list");
            verify(ComposerModel.choices("project", "Groc", service, null).some(function(r) { return r.id === "groceries"; }), "Quick Add # picker");
        }
        function test_color_and_parent_are_sent_when_chosen() {
            openForm();
            nameField().text = "Errands";
            form().chosenColor = "teal"; form().parentId = "perso";
            verify(findChild(form(), "projectColorSwatch").visible);
            compare(JSON.stringify(form().parentOptions.map(function(o) { return o.value; })), JSON.stringify(["", "pro", "perso"]));
            mouseClick(findChild(form(), "addProject"));
            compare(JSON.stringify(service.sent[0].body.commands[0].args), JSON.stringify({name: "Errands", color: "teal", parent_id: "perso"}));
        }
        function test_add_is_disabled_without_a_name() {
            openForm();
            verify(!findChild(form(), "addProject").enabled);
            type("   ");
            verify(!findChild(form(), "addProject").enabled);
            keyClick(Qt.Key_Return);
            compare(service.sent.length, 0);
        }
        function test_a_rejected_project_keeps_the_form_open_with_the_error() {
            openForm();
            type("Sixth");
            keyClick(Qt.Key_Return);
            var command = service.sent[0].body.commands[0], status = {};
            status[command.uuid] = {error: "Maximum number of projects reached"};
            service.sent[0].callback({sync_token: "next", sync_status: status}, "", 200);
            verify(popup().opened);
            verify(!form().pending);
            compare(form().message, "Maximum number of projects reached");
            compare(nameField().text, "Sixth");
        }
        function test_the_header_button_cannot_reset_a_pending_project() {
            openForm();
            type("Pending");
            keyClick(Qt.Key_Return);
            var button = findChild(taskList, "newProjectButton");
            verify(form().pending); verify(!button.enabled); taskList.reset(); verify(popup().opened);
            mouseClick(button); mouseClick(button);
            verify(popup().opened);
            verify(form().pending);
            compare(nameField().text, "Pending");
            var command = service.sent[0].body.commands[0], status = {};
            status[command.uuid] = {error: "Maximum number of projects reached"};
            service.sent[0].callback({sync_token: "next", sync_status: status}, "", 200);
            compare(form().message, "Maximum number of projects reached");
            compare(nameField().text, "Pending");
            verify(button.enabled);
            mouseClick(button);
            tryCompare(popup(), "opened", false);
            openForm();
            compare(nameField().text, "");
        }
        function test_escape_closes_the_form_and_reopening_starts_empty() {
            openForm(); type("Draft");
            keyClick(Qt.Key_Escape);
            tryCompare(popup(), "opened", false);
            openForm();
            compare(nameField().text, "");
            compare(service.sent.length, 0);
        }
    }
}
