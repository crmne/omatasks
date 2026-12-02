.import "../Model.js" as Model
// The New project form: its choices, and the Sync API project_add arguments.

// Todoist's project colors, in the order its color picker lists them.
var COLORS = [
    {value: "berry_red", label: "Berry red", hex: "#b8255f"}, {value: "red", label: "Red", hex: "#dc4c3e"},
    {value: "orange", label: "Orange", hex: "#c77100"}, {value: "yellow", label: "Yellow", hex: "#b29104"},
    {value: "olive_green", label: "Olive green", hex: "#949c31"}, {value: "lime_green", label: "Lime green", hex: "#65a33a"},
    {value: "green", label: "Green", hex: "#369307"}, {value: "mint_green", label: "Mint green", hex: "#42a393"},
    {value: "teal", label: "Teal", hex: "#148fad"}, {value: "sky_blue", label: "Sky blue", hex: "#319dc0"},
    {value: "light_blue", label: "Light blue", hex: "#6988a4"}, {value: "blue", label: "Blue", hex: "#4180ff"},
    {value: "grape", label: "Grape", hex: "#692ec2"}, {value: "violet", label: "Violet", hex: "#ca3fee"},
    {value: "lavender", label: "Lavender", hex: "#a4698c"}, {value: "magenta", label: "Magenta", hex: "#e05095"},
    {value: "salmon", label: "Salmon", hex: "#c9766f"}, {value: "charcoal", label: "Charcoal", hex: "#808080"},
    {value: "grey", label: "Grey", hex: "#999999"}, {value: "taupe", label: "Taupe", hex: "#8f7a69"}
];
// Todoist's own limit for a project name.
var NAME_LIMIT = 120;

// "" leaves the color to Todoist, which picks Charcoal.
function colorOptions() { return [{value: "", label: "Default"}].concat(COLORS.map(function(c) { return {value: c.value, label: c.label}; })); }
function colorHex(value) { var found = COLORS.filter(function(c) { return c.value === value; })[0]; return found ? found.hex : ""; }
// Every project except the Inbox, which cannot hold others, indented under its parent.
function parentOptions(projectList) {
    var known = Model.byId(projectList);
    return [{value: "", label: "None"}].concat(Model.folderTree(projectList).filter(function(node) {
        return !known[node.id].inbox_project;
    }).map(function(node) {
        return {value: node.id, label: "    ".repeat(node.depth) + node.name};
    }));
}
// The arguments of a project_add command, or an error a person can act on.
function addArgs(projectList, name, color, parentId) {
    var clean = String(name || "").replace(/\s+/g, " ").trim();
    if (!clean) throw new Error("Enter a project name.");
    if (clean.length > NAME_LIMIT) throw new Error("Project names can be up to " + NAME_LIMIT + " characters.");
    var args = {name: clean};
    if (color) {
        if (!colorHex(color)) throw new Error("Choose one of Todoist’s project colors.");
        args.color = color;
    }
    if (parentId) {
        var parent = Model.byId(projectList)[String(parentId)];
        if (!parent || parent.inbox_project) throw new Error("That parent project is no longer available. Choose another.");
        args.parent_id = String(parent.id);
    }
    return args;
}
