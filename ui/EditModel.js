// Todoist keeps the words a date was typed with, so a task scheduled for
// "tomorrow" yesterday still says "tomorrow" today. Name its day from now,
// or a picked "tomorrow" would look unchanged and never be sent.
function dueText(due, now) {
    var text = due.string || due.date || "", match = /^(?:today|tomorrow|yesterday|next week)\b/i.exec(text);
    if (!match || due.is_recurring || !due.date || !now) return text;
    var day = /Z$/.test(due.date) ? dateKey(new Date(due.date)) : due.date.slice(0, 10), next = new Date(now);
    next.setDate(next.getDate() + 1);
    return (day === dateKey(now) ? "today" : day === dateKey(next) ? "tomorrow" : day) + text.slice(match[0].length);
}
function snapshot(task, now) {
    return {
        text: task.content || "", description: task.description || "",
        projectId: String(task.project_id || ""), sectionId: String(task.section_id || ""),
        labels: (task.labels || []).slice(), priority: 5 - Number(task.priority || 1),
        due: dueText(task.due || {}, now),
        deadline: (task.deadline || {}).date || "",
        assigneeId: String(task.responsible_uid || task.assignee_id || ""),
        duration: (task.duration || {}).amount || 0, durationUnit: (task.duration || {}).unit || "minute"
    };
}
function dateKey(date) { return date.getFullYear() + "-" + String(date.getMonth() + 1).padStart(2, "0") + "-" + String(date.getDate()).padStart(2, "0"); }
function deadlineDate(value, now) {
    var input = value.trim().toLowerCase(), date = new Date(now);
    if (!input) return "";
    if (input === "today") return dateKey(date);
    if (input === "tomorrow" || input === "next week") { date.setDate(date.getDate() + (input === "tomorrow" ? 1 : 7)); return dateKey(date); }
    if (/^\d{4}-\d{2}-\d{2}$/.test(input)) {
        var parts = input.split("-").map(Number), parsed = new Date(parts[0], parts[1] - 1, parts[2]);
        if (dateKey(parsed) === input) return input;
    }
    throw new Error("Use Today, Tomorrow, Next week, or YYYY-MM-DD for the deadline.");
}
function changes(task, draft, now) {
    var original = snapshot(task, now), args = {}, move = null;
    if (!draft.text.trim()) throw new Error("Enter a task name.");
    if (draft.text !== original.text) args.content = draft.text.trim();
    if (draft.description !== original.description) args.description = draft.description;
    if (JSON.stringify(draft.labels.slice().sort()) !== JSON.stringify(original.labels.slice().sort())) args.labels = draft.labels;
    if (draft.priority !== original.priority) args.priority = 5 - (draft.priority || 4);
    // Send only changed fields. In particular, editing a title must not
    // reinterpret an old 'tomorrow' string or reset a recurring schedule.
    if (draft.due !== original.due) {
        args.due = draft.due.trim() ? {string: draft.due.trim()} : null;
        if (args.due && task.due && task.due.timezone) args.due.timezone = task.due.timezone;
    }
    if (draft.deadline !== original.deadline) args.deadline = draft.deadline.trim() ? {date: deadlineDate(draft.deadline, now)} : null;
    if (draft.assigneeId !== original.assigneeId) args.responsible_uid = draft.assigneeId || null;
    var amount = Number(draft.duration);
    if (!Number.isInteger(amount) || amount < 0) throw new Error("Duration must be a whole number, or 0 for none.");
    if (amount !== original.duration || draft.durationUnit !== original.durationUnit) args.duration = amount ? {amount: amount, unit: draft.durationUnit} : null;
    if (draft.projectId !== original.projectId || draft.sectionId !== original.sectionId) {
        if (!draft.projectId) throw new Error("Choose a project.");
        move = draft.sectionId ? {section_id: draft.sectionId} : {project_id: draft.projectId};
    }
    return {update: args, move: move};
}
// Todoist stores natural-language dates and absolute reminder times in
// 24-hour format. Show their clock times in the selected format as well.
function formatClockText(value, format) {
    var m = /^(\d{1,2}):(\d{2})$/.exec(String(value || "").trim());
    if (!m || Number(m[1]) > 23 || Number(m[2]) > 59) return String(value || "");
    if (format !== "12h") return m[0];
    var hours = Number(m[1]), suffix = hours >= 12 ? "PM" : "AM", h = hours % 12;
    if (h === 0) h = 12;
    return h + ":" + m[2] + " " + suffix;
}
function reminderMoment(value) {
    var raw = String(value || "");
    if (raw.indexOf("T") < 0) return null;
    var d = new Date(raw);
    return isFinite(d.getTime()) ? d : null;
}
function localDay(d) {
    return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
}
function localClock(d) {
    return String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0");
}
function localizeTimeText(value, format) {
    return String(value || "").replace(/\b([01]?\d|2[0-3]):([0-5]\d)(\s*[AaPp][Mm])?\b/g, function(text, h, m, suffix) {
        return suffix ? text : formatClockText(h + ":" + m, format);
    });
}
function reminderText(reminder, format) {
    var text;
    if (reminder.type === "location") text = (reminder.loc_trigger === "on_leave" ? "Leaving " : "Arriving at ") + (reminder.name || "location");
    else if (reminder.minute_offset != null && Number(reminder.minute_offset) >= 0) text = Number(reminder.minute_offset) === 0 ? "At due time" : reminder.minute_offset + " minutes before";
    else if (format === "12h") {
        var due = reminder.due || {};
        if (due.string) text = localizeTimeText(due.string, format);
        else {
            // Build the displayed date and clock from the same local Date so a
            // UTC timestamp near midnight does not show the next day's date.
            var dated = reminderMoment(due.date), at = dated || reminderMoment(due.datetime);
            if (at) text = (dated ? localDay(at) + " " : "") + formatClockText(localClock(at), format);
            else text = localizeTimeText(due.date || "Reminder", format);
        }
    } else text = (reminder.due || {}).string || (reminder.due || {}).date || "Reminder";
    return text + (reminder.is_urgent ? " · Urgent" : "");
}
function reminderArgs(value, taskId) {
    var match = /^(\d+)(mb|m|h)$/i.exec(value.trim());
    return match ? {item_id: taskId, type: "absolute", minute_offset: Number(match[1]) * (match[2].toLowerCase() === "h" ? 60 : 1)}
        : {item_id: taskId, type: "absolute", due: {string: value.trim()}};
}
