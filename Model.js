// Pure data transformations; also exercised by node --test.
var DEFAULT_VIEW = { grouping: "none", sorting: "smart", assignee: "mine", priority: "all", label: "all", deadline: "all", folder: null };
var VIEW_DEFAULTS = { all: { grouping: "project" } };
var VIEWS = ["today", "inbox", "upcoming", "all"];
var API_BASE = "https://api.todoist.com/api/v1";
var TOKEN_URL = "https://app.todoist.com/app/settings/integrations/developer";
// A pinned project's tab is "project:<id>", after the fixed tabs.
var PROJECT_TAB = "project:";

function dateKey(date) {
    return date.getFullYear() + "-" + String(date.getMonth() + 1).padStart(2, "0") + "-" + String(date.getDate()).padStart(2, "0");
}
function dateFromKey(key) {
    var p = key.split("-").map(Number);
    return new Date(p[0], p[1] - 1, p[2]);
}
function addDays(key, count) { var d = dateFromKey(key); d.setDate(d.getDate() + count); return dateKey(d); }
function dueTime(task) {
    var due = task.due || {};
    var value = due.datetime || due.date || "";
    return value.indexOf("T") >= 0 ? new Date(value) : null;
}
function dueDay(task) {
    var timed = dueTime(task);
    return timed && isFinite(timed.getTime()) ? dateKey(timed) : String((task.due || {}).date || "").slice(0, 10);
}
function scheduledDay(task) { return dueDay(task) || String((task.deadline || {}).date || ""); }
function overdue(task, now) {
    var time = dueTime(task);
    return time ? time.getTime() < now.getTime() : !!scheduledDay(task) && scheduledDay(task) < dateKey(now);
}
var timeFormat = "24h";
function setTimeFormat(value) { timeFormat = value === "12h" ? "12h" : "24h"; }
function clockText(date, format) {
    var fmt = format || timeFormat;
    var hours = date.getHours(), minutes = String(date.getMinutes()).padStart(2, "0");
    if (fmt === "12h") {
        var suffix = hours >= 12 ? "PM" : "AM";
        var h = hours % 12; if (h === 0) h = 12;
        return h + ":" + minutes + " " + suffix;
    }
    return String(hours).padStart(2, "0") + ":" + minutes;
}
function dayLabel(key, today) {
    if (!key) return "No date";
    if (key === today) return "Today";
    if (key === addDays(today, 1)) return "Tomorrow";
    return typeof Qt !== "undefined" ? Qt.formatDate(dateFromKey(key), "d MMM") : dateFromKey(key).toLocaleDateString(undefined, { month: "short", day: "numeric" });
}
function dueLabel(task, now, view, grouping, format) {
    var day = dueDay(task), time = dueTime(task), text = "";
    if (day && (day !== dateKey(now) || view !== "today" || grouping !== "none")) text = dayLabel(day, dateKey(now));
    if (time) {
        text += (text ? " " : "") + clockText(time, format);
        if (task.duration && task.duration.unit === "minute") text += "–" + clockText(new Date(time.getTime() + task.duration.amount * 60000), format);
    }
    return text;
}
function shortId(id) {
    var value = String(id);
    return value.length > 8 ? "…" + value.slice(-5) : value;
}

function plain(text) {
    return String(text || "").replace(/\[([^\]]+)\]\([^)]+\)/g, "$1").replace(/\*\*([^*]+)\*\*/g, "$1").replace(/`([^`]+)`/g, "$1").replace(/\s+/g, " ").trim();
}
function asArray(items) { return Array.isArray(items) ? items : items && typeof items === "object" ? Object.keys(items).map(function(k) { return items[k]; }).filter(function(x) { return x && typeof x === "object"; }) : []; }
function byId(items) { var out = {}; asArray(items).forEach(function(x) { out[String(x.id)] = x; }); return out; }
function merge(previous, updates, full) {
    var map = full ? {} : byId(previous);
    asArray(updates).forEach(function(x) { if (x.is_deleted) delete map[String(x.id)]; else map[String(x.id)] = x; });
    return Object.keys(map).map(function(k) { return map[k]; });
}
function projectPath(id, projects, sectionId, sections) {
    var project = projects[String(id)], section = sections ? sections[String(sectionId)] : null;
    return (project ? project.name : "Inbox") + (section ? " / " + section.name : "");
}
function folderRank(project) { return project.order_key || String(project.child_order || 0).padStart(8, "0"); }
// Projects in Todoist order, each directly after its parent, so a parent always precedes its descendants.
function folderTree(projectList) {
    var list = asArray(projectList), known = byId(list), children = {}, nodes = [];
    list.forEach(function(p) {
        var parent = p.parent_id && known[String(p.parent_id)] ? String(p.parent_id) : "";
        (children[parent] = children[parent] || []).push(p);
    });
    (function walk(parent, depth, path) {
        (children[parent] || []).sort(function(a, b) { return compareText(folderRank(a), folderRank(b)); }).forEach(function(p) {
            nodes.push({id: String(p.id), name: p.name, depth: depth, parentId: parent, path: path});
            walk(String(p.id), depth + 1, path ? path + " / " + p.name : p.name);
        });
    })("", 0, "");
    return nodes;
}
// A folder selection is {include, exclude}: each project inherits the mark of its nearest marked ancestor.
function folderSelected(nodes, folder) {
    var include = (folder && folder.include) || [], exclude = (folder && folder.exclude) || [], selected = {};
    nodes.forEach(function(n) {
        selected[n.id] = include.indexOf(n.id) >= 0 ? true : exclude.indexOf(n.id) >= 0 ? false : !!selected[n.parentId];
    });
    return selected;
}
function folderIds(projectList, folder) {
    var selected = folderSelected(folderTree(projectList), folder), ids = {}, any = false;
    Object.keys(selected).forEach(function(id) { if (selected[id]) { ids[id] = true; any = true; } });
    return any ? ids : null;
}
function folderSubtree(nodes, id) {
    var start = nodes.findIndex(function(n) { return n.id === id; }), ids = [];
    for (var i = start; start >= 0 && i < nodes.length && (i === start || nodes[i].depth > nodes[start].depth); i++) ids.push(nodes[i].id);
    return ids;
}
function folderState(projectList, folder, id) {
    var nodes = folderTree(projectList), selected = folderSelected(nodes, folder), subtree = folderSubtree(nodes, id);
    var chosen = subtree.filter(function(x) { return selected[x]; }).length;
    return chosen === 0 ? "unchecked" : chosen === subtree.length ? "checked" : "partial";
}
function toggleFolder(projectList, folder, id) {
    var nodes = folderTree(projectList), subtree = folderSubtree(nodes, id), outside = function(x) { return subtree.indexOf(x) < 0; };
    var next = {include: ((folder && folder.include) || []).filter(outside), exclude: ((folder && folder.exclude) || []).filter(outside)};
    if (!subtree.length) return next;
    var parentId = nodes.find(function(n) { return n.id === id; }).parentId, check = folderState(projectList, folder, id) !== "checked";
    if (check !== !!folderSelected(nodes, next)[parentId]) (check ? next.include : next.exclude).push(id);
    return next;
}
function folderValues(projectList, folder) {
    var selected = folderSelected(folderTree(projectList), folder);
    return Object.keys(selected).filter(function(id) { return selected[id]; });
}
function folderSummary(projectList, folder) {
    var nodes = folderTree(projectList), selected = folderSelected(nodes, folder);
    var names = nodes.filter(function(n) { return selected[n.id] && !selected[n.parentId]; }).map(function(n) {
        var subtree = folderSubtree(nodes, n.id), chosen = subtree.filter(function(id) { return selected[id]; }).length;
        return n.name + (chosen < subtree.length ? " (" + chosen + "/" + subtree.length + ")" : "");
    });
    return names.length ? names.join(", ") : "All";
}
function mergeCompleted(previous, updates, full) {
    var map = {};
    (full ? [] : asArray(previous)).concat(asArray(updates)).forEach(function(x) {
        var key = x.item_id ? "task:" + x.item_id : x.section_id ? "section:" + x.section_id : "project:" + x.project_id;
        map[key] = x;
    });
    return Object.keys(map).map(function(key) { return map[key]; });
}
function assigned(task) { return String(task.responsible_uid || task.assignee_id || ""); }
function active(task) { return !task.checked && !task.is_completed && !task.is_deleted; }
function inView(task, view, today, projects) {
    if (!active(task)) return false;
    if (view === "all") return true;
    var pinned = tabProject(view);
    if (pinned) return String(task.project_id) === pinned;
    var day = scheduledDay(task), project = projects[String(task.project_id)] || {};
    if (view === "inbox") return !!(project.inbox_project || project.is_inbox_project);
    if (view === "today") return !!day && day <= today;
    return !!day; // Upcoming includes every scheduled task, with overdue first.
}
function matches(task, options, userId, today, folders) {
    var who = assigned(task);
    if (folders && !folders[String(task.project_id)]) return false;
    if (options.assignee === "mine" && who && who !== String(userId)) return false;
    if (options.assignee === "me" && who !== String(userId)) return false;
    if (options.assignee === "unassigned" && who) return false;
    if (options.priority !== "all" && Number(task.priority) !== Number(options.priority)) return false;
    if (options.label !== "all" && (task.labels || []).indexOf(options.label) < 0) return false;
    var deadline = (task.deadline || {}).date;
    if (options.deadline === "has" && !deadline) return false;
    if (options.deadline === "none" && deadline) return false;
    if (options.deadline === "overdue" && (!deadline || deadline >= today)) return false;
    return true;
}
function compareText(a, b) { return String(a || "").localeCompare(String(b || "")); }
// Inbox, All and project tabs order tasks as siblings of their project; Today and Upcoming use Todoist's day order.
function usesSiblingOrder(view) { return view === "inbox" || view === "all" || !!tabProject(view); }
function manualCompare(a, b, view) {
    if (!usesSiblingOrder(view)) {
        var ao = a.day_order >= 0 ? a.day_order : 1e12, bo = b.day_order >= 0 ? b.day_order : 1e12;
        if (ao !== bo) return ao - bo;
    }
    if (a.order_key && b.order_key) return a.order_key < b.order_key ? -1 : a.order_key > b.order_key ? 1 : 0;
    return Number(a.child_order || a.order || 0) - Number(b.child_order || b.order || 0);
}
function sortTasks(tasks, mode, view, projects, people) {
    function dateSort(t) { var time = dueTime(t); return time ? time.getTime() : scheduledDay(t) ? dateFromKey(scheduledDay(t)).getTime() + 86399999 : Infinity; }
    return tasks.slice().sort(function(a, b) {
        var result = 0;
        if (mode === "name") result = compareText(plain(a.content), plain(b.content));
        else if (mode === "priority") result = b.priority - a.priority;
        else if (mode === "date") result = dateSort(a) - dateSort(b);
        else if (mode === "added") result = compareText(a.added_at || a.created_at, b.added_at || b.created_at);
        else if (mode === "deadline") result = compareText((a.deadline || {}).date || "9999", (b.deadline || {}).date || "9999");
        else if (mode === "project") result = compareText(projectPath(a.project_id, projects), projectPath(b.project_id, projects));
        else if (mode === "assignee") result = compareText((people[assigned(a)] || {}).full_name, (people[assigned(b)] || {}).full_name);
        else if (mode === "smart") result = dateSort(a) - dateSort(b) || b.priority - a.priority || compareText((a.deadline || {}).date || "9999", (b.deadline || {}).date || "9999");
        return result || manualCompare(a, b, view) || compareText(a.added_at, b.added_at) || compareText(a.id, b.id);
    });
}
function viewRows(tasks, projectList, collaborators, options, view, userId, now) {
    var projects = byId(projectList), people = byId(collaborators), today = dateKey(now);
    var folders = folderIds(projectList, options.folder);
    var selected = tasks.filter(function(t) { return inView(t, view, today, projects) && matches(t, options, userId, today, folders); });
    selected = sortTasks(selected, options.sorting, view, projects, people);
    var groups = {}, keys = [];
    var hasOverdue = view === "today" && selected.some(function(t) { return scheduledDay(t) < today; });
    selected.forEach(function(t) {
        if (options.grouping === "label") {
            ((t.labels || []).length ? t.labels : ["No label"]).forEach(function(label) {
                if (!groups[label]) { groups[label] = {label: label, rank: label, tasks: [], projectId: ""}; keys.push(label); }
                groups[label].tasks.push(t);
            });
            return;
        }
        var key = "", label = "", rank = "", projectId = "";
        if (options.grouping === "project") { var p = projects[String(t.project_id)] || {id: t.project_id, name: "Inbox"}; key = String(p.id); label = p.name; rank = p.order_key || String(p.child_order || 0).padStart(8, "0"); projectId = String(p.id); }
        else if (options.grouping === "priority") { key = String(5 - t.priority); label = t.priority > 1 ? "Priority " + key : "No priority"; rank = key; }
        else if (options.grouping === "date" || view === "upcoming") { key = scheduledDay(t) || "9999"; if (key < today) key = "0000"; label = key === "0000" ? "Overdue" : key === "9999" ? "No date" : dayLabel(key, today); rank = key; }
        else if (view === "today" && scheduledDay(t) < today) { key = "overdue"; label = "Overdue"; rank = "0"; }
        else if (hasOverdue) { key = "today"; label = "Today"; rank = "1"; }
        if (!groups[key]) { groups[key] = {label: label, rank: rank, tasks: [], projectId: projectId}; keys.push(key); }
        groups[key].tasks.push(t);
    });
    keys.sort(function(a, b) { return compareText(groups[a].rank, groups[b].rank); });
    var rows = [];
    keys.forEach(function(k) {
        var g = groups[k];
        if (g.label) rows.push({kind: "group", key: k, title: g.label});
        g.tasks.forEach(function(t) { rows.push({kind: "task", key: String(t.id), groupKey: k, task: t}); });
        if (options.grouping === "project") rows.push({kind: "add", key: "add:" + k, projectId: g.projectId});
    });
    // A project tab adds to its project, as a project group does.
    if (options.grouping !== "project" || !keys.length) rows.push({kind: "add", key: "add", projectId: tabProject(view)});
    return rows;
}
// The keyboard cursor names a task row by its group as well, since label
// grouping lists a task under each of its labels. A step stops at either end;
// with no cursor, down starts at the first task and up at the last.
function rowCursor(row) { return row && row.kind === "task" ? String(row.groupKey) + "\n" + String(row.key) : ""; }
function moveCursor(rows, cursor, step) {
    var keys = rows.map(rowCursor).filter(function(key) { return key !== ""; });
    if (!keys.length) return "";
    var at = keys.indexOf(cursor);
    return keys[at < 0 ? (step > 0 ? 0 : keys.length - 1) : Math.max(0, Math.min(keys.length - 1, at + step))];
}
function tabProject(view) { return String(view || "").indexOf(PROJECT_TAB) === 0 ? String(view).slice(PROJECT_TAB.length) : ""; }
// Pinned project IDs in tab order, from views.json.
function pinnedIds(preferences) {
    var list = (preferences || {}).pinnedProjects, seen = {};
    return (Array.isArray(list) ? list : []).filter(function(id) { return typeof id === "string" || typeof id === "number"; }).map(String).filter(function(id) { if (!id || seen[id]) return false; seen[id] = true; return true; });
}
// Tabs for pinned projects that still exist. A pin whose project is gone,
// archived or not yet synced keeps its place and shows no tab.
function pinnedTabs(preferences, projectList) {
    var projects = byId(projectList);
    return pinnedIds(preferences).filter(function(id) { return projects[id]; }).map(function(id) {
        return {id: PROJECT_TAB + id, title: projects[id].name, projectId: id};
    });
}
function tabIds(preferences, projectList) { return VIEWS.concat(pinnedTabs(preferences, projectList).map(function(t) { return t.id; })); }
// Pinning adds a project as the last tab; pinning it again removes it.
function togglePin(preferences, projectId) {
    var ids = pinnedIds(preferences), id = String(projectId);
    return ids.indexOf(id) >= 0 ? ids.filter(function(x) { return x !== id; }) : ids.concat([id]);
}
// The projects that can be pinned: all but the Inbox, which has its own tab.
function pinOptions(projectList) {
    var projects = byId(projectList);
    return folderTree(projectList).filter(function(n) { var p = projects[n.id]; return !(p.inbox_project || p.is_inbox_project); });
}
// The tab the panel opens on: the saved one if it still exists, else Today.
// Before the first sync, a pinned tab is kept until its project can be checked.
function panelTab(preferences, projectList) {
    var tab = (preferences || {}).panelTab;
    if (typeof tab !== "string") return "today";
    if (VIEWS.indexOf(tab) >= 0) return tab;
    var id = tabProject(tab);
    if (id && pinnedIds(preferences).indexOf(id) >= 0 && (!asArray(projectList).length || byId(projectList)[id])) return tab;
    return "today";
}
function todayCount(tasks, projectList, userId, now, folder) {
    var projects = byId(projectList), today = dateKey(now), folders = folderIds(projectList, folder);
    return tasks.filter(function(t) { return inView(t, "today", today, projects) && matches(t, DEFAULT_VIEW, userId, today, folders); }).length;
}
function uuid() { return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, function(c) { var r = Math.random() * 16 | 0; return (c === "x" ? r : (r & 3 | 8)).toString(16); }); }
var TOO_LARGE_MESSAGE = "Todoist sent more data than OmaTasks reads at once (16 MB). Try again later.";
// Fetch.py answers with one JSON status line, then the response body.
function fetchResult(output) {
    var text = String(output || ""), split = text.indexOf("\n"), meta = null;
    try { meta = JSON.parse(split < 0 ? text : text.slice(0, split)); } catch (e) { meta = null; }
    if (!meta || typeof meta !== "object") return {status: 0, retryAfter: "", error: "", body: ""};
    return {status: Number(meta.status) || 0, retryAfter: String(meta.retryAfter || ""), error: String(meta.error || ""), body: split < 0 ? "" : text.slice(split + 1)};
}
function errorMessage(status) {
    if (status === 401 || status === 403) return "Todoist could not authorize this request. Check your API token in Settings.";
    if (status === 429) return "Todoist is receiving too many requests. Please wait a moment.";
    if (status === 0) return "Could not reach Todoist. Check your connection and try again.";
    if (status === 400) return "Todoist could not save that task. Check the text and try again.";
    return "Todoist could not finish the request (" + status + "). Try again.";
}
