const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const Model = vm.createContext({ Date });
vm.runInContext(fs.readFileSync('Model.js', 'utf8'), Model);
const P = vm.createContext({ Model });
vm.runInContext(fs.readFileSync('ui/ProjectModel.js', 'utf8').replace(/^\.import.*$/gm, ''), P);
const plain = value => JSON.parse(JSON.stringify(value));
const projects = [{id: 'inbox', name: 'Inbox', inbox_project: true, child_order: 0}, {id: 'pro', name: 'Pro', child_order: 2},
    {id: 'perso', name: 'Perso', child_order: 1}, {id: 'errands', name: 'Errands', parent_id: 'perso', child_order: 1}];

test('Parents are every project but the Inbox, in folder order and indented under their parent', () => {
    assert.deepEqual(plain(P.parentOptions(projects)), [
        {value: '', label: 'None'}, {value: 'perso', label: 'Perso'}, {value: 'errands', label: '    Errands'}, {value: 'pro', label: 'Pro'}]);
});
test('Colors are Todoist’s twenty project colors, with Default leaving the choice to Todoist', () => {
    const options = P.colorOptions();
    assert.equal(options.length, 21);
    assert.deepEqual(plain(options[0]), {value: '', label: 'Default'});
    assert.ok(options.some(o => o.value === 'berry_red'));
    assert.equal(P.colorHex('charcoal'), '#808080');
    assert.equal(P.colorHex(''), '');
});
test('Project arguments collapse whitespace and keep only what was chosen', () => {
    assert.deepEqual(plain(P.addArgs(projects, '  Weekly\n groceries ', '', '')), {name: 'Weekly groceries'});
    assert.deepEqual(plain(P.addArgs(projects, 'Errands 2', 'teal', 'perso')), {name: 'Errands 2', color: 'teal', parent_id: 'perso'});
    assert.equal(P.addArgs(projects, 'x'.repeat(120), '', '').name.length, 120);
    assert.throws(() => P.addArgs(projects, 'x'.repeat(121), '', ''), /120/);
    assert.throws(() => P.addArgs(projects, '', '', ''), /Enter a project name/);
    assert.throws(() => P.addArgs(projects, 'A', 'chartreuse', ''), /colors/);
    assert.throws(() => P.addArgs(projects, 'A', '', 'inbox'), /parent/);
});
