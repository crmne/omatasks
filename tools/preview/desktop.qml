// Renders OmaTasks on a made-up desktop for the README and marketplace
// images, with the sample service: a fictional account, and every network
// entry point replaced. The desktop is a full-screen layer holding the
// theme's wallpaper and a stand-in for the Omarchy bar, with the real bar
// widget in it; its panel opens beneath it as on a real bar. Neither
// surface takes the keyboard. Run by tools/render-preview, which sets the
// device scale.
//
// TODOIST_PREVIEW_SHOTS lists the shots:
//   panel      the desktop and, separately, the panel open on Today
//   quick-add  the desktop with the Quick Add card in the middle
import QtQuick
import QtQuick.Controls as C
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "plugin" as Plugin
import "plugin/ui" as Tasks

ShellRoot {
    id: shell

    readonly property string outDir: Quickshell.env("TODOIST_PREVIEW_OUT")
    readonly property string wallpaper: Quickshell.env("TODOIST_PREVIEW_WALLPAPER") || ""
    // How much of the desktop's right side an image keeps, in logical
    // pixels; 0 for all of it. The bar's left side and clock are laid out in
    // that part, so the crop reads as a whole bar.
    readonly property real viewWidth: Number(Quickshell.env("TODOIST_PREVIEW_VIEW_WIDTH") || 0)
    readonly property var shots: String(Quickshell.env("TODOIST_PREVIEW_SHOTS") || "panel,quick-add").split(",")

    SampleService { id: service }

    // ---- Stand-in for the bar the widget sits in.
    QtObject {
        id: fakeBar
        property string position: "top"
        property bool vertical: false
        property int barSize: Style.bar.sizeHorizontal
        property var activePopout: null
        property var clickTargets: []
        property color barForeground: Commons.Color.foreground
        property color foreground: Commons.Color.foreground
        property color background: Commons.Color.background
        property color urgent: Commons.Color.urgent
        property bool foregroundAnimationEnabled: false
        property bool transparent: false
        property string fontFamily: Style.font.family
        property var shell: QtObject {
            property var barConfig: null
            property var pluginRegistry: null
            function serviceFor(id) { return service; }
            function updateEntryInline(id, entry) { return true; }
            function summon(id, payload) {}
            function hide(id) {}
        }
        function run(command) {}
        function requestPopout(key) { activePopout = key; }
        function releasePopout(key) { if (activePopout === key) activePopout = null; }
        function targetBelongsToWindow(target, window) { return false; }
        function switchPanelFrom(item, direction) { return false; }
        function setCenterHoverRevealSuppressed(value) {}
    }

    // A glyph in the bar, drawn the way Omarchy's status icons are.
    component BarGlyph: Text {
        property bool dim: false
        textFormat: Text.PlainText
        width: Style.bar.iconSlot
        height: fakeBar.barSize
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: Commons.Color.foreground
        opacity: dim ? 0.5 : 1
        font.family: Style.font.family
        font.pixelSize: Style.bar.iconFont
    }

    PanelWindow {
        id: desktop
        anchors { top: true; left: true; right: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        color: Commons.Color.background
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "omatasks-preview"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Item {
            id: desktopContent
            anchors.fill: parent

            Image {
                anchors.fill: parent
                source: shell.wallpaper ? "file://" + shell.wallpaper : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: false
                smooth: true
                mipmap: true
            }

            Rectangle {
                id: barStrip
                readonly property real viewLeft: shell.viewWidth > 0 ? Math.max(0, width - shell.viewWidth) : 0
                anchors { top: parent.top; left: parent.left; right: parent.right }
                height: fakeBar.barSize
                color: Commons.Color.background

                Row {
                    x: barStrip.viewLeft + Style.space(4)
                    anchors.verticalCenter: parent.verticalCenter
                    BarGlyph { text: "\ue900"; font.family: "omarchy" }
                    Repeater {
                        model: 5
                        BarGlyph {
                            required property int index
                            width: Style.space(20)
                            text: index === 0 ? "󱓻" : String(index + 1)
                            dim: index > 2
                        }
                    }
                }

                // The bar's sections name their region, as Omarchy's do, so
                // the widget can tell how much room its task name has.
                Text {
                    property string region: "center"
                    property var entry: null
                    x: Math.round(barStrip.viewLeft + (barStrip.width - barStrip.viewLeft - width) / 2)
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Tuesday 09:00"
                    textFormat: Text.PlainText
                    color: Commons.Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                }

                Row {
                    property string region: "right"
                    property var entries: []
                    anchors { right: parent.right; rightMargin: Style.space(4); top: parent.top; bottom: parent.bottom }
                    spacing: Style.space(6)

                    Plugin.BarWidget {
                        id: widget
                        height: parent.height
                        bar: fakeBar
                        settings: ({ id: "crmne.todoist" })
                    }

                    Row {
                        height: parent.height
                        BarGlyph { text: "󰂯" }
                        BarGlyph { text: "󰕾" }
                        BarGlyph { text: "󰖩" }
                        BarGlyph { text: "" }
                    }
                }
            }

            // QuickAdd.qml's card, as its overlay draws it in the middle of
            // the screen. The overlay itself takes the keyboard, so the
            // preview draws its card here instead.
            Rectangle {
                id: quickCard
                visible: false
                anchors.centerIn: parent
                width: Math.min(Style.space(460), parent.width - Style.space(32))
                height: Math.min(composer.implicitHeight + Style.space(36), parent.height - Style.space(32))
                color: Commons.Color.popups.background
                border.color: Commons.Color.popups.border; border.width: 1; radius: Style.cornerRadius
                C.ScrollView {
                    anchors.fill: parent
                    anchors.margins: Style.space(18)
                    contentWidth: availableWidth
                    clip: true
                    Tasks.Composer {
                        id: composer
                        width: parent.width
                        service: service
                        text: "Plan the launch tomorrow at 10am p2 #Studio @next"
                    }
                }
            }
        }
    }

    function findByObjectName(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        var kids = item.data || item.children || [];
        for (var i = 0; i < kids.length; i++) {
            var found = findByObjectName(kids[i], name);
            if (found) return found;
        }
        return null;
    }

    // The panel's card: the bordered surface the task list sits in.
    function cardItem() {
        var card = taskList;
        while (card && card.borderSpec === undefined) card = card.parent;
        return card;
    }
    property var panel: null
    property var taskList: null

    function grab(item, name, next) {
        item.grabToImage(function(result) {
            result.saveToFile(shell.outDir + "/" + name + ".png");
            next();
        });
    }

    function geometry(name, item) {
        var origin = desktopContent.mapToGlobal(0, 0);
        var g = item.mapToGlobal(0, 0);
        console.log("TODOIST-GEOMETRY " + JSON.stringify({
            name: name, x: g.x - origin.x, y: g.y - origin.y, width: item.width, height: item.height,
            desktop: { width: desktop.width, height: desktop.height }, bar: { height: barStrip.height }
        }));
    }

    property int shot: -1
    function nextShot() {
        shot++;
        if (shot >= shots.length) { widget.close(); Qt.quit(); return; }
        var kind = shots[shot];
        if (kind === "panel") {
            quickCard.visible = false;
            // Yielding keeps the panel off the keyboard and lets the pointer
            // through; it changes nothing that is drawn.
            panel = findByObjectName(widget, "taskPanel");
            panel.yielding = true;
            widget.open();
        } else {
            widget.close();
            quickCard.visible = true;
            composer.closePicker();
        }
        settle.start();
    }
    function capture() {
        var kind = shots[shot];
        if (kind === "panel") {
            if (!taskList) taskList = findByTaskList(panel);
            var card = cardItem();
            if (!card || card.height < 100) { settle.start(); return; }
            geometry("panel-card", card);
            geometry("panel-widget", widget);
            grab(desktopContent, "panel", function() { grab(card, "panel-card", shell.nextShot); });
        } else {
            geometry("quick-add-card", quickCard);
            geometry("quick-add-widget", widget);
            grab(desktopContent, "quick-add", shell.nextShot);
        }
    }
    function findByTaskList(item) {
        if (!item) return null;
        if (item.viewTabs !== undefined && item.service !== undefined) return item;
        var kids = item.data || item.children || [];
        for (var i = 0; i < kids.length; i++) {
            var found = findByTaskList(kids[i]);
            if (found) return found;
        }
        return null;
    }

    Timer { id: settle; interval: 900; onTriggered: shell.capture() }
    Timer { interval: 1200; running: true; onTriggered: shell.nextShot() }
}
