// Synthetic tasks and intercepted requests: this test never contacts Todoist.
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
        enableNotifications: false
        stateDir: Quickshell.env("TODOIST_TEST_DIR") + "/state"
        property var captured: []
        property var completions: []
        property bool failNext: false
        function applyToken(value) {}
        property bool manualRefresh: false
        function refresh(manual) { manualRefresh = manual === true; }
        function completeTask(task) { completions = completions.concat([String(task.id)]); }
        function request(method, path, body, credential, callback, requestId) {
            if (path === "/tasks/quick") {
                captured = captured.concat([{type: "quick_add", text: body.text}]);
                callback({id: "quick-" + captured.length, content: body.text, project_id: "inbox", priority: 1, due: {date: "2026-09-15"}}, "");
                return;
            }
            if (path !== "/sync" || !body.commands) throw new Error("Unexpected request");
            captured = captured.concat(body.commands);
            if (failNext) { failNext = false; callback(null, "Connection lost"); return; }
            var statuses = {};
            body.commands.forEach(function(c) { statuses[c.uuid] = "ok"; });
            callback({sync_token: "fixture", sync_status: statuses}, "");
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
        name: "TodoistDrag"
        when: window.visible
        function cleanupTestCase() { console.log("DRAG UI RESULTS", qtest_results.passCount, "passed", qtest_results.failCount, "failed"); Qt.callLater(Qt.quit); }
        function cleanup() { console.log("TEST", qtest_results.functionName, qtest_results.failed ? "FAILED" : "PASSED"); }
        function init() {
            service.token = "fixture"; service.loaded = true; service.error = ""; service.bulkRetry = null;
            service.now = new Date(2026, 8, 15, 12);
            service.user = {id: "me"}; service.preferences = {};
            service.projects = [{id: "inbox", name: "Inbox", inbox_project: true}];
            service.tasks = Array.from({length: 24}, function(_, i) { return {id: String(i), content: "Task " + (i + 1) + " with a useful description", description: "Description of the task to check dragging and layout.", priority: 1, project_id: "inbox", day_order: i, due: {date: "2026-09-15"}}; });
            service.captured = []; service.completions = []; service.failNext = false; taskList.reset(); taskList.anchors.bottomMargin = 18;
            var list = findChild(taskList, "taskListView"); list.positionViewAtBeginning();
            wait(150);
        }
        function test_sync_retry_button() {
            service.error = "Could not reach Todoist. Retrying automatically.";
            service.manualRefresh = false;
            var button = findChild(taskList, "retrySync");
            tryCompare(button, "visible", true);
            wait(100);
            mouseClick(button);
            compare(service.manualRefresh, true, "Retry button requests an immediate sync");
            service.loading = true;
            compare(button.enabled, false); compare(button.text, "Retrying…");
            service.loading = false; service.error = "";
            tryCompare(button, "visible", false);
        }
        function test_drag_saves_order() {
            var source = findChild(taskList, "taskPointer_2"), target = findChild(taskList, "taskPointer_0");
            verify(source !== null); verify(target !== null);
            mousePress(source, 65, 12); mouseMove(source, 65, 35, 50);
            console.log("STARTED", taskList.dragging); verify(taskList.dragging);
            var point = source.mapFromItem(target, 65, 6);
            mouseMove(source, point.x, point.y, 50); wait(80);
            console.log("DROP", taskList.dropIndex, taskList.dropAfter); compare(taskList.dropIndex, 0); compare(taskList.dropAfter, false);

            mouseRelease(source, point.x, point.y); wait(100);
            compare(taskList.dragging, false); compare(service.captured.length, 1);
            compare(service.captured[0].type, "item_update_day_orders");
            compare(service.preferences.today.sorting, "manual");
            compare(taskList.rows[0].task.id, "2");
            verify(!findChild(taskList, "taskDetailsPopup").opened);
        }
        function test_escape_cancels() {
            var source = findChild(taskList, "taskPointer_1");
            mousePress(source, 65, 12); mouseMove(source, 65, 40, 50);
            verify(taskList.dragging); keyClick(Qt.Key_Escape); verify(!taskList.dragging);
            mouseRelease(source, 65, 40); wait(80);
            compare(service.captured.length, 0);
            verify(!findChild(taskList, "taskDetailsPopup").opened);
        }
        function test_edge_scroll_and_outside_cancel() {
            var source = findChild(taskList, "taskPointer_1"), list = findChild(taskList, "taskListView");
            mousePress(source, 65, 12); mouseMove(source, 65, 40, 50);
            var point = source.mapFromItem(list, 65, list.height - 5);
            mouseMove(source, point.x, point.y, 50); tryVerify(function() { return list.contentY > 1100; }, 4000); verify(taskList.dragging);
            point = source.mapFromItem(list, -30, list.height / 2);
            mouseMove(source, point.x, point.y, 50); compare(taskList.dropIndex, -1);
            mouseRelease(source, point.x, point.y); wait(80);
            compare(service.captured.length, 0); verify(!taskList.dragging);
        }
        function test_long_drag_keeps_scroll_position() {
            var source = findChild(taskList, "taskPointer_1"), list = findChild(taskList, "taskListView");
            mousePress(source, 65, 12); mouseMove(source, 65, 40, 50);
            var point = source.mapFromItem(list, 65, list.height - 5);
            mouseMove(source, point.x, point.y, 50); tryVerify(function() { return list.contentY > 1100; }, 4000); verify(taskList.dragging);
            point = source.mapFromItem(list, 65, list.height / 2);
            mouseMove(source, point.x, point.y, 50);
            verify(taskList.dropIndex > 10);
            var offset = list.contentY;
            mouseRelease(source, point.x, point.y); wait(150);
            console.log("SCROLL AFTER DROP", offset, list.contentY);
            verify(Math.abs(list.contentY - offset) < 50);
            compare(service.captured.length, 1);
        }
        function test_click_on_the_id_copies_it_without_opening_details() {
            service.tasks = [Object.assign({}, service.tasks[0], {id: "9demoTaskId7K2QX", labels: ["design", "next"]})]; wait(100);
            var tag = findChild(taskList, "taskId_9demoTaskId7K2QX"), pointer = findChild(taskList, "taskPointer_9demoTaskId7K2QX");
            compare(tag.text, "⧉ …7K2QX");
            var point = pointer.mapFromItem(tag, tag.width / 2, tag.height / 2);
            Quickshell.clipboardText = "";
            mouseClick(pointer, point.x, point.y, Qt.LeftButton, Qt.ControlModifier);
            compare(Quickshell.clipboardText, "", "Ctrl-click still selects"); compare(taskList.selectedIds.length, 1);
            keyClick(Qt.Key_Escape);
            mouseClick(pointer, point.x, point.y);
            compare(Quickshell.clipboardText, "9demoTaskId7K2QX");
            compare(tag.text, "✓ Copied");
            verify(!findChild(taskList, "taskDetailsPopup").opened);
            tryCompare(tag, "copied", false, 3000);
        }
        function test_drag_can_start_on_the_id() {
            var source = findChild(taskList, "taskPointer_1"), tag = findChild(taskList, "taskId_1");
            var point = source.mapFromItem(tag, tag.width / 2, tag.height / 2);
            Quickshell.clipboardText = "";
            mousePress(source, point.x, point.y); mouseMove(source, point.x, point.y + 30, 50);
            verify(taskList.dragging);
            keyClick(Qt.Key_Escape); mouseRelease(source, point.x, point.y + 30); wait(80);
            compare(Quickshell.clipboardText, "");
        }
        function test_details_copy_the_id_from_the_row_and_the_fixed_button() {
            mouseClick(findChild(taskList, "taskPointer_3"), 65, 12); wait(150);
            var popup = findChild(taskList, "taskDetailsPopup");
            var button = findChild(popup.contentItem, "copyTaskIdButton"), tag = findChild(popup.contentItem, "detailTaskId");
            compare(tag.text, "⧉ 3");
            // Just under the inner width of a 440px panel, the minimum.
            taskList.anchors.rightMargin = 18 + taskList.width - 404; wait(100);
            compare(taskList.width, 404);
            var footer = button.parent;
            verify(footer.implicitWidth <= footer.width, "The buttons fit the minimum panel width: " + footer.implicitWidth + " <= " + footer.width);
            taskList.anchors.rightMargin = 18; wait(50);
            Quickshell.clipboardText = "";
            mouseClick(button); compare(Quickshell.clipboardText, "3"); compare(button.text, "✓ Copied");
            Quickshell.clipboardText = "";
            mouseClick(tag); compare(Quickshell.clipboardText, "3");
            verify(popup.opened);
        }
        function test_click_opens_details() {
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12); wait(80);
            verify(findChild(taskList, "taskDetailsPopup").opened);
            compare(service.captured.length, 0);
        }
        // j/k and the arrow keys move a cursor through the tasks, as in
        // Omarchy's panels; Enter or Space opens the task under it.
        function test_keyboard_cursor_moves_through_tasks_and_opens_one() {
            taskList.forceActiveFocus();
            compare(taskList.cursorIndex, -1);
            keyClick(Qt.Key_J); compare(taskList.rows[taskList.cursorIndex].task.id, "0");
            keyClick(Qt.Key_J); keyClick(Qt.Key_Down); compare(taskList.rows[taskList.cursorIndex].task.id, "2");
            keyClick(Qt.Key_K); compare(taskList.rows[taskList.cursorIndex].task.id, "1");
            keyClick(Qt.Key_Up); keyClick(Qt.Key_K); compare(taskList.rows[taskList.cursorIndex].task.id, "0");
            var row = findChild(taskList, "taskPointer_0").parent;
            verify(row.current);
            verify(findChild(row, "taskCursor").visible, "The cursor row has the hover-cursor border");
            verify(!findChild(taskList, "taskPointer_1").parent.current);
            keyClick(Qt.Key_Return); wait(80);
            var details = findChild(taskList, "taskDetailsPopup");
            verify(details.opened);
            compare(taskList.selectedTask.id, "0");
            keyClick(Qt.Key_J);
            compare(taskList.rows[taskList.cursorIndex].task.id, "0", "Keys go to the open details, not the list");
            keyClick(Qt.Key_Escape); tryCompare(details, "opened", false);
            taskList.forceActiveFocus();
            keyClick(Qt.Key_Space); wait(80);
            verify(details.opened);
            keyClick(Qt.Key_Escape); tryCompare(details, "opened", false);
            compare(service.captured.length, 0); compare(service.completions.length, 0);
        }
        function test_keyboard_cursor_scrolls_into_view_and_clears_on_tab_change() {
            taskList.forceActiveFocus();
            var list = findChild(taskList, "taskListView");
            for (var i = 0; i < 23; i++) keyClick(Qt.Key_J);
            compare(taskList.rows[taskList.cursorIndex].task.id, "22");
            verify(list.contentY > 0, "The list scrolls to keep the cursor in view");
            var row = findChild(taskList, "taskPointer_22").parent;
            var top = row.mapToItem(list, 0, 0).y;
            verify(top >= 0 && top + row.height <= list.height + 1, "Row 22 is visible: " + top);
            keyClick(Qt.Key_Tab, Qt.ControlModifier);
            compare(taskList.cursorIndex, -1);
        }
        function test_typing_j_in_the_composer_does_not_move_the_cursor() {
            taskList.forceActiveFocus();
            keyClick(Qt.Key_J);
            var addRow = taskList.rows.findIndex(function(r) { return r.kind === "add"; });
            taskList.addAt(taskList.rows[addRow].key, "");
            wait(150);
            keyClick(Qt.Key_J); keyClick(Qt.Key_K); keyClick(Qt.Key_Down);
            compare(taskList.rows[taskList.cursorIndex].task.id, "0");
            keyClick(Qt.Key_Escape); tryCompare(taskList, "composerKey", "");
        }
        function test_ctrl_click_selects_and_toggles() {
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.LeftButton, Qt.ControlModifier);
            mouseClick(findChild(taskList, "taskPointer_1"), 65, 12, Qt.LeftButton, Qt.ControlModifier);
            compare(taskList.selectedIds.join(","), "0,1");
            verify(!findChild(taskList, "taskDetailsPopup").opened);
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.LeftButton, Qt.ControlModifier);
            compare(taskList.selectedIds.join(","), "1");
            compare(service.captured.length, 0);
            keyClick(Qt.Key_Escape); compare(taskList.selectedIds.length, 0);
        }
        function test_ctrl_click_circle_selects_without_completing() {
            mouseClick(findChild(taskList, "taskPointer_0"), 13, 18, Qt.LeftButton, Qt.ControlModifier);
            compare(taskList.selectedIds.join(","), "0");
            compare(service.completions.length, 0);
            verify(!findChild(taskList, "taskDetailsPopup").opened);
        }
        function test_plain_click_circle_still_completes() {
            mouseClick(findChild(taskList, "taskPointer_0"), 13, 18);
            compare(service.completions.join(","), "0");
            verify(!findChild(taskList, "taskDetailsPopup").opened);
        }
        function test_context_priority_applies_to_entire_selection() {
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.LeftButton, Qt.ControlModifier);
            mouseClick(findChild(taskList, "taskPointer_1"), 65, 12, Qt.LeftButton, Qt.ControlModifier);
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.RightButton);
            var menu = findChild(taskList, "taskContextMenu");
            tryCompare(menu, "opened", true); wait(50);
            compare(menu.taskIds.join(","), "0,1");
            verify(menu.x >= 0 && menu.y >= 0 && menu.x + menu.width <= taskList.width && menu.y + menu.height <= taskList.height);
            var priority = findChild(menu.contentItem, "bulkPriority_4");
            if (Quickshell.env("TODOIST_SELECTION_SCREENSHOT")) grabImage(window.contentItem).save(Quickshell.env("TODOIST_SELECTION_SCREENSHOT"));
            mouseClick(priority, priority.width / 2, priority.height / 2); wait(50);
            compare(service.captured.length, 2);
            compare(service.captured[0].args.priority, 4); compare(service.captured[1].args.priority, 4);
            compare(taskList.selectedIds.length, 0); verify(!menu.opened);
        }
        function test_right_click_unselected_task_replaces_selection() {
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.LeftButton, Qt.ControlModifier);
            mouseClick(findChild(taskList, "taskPointer_1"), 65, 12, Qt.RightButton);
            var menu = findChild(taskList, "taskContextMenu"); tryCompare(menu, "opened", true);
            compare(taskList.selectedIds.join(","), "1"); compare(menu.taskIds.join(","), "1");
            keyClick(Qt.Key_Escape); tryCompare(menu, "opened", false);
            compare(service.captured.length, 0);
        }
        function test_selection_prevents_accidental_drag_and_clears_on_tab_change() {
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.LeftButton, Qt.ControlModifier);
            var source = findChild(taskList, "taskPointer_0");
            mousePress(source, 65, 12, Qt.LeftButton, Qt.ControlModifier); mouseMove(source, 65, 40, 50);
            verify(!taskList.dragging);
            mouseRelease(source, 65, 40, Qt.LeftButton, Qt.ControlModifier);
            taskList.view = "inbox"; compare(taskList.selectedIds.length, 0);
        }
        function test_select_all_deduplicates_label_groups_and_prunes_hidden_tasks() {
            service.tasks = service.tasks.slice(0, 2).map(function(t) { return Object.assign({}, t, {labels: ["work", "next"]}); });
            service.setOption("today", "grouping", "label");
            taskList.forceActiveFocus(); keyClick(Qt.Key_A, Qt.ControlModifier);
            compare(taskList.selectedIds.length, 2);
            service.tasks = service.tasks.slice(1); wait(30);
            compare(taskList.selectedIds.join(","), "1");
        }
        function test_bulk_delete_requires_confirmation() {
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.RightButton);
            var menu = findChild(taskList, "taskContextMenu"); tryCompare(menu, "opened", true);
            // The final action can be below the fold on a short panel.
            menu.showPage("delete"); wait(30);
            compare(service.captured.length, 0);
            var confirm = findChild(menu, "bulkConfirmDelete"); mouseClick(confirm, confirm.width / 2, confirm.height / 2);
            compare(service.captured.length, 1); compare(service.captured[0].type, "item_delete");
        }
        function test_bulk_custom_date_and_deadline_validation() {
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.RightButton);
            var menu = findChild(taskList, "taskContextMenu"); tryCompare(menu, "opened", true);
            menu.showPage("deadline"); wait(30);
            var input = findChild(menu, "bulkDateInput"); input.text = "2026-02-30";
            var apply = findChild(menu, "bulkApplyInput"); mouseClick(apply, apply.width / 2, apply.height / 2);
            verify(menu.message.indexOf("YYYY-MM-DD") >= 0); compare(service.captured.length, 0);
            menu.showPage("customDate"); input.text = "every Monday at 10am"; wait(30);
            mouseClick(apply, apply.width / 2, apply.height / 2);
            compare(service.captured.length, 1); compare(service.captured[0].args.due.string, "every Monday at 10am");
        }
        function test_menu_fits_short_panel_and_resets_after_subpage() {
            taskList.anchors.bottomMargin = window.height - 262; wait(30);
            compare(taskList.height, 244);
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.RightButton);
            var menu = findChild(taskList, "taskContextMenu"); tryCompare(menu, "opened", true); wait(30);
            verify(menu.height <= taskList.height); verify(menu.y >= 0);
            menu.showPage("move"); wait(30); menu.close();
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.RightButton);
            tryCompare(menu, "opened", true); compare(menu.page, "main");
            menu.close(); taskList.anchors.bottomMargin = 18;
        }
        function test_quick_entry_bar_adds_tasks_from_keyboard() {
            taskList.forceActiveFocus();
            keyClick(Qt.Key_A);
            var input = findChild(taskList, "quickEntryInput");
            verify(input && input.activeFocus);
            input.text = "Buy coffee p1";
            keyClick(Qt.Key_Return); wait(80);
            compare(service.captured.length, 1);
            compare(service.captured[0].type, "quick_add");
            compare(input.text, "");
            verify(input.activeFocus, "Quick entry stays focused for rapid entry");
            keyClick(Qt.Key_Escape);
            verify(!input.activeFocus);
        }
        function test_keyboard_shortcuts_edit_complete_and_prioritize() {
            taskList.forceActiveFocus();
            keyClick(Qt.Key_J);
            compare(taskList.rows[taskList.cursorIndex].task.id, "0");
            keyClick(Qt.Key_1); wait(50);
            compare(service.captured.length, 1);
            compare(service.captured[0].args.priority, 4);
            keyClick(Qt.Key_X); wait(50);
            compare(service.completions.join(","), "0");
            keyClick(Qt.Key_E); wait(150);
            var popup = findChild(taskList, "taskDetailsPopup");
            verify(popup.opened);
            verify(popup.contentItem.item.editing);
            keyClick(Qt.Key_Escape); wait(50);
            keyClick(Qt.Key_Escape); tryCompare(popup, "opened", false);
        }
        function test_details_quick_priority_and_clickable_property_rows() {
            mouseClick(findChild(taskList, "taskPointer_2"), 65, 12); wait(150);
            var popup = findChild(taskList, "taskDetailsPopup");
            var p1 = findChild(popup.contentItem, "detailPriority_4");
            verify(p1 !== null);
            mouseClick(p1, p1.width / 2, p1.height / 2); wait(80);
            compare(service.captured.length, 1);
            compare(service.captured[0].args.priority, 4);
            var projectRow = findChild(popup.contentItem, "detailRow_project");
            verify(projectRow !== null);
            mouseClick(projectRow, projectRow.width / 2, projectRow.height / 2); wait(150);
            verify(popup.contentItem.item.editing);
            keyClick(Qt.Key_Escape); wait(50);
            keyClick(Qt.Key_Escape); wait(50);
            keyClick(Qt.Key_Escape); tryCompare(popup, "opened", false);
        }
        function test_bulk_failure_preserves_menu_and_retry() {
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.LeftButton, Qt.ControlModifier);
            mouseClick(findChild(taskList, "taskPointer_1"), 65, 12, Qt.LeftButton, Qt.ControlModifier);
            mouseClick(findChild(taskList, "taskPointer_0"), 65, 12, Qt.RightButton);
            var menu = findChild(taskList, "taskContextMenu"); tryCompare(menu, "opened", true); wait(30);
            service.failNext = true;
            var priority = findChild(menu.contentItem, "bulkPriority_4"); mouseClick(priority, priority.width / 2, priority.height / 2);
            verify(menu.opened); verify(menu.canRetry); verify(!menu.pending); compare(taskList.selectedIds.length, 2);
            verify(menu.message.indexOf("Connection lost") >= 0);
            var firstId = service.captured[0].uuid;
            menu.pending = true; verify(service.retryTaskAction());
            compare(service.captured[2].uuid, firstId); verify(!menu.opened); compare(taskList.selectedIds.length, 0);
        }
    }
}
