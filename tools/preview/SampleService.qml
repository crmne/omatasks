// The real service with a fictional account. Every network entry point is
// replaced, so a preview cannot reach Todoist, and the token is fixed text.
import QtQuick
import Quickshell
import "plugin" as Plugin

Plugin.Service {
    id: service
    enableShortcuts: false
    enableNotifications: false
    stateDir: Quickshell.env("TODOIST_PREVIEW_DIR") + "/state"
    function applyToken(value) {}
    function refresh() {}
    function request(method, path, body, credential, callback, requestId) { throw new Error("Preview must not access the network"); }
    Component.onCompleted: {
        token = "sample-data"; loaded = true; now = new Date(2026, 8, 15, 9);
        user = {id: "me"};
        projects = [{id: "inbox", name: "Inbox", inbox_project: true}, {id: "studio", name: "Studio"}, {id: "personal", name: "Personal"}];
        sections = [{id: "website", project_id: "studio", name: "Website"}];
        labels = [{id: "next", name: "next"}, {id: "design", name: "design"}, {id: "email", name: "email"}];
        tasks = [
            {id: "1", content: "Review the mockups", description: "Leave feedback on typography and the mobile layout.", project_id: "studio", section_id: "website", priority: 4, due: {date: "2026-09-15T10:00:00"}, duration: {amount: 30, unit: "minute"}, labels: ["design", "next"]},
            {id: "2", content: "Send the first beta invites", description: "Start with the early testers and include the setup guide.", project_id: "studio", priority: 3, due: {date: "2026-09-15T14:00:00"}, labels: ["email"]},
            {id: "3", content: "Polish the launch demo", description: "Keep it short: capture a task, plan the day, then get back to work.", project_id: "studio", priority: 4, due: {date: "2026-09-15"}, labels: ["next"]},
            {id: "4", content: "Write the release notes", description: "A clear introduction, a few examples, and a good screenshot.", project_id: "studio", priority: 3, due: {date: "2026-09-15"}, labels: ["next"]},
            {id: "5", content: "Book a table for Friday", project_id: "personal", priority: 2, due: {date: "2026-09-15"}, labels: []},
            {id: "6", content: "Pick up coffee beans", description: "Try the new roaster around the corner.", project_id: "personal", priority: 1, due: {date: "2026-09-15"}, labels: []},
            {id: "7", content: "Read a chapter", project_id: "personal", priority: 1, due: {date: "2026-09-15", is_recurring: true}, labels: []}
        ];
    }
}
