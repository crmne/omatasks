const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const edit = vm.createContext({ Date });
vm.runInContext(fs.readFileSync('ui/EditModel.js', 'utf8'), edit);
const task = {id: 'task', content: 'Write the report', description: 'Original **formatting**', project_id: 'work', section_id: 'drafts', priority: 4, labels: ['next', 'email'], responsible_uid: 'me', due: {date: '2026-09-18T08:00:00Z', string: 'every Friday at 10am', is_recurring: true, timezone: 'Europe/Berlin'}, deadline: {date: '2026-10-01'}, duration: {amount: 30, unit: 'minute'}};
const now = new Date(2026, 8, 15);
const plain = data => JSON.parse(JSON.stringify(data));
test('Editing only a description preserves the exact recurring due date and other metadata', () => {
    const draft = edit.snapshot(task); draft.description = 'Updated **formatting**';
    assert.deepEqual(plain(edit.changes(task, draft, now)), {update: {description: 'Updated **formatting**'}, move: null});
});
test('An unchanged editor produces no update; title text is literal', () => {
    const draft = edit.snapshot(task);
    assert.deepEqual(plain(edit.changes(task, draft, now)), {update: {}, move: null});
    draft.text = 'Discuss tomorrow @work #project p1';
    assert.deepEqual(plain(edit.changes(task, draft, now).update), {content: draft.text});
});
test('Clearing optional fields explicitly sends null or empty collections', () => {
    const draft = edit.snapshot(task);
    Object.assign(draft, {due: '', deadline: '', assigneeId: '', duration: '0', labels: [], priority: 4});
    assert.deepEqual(plain(edit.changes(task, draft, now).update), {labels: [], priority: 1, due: null, deadline: null, responsible_uid: null, duration: null});
});
test('Moving to a project or section uses one destination and does not rewrite the task', () => {
    const draft = edit.snapshot(task); draft.projectId = 'home'; draft.sectionId = '';
    assert.deepEqual(plain(edit.changes(task, draft, now)), {update: {}, move: {project_id: 'home'}});
    draft.sectionId = 'review';
    assert.deepEqual(plain(edit.changes(task, draft, now).move), {section_id: 'review'});
});
test('Changed dates retain fixed timezone; deadlines validate actual calendar dates', () => {
    const draft = edit.snapshot(task); draft.due = 'every Monday at 3pm'; draft.deadline = 'tomorrow';
    assert.deepEqual(plain(edit.changes(task, draft, now).update), {due: {string: 'every Monday at 3pm', timezone: 'Europe/Berlin'}, deadline: {date: '2026-09-16'}});
    draft.deadline = '2026-02-30'; assert.throws(() => edit.changes(task, draft, now), /YYYY-MM-DD/);
    draft.deadline = ''; draft.duration = '1.5'; assert.throws(() => edit.changes(task, draft, now), /whole number/);
});
test('Reminder additions distinguish relative offsets and absolute date strings', () => {
    assert.deepEqual(plain(edit.reminderArgs('30mb', 'task')), {item_id: 'task', type: 'absolute', minute_offset: 30});
    assert.deepEqual(plain(edit.reminderArgs('1h', 'task')), {item_id: 'task', type: 'absolute', minute_offset: 60});
    assert.deepEqual(plain(edit.reminderArgs('tomorrow at 4pm', 'task')), {item_id: 'task', type: 'absolute', due: {string: 'tomorrow at 4pm'}});
    assert.equal(edit.reminderText({type: 'absolute', minute_offset: 0}), 'At due time');
});
test('A date typed as "tomorrow" yesterday reads as today, so picking Tomorrow reschedules it', () => {
    const stale = {...task, due: {date: '2026-09-15', string: 'tomorrow', is_recurring: false}};
    const draft = edit.snapshot(stale, now);
    assert.equal(draft.due, 'today');
    assert.deepEqual(plain(edit.changes(stale, draft, now)), {update: {}, move: null});
    draft.due = 'tomorrow';
    assert.deepEqual(plain(edit.changes(stale, draft, now).update), {due: {string: 'tomorrow'}});
    const timed = {...task, due: {date: '2026-09-20T10:00:00', string: 'tomorrow at 10am', is_recurring: false}};
    assert.equal(edit.snapshot(timed, now).due, '2026-09-20 at 10am');
});

test('Reminder and recurring due text localize clock times in 12-hour mode', () => {
    assert.equal(edit.reminderText({ due: { string: 'every day at 14:30' } }), 'every day at 14:30');
    assert.equal(edit.reminderText({ due: { string: 'every day at 14:30' } }, '12h'), 'every day at 2:30 PM');
    assert.equal(edit.reminderText({ due: { date: '2026-10-21T00:05:00' } }, '12h'), '2026-10-21 12:05 AM');
    assert.equal(edit.reminderText({ due: { datetime: '2026-10-21T15:00:00' } }, '12h'), '3:00 PM');
    assert.equal(edit.localizeTimeText('at 12:00 and 00:15', '12h'), 'at 12:00 PM and 12:15 AM');
    assert.equal(edit.localizeTimeText('every day at 8:30 pm', '12h'), 'every day at 8:30 pm');
    assert.equal(edit.localizeTimeText('every day at 8:30 pm and 14:30', '12h'), 'every day at 8:30 pm and 2:30 PM');
    assert.equal(edit.reminderText({ due: { string: 'every day at 8:30 pm' } }, '12h'), 'every day at 8:30 pm');
});

test('An absolute UTC reminder shows its local date and local clock from the same moment', () => {
    const utc = new Date('2026-10-21T00:05:00Z');
    const day = `${utc.getFullYear()}-${String(utc.getMonth() + 1).padStart(2, '0')}-${String(utc.getDate()).padStart(2, '0')}`;
    const h = utc.getHours(), clock = `${h % 12 || 12}:${String(utc.getMinutes()).padStart(2, '0')} ${h >= 12 ? 'PM' : 'AM'}`;
    assert.equal(edit.reminderText({ due: { date: '2026-10-21T00:05:00Z' } }, '12h'), `${day} ${clock}`);
});
