import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Popup {
    id: palette
    parent: Overlay.overlay
    modal: true
    focus: true
    width: Math.min(560, parent ? parent.width - 28 : 560)
    height: Math.min(460, parent ? parent.height - 28 : 460)
    padding: 0
    enter: Transition {}
    exit: Transition {}
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    Overlay.modal: Rectangle { color: "#A8000000" }

    signal navigateTab(int tabIdx)
    signal navigateStudioMode(string mode)
    signal navigateCourse(string courseId)
    signal navigatePortal(string serviceKey)
    signal openPdf(string path, string title, string courseId)
    signal openSettings()
    signal openSettingsProfile()
    signal openQuickAdd(string mode)
    signal openBluDrawer()
    signal syncAttendance()
    signal extractSyllabus()

    onOpened: {
        cachedEntries = buildCommandEntries();
        queryField.text = "";
        selectedIndex = 0;
        queryField.forceActiveFocus();
    }

    property int selectedIndex: 0
    property var cachedEntries: []

    function buildCommandEntries() {
        var list = [
            { kind: "TAB", label: qsTr("Go to Today Cockpit"), sub: "1", action: "tab:0" },
            { kind: "TAB", label: qsTr("Go to Weekly Timetable"), sub: "2", action: "tab:1" },
            { kind: "TAB", label: qsTr("Go to Courses & Syllabus"), sub: "3", action: "tab:2" },
            { kind: "TAB", label: qsTr("Go to Markdown Notes"), sub: "4", action: "studio:notes" },
            { kind: "TAB", label: qsTr("Go to College Links"), sub: "5", action: "tab:4" },
            { kind: "TAB", label: qsTr("Go to Blu AI Teacher & Optimizer"), sub: "6", action: "tab:5" },
            { kind: "ACTION", label: qsTr("Ask Blu AI Quick Drawer"), sub: "B", action: "blu-drawer" },
            { kind: "ACTION", label: qsTr("Sync Official Moodle"), sub: "LMS", action: "sync-attendance" },
            { kind: "STUDIO", label: qsTr("Open PDF + Notes Side-by-Side"), sub: "SPLIT", action: "studio:split" },
            { kind: "STUDIO", label: qsTr("Review Markdown Flashcards"), sub: backend.dueFlashcardCount + " DUE", action: "studio:flashcards" },
            { kind: "STUDIO", label: qsTr("Open Focus Study Analytics"), sub: "STATS", action: "studio:analytics" },
            { kind: "PORTAL", label: qsTr("Open Moodle in Browser"), sub: "M", action: "portal:moodle" },
            { kind: "PORTAL", label: qsTr("Open Gmail in Browser"), sub: "E", action: "portal:gmail" },
            { kind: "PORTAL", label: qsTr("Open Google Classroom"), sub: "LINK", action: "portal:classroom" },
            { kind: "PORTAL", label: qsTr("Open Google Drive"), sub: "LINK", action: "portal:drive" },
            { kind: "PORTAL", label: qsTr("Open Google Docs"), sub: "LINK", action: "portal:docs" },
            { kind: "PORTAL", label: qsTr("Open Google Calendar"), sub: "LINK", action: "portal:calendar" },
            { kind: "ACTION", label: qsTr("Start / Pause Focus Timer"), sub: "F", action: "focus" },
            { kind: "ACTION", label: qsTr("Sync SICSR Timetable"), sub: "MRBS", action: "sync-sicsr" },
            { kind: "ACTION", label: qsTr("Test Study Alarm Chime"), sub: "ALARM", action: "test-alarm" },
            { kind: "ACTION", label: qsTr("Toggle Monochrome Theme Mode"), sub: "THEME", action: "toggle-mono" },
            { kind: "ACTION", label: qsTr("Export Semester Backup (JSON)"), sub: "BACKUP", action: "export-backup" },
            { kind: "ACTION", label: qsTr("Add Task / Deadline"), sub: "N", action: "add:task" },
            { kind: "ACTION", label: qsTr("Open Settings"), sub: "P", action: "settings" },
            { kind: "ACTION", label: qsTr("Edit Student Profile"), sub: "PROFILE", action: "settings:profile" }
        ];

        for (var i = 0; i < backend.courses.length; i++) {
            var c = backend.courses[i];
            list.push({ kind: "COURSE", label: c.code + " — " + c.name, sub: Math.round(c.attendancePercent) + "%", action: "course:" + c.id });
        }
        for (var tIdx = 0; tIdx < backend.tasks.length; tIdx++) {
            var t = backend.tasks[tIdx];
            if (!t.completed)
                list.push({ kind: "TASK", label: "Toggle Done: " + t.title, sub: (t.courseCode || "") + " · " + t.dueLabel, action: "task:" + t.id });
        }
        for (var nIdx = 0; nIdx < backend.notes.length; nIdx++) {
            var n = backend.notes[nIdx];
            list.push({ kind: "NOTE", label: n.title, sub: n.courseCode || qsTr("General"), action: "studio:notes" });
        }
        for (var j = 0; j < backend.documents.length; j++) {
            var d = backend.documents[j];
            if (d.isPdf && d.exists)
                list.push({ kind: "PDF", label: d.title, sub: d.courseCode + " · " + d.folder, action: "pdf:" + d.id });
        }
        return list;
    }

    function filteredEntries() {
        var q = queryField.text.trim().toLowerCase();
        var all = cachedEntries.length > 0 ? cachedEntries : buildCommandEntries();
        if (q.length === 0)
            return all.slice(0, 14);
        var tokens = q.split(/\s+/);
        var out = [];
        for (var i = 0; i < all.length; i++) {
            var item = all[i];
            var hay = (item.label + " " + item.kind + " " + item.sub).toLowerCase();
            var match = true;
            for (var k = 0; k < tokens.length; k++) {
                if (hay.indexOf(tokens[k]) === -1) { match = false; break; }
            }
            if (match) out.push(item);
        }
        return out.slice(0, 14);
    }

    function executeAction(act) {
        close();
        if (act.indexOf("tab:") === 0) {
            navigateTab(parseInt(act.slice(4)));
        } else if (act.indexOf("studio:") === 0) {
            navigateStudioMode(act.slice(7));
        } else if (act.indexOf("portal:") === 0) {
            navigatePortal(act.slice(7));
        } else if (act.indexOf("course:") === 0) {
            navigateCourse(act.slice(7));
        } else if (act.indexOf("task:") === 0) {
            backend.toggleTask(act.slice(5));
        } else if (act.indexOf("pdf:") === 0) {
            var docId = act.slice(4);
            for (var i = 0; i < backend.documents.length; i++) {
                var d = backend.documents[i];
                if (d.id === docId) {
                    openPdf(d.pathOrUrl, d.title, d.courseId);
                    break;
                }
            }
        } else if (act === "focus") {
            backend.startPauseFocus();
        } else if (act === "sync-sicsr") {
            backend.syncSicsrTimetable();
        } else if (act === "test-alarm") {
            backend.triggerTestAlarm();
        } else if (act === "toggle-mono") {
            backend.monochromeMode = !backend.monochromeMode;
        } else if (act === "export-backup") {
            backend.pickAndExportData();
        } else if (act === "blu-drawer") {
            openBluDrawer();
        } else if (act === "sync-attendance") {
            syncAttendance();
        } else if (act === "extract-syllabus") {
            extractSyllabus();
        } else if (act.indexOf("add:") === 0) {
            openQuickAdd(act.slice(4));
        } else if (act === "settings") {
            openSettings();
        } else if (act === "settings:profile") {
            openSettingsProfile();
        }
    }

    background: Rectangle {
        color: win.bgCard
        border.color: win.ruleStrong
        border.width: 1
        radius: 12
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            height: 48
            color: win.bgVoid
            radius: 10
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 10
                color: win.bgVoid
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: win.ruleColor
            }
            Text {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                verticalAlignment: Text.AlignVCenter
                visible: queryField.text.length === 0
                text: qsTr("Jump to course, PDF, Moodle, Gmail, flashcards, or action...")
                font.family: win.uiFont
                font.pixelSize: 13
                color: win.inkMuted
                elide: Text.ElideRight
            }
            TextInput {
                id: queryField
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                verticalAlignment: TextInput.AlignVCenter
                font.family: win.uiFont
                font.pixelSize: 13
                color: win.inkPrimary
                selectByMouse: true
                clip: true
                onTextChanged: palette.selectedIndex = 0
                Keys.onDownPressed: {
                    var list = palette.filteredEntries();
                    if (list.length > 0) {
                        palette.selectedIndex = (palette.selectedIndex + 1) % list.length;
                        paletteList.positionViewAtIndex(palette.selectedIndex, ListView.Contain);
                    }
                }
                Keys.onUpPressed: {
                    var list = palette.filteredEntries();
                    if (list.length > 0) {
                        palette.selectedIndex = (palette.selectedIndex - 1 + list.length) % list.length;
                        paletteList.positionViewAtIndex(palette.selectedIndex, ListView.Contain);
                    }
                }
                Keys.onPressed: function(ev) {
                    if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_N) {
                        var l1 = palette.filteredEntries();
                        if (l1.length > 0) {
                            palette.selectedIndex = (palette.selectedIndex + 1) % l1.length;
                            paletteList.positionViewAtIndex(palette.selectedIndex, ListView.Contain);
                        }
                        ev.accepted = true;
                    } else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_P) {
                        var l2 = palette.filteredEntries();
                        if (l2.length > 0) {
                            palette.selectedIndex = (palette.selectedIndex - 1 + l2.length) % l2.length;
                            paletteList.positionViewAtIndex(palette.selectedIndex, ListView.Contain);
                        }
                        ev.accepted = true;
                    }
                }
                Keys.onReturnPressed: {
                    var list = palette.filteredEntries();
                    if (palette.selectedIndex >= 0 && palette.selectedIndex < list.length)
                        palette.executeAction(list[palette.selectedIndex].action);
                }
            }
        }

        ListView {
            id: paletteList
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 6
            clip: true
            model: palette.filteredEntries()
            delegate: Rectangle {
                required property var modelData
                required property int index
                readonly property bool selected: index === palette.selectedIndex
                width: ListView.view.width
                height: 40
                radius: 8
                color: selected ? win.bgCardHover : "transparent"

                Rectangle {
                    visible: selected
                    width: 3
                    height: 18
                    radius: 2
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    color: win.activeAccent
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12
                    Text {
                        Layout.preferredWidth: 56
                        text: modelData.kind
                        color: win.activeAccent
                        font.family: win.monoFont
                        font.pixelSize: 10
                        font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.label
                        color: win.inkPrimary
                        font.family: win.uiFont
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                    Text {
                        text: modelData.sub
                        color: win.inkMuted
                        font.family: win.monoFont
                        font.pixelSize: 11
                    }
                }
                TapHandler { onTapped: palette.executeAction(modelData.action) }
            }
        }
    }
}
