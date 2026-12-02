import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    property string activeSubTab: "week" // "week" | "exams"
    signal openAddSlot()
    signal openPortals()
    signal openCourseDetails(string courseId)

    property bool showWeekend: false
    property int weekOffset: 0

    readonly property date currentBackendDate: {
        var iso = backend.currentDateIso;
        var d = Date.fromLocaleString(Qt.locale("C"), iso, "yyyy-MM-dd");
        return isNaN(d.getTime()) ? new Date() : d;
    }
    readonly property int todayDow: currentBackendDate.getDay() === 0 ? 7 : currentBackendDate.getDay()
    readonly property int hourHeight: 54

    readonly property var weekSlots: {
        var _dep = backend.timetableSlots;
        return backend.slotsForWeek(weekMondayIso());
    }
    readonly property int visibleWeekSlotCount: {
        var count = 0;
        for (var i = 0; i < weekSlots.length; i++) {
            if (showWeekend || weekSlots[i].dayOfWeek <= 5)
                count++;
        }
        return count;
    }
    readonly property int hiddenWeekendSlotCount: {
        if (showWeekend) return 0;
        var count = 0;
        for (var i = 0; i < weekSlots.length; i++) {
            if (weekSlots[i].dayOfWeek > 5)
                count++;
        }
        return count;
    }
    readonly property int startHour: {
        var m = 8;
        for (var i = 0; i < weekSlots.length; i++) {
            if (showWeekend || weekSlots[i].dayOfWeek <= 5) {
                var h = Math.floor(timeToMinutes(weekSlots[i].startTime) / 60);
                if (h < m) m = h;
            }
        }
        return Math.max(0, m);
    }
    readonly property int endHour: {
        var m = 20;
        for (var i = 0; i < weekSlots.length; i++) {
            if (showWeekend || weekSlots[i].dayOfWeek <= 5) {
                var eMin = timeToMinutes(weekSlots[i].endTime);
                var h = Math.ceil(eMin / 60) - 1;
                if (h > m) m = h;
            }
        }
        return Math.min(23, m);
    }

    function weekMonday() {
        var now = currentBackendDate;
        var d = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        var day = d.getDay();
        var diff = day === 0 ? -6 : (1 - day);
        d.setDate(d.getDate() + diff + weekOffset * 7);
        return d;
    }

    function weekMondayIso() {
        return Qt.formatDate(weekMonday(), "yyyy-MM-dd");
    }

    function weekTitle() {
        var mon = weekMonday();
        return qsTr("Week of %1").arg(Qt.formatDate(mon, "MMM d"));
    }

    readonly property var daysModel: {
        var mon = weekMonday();
        var count = showWeekend ? 7 : 5;
        var names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
        var out = [];
        for (var i = 0; i < count; i++) {
            var dt = new Date(mon.getFullYear(), mon.getMonth(), mon.getDate() + i);
            out.push({ dow: i + 1, label: names[i] + " " + dt.getDate(), dateIso: Qt.formatDate(dt, "yyyy-MM-dd") });
        }
        return out;
    }

    function timeToMinutes(hhmm) {
        var parts = String(hhmm || "09:00").split(":");
        var h = parseInt(parts[0], 10);
        if (isNaN(h)) h = 9;
        var m = parseInt(parts[1], 10);
        if (isNaN(m)) m = 0;
        return h * 60 + m;
    }

    // Computes non-overlapping column layout for slots on a given day using reactive weekSlots
    function positionedSlotsForDay(dow) {
        var list = [];
        for (var i = 0; i < root.weekSlots.length; i++) {
            var s = root.weekSlots[i];
            if (s.dayOfWeek !== dow) continue;
            var sMin = timeToMinutes(s.startTime);
            var eMin = Math.max(sMin + 30, timeToMinutes(s.endTime));
            list.push({ slot: s, startMin: sMin, endMin: eMin, col: 0, cols: 1 });
        }
        list.sort(function(a, b) {
            if (a.startMin !== b.startMin) return a.startMin - b.startMin;
            return a.endMin - b.endMin;
        });

        // Assign columns for overlapping slots
        for (var idx = 0; idx < list.length; idx++) {
            var overlapGroup = [list[idx]];
            var maxEnd = list[idx].endMin;
            for (var j = idx + 1; j < list.length; j++) {
                if (list[j].startMin < maxEnd) {
                    overlapGroup.push(list[j]);
                    maxEnd = Math.max(maxEnd, list[j].endMin);
                } else {
                    break;
                }
            }
            if (overlapGroup.length > 1) {
                for (var k = 0; k < overlapGroup.length; k++) {
                    overlapGroup[k].col = k;
                    overlapGroup[k].cols = overlapGroup.length;
                }
                idx += overlapGroup.length - 1;
            }
        }
        return list;
    }

    function examItems() {
        var out = [];
        for (var i = 0; i < backend.tasks.length; i++) {
            var t = backend.tasks[i];
            if (t.kind === "Exam")
                out.push(t);
        }
        return out;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: win.uiPad
        spacing: 20

        // Top Header + Ghost Actions
        GridLayout {
            Layout.fillWidth: true
            columns: width >= 850 ? 2 : 1
            columnSpacing: 16
            rowSpacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 4
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: root.activeSubTab === "exams" ? qsTr("Exams") : root.weekTitle()
                    color: win.inkPrimary
                    font.family: win.uiFont
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: backend.sicsrBatches.length > 0
                          ? qsTr("Synced campus timetable · Batch %1").arg(backend.sicsrBatches.join(", "))
                          : qsTr("Weekly schedule & exam timetable")
                    color: win.inkMuted
                    font.family: win.uiFont
                    font.pixelSize: 12
                }
            }

            Flow {
                objectName: "timetableToolbar"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: 12
                RowLayout {
                    visible: root.activeSubTab === "week"
                    spacing: 4
                    BrutalButton { text: "‹"; flat: true; implicitWidth: 28; leftPadding: 0; rightPadding: 0; onClicked: root.weekOffset -= 1 }
                    BrutalButton { text: qsTr("Today"); flat: true; active: root.weekOffset === 0; onClicked: root.weekOffset = 0 }
                    BrutalButton { text: "›"; flat: true; implicitWidth: 28; leftPadding: 0; rightPadding: 0; onClicked: root.weekOffset += 1 }
                }
                BrutalButton {
                    visible: root.activeSubTab === "week"
                    text: root.hiddenWeekendSlotCount > 0
                          ? qsTr("Show weekend (%1)").arg(root.hiddenWeekendSlotCount)
                          : (root.showWeekend ? qsTr("Hide weekend") : qsTr("Show weekend"))
                    flat: true
                    active: root.showWeekend || root.hiddenWeekendSlotCount > 0
                    onClicked: root.showWeekend = !root.showWeekend
                }
                BrutalButton {
                    text: qsTr("Import .ics")
                    flat: false
                    onClicked: backend.pickAndImportIcs()
                }
                BrutalButton {
                    text: backend.busy ? qsTr("Syncing...") : qsTr("↻ Sync")
                    flat: true
                    enabled: !backend.busy
                    onClicked: backend.sicsrBatches.length > 0 ? backend.syncSicsrTimetable() : root.openPortals()
                }
                BrutalButton {
                    text: qsTr("+ Slot")
                    onClicked: root.openAddSlot()
                }
            }
        }

        // =====================================================================
        // SUB-TAB 1: TIME-AXIS WEEKLY GRID
        // =====================================================================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.activeSubTab === "week"
            spacing: 0

            RowLayout {
                objectName: "timetableDayHeader"
                Layout.fillWidth: true
                Layout.minimumHeight: 34
                Layout.preferredHeight: 34
                Layout.maximumHeight: 34
                spacing: 0

                Item { Layout.preferredWidth: 54; Layout.fillHeight: true }

                Repeater {
                    model: root.daysModel
                    delegate: Item {
                        required property var modelData
                        readonly property bool isToday: modelData.dateIso === backend.currentDateIso
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: isToday ? win.inkPrimary : win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                            font.weight: isToday ? Font.DemiBold : Font.Normal
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.minimumHeight: 1
                Layout.preferredHeight: 1
                Layout.maximumHeight: 1
                color: "#262626"
            }

            // Scrollable Hour Grid (contentHeight + implicitHeight wired for Qt 6 ScrollView)
            Item {
                objectName: "timetableGridViewport"
                Layout.fillWidth: true
                Layout.fillHeight: true

                ScrollView {
                    id: gridScroll
                    anchors.fill: parent
                    contentWidth: availableWidth
                    contentHeight: gridCanvas.implicitHeight
                    clip: true
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    ScrollBar.vertical.policy: ScrollBar.AsNeeded

                    Item {
                        id: gridCanvas
                        width: gridScroll.availableWidth
                        implicitWidth: gridScroll.availableWidth
                        implicitHeight: (root.endHour - root.startHour + 1) * root.hourHeight + 16
                        height: implicitHeight

                        // Hourly Horizontal Lines + Left Time Ruler
                        Repeater {
                            model: root.endHour - root.startHour + 1
                            delegate: Item {
                                required property int index
                                readonly property int hr: root.startHour + index
                                y: 8 + index * root.hourHeight
                                width: gridCanvas.width
                                height: root.hourHeight

                                Text {
                                    x: 0
                                    y: -6
                                    width: 44
                                    horizontalAlignment: Text.AlignRight
                                    text: (hr < 10 ? "0" : "") + hr + ":00"
                                    color: win.inkMuted
                                    font.family: win.monoFont
                                    font.pixelSize: 10
                                }
                                Rectangle {
                                    x: 54
                                    y: 0
                                    width: Math.max(0, gridCanvas.width - 54)
                                    height: 1
                                    color: "#18181D"
                                }
                            }
                        }

                        // 1px Current-Time "Now" Line across Grid
                        Rectangle {
                            readonly property int nowMin: backend.currentMinuteOfDay
                            visible: root.weekOffset === 0 && nowMin >= root.startHour * 60 && nowMin <= (root.endHour + 1) * 60
                            x: 54
                            y: 8 + ((nowMin - root.startHour * 60) / 60.0) * root.hourHeight
                            width: Math.max(0, gridCanvas.width - 54)
                            height: 1
                            color: win.inkSafe
                            z: 10
                            Rectangle {
                                width: 6
                                height: 6
                                radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                x: -3
                                color: win.inkSafe
                            }
                        }

                        // Day Columns + Positioned Slot Cards
                        Row {
                            x: 54
                            y: 8
                            width: Math.max(0, gridCanvas.width - 54)
                            height: gridCanvas.height - 8

                        Repeater {
                            model: root.daysModel
                            delegate: Item {
                                required property var modelData
                                width: parent.width / Math.max(1, root.daysModel.length)
                                height: parent.height

                                // Vertical Day Divider
                                Rectangle {
                                    x: 0
                                    width: 1
                                    height: parent.height
                                    color: "#18181D"
                                }

                                Repeater {
                                    model: root.positionedSlotsForDay(modelData.dow)
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property var s: modelData.slot
                                        readonly property bool isExam: String(s.kindLabel || "").toLowerCase().indexOf("exam") !== -1
                                        readonly property bool isStudyBlock: (s.dateIso && s.dateIso.length > 0) || s.kind === "Study"
                                        readonly property real minOffset: Math.max(0, modelData.startMin - root.startHour * 60)
                                        readonly property real durMin: Math.max(40, modelData.endMin - modelData.startMin)
                                        readonly property real colW: (parent.width - 8) / Math.max(1, modelData.cols)

                                        x: 4 + modelData.col * colW
                                        y: (minOffset / 60.0) * root.hourHeight + 2
                                        width: Math.max(40, colW - 4)
                                        height: Math.max(46, (durMin / 60.0) * root.hourHeight - 4)
                                        radius: 8
                                        color: isStudyBlock ? "#131820" : (cardHover.hovered ? "#1B1B21" : win.bgCard)
                                        border.width: 1
                                        border.color: s.isNow ? win.inkSafe : (isExam ? "#785332" : (isStudyBlock ? win.activeAccent : (cardHover.hovered ? win.ruleStrong : win.ruleColor)))
                                        clip: true
                                        HoverHandler { id: cardHover }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 9
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                Rectangle {
                                                    width: 6
                                                    height: 6
                                                    radius: 3
                                                    color: isExam ? win.inkDanger : (s.courseColor || "#60A5FA")
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: s.courseCode + (isExam ? " · Exam" : "")
                                                    color: win.inkPrimary
                                                    font.family: win.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    visible: cardHover.hovered
                                                    text: "×"
                                                    color: win.inkMuted
                                                    font.pixelSize: 12
                                                    TapHandler { onTapped: backend.deleteSlot(s.id) }
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: backend.formatClockTime(s.startTime) + "–" + backend.formatClockTime(s.endTime)
                                                      + (s.room ? " · " + s.room : "")
                                                color: win.inkMuted
                                                font.family: win.monoFont
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                        }

                                        TapHandler { onTapped: root.openCourseDetails(s.courseId) }
                                        ToolTip.visible: cardHover.hovered
                                        ToolTip.delay: 350
                                        ToolTip.text: (s.courseName || s.courseCode) + "\n"
                                                    + backend.formatClockTime(s.startTime) + "–" + backend.formatClockTime(s.endTime)
                                                    + (s.room ? " · " + s.room : "")
                                    }
                                }
                            }
                        }
                    }
                }

                // Clear Empty State / Weekend Hint when Week Grid has 0 visible weekday slots
                Rectangle {
                    visible: root.visibleWeekSlotCount === 0
                    anchors.centerIn: parent
                    width: Math.min(420, parent.width - 48)
                    implicitHeight: ttEmptyCol.implicitHeight + 36
                    radius: 12
                    color: "#EB111115"
                    border.width: 1
                    border.color: win.ruleStrong
                    z: 15

                    ColumnLayout {
                        id: ttEmptyCol
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 10

                        Text {
                            Layout.fillWidth: true
                            text: root.hiddenWeekendSlotCount > 0
                                  ? qsTr("No weekday classes — %n class(es) on weekend", "", root.hiddenWeekendSlotCount)
                                  : qsTr("No classes scheduled for this week")
                            color: win.inkPrimary
                            font.family: win.uiFont
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            wrapMode: Text.WordWrap
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.hiddenWeekendSlotCount > 0
                                  ? qsTr("Toggle weekend columns to inspect Saturday and Sunday bookings.")
                                  : qsTr("Import an .ics calendar, connect an available campus timetable in Settings, or add a class slot.")
                            color: win.inkSecondary
                            font.family: win.uiFont
                            font.pixelSize: 12
                            lineHeight: 1.45
                            wrapMode: Text.WordWrap
                        }
                        RowLayout {
                            Layout.topMargin: 4
                            spacing: 8
                            AccentButton {
                                visible: root.hiddenWeekendSlotCount > 0
                                text: qsTr("Show Weekend")
                                onClicked: root.showWeekend = true
                            }
                            AccentButton {
                                visible: root.hiddenWeekendSlotCount === 0 && backend.sicsrBatches.length > 0
                                text: qsTr("↻ Sync Campus")
                                onClicked: backend.syncSicsrTimetable()
                            }
                            BrutalButton {
                                visible: root.hiddenWeekendSlotCount === 0
                                text: qsTr("+ Add Slot")
                                onClicked: root.openAddSlot()
                            }
                            BrutalButton {
                                visible: backend.isEmpty
                                text: qsTr("Load Sample")
                                flat: true
                                onClicked: backend.loadSampleSemester()
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // SUB-TAB 2: EXAMS LIST
        // =====================================================================
        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.activeSubTab === "exams"
            contentWidth: availableWidth
            clip: true

            ColumnLayout {
                width: parent.width
                spacing: 0

                readonly property var exams: root.examItems()

                Text {
                    visible: parent.exams.length === 0
                    Layout.topMargin: 24
                    text: qsTr("No exams scheduled yet. Sync your campus timetable or add an exam deadline.")
                    color: win.inkMuted
                    font.family: win.uiFont
                    font.pixelSize: 13
                }

                Repeater {
                    model: parent.exams
                    delegate: Item {
                        required property var modelData
                        Layout.fillWidth: true
                        height: 62
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                        RowLayout {
                            anchors.fill: parent
                            spacing: 14

                            Rectangle {
                                width: 6
                                height: 6
                                radius: 3
                                color: modelData.completed ? win.inkSafe : win.inkDanger
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 14
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.courseCode + " · " + Math.round(modelData.syllabusPercent || 0) + "% syl · "
                                          + (modelData.dueFlashcards || 0) + " due cards · "
                                          + (modelData.pastPaperCount || 0) + " papers"
                                          + (modelData.notes ? " · " + modelData.notes : "")
                                    color: win.inkMuted
                                    font.family: win.uiFont
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }
                            BrutalButton {
                                visible: !modelData.completed
                                text: qsTr("▶ Focus")
                                flat: true
                                implicitHeight: 28
                                onClicked: backend.startFocusForCourse(modelData.courseId, -1, modelData.id)
                            }
                            Text {
                                text: modelData.dueLabel
                                color: modelData.overdue ? win.inkDanger : win.inkWarn
                                font.family: win.monoFont
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }
        }
    }
}
}
