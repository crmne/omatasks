// Run the service's JavaScript methods with controlled Fetch.py responses.
// Rendering and FileView/Process behavior are checked separately in Quickshell.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

function service() {
    const wires = [];
    // Stands in for a Fetch.py process: it reads the request the service
    // writes to stdin and answers in Fetch.py's output format.
    const fetchProcess = { createObject(parent, props) {
        const listeners = [];
        const request = JSON.parse(props.input);
        const wire = { input: props.input, method: request.method, url: request.url, body: request.body,
            headers: { Authorization: 'Bearer ' + request.token, 'Content-Type': request.contentType, ...(request.requestId ? { 'X-Request-Id': request.requestId } : {}) },
            answered: { connect(fn) { listeners.push(fn); } },
            set running(value) { if (value) { this.started = true; wires.push(this); } else if (this.started && !this.exited) { this.aborted = true; this.output(''); } },
            destroy() { this.destroyed = true; },
            output(text) { this.exited = true; listeners.forEach(fn => fn(text)); },
            respond(status, body, headers = {}) {
                this.output(JSON.stringify({ status, retryAfter: headers['Retry-After'] || '' }) + '\n' + (typeof body === 'string' ? body : JSON.stringify(body)));
            } };
        return wire;
    } };
    const Model = vm.createContext({ Date });
    vm.runInContext(fs.readFileSync('Model.js', 'utf8'), Model);
    const Fractional = vm.createContext({});
    vm.runInContext(fs.readFileSync('ui/Fractional.js', 'utf8'), Fractional);
    const Order = vm.createContext({ Model, Fractional });
    vm.runInContext(fs.readFileSync('ui/OrderModel.js', 'utf8').replace(/^\.import.*$/gm, ''), Order);
    const Edit = vm.createContext({ Date });
    vm.runInContext(fs.readFileSync('ui/EditModel.js', 'utf8'), Edit);
    const Bulk = vm.createContext({ Model, Edit, Date });
    vm.runInContext(fs.readFileSync('ui/BulkModel.js', 'utf8').replace(/^\.import.*$/gm, ''), Bulk);
    const ctx = vm.createContext({ Order, preferences: {}, now: new Date(2026, 8, 15, 12), pendingReorder: null, reorderCache: {}, settingsFile: { setText() {} }, Model, fetchProcess, Date, requests: [], writeQueue: [], needsRefresh: false, completionIds: {}, generation: 0, token: 'test-token', configured: true, loading: false, saving: false, connecting: false, storageReady: true, error: '', retryAfter: 0, nextSyncRetry: 0, syncFailures: 0, syncToken: '*', tasks: [], projects: [], sections: [], labels: [], collaborators: [], reminders: [], completedInfo: [], user: {}, lastSync: 0, taskAdded() { ctx.added = true; }, taskUpdated(id) { ctx.updated = id; }, taskCompleted(id) { ctx.completed = id; }, operationFailed(message) { ctx.failed = message; } });
    ctx.root = ctx;
    const Bar = vm.createContext({ Model, Date });
    vm.runInContext(fs.readFileSync('ui/BarModel.js', 'utf8').replace(/^\.import.*$/gm, ''), Bar);
    ctx.Bar = Bar;
    const Notify = vm.createContext({ Model, Date });
    vm.runInContext(fs.readFileSync('ui/NotifyModel.js', 'utf8').replace(/^\.import.*$/gm, ''), Notify);
    ctx.sent = [];
    Object.assign(ctx, { Notify, notifySettings: Notify.settings({}), notifying: true, loaded: true, startedAt: 0, shownAlerts: {}, snoozed: {}, projectMap: {}, sectionMap: {},
        notifier: { running: true, write(line) { ctx.sent.push(JSON.parse(line)); } } });
    ctx.Bulk = Bulk; ctx.bulkRetry = null; ctx.taskActionFinished = () => { ctx.bulkFinished = true; };
    const ProjectModel = vm.createContext({ Model });
    vm.runInContext(fs.readFileSync('ui/ProjectModel.js', 'utf8').replace(/^\.import.*$/gm, ''), ProjectModel);
    ctx.ProjectModel = ProjectModel; ctx.projectRetry = null; ctx.projectAdded = id => { ctx.addedProject = id; };
    const source = fs.readFileSync('Service.qml', 'utf8');
    const functions = [...source.matchAll(/^    function .+?\{[\s\S]*?^    \}/gm)].map(m => m[0]).join('\n');
    vm.runInContext(functions, ctx);
    return { s: ctx, wires };
}
test('View options start from per-tab defaults: All groups by project, others stay ungrouped, and a saved choice wins', () => {
    const { s } = service();
    assert.equal(s.viewOptions('all').grouping, 'project');
    assert.equal(s.viewOptions('all').sorting, 'smart');
    assert.equal(s.viewOptions('today').grouping, 'none');
    s.setOption('all', 'grouping', 'none');
    assert.equal(s.viewOptions('all').grouping, 'none');
    s.resetView('all');
    assert.equal(s.viewOptions('all').grouping, 'project');
});
function reorderFixture() {
    const fixture = service(), s = fixture.s;
    s.projects = [{id: 'inbox', name: 'Inbox', inbox_project: true}];
    s.user = {id: 'me'};
    s.tasks = ['a', 'b', 'c'].map((id, i) => ({id, content: id, project_id: 'inbox', priority: 1, day_order: i, order_key: 'a' + i, due: {date: '2026-09-15'}}));
    return fixture;
}
// A read gets a second attempt; let both time out.
function timeOutTwice(s) {
    s.requests[0].timeout();
    s.requests[0].tick(Date.now() + 2000);
    s.requests[0].timeout();
}
const commandsOf = request => JSON.parse(new URLSearchParams(request.body).get('commands'));
test('Reordering is optimistic, cancels stale sync, persists day order and switches to Manual', () => {
    const {s, wires} = reorderFixture();
    s.refresh();
    assert.equal(s.reorderTasks('today', 'c', 'a', false, ''), true);
    assert.equal(wires[0].aborted, true);
    assert.equal(s.saving, true);
    assert.equal(s.preferences.today.sorting, 'manual');
    assert.equal(s.tasks[2].day_order, 0);
    const commands = commandsOf(wires[1]);
    assert.equal(commands[0].type, 'item_update_day_orders');
    assert.deepEqual(commands[0].args.ids_to_orders, {c: 0, a: 1, b: 2});
    wires[0].respond(200, {sync_token: 'stale', day_orders: {c: 99}});
    assert.equal(s.tasks[2].day_order, 0);
    wires[1].respond(200, {sync_token: 'new', sync_status: {[commands[0].uuid]: 'ok'}, day_orders: {a: 1, b: 2, c: 0}});
    assert.equal(s.saving, false); assert.equal(s.pendingReorder, null);
    assert.equal(s.error, ''); assert.equal(s.syncToken, 'new');
});
test('Failed reorder rolls back order and sorting, and an uncertain retry reuses its command UUID', () => {
    const {s, wires} = reorderFixture();
    s.reorderTasks('today', 'c', 'a', false, '');
    const first = commandsOf(wires[0])[0];
    s.tasks[0].content = 'Concurrent title edit';
    wires[0].respond(503, {});
    assert.equal(s.preferences.today.sorting, 'smart');
    assert.equal(s.tasks[2].day_order, 2);
    assert.equal(s.tasks[0].content, 'Concurrent title edit');
    assert.equal(s.saving, false);
    assert.match(s.error, /Could not save task order/);
    s.reorderTasks('today', 'c', 'a', false, '');
    assert.equal(commandsOf(wires[1])[0].uuid, first.uuid);
    wires[1].respond(200, {sync_token: 'retry', sync_status: {[first.uuid]: 'ok'}});
    assert.equal(s.preferences.today.sorting, 'manual');
    assert.equal(s.tasks[2].day_order, 0);
});
test('HTTP 200 with a rejected reorder command rolls back and reports the API error', () => {
    const {s, wires} = reorderFixture();
    s.reorderTasks('inbox', 'c', 'a', false, '');
    const command = commandsOf(wires[0])[0];
    assert.deepEqual(Object.keys(command.args).sort(), ['id', 'order_key']);
    wires[0].respond(200, {sync_token: 'new', sync_status: {[command.uuid]: {error: 'Read-only project'}}});
    assert.equal(s.tasks[2].order_key, 'a2');
    assert.equal(s.preferences.inbox.sorting, 'smart');
    assert.match(s.error, /Read-only project/);
});
test('Account changes cancel pending reorders without restoring old account tasks', () => {
    const {s, wires} = reorderFixture();
    s.reorderTasks('today', 'c', 'a', false, '');
    const command = commandsOf(wires[0])[0];
    s.applyToken('another-token');
    assert.equal(s.pendingReorder, null);
    wires[0].respond(200, {sync_token: 'old', items: [{id: 'old-task'}], sync_status: {[command.uuid]: 'ok'}});
    assert.equal(s.tasks.length, 0);
    assert.equal(s.preferences.today.sorting, 'smart');
});
test('Large Inbox reorders batch commands and roll back only unconfirmed changes', () => {
    const {s, wires} = reorderFixture();
    s.tasks = Array.from({length: 120}, (_, i) => ({id: String(i), content: String(i), project_id: 'inbox', child_order: i, priority: 1}));
    assert.equal(s.reorderTasks('inbox', '119', '0', false, ''), true);
    const first = commandsOf(wires[0]);
    assert.equal(first.length, 100);
    wires[0].respond(200, {sync_token: 'batch-one', sync_status: Object.fromEntries(first.map(c => [c.uuid, 'ok']))});
    const second = commandsOf(wires[1]);
    assert.equal(second.length, 20);
    assert.equal(new URLSearchParams(wires[1].body).get('sync_token'), 'batch-one');
    wires[1].respond(500, {});
    assert.equal(s.saving, false);
    assert.equal(s.preferences.inbox.sorting, 'manual');
    assert.match(s.error, /Some tasks were reordered/);
    assert.equal(s.tasks.filter(t => t.order_key).length, 100);
});
test('Sync uses form encoding, Bearer auth and the incremental token', () => {
    const { s, wires } = service();
    s.refresh();
    const req = wires[0];
    assert.equal(req.headers['Content-Type'], 'application/x-www-form-urlencoded');
    assert.equal(req.headers.Authorization, 'Bearer test-token');
    assert.ok(new URLSearchParams(req.body).get('resource_types').includes('items'));
    req.respond(200, { sync_token: 'next', full_sync: true, items: [{ id: 'a' }] });
    assert.equal(s.loaded, true);
    s.refresh();
    assert.equal(new URLSearchParams(wires[1].body).get('sync_token'), 'next');
});
test('Completing a recurring task uses close and syncs its next occurrence', () => {
    const { s, wires } = service();
    const task = { id: 'recurring', due: { date: '2026-09-15', is_recurring: true } };
    s.tasks = [task];
    s.completeTask(task);
    assert.match(wires[0].url, /\/tasks\/recurring\/close$/);
    wires[0].respond(200, null);
    wires[1].respond(200, { sync_token: 'next', items: [{ ...task, due: { date: '2026-09-16', is_recurring: true } }] });
    assert.equal(s.tasks[0].due.date, '2026-09-16');
});
test('A write cancels an older sync so stale responses cannot restore completed tasks', () => {
    const { s, wires } = service();
    s.refresh();
    s.addTask('Buy milk tomorrow p2', 'stable-request-id');
    assert.equal(wires[0].aborted, true);
    wires[0].respond(200, { sync_token: 'stale', items: [{ id: 'stale' }] });
    assert.equal(s.tasks.length, 0);
    assert.equal(wires[1].headers['X-Request-Id'], 'stable-request-id');
    assert.equal(JSON.parse(wires[1].body).text, 'Buy milk tomorrow p2');
});
test('Failed additions keep a recoverable error and never emit success', () => {
    const { s, wires } = service();
    s.addTask('Draft', 'same-id');
    wires[0].respond(500, {});
    assert.equal(s.saving, false);
    assert.equal(s.added, undefined);
    assert.ok(s.failed.includes('500'));
    assert.equal(s.addTask('Draft', 'same-id'), true);
    assert.equal(wires[1].headers['X-Request-Id'], 'same-id');
});
test('Rate limits back off; timeouts release loading state', () => {
    const { s, wires } = service();
    s.refresh(); wires[0].respond(429, {}, { 'Retry-After': '120' });
    s.refresh(); assert.equal(wires.length, 1);
    s.retryAfter = 0;
    s.refresh(true); timeOutTwice(s);
    assert.equal(s.loading, false);
    assert.ok(s.error.includes('connection'));
});
test('Changing accounts ignores the previous account’s in-flight response', () => {
    const { s, wires } = service();
    s.refresh(); s.applyToken('replacement');
    wires[0].respond(200, { sync_token: 'old-account', items: [{ id: 'private-old-task' }] });
    assert.equal(s.tasks.length, 0);
    assert.equal(s.token, 'replacement');
});
test('Retrying an uncertain recurring completion reuses its request ID', () => {
    const { s, wires } = service();
    const task = { id: 'daily', updated_at: '2026-09-15', due: { date: '2026-09-15', is_recurring: true } };
    s.completeTask(task);
    wires[0].respond(0, '');
    s.completeTask(task);
    assert.equal(wires[0].headers['X-Request-Id'], wires[1].headers['X-Request-Id']);
});
test('Task edits use Sync commands, check command statuses and ingest the server result', () => {
    const { s, wires } = service();
    s.tasks = [{id: 'task', content: 'Before'}];
    const commands = [{uuid: 'edit-id', type: 'item_update', args: {id: 'task', content: 'After'}}];
    assert.equal(s.updateTask('task', commands), true);
    const body = new URLSearchParams(wires[0].body);
    assert.deepEqual(JSON.parse(body.get('commands')), commands);
    wires[0].respond(200, {sync_token: 'next', sync_status: {'edit-id': 'ok'}, items: [{id: 'task', content: 'After'}]});
    assert.equal(s.updated, 'task'); assert.equal(s.tasks[0].content, 'After'); assert.equal(s.saving, false);
});
test('Partial edit failures retain synced changes and report failure, even with HTTP 200', () => {
    const { s, wires } = service();
    const commands = [{uuid: 'move', type: 'item_move', args: {id: 'task', project_id: 'new'}}, {uuid: 'edit', type: 'item_update', args: {id: 'task', due: {string: 'invalid'}}}];
    s.updateTask('task', commands);
    wires[0].respond(200, {sync_token: 'next', sync_status: {move: 'ok', edit: {error: 'Invalid date'}}, items: [{id: 'task', project_id: 'new'}]});
    assert.equal(s.updated, undefined); assert.match(s.failed, /Some changes were saved.*Invalid date/);
    assert.equal(s.tasks[0].project_id, 'new'); assert.equal(s.saving, false);
});
test('An uncertain task edit can retry the same command UUID without reporting false success', () => {
    const { s, wires } = service();
    const commands = [{uuid: 'stable', type: 'reminder_add', args: {item_id: 'task', minute_offset: 30, type: 'absolute'}}];
    s.updateTask('task', commands); wires[0].respond(0, '');
    assert.equal(s.updated, undefined);
    s.updateTask('task', commands);
    assert.equal(JSON.parse(new URLSearchParams(wires[1].body).get('commands'))[0].uuid, 'stable');
    wires[1].respond(200, {sync_token: 'next'});
    assert.equal(s.updated, undefined); assert.match(s.failed, /did not confirm/);
});
test('Bulk writes cancel stale syncs, deduplicate tasks and ingest confirmed changes', () => {
    const {s, wires} = reorderFixture();
    s.refresh();
    assert.equal(s.applyTaskAction(['a', 'b', 'a'], 'priority', 4), true);
    assert.equal(wires[0].aborted, true);
    const commands = commandsOf(wires[1]);
    assert.deepEqual(commands.map(c => c.args), [{id: 'a', priority: 4}, {id: 'b', priority: 4}]);
    wires[1].respond(200, {sync_token: 'bulk', sync_status: Object.fromEntries(commands.map(c => [c.uuid, 'ok'])), items: [{...s.tasks[0], priority: 4}, {...s.tasks[1], priority: 4}]});
    assert.equal(s.tasks[0].priority, 4); assert.equal(s.tasks[2].priority, 1);
    assert.equal(s.saving, false); assert.equal(s.bulkFinished, true); assert.equal(s.bulkRetry, null);
});
test('A partial bulk failure retries only unconfirmed commands with their original UUIDs', () => {
    const {s, wires} = reorderFixture();
    s.applyTaskAction(['a', 'b', 'c'], 'duplicate', null);
    const first = commandsOf(wires[0]);
    wires[0].respond(200, {sync_token: 'partial', sync_status: {[first[0].uuid]: 'ok', [first[1].uuid]: {error: 'Project unavailable'}}});
    assert.equal(s.bulkFinished, undefined); assert.match(s.error, /1 changes saved.*Project unavailable/);
    assert.equal(s.bulkRetry.commands.length, 2);
    assert.equal(s.applyTaskAction(['c', 'b', 'a'], 'duplicate', null), true);
    assert.deepEqual(commandsOf(wires[1]), first.slice(1));
    wires[1].respond(200, {sync_token: 'done', sync_status: Object.fromEntries(first.slice(1).map(c => [c.uuid, 'ok']))});
    assert.equal(s.bulkFinished, true); assert.equal(s.bulkRetry, null);
});
test('Bulk batches stop on a transport error and retain later tasks for an explicit retry', () => {
    const {s, wires} = reorderFixture();
    s.tasks = Array.from({length: 205}, (_, i) => ({id: String(i), content: 'Task ' + i}));
    s.applyTaskAction(s.tasks.map(t => t.id), 'priority', 3);
    const first = commandsOf(wires[0]); assert.equal(first.length, 100);
    wires[0].respond(200, {sync_token: 'first', sync_status: Object.fromEntries(first.map(c => [c.uuid, 'ok']))});
    const second = commandsOf(wires[1]); assert.equal(second.length, 100);
    assert.equal(new URLSearchParams(wires[1].body).get('sync_token'), 'first');
    wires[1].respond(503, {});
    assert.equal(s.saving, false); assert.equal(s.bulkRetry.commands.length, 105); assert.equal(s.syncToken, '*');
    assert.equal(s.retryTaskAction(), true);
    assert.deepEqual(commandsOf(wires[2]), second);
    wires[2].respond(200, {sync_token: 'second', sync_status: Object.fromEntries(second.map(c => [c.uuid, 'ok']))});
    const last = commandsOf(wires[3]); assert.equal(last.length, 5);
    wires[3].respond(200, {sync_token: 'last', sync_status: Object.fromEntries(last.map(c => [c.uuid, 'ok']))});
    assert.equal(s.bulkFinished, true); assert.equal(s.saving, false);
});
test('Duplicate subtask parents are resolved across batch boundaries', () => {
    const {s, wires} = reorderFixture();
    s.tasks = Array.from({length: 101}, (_, i) => ({id: String(i), content: 'Task ' + i, project_id: 'inbox', parent_id: i ? String(i - 1) : null}));
    s.applyTaskAction(['0'], 'duplicate', null);
    const first = commandsOf(wires[0]);
    wires[0].respond(200, {sync_token: 'first', sync_status: Object.fromEntries(first.map(c => [c.uuid, 'ok'])), temp_id_mapping: {[first[99].temp_id]: 'new-parent'}});
    assert.equal(commandsOf(wires[1])[0].args.parent_id, 'new-parent');
});
test('Bulk recurring completions use close and trust the new occurrence returned by sync', () => {
    const {s, wires} = reorderFixture();
    s.tasks[0].due.is_recurring = true;
    s.applyTaskAction(['a'], 'complete', null);
    const command = commandsOf(wires[0])[0]; assert.equal(command.type, 'item_close');
    wires[0].respond(200, {sync_token: 'next', sync_status: {[command.uuid]: 'ok'}, items: [{...s.tasks[0], due: {date: '2026-09-16', is_recurring: true}}]});
    assert.equal(s.tasks[0].due.date, '2026-09-16'); assert.equal(s.bulkFinished, true);
});
test('Account changes discard bulk retries and ignore a previous account’s in-flight batch', () => {
    const {s, wires} = reorderFixture();
    s.applyTaskAction(['a', 'b'], 'delete', null);
    const commands = commandsOf(wires[0]);
    s.applyToken('new-account');
    wires[0].respond(200, {sync_token: 'old', sync_status: Object.fromEntries(commands.map(c => [c.uuid, 'ok'])), items: [{id: 'old-task'}]});
    assert.equal(s.tasks.length, 0); assert.equal(s.bulkRetry, null); assert.equal(s.bulkFinished, undefined);
});

test('Transient sync failures back off to five minutes, preserve tasks and recover with the same token', () => {
    const {s, wires} = service();
    let now = Date.now();
    s.Date = class extends Date { static now() { return now; } };
    s.tasks = [{id: 'cached'}]; s.syncToken = 'incremental';
    for (const delay of [5000, 10000, 20000, 40000, 80000, 160000, 300000, 300000]) {
        s.refresh();
        wires.at(-1).respond(503, {});
        assert.equal(s.nextSyncRetry, now + delay);
        assert.equal(s.tasks[0].id, 'cached');
        assert.equal(s.token, 'test-token');
        assert.match(s.error, /Retrying automatically/);
        const count = wires.length;
        now += delay - 1; s.refresh(); assert.equal(wires.length, count);
        now++;
    }
    s.refresh();
    assert.equal(new URLSearchParams(wires.at(-1).body).get('sync_token'), 'incremental');
    wires.at(-1).respond(200, {sync_token: 'recovered'});
    assert.equal(s.error, ''); assert.equal(s.syncFailures, 0); assert.equal(s.nextSyncRetry, 0);
});

test('Manual retry bypasses sync backoff, but respects server rate limits', () => {
    const {s, wires} = service();
    s.refresh(); wires[0].respond(0, '');
    s.requests[0].tick(Date.now() + 2000); wires[1].respond(0, '');
    s.refresh(true); assert.equal(wires.length, 3);
    wires[2].respond(429, {}, {'Retry-After': '120'});
    assert.equal(s.nextSyncRetry, s.retryAfter);
    s.refresh(true); assert.equal(wires.length, 3);
});

test('Timeout retries ignore late responses and account changes discard scheduled retries', () => {
    const {s, wires} = service();
    s.refresh(); timeOutTwice(s);
    const scheduled = s.nextSyncRetry;
    assert.ok(scheduled > Date.now());
    wires[0].respond(200, {sync_token: 'late', items: [{id: 'late'}]});
    assert.equal(s.syncToken, '*'); assert.equal(s.nextSyncRetry, scheduled);
    s.applyToken('replacement');
    assert.equal(s.nextSyncRetry, 0); assert.equal(s.syncFailures, 0);
    assert.equal(wires[2].headers.Authorization, 'Bearer replacement');
});

test('Authorization failures do not schedule transient retries; malformed sync responses do', () => {
    const {s, wires} = service();
    s.refresh(); wires[0].respond(401, {});
    assert.equal(s.nextSyncRetry, 0); assert.doesNotMatch(s.error, /Retrying automatically/);
    s.refresh(true); wires[1].respond(200, 'not json');
    assert.ok(s.nextSyncRetry > Date.now());
    s.refresh(true); wires[2].respond(200, {});
    assert.equal(s.syncFailures, 2);
});

test('Due tasks are sent to the notifier once, with Complete and Snooze', () => {
    const {s} = service();
    const due = new Date(Date.now() - 60000);
    const local = d => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}T${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}:00`;
    s.user = {id: 'me'};
    s.tasks = [{id: 't1', content: 'Call **Ana**', project_id: 'p', priority: 1, due: {date: local(due)}}];
    s.notifySettings = s.Notify.settings({notifications: {recap: false, deadlines: false}});
    s.checkNotifications(false);
    s.checkNotifications(false);
    assert.equal(s.sent.length, 1);
    assert.equal(s.sent[0].id, 'task:t1');
    assert.equal(s.sent[0].title, 'Call Ana');
    assert.deepEqual(s.sent[0].actions.map(a => a[0]), ['default', 'complete', 'snooze']);
});
test('The recap waits while you are away and is sent once a day', () => {
    const {s} = service();
    s.user = {id: 'me'};
    s.notifySettings = s.Notify.settings({notifications: {recapTime: '00:00'}});
    s.checkNotifications(true);
    assert.equal(s.sent.length, 0);
    s.checkNotifications(false);
    s.checkNotifications(false);
    assert.deepEqual(s.sent.map(r => [r.id, r.title, r.marker.startsWith('recap-')]), [['recap', 'Nothing due today', true]]);
    s.notifyRecap(true);
    assert.equal(s.sent[1].marker, '');
});
test('Notification buttons complete, snooze, or open the panel', () => {
    const {s, wires} = service();
    s.tasks = [{id: 't1', content: 'Call', project_id: 'p', priority: 1}];
    s.answerNotification(JSON.stringify({id: 'task:t1', action: 'snooze'}));
    assert.ok(s.snoozed.t1 > Date.now() + 14 * 60000);
    s.answerNotification(JSON.stringify({id: 'task:t1', action: 'complete'}));
    assert.match(wires.at(-1).url, /\/tasks\/t1\/close$/);
    s.openPanel = () => { s.panelOpened = true; };
    s.answerNotification(JSON.stringify({id: 'recap', action: 'default'}));
    assert.equal(s.panelOpened, true);
    s.answerNotification('not json');
});
test('Notification settings are saved with the view preferences', () => {
    const {s} = service();
    assert.equal(s.setNotification('recapTime', '7:30'), true);
    assert.equal(s.preferences.notifications.recapTime, '07:30');
    assert.equal(s.setNotification('recapTime', 'later'), false);
    assert.equal(s.setNotification('unknown', true), false);
    assert.equal(s.setNotification('overdueHours', 2), true);
    assert.equal(s.Notify.settings(s.preferences).overdueHours, 2);
});
test('The bar mode is saved with the view preferences and rejects unknown modes', () => {
    const {s} = service();
    s.setBarMode('count');
    assert.equal(s.preferences.barTask, 'count');
    s.setBarMode('everything');
    assert.equal(s.preferences.barTask, 'count');
});
test('The panel tab is saved with the view preferences, written only when it changes, and rejects unknown tabs', () => {
    const {s} = service();
    const written = [];
    s.settingsFile = { setText(text) { written.push(JSON.parse(text)); } };
    s.setPanelTab('inbox');
    assert.equal(s.preferences.panelTab, 'inbox');
    assert.equal(written.at(-1).panelTab, 'inbox');
    s.setPanelTab('inbox');
    s.setPanelTab('calendar');
    assert.equal(s.preferences.panelTab, 'inbox');
    assert.equal(written.length, 1);
    s.setPanelTab('all');
    assert.equal(s.Model.panelTab(s.preferences), 'all');
});
test('Toggling the panel opens it on the focused monitor, or closes every open one', () => {
    const {s} = service();
    const widget = name => ({opened: false, QsWindow: {window: {screen: {name}}}, open() { this.opened = true; }, close() { this.opened = false; }});
    s.widgets = [widget('DP-1'), widget('DP-2')];
    s.Hyprland = {focusedMonitor: {name: 'DP-2'}};
    s.togglePanel();
    assert.deepEqual(s.widgets.map(w => w.opened), [false, true]);
    s.togglePanel();
    assert.deepEqual(s.widgets.map(w => w.opened), [false, false]);
});
test('Quick Add from a command closes the panel and opens the overlay', () => {
    const {s} = service();
    const panel = {opened: true, close() { this.opened = false; }};
    s.widgets = [panel];
    s.manifest = {id: 'crmne.todoist'};
    s.shell = {summon(id, payload) { s.summoned = [id, payload]; }};
    s.quickAdd();
    assert.equal(panel.opened, false);
    assert.deepEqual(s.summoned, ['crmne.todoist', '{}']);
});

test('A response over Fetch.py’s cap fails the sync, keeps cached tasks and backs off', () => {
    const {s, wires} = service();
    s.tasks = [{id: 'cached'}];
    s.refresh();
    wires[0].output(JSON.stringify({status: 0, error: 'too-large'}) + '\n');
    assert.equal(s.loading, false);
    assert.equal(s.tasks[0].id, 'cached');
    assert.match(s.error, /more data than OmaTasks reads at once/);
    assert.ok(s.nextSyncRetry > 0);
    assert.equal(wires[0].destroyed, true);
    assert.equal(s.requests.length, 0);
});

test('A failed sync tries once more on a new helper before showing an error', () => {
    const {s, wires} = service();
    s.refresh();
    wires[0].output(JSON.stringify({status: 0, error: 'network'}));
    assert.equal(s.error, ''); assert.equal(s.loading, true);
    s.requests[0].tick(Date.now());
    assert.equal(wires.length, 1);
    s.requests[0].tick(Date.now() + 2000);
    assert.equal(wires.length, 2);
    assert.equal(wires[1].input, wires[0].input);
    wires[0].respond(200, {sync_token: 'late'});
    assert.equal(s.syncToken, '*');
    wires[1].respond(200, {sync_token: 'fresh'});
    assert.equal(s.syncToken, 'fresh'); assert.equal(s.error, ''); assert.equal(s.syncFailures, 0);
});

test('A sync that stalls is replaced by a new helper instead of failing', () => {
    const {s, wires} = service();
    s.refresh();
    s.requests[0].tick(Date.now() + 21000);
    assert.equal(wires[0].aborted, true); assert.equal(s.error, '');
    s.requests[0].tick(Date.now() + 2000);
    assert.equal(wires.length, 2);
    s.requests[0].tick(Date.now() + 5000);
    assert.equal(wires.length, 2);
});

test('A sync that fails twice reports the error once and backs off', () => {
    const {s, wires} = service();
    s.refresh();
    wires[0].output(JSON.stringify({status: 0, error: 'unreachable'}));
    s.requests[0].tick(Date.now() + 2000);
    wires[1].output(JSON.stringify({status: 0, error: 'unreachable'}));
    assert.equal(wires.length, 2); assert.equal(s.requests.length, 0);
    assert.equal(s.syncFailures, 1); assert.ok(s.error.includes('Retrying automatically'));
});

test('A write that may have arrived is never sent again by the service', () => {
    const task = {id: 'a', content: 'a'};
    for (const start of [s => s.completeTask(task), s => s.addTask('new', 'stable-id'),
        s => s.updateTask('a', [{uuid: 'u', type: 'item_update', args: {id: 'a'}}])]) {
        for (const failure of [{status: 0, error: 'network'}, {status: 0, error: 'timeout'}, null]) {
            const {s, wires} = service();
            start(s);
            if (failure) wires[0].output(JSON.stringify(failure)); else s.requests[0].timeout();
            assert.equal(s.requests.length, 0);
            assert.equal(s.saving, false);
            assert.ok(s.failed.includes('Could not reach Todoist'));
            assert.equal(wires.length, 1);
        }
    }
});

test('A write that never left is sent once more with the same identity', () => {
    const {s, wires} = service();
    s.completeTask({id: 'a', content: 'a'});
    wires[0].output(JSON.stringify({status: 0, error: 'unreachable'}));
    assert.equal(s.saving, true); assert.equal(s.failed, undefined);
    s.requests[0].tick(Date.now() + 2000);
    assert.equal(wires[1].input, wires[0].input);
    assert.ok(wires[1].headers['X-Request-Id']);
    wires[1].respond(200, {});
    assert.equal(s.completed, 'a'); assert.equal(wires.length, 3); // the follow-up sync
});

test('Starting a write cancels a read waiting for its second attempt', () => {
    const {s, wires} = service();
    s.refresh();
    wires[0].output(JSON.stringify({status: 0, error: 'network'}));
    const waiting = s.requests[0];
    s.addTask('new', 'stable-id');
    waiting.tick(Date.now() + 2000);
    assert.equal(wires.length, 2);
    assert.ok(wires[1].url.endsWith('/tasks/quick'));
});

test('Requests go through Fetch.py with the token on stdin, never in its command', () => {
    const {s, wires} = service();
    s.refresh();
    const request = JSON.parse(wires[0].input);
    assert.equal(request.token, 'test-token');
    assert.equal(request.url, 'https://api.todoist.com/api/v1/sync');
    const source = fs.readFileSync('Service.qml', 'utf8');
    assert.doesNotMatch(source, /XMLHttpRequest/);
    const command = source.match(/id: fetchProcess[\s\S]*?command: (\[.*\])/)[1];
    assert.equal(command, '["/usr/bin/python3", root.fetcherPath]');
});

test('Fetch.py output parsing tolerates empty, malformed and body-less answers', () => {
    const {s} = service();
    assert.equal(s.Model.fetchResult('').status, 0);
    assert.equal(s.Model.fetchResult('garbage\n{}').status, 0);
    assert.deepEqual(JSON.parse(JSON.stringify(s.Model.fetchResult('{"status":200,"retryAfter":""}\n{"a":"b\\nc"}'))), {status: 200, retryAfter: '', error: '', body: '{"a":"b\\nc"}'});
    assert.equal(s.Model.fetchResult('{"status":503}').body, '');
});

const projectFixture = () => {
    const fixture = service();
    fixture.s.projects = [{id: 'inbox', name: 'Inbox', inbox_project: true}, {id: 'work', name: 'Work'}];
    return fixture;
};
test('A new project is sent as one project_add through Sync and is listed from the same response', () => {
    const {s, wires} = projectFixture();
    assert.equal(s.addProject('  Groceries  ', 'lime_green', 'work'), true);
    assert.equal(s.saving, true);
    assert.equal(wires[0].method, 'POST');
    assert.equal(wires[0].url, 'https://api.todoist.com/api/v1/sync');
    assert.equal(wires[0].headers['Content-Type'], 'application/x-www-form-urlencoded');
    const params = new URLSearchParams(wires[0].body), [command] = commandsOf(wires[0]);
    assert.equal(params.get('sync_token'), '*');
    assert.ok(JSON.parse(params.get('resource_types')).includes('projects'));
    assert.equal(command.type, 'project_add');
    assert.deepEqual(command.args, {name: 'Groceries', color: 'lime_green', parent_id: 'work'});
    assert.ok(command.uuid && command.temp_id && command.uuid !== command.temp_id);
    wires[0].respond(200, {sync_token: 'next', sync_status: {[command.uuid]: 'ok'}, temp_id_mapping: {[command.temp_id]: 'new'},
        projects: [{id: 'new', name: 'Groceries', color: 'lime_green', parent_id: 'work'}]});
    assert.equal(s.saving, false); assert.equal(s.error, '');
    assert.equal(s.addedProject, 'new');
    assert.deepEqual([...s.projects.map(p => p.id)].sort(), ['inbox', 'new', 'work']);
    assert.deepEqual(Array.from(s.Model.folderTree(s.projects), n => n.id), ['inbox', 'work', 'new']);
    assert.equal(s.projectRetry, null);
    assert.equal(wires.length, 1, 'the response already carried the project, so no extra sync');
});
test('A project name alone is enough: color and parent are left out of the command', () => {
    const {s, wires} = projectFixture();
    s.addProject('Work list', '', '');
    assert.deepEqual(commandsOf(wires[0])[0].args, {name: 'Work list'});
});
test('Invalid project input fails before any request', () => {
    const {s, wires} = projectFixture();
    assert.equal(s.addProject('   ', '', ''), false);
    assert.match(s.failed, /Enter a project name/);
    assert.equal(s.addProject('x'.repeat(121), '', ''), false);
    assert.equal(s.addProject('Ok', 'neon', ''), false);
    assert.equal(s.addProject('Ok', '', 'inbox'), false, 'the Inbox cannot hold projects');
    assert.equal(s.addProject('Ok', '', 'gone'), false);
    assert.equal(wires.length, 0); assert.equal(s.saving, false);
});
test('Retrying a project after an uncertain failure reuses its UUID; a changed name is a new command', () => {
    const {s, wires} = projectFixture();
    s.addProject('Groceries', '', '');
    const first = commandsOf(wires[0])[0];
    wires[0].respond(503, {});
    assert.equal(s.saving, false); assert.match(s.failed, /503/);
    s.addProject('Groceries', '', '');
    const again = commandsOf(wires[1])[0];
    assert.equal(again.uuid, first.uuid); assert.equal(again.temp_id, first.temp_id);
    wires[1].respond(503, {});
    s.addProject('Groceries 2', '', '');
    assert.notEqual(commandsOf(wires[2])[0].uuid, first.uuid);
});
test('A project Todoist rejects reports its error, and the next attempt is a new command', () => {
    const {s, wires} = projectFixture();
    s.addProject('Sixth project', '', '');
    const first = commandsOf(wires[0])[0];
    wires[0].respond(200, {sync_token: 'next', sync_status: {[first.uuid]: {error: 'Maximum number of projects reached', error_code: 36}}});
    assert.equal(s.failed, 'Maximum number of projects reached');
    assert.equal(s.error, 'Maximum number of projects reached');
    assert.equal(s.addedProject, undefined);
    assert.equal(s.projectRetry, null);
    s.addProject('Sixth project', '', '');
    assert.notEqual(commandsOf(wires[1])[0].uuid, first.uuid);
});
test('Changing accounts forgets a pending project retry', () => {
    const {s, wires} = projectFixture();
    s.addProject('Groceries', '', '');
    wires[0].respond(503, {});
    assert.ok(s.projectRetry);
    s.applyToken('');
    assert.equal(s.projectRetry, null);
});

test('Pins are saved in views.json with the panel tab, and a pinned tab can be the saved tab', () => {
    const {s} = service();
    const saved = []; s.settingsFile = { setText(text) { saved.push(JSON.parse(text)); } };
    s.projects = [{id: 'work', name: 'Work'}, {id: 'groceries', name: 'Groceries'}];
    s.togglePin('groceries'); s.togglePin('work');
    assert.deepEqual([...saved.at(-1).pinnedProjects], ['groceries', 'work']);
    s.setPanelTab('project:work');
    assert.equal(saved.at(-1).panelTab, 'project:work');
    s.setPanelTab('project:unknown');
    assert.equal(saved.at(-1).panelTab, 'project:work', 'only a pinned project is a tab');
    s.setOption('project:work', 'sorting', 'name');
    assert.equal(saved.at(-1)['project:work'].sorting, 'name');
    s.togglePin('groceries');
    assert.deepEqual([...saved.at(-1).pinnedProjects], ['work']);
});

test('Completing tasks is optimistic, queues rapid completions, and rolls back only failed ones', () => {
    const {s, wires} = reorderFixture();
    assert.equal(s.completeTask(s.tasks[0]), true);
    assert.deepEqual(s.tasks.map(t => t.id), ['b', 'c']);
    assert.equal(s.completeTask(s.tasks[0]), true);
    assert.deepEqual(s.tasks.map(t => t.id), ['c']);
    assert.equal(wires.length, 1, 'second completion waits in the write queue');
    wires[0].respond(200, null);
    assert.equal(s.completed, 'a');
    assert.equal(wires.length, 2, 'second completion runs next without an intermediate sync');
    assert.match(wires[1].url, /\/tasks\/b\/close$/);
    wires[1].respond(503, {});
    assert.deepEqual(s.tasks.map(t => t.id), ['c', 'b'], 'failed completion restores only b');
    assert.equal(s.saving, false);
    assert.equal(wires.length, 3, 'trailing refresh runs after queue drains because a succeeded');
});

test('Task edits and bulk actions apply optimistically and roll back on failure', () => {
    const {s, wires} = reorderFixture();
    const cmd = [{uuid: 'u1', type: 'item_update', args: {id: 'a', content: 'Edited', priority: 4}}];
    assert.equal(s.updateTask('a', cmd), true);
    assert.equal(s.tasks[0].content, 'Edited');
    assert.equal(s.tasks[0].priority, 4);
    wires[0].respond(500, {});
    assert.equal(s.tasks[0].content, 'a');
    assert.equal(s.tasks[0].priority, 1);

    assert.equal(s.applyTaskAction(['a', 'b'], 'delete', null), true);
    assert.deepEqual(s.tasks.map(t => t.id), ['c']);
    wires[1].respond(503, {});
    assert.deepEqual(s.tasks.map(t => t.id).sort(), ['a', 'b', 'c']);
});

test('Optimistic task add inserts a placeholder immediately and reconciles or rolls back', () => {
    const {s, wires} = reorderFixture();
    assert.equal(s.addTask('Buy milk', 'req-1', {content: 'Buy milk', project_id: 'inbox', due: {date: '2026-09-15'}}), true);
    assert.equal(s.tasks.length, 4);
    assert.equal(s.tasks[3]._optimistic, true);
    assert.equal(s.tasks[3].content, 'Buy milk');
    wires[0].respond(200, {id: 'real-1', content: 'Buy milk', project_id: 'inbox', due: {date: '2026-09-15'}});
    assert.equal(s.tasks.length, 4);
    assert.equal(s.tasks[3].id, 'real-1');
    assert.equal(s.tasks[3]._optimistic, undefined);
    wires[1].respond(200, {sync_token: 'synced'});

    assert.equal(s.addTask('Fails', 'req-2', {content: 'Fails', project_id: 'inbox'}), true);
    assert.equal(s.tasks.length, 5);
    wires[2].respond(500, {});
    assert.equal(s.tasks.length, 4, 'optimistic task removed on failure');
});

test('Time format is saved with preferences and used for recap time', () => {
    const {s} = service();
    s.setTimeFormat('12h');
    assert.equal(s.preferences.timeFormat, '12h');
    assert.equal(s.Notify.settings(s.preferences).recapTime, '8:00 AM');
    assert.equal(s.setNotification('recapTime', '7:30 PM'), true);
    assert.equal(s.preferences.notifications.recapTime, '7:30 PM');
    s.setTimeFormat('bogus');
    assert.equal(s.preferences.timeFormat, '12h');
    s.setTimeFormat('24h');
    assert.equal(s.preferences.timeFormat, '24h');
    assert.equal(s.Notify.settings(s.preferences).recapTime, '19:30');
});
