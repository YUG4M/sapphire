import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    property string activeSubTab: "overview" // "overview" | "deadlines" | "mail"
    signal subTabSelected(string tab)
    signal openAddTask()
    signal openAddCourse()
    signal openCourseDetails(string courseId)
    signal openPortalUrl(string url, string serviceKey)
    signal openSettings()
    signal openAnalytics()
    signal openBlu()
    signal syncMoodleAttendance()

    property string leftMode: "attendance" // "attendance" | "alarms"
    property string taskFilter: "Open"     // "Open" | "Done" | "All"
    property string selectedMailId: ""

    function findCourseById(cid) {
        for (var i = 0; i < backend.courses.length; i++) {
            if (backend.courses[i].id === cid)
                return backend.courses[i];
        }
        return null;
    }

    function nextSlotObj() {
        for (var i = 0; i < backend.todaySlots.length; i++) {
            if (backend.todaySlots[i].id === backend.nextSlotId)
                return backend.todaySlots[i];
        }
        return backend.todaySlots.length > 0 ? backend.todaySlots[0] : null;
    }

    function markedTodayCount() {
        var c = 0;
        for (var i = 0; i < backend.todaySlots.length; i++) {
            var st = backend.todaySlots[i].todayStatus;
            if (st === "present" || st === "absent" || st === "cancelled")
                c++;
        }
        return c;
    }

    function filteredTasks(limit) {
        var out = [];
        for (var i = 0; i < backend.tasks.length; i++) {
            var t = backend.tasks[i];
            if (taskFilter === "Open" && t.completed) continue;
            if (taskFilter === "Done" && !t.completed) continue;
            out.push(t);
            if (limit > 0 && out.length >= limit) break;
        }
        return out;
    }

    function openTasksLimited(limit) {
        var out = [];
        for (var i = 0; i < backend.tasks.length; i++) {
            if (!backend.tasks[i].completed) {
                out.push(backend.tasks[i]);
                if (limit > 0 && out.length >= limit) break;
            }
        }
        return out;
    }

    function topCourses(limit) {
        var sel = [];
        var rest = [];
        for (var i = 0; i < backend.courses.length; i++) {
            if (backend.courses[i].selected) sel.push(backend.courses[i]);
            else rest.push(backend.courses[i]);
        }
        var combined = sel.concat(rest);
        return combined.slice(0, limit);
    }

    function activeMailObj() {
        if (backend.mailItems.length === 0) return null;
        for (var i = 0; i < backend.mailItems.length; i++) {
            if (backend.mailItems[i].id === selectedMailId)
                return backend.mailItems[i];
        }
        return backend.mailItems[0];
    }

    function quickCourseChoices() {
        var out = [{ id: "", label: qsTr("General") }];
        for (var i = 0; i < backend.courses.length; i++)
            out.push({ id: backend.courses[i].id, label: backend.courses[i].code });
        return out;
    }

    // Empty / Onboarding State
    Item {
        anchors.fill: parent
        visible: backend.isEmpty && backend.mailItems.length === 0

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(500, parent.width - 64)
            height: emptyCol.implicitHeight + 56
            radius: 12
            color: win.bgCard
            border.width: 1
            border.color: win.ruleColor

            ColumnLayout {
                id: emptyCol
                anchors.centerIn: parent
                width: parent.width - 56
                spacing: 16

                Text {
                    text: qsTr("Welcome to Sapphire")
                    color: win.inkPrimary
                    font.family: win.uiFont
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: win.inkSecondary
                    font.family: win.uiFont
                    font.pixelSize: 13
                    lineHeight: 1.5
                    text: qsTr("Connect Moodle or Google in Settings to sync classes, calendar, coursework, and attendance when your Moodle site exposes it.")
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 8
                    AccentButton { text: qsTr("Campus Settings"); onClicked: root.openSettings() }
                    BrutalButton { text: qsTr("Sync Moodle"); onClicked: root.syncMoodleAttendance() }
                    BrutalButton { text: qsTr("Open Gmail"); onClicked: root.openPortalUrl("", "gmail") }
                    BrutalButton { text: qsTr("Load Sample"); onClicked: backend.loadSampleSemester() }
                }
            }
        }
    }

    // =========================================================================
    // SUB-TAB 1: OVERVIEW
    // =========================================================================
    component DeadlineStatus: Label {
        required property var task
        text: task.dueLabel
        color: task.overdue ? win.inkDanger : win.inkSecondary
        font.family: win.uiFont
        font.pixelSize: 12
        font.weight: task.overdue ? Font.DemiBold : Font.Normal
        leftPadding: 8
        rightPadding: 8
        topPadding: 4
        bottomPadding: 4
        elide: Text.ElideRight
        background: Rectangle {
            visible: task.overdue
            radius: height / 2
            color: "#2B171B"
            border.color: "#613039"
        }
    }

    ScrollView {
        id: overviewScroll
        anchors.fill: parent
        visible: (!backend.isEmpty || backend.mailItems.length > 0) && root.activeSubTab === "overview"
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

        ColumnLayout {
            width: overviewScroll.availableWidth
            spacing: 0

            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: win.uiPad
                spacing: 28

                // HERO SECTION: Next Up + Today Mini-List
                GridLayout {
                    id: heroRow
                    objectName: "gistHero"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    columns: width >= 760 ? 2 : 1
                    columnSpacing: 28
                    rowSpacing: 24

                    readonly property var slot: root.nextSlotObj()
                    readonly property var slotCourse: slot ? root.findCourseById(slot.courseId) : null

                    // Left Hero Column (~65%)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: 65
                        spacing: 12

                        RowLayout {
                            spacing: 8
                            Rectangle {
                                width: 6
                                height: 6
                                radius: 3
                                color: heroRow.slot ? win.inkSafe : win.inkMuted
                            }
                            Text {
                                text: backend.nextClassCountdown.length > 0
                                      ? qsTr("Next up · %1").arg(backend.nextClassCountdown)
                                      : qsTr("Today's overview")
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 12
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: heroRow.slot ? heroRow.slot.courseName : qsTr("No remaining classes today")
                            color: win.inkPrimary
                            font.family: win.uiFont
                            font.pixelSize: 28
                            font.weight: Font.DemiBold
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: heroRow.slot !== null
                            text: {
                                var s = heroRow.slot;
                                var c = heroRow.slotCourse;
                                if (!s) return "";
                                var parts = [s.courseCode, s.kindLabel];
                                if (c && c.instructor) parts.push(c.instructor);
                                return parts.join(" · ");
                            }
                            color: win.inkSecondary
                            font.family: win.uiFont
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }

                        // Key Metrics Strip
                        RowLayout {
                            Layout.topMargin: 6
                            spacing: 36
                            visible: heroRow.slot !== null

                            ColumnLayout {
                                spacing: 2
                                Text {
                                    text: heroRow.slot ? (backend.formatClockTime(heroRow.slot.startTime) + "–" + backend.formatClockTime(heroRow.slot.endTime)) : "—"
                                    color: win.inkPrimary
                                    font.family: win.monoFont
                                    font.pixelSize: 15
                                    font.weight: Font.Medium
                                }
                                Text { text: qsTr("Time"); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 11 }
                            }

                            ColumnLayout {
                                spacing: 2
                                Text {
                                    text: (heroRow.slot && heroRow.slot.room) ? heroRow.slot.room : "—"
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 15
                                    font.weight: Font.Medium
                                }
                                Text { text: qsTr("Room"); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 11 }
                            }

                            ColumnLayout {
                                spacing: 2
                                Text {
                                    text: heroRow.slotCourse && heroRow.slotCourse.attendancePercent < 0 ? "—" : heroRow.slotCourse ? (Number(heroRow.slotCourse.attendancePercent).toLocaleString(Qt.locale(), 'f', 1) + "%")
                                            : backend.overallAttendance < 0 ? "—" : (Number(backend.overallAttendance).toLocaleString(Qt.locale(), 'f', 1) + "%")
                                    color: win.inkPrimary
                                    font.family: win.monoFont
                                    font.pixelSize: 15
                                    font.weight: Font.Medium
                                }
                                Text {
                                    text: heroRow.slotCourse ? heroRow.slotCourse.attendanceSource : qsTr("Attendance")
                                    color: win.inkMuted
                                    font.family: win.uiFont
                                    font.pixelSize: 11
                                    HoverHandler { id: attendanceSourceHover }
                                    ToolTip.visible: attendanceSourceHover.hovered
                                    ToolTip.text: heroRow.slotCourse && heroRow.slotCourse.attendanceMeasure === "legacy"
                                                  ? qsTr("Refresh from the SICSR attendance report to verify this number.")
                                                  : heroRow.slotCourse && heroRow.slotCourse.lmsSyncIso
                                                    ? qsTr("SICSR report updated %1. Local check-ins are recorded separately.").arg(heroRow.slotCourse.lmsSyncIso)
                                                    : qsTr("Based on local check-ins.")
                                }
                            }
                        }

                        // Hero Actions
                        Flow {
                            objectName: "gistHeroActions"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.topMargin: 8
                            spacing: 12

                            BrutalButton {
                                objectName: "gistContinueStudying"
                                text: qsTr("Continue studying")
                                implicitHeight: 36
                                topPadding: 8; bottomPadding: 8
                                leftPadding: 16; rightPadding: 16
                                onClicked: root.openBlu()
                            }
                            AccentButton {
                                visible: backend.nextSlotId.length > 0
                                objectName: "gistCheckIn"
                                text: qsTr("Check in")
                                implicitHeight: 36
                                topPadding: 8; bottomPadding: 8
                                leftPadding: 16; rightPadding: 16
                                enabled: !!heroRow.slot && !heroRow.slot.todayStatus
                                onClicked: if (heroRow.slot) backend.markSlotToday(heroRow.slot.id, "present")
                            }
                            BrutalButton {
                                visible: heroRow.slot !== null
                                text: qsTr("Course details")
                                flat: true
                                implicitHeight: 36
                                topPadding: 8; bottomPadding: 8
                                leftPadding: 16; rightPadding: 16
                                onClicked: if (heroRow.slot) root.openCourseDetails(heroRow.slot.courseId)
                            }
                            BrutalButton {
                                visible: heroRow.slot === null
                                text: qsTr("Open Timetable")
                                flat: true
                                onClicked: win.currentTab = 1
                            }
                        }
                    }

                    // Right Today Mini-List (~35%)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: 35
                        Layout.alignment: Qt.AlignTop
                        spacing: 6

                        Text {
                            text: qsTr("Today")
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            Layout.leftMargin: 10
                            Layout.bottomMargin: 2
                        }

                        Text {
                            visible: backend.todaySlots.length === 0
                            text: qsTr("No classes scheduled")
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                            Layout.leftMargin: 10
                        }

                        Repeater {
                            model: backend.todaySlots.slice(0, 5)
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool isNext: modelData.id === backend.nextSlotId || modelData.isNow
                                Layout.fillWidth: true
                                height: 36
                                radius: 8
                                color: isNext ? win.bgCard : (miniHover.hovered ? "#121216" : "transparent")
                                HoverHandler { id: miniHover }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Rectangle {
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: modelData.courseColor || "#60A5FA"
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.courseCode
                                        color: isNext ? win.inkPrimary : win.inkSecondary
                                        font.family: win.uiFont
                                        font.pixelSize: 12
                                        font.weight: isNext ? Font.Medium : Font.Normal
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: backend.formatClockTime(modelData.startTime)
                                        color: win.inkMuted
                                        font.family: win.monoFont
                                        font.pixelSize: 11
                                    }
                                }
                                TapHandler { onTapped: root.openCourseDetails(modelData.courseId) }
                            }
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: win.ruleColor }

                // MIDDLE 2-COLUMN SECTION: Attendance (Left) | Deadlines (Right)
                GridLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    columns: width >= 760 ? 2 : 1
                    columnSpacing: 28
                    rowSpacing: 24

                    // Left: Attendance / Alarms
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.minimumWidth: 0
                        Layout.alignment: Qt.AlignTop
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Text {
                                text: qsTr("Attendance")
                                color: root.leftMode === "attendance" ? win.inkPrimary : win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                TapHandler { onTapped: root.leftMode = "attendance" }
                            }
                            Text {
                                text: qsTr("Alarms (%1)").arg(backend.alarms.length)
                                color: root.leftMode === "alarms" ? win.inkPrimary : win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                TapHandler { onTapped: root.leftMode = "alarms" }
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                visible: root.leftMode === "attendance"
                                text: qsTr("%1 of %2 marked").arg(root.markedTodayCount()).arg(backend.todaySlots.length)
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 11
                            }
                            Text {
                                visible: root.leftMode === "alarms"
                                text: qsTr("+ Alarm")
                                color: win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 11
                                TapHandler { onTapped: addAlarmPopup.open() }
                            }
                        }

                        // Today's Attendance Rows
                        ColumnLayout {
                            visible: root.leftMode === "attendance"
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                visible: backend.todaySlots.length === 0
                                Layout.topMargin: 12
                                text: qsTr("No classes scheduled today.")
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 12
                            }

                            Repeater {
                                model: backend.todaySlots.slice(0, 6)
                                delegate: Item {
                                    id: attRowItem
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 58
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        spacing: 8

                                        Text {
                                            Layout.preferredWidth: backend.use24HourClock ? 44 : 65
                                            text: backend.formatClockTime(modelData.startTime)
                                            color: win.inkMuted
                                            font.family: win.monoFont
                                            font.pixelSize: 11
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8
                                                Text {
                                                    text: modelData.courseCode
                                                    color: win.inkPrimary
                                                    font.family: win.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                    TapHandler { onTapped: root.openCourseDetails(modelData.courseId) }
                                                }
                                                Text {
                                                    visible: (modelData.courseMustAttend || 0) > 0 || (modelData.courseSafeToSkip || 0) > 0
                                                    text: (modelData.courseMustAttend || 0) > 0
                                                          ? qsTr("Need %1").arg(modelData.courseMustAttend)
                                                          : qsTr("Skip %1").arg(modelData.courseSafeToSkip)
                                                    color: (modelData.courseMustAttend || 0) > 0 ? win.inkDanger : win.inkSafe
                                                    font.family: win.monoFont
                                                    font.pixelSize: 10
                                                }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.kindLabel + (modelData.room ? " · " + modelData.room : "")
                                                color: win.inkMuted
                                                font.family: win.uiFont
                                                font.pixelSize: 11
                                                elide: Text.ElideRight
                                            }
                                        }
                                        RowLayout {
                                            Layout.preferredWidth: 160
                                            Layout.minimumWidth: 160
                                            Layout.maximumWidth: 160
                                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                            spacing: 4
                                            Repeater {
                                                model: [
                                                    { id: "present", label: qsTr("Present"), activeColor: win.inkSafe },
                                                    { id: "absent", label: qsTr("Absent"), activeColor: win.inkDanger },
                                                    { id: "cancelled", label: qsTr("Off"), activeColor: win.inkPrimary }
                                                ]
                                                delegate: BrutalButton {
                                                    required property var modelData
                                                    Layout.fillWidth: true
                                                    Layout.preferredWidth: 1
                                                    Layout.minimumWidth: 0
                                                    implicitHeight: 34
                                                    leftPadding: 2
                                                    rightPadding: 2
                                                    active: attRowItem.modelData.todayStatus === modelData.id
                                                    activeTextColor: modelData.activeColor
                                                    flat: !active
                                                    text: modelData.label
                                                    font.pixelSize: 12
                                                    onClicked: backend.markSlotToday(attRowItem.modelData.id, modelData.id)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Compact Alarms List
                        ColumnLayout {
                            visible: root.leftMode === "alarms"
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                visible: backend.alarms.length === 0
                                Layout.topMargin: 12
                                text: qsTr("No alarms set.")
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 12
                            }

                            Repeater {
                                model: backend.alarms.slice(0, 6)
                                delegate: Item {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 50
                                    opacity: modelData.enabled ? 1.0 : 0.45
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                                    RowLayout {
                                        anchors.fill: parent
                                        spacing: 12
                                        Text {
                                            Layout.preferredWidth: 46
                                            text: backend.formatClockTime(modelData.timeHHMM)
                                            color: win.inkPrimary
                                            font.family: win.monoFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Text { Layout.fillWidth: true; text: modelData.title; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; elide: Text.ElideRight }
                                            Text { text: modelData.repeat; color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 11 }
                                        }
                                        Text {
                                            text: modelData.enabled ? qsTr("On") : qsTr("Off")
                                            color: modelData.enabled ? win.inkSafe : win.inkMuted
                                            font.family: win.uiFont
                                            font.pixelSize: 11
                                            TapHandler { onTapped: backend.toggleAlarm(modelData.id) }
                                        }
                                        Text {
                                            text: "×"
                                            color: win.inkMuted
                                            font.pixelSize: 13
                                            TapHandler { onTapped: backend.deleteAlarm(modelData.id) }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Right: Deadlines
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.minimumWidth: 0
                        Layout.alignment: Qt.AlignTop
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: qsTr("Deadlines")
                                color: win.inkPrimary
                                font.family: win.uiFont
                                font.pixelSize: 13
                                font.weight: Font.Medium
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: qsTr("%1 open").arg(backend.pendingTaskCount)
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 11
                                TapHandler { onTapped: root.subTabSelected("deadlines") }
                            }
                        }

                        readonly property var openList: root.openTasksLimited(6)

                        Text {
                            visible: parent.openList.length === 0
                            Layout.topMargin: 12
                            text: qsTr("All caught up — no pending deadlines.")
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                        }

                        Repeater {
                            model: parent.openList
                            delegate: Item {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 58
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 12

                                    Rectangle {
                                        width: 16
                                        height: 16
                                        radius: 4
                                        color: modelData.completed ? win.inkSafe : "transparent"
                                        border.width: 1
                                        border.color: modelData.overdue ? win.inkDanger : win.ruleStrong
                                        Text {
                                            visible: modelData.completed
                                            anchors.centerIn: parent
                                            text: "✓"
                                            color: "#09090B"
                                            font.pixelSize: 10
                                            font.bold: true
                                        }
                                        TapHandler { onTapped: backend.toggleTask(modelData.id) }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.title
                                            color: win.inkPrimary
                                            font.family: win.uiFont
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.courseCode + " · " + modelData.kindLabel
                                            color: win.inkMuted
                                            font.family: win.uiFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                    }

                                    DeadlineStatus {
                                        task: modelData
                                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: win.ruleColor; visible: backend.courses.length > 0 }

                // BOTTOM: Courses Preview Strip
                ColumnLayout {
                    visible: backend.courses.length > 0
                    Layout.fillWidth: true
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: qsTr("Courses"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; font.weight: Font.Medium }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: qsTr("View all")
                            color: viewAllHover.hovered ? win.inkPrimary : win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                            HoverHandler { id: viewAllHover }
                            TapHandler { onTapped: win.currentTab = 2 }
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: win.compactWindow ? 2 : 4
                        columnSpacing: 12
                        rowSpacing: 12

                        Repeater {
                            model: root.topCourses(4)
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 68
                                radius: 10
                                color: cCardHover.hovered ? win.bgCardHover : win.bgCard
                                border.width: 1
                                border.color: cCardHover.hovered ? win.ruleStrong : win.ruleColor
                                HoverHandler { id: cCardHover }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 6

                                    RowLayout {
                                        spacing: 6
                                        Rectangle { width: 6; height: 6; radius: 3; color: modelData.color || "#60A5FA" }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.code
                                            color: win.inkMuted
                                            font.family: win.monoFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: modelData.attendancePercent < 0 ? "—" : Math.round(modelData.attendancePercent) + "%"
                                            color: modelData.status === "danger" ? win.inkDanger : win.inkMuted
                                            font.family: win.monoFont
                                            font.pixelSize: 11
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.name
                                        color: win.inkPrimary
                                        font.family: win.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }
                                }
                                TapHandler { onTapped: root.openCourseDetails(modelData.id) }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // SUB-TAB 2: DEADLINES
    // =========================================================================
    ScrollView {
        id: deadlinesScroll
        anchors.fill: parent
        visible: (!backend.isEmpty || backend.mailItems.length > 0) && root.activeSubTab === "deadlines"
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

        ColumnLayout {
            width: deadlinesScroll.availableWidth

            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: win.uiPad
                spacing: 20

                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        spacing: 4
                        Text { text: qsTr("Deadlines"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 22; font.weight: Font.DemiBold }
                        Text {
                            text: qsTr("%1 open · %2 done").arg(backend.pendingTaskCount).arg(Math.max(0, backend.tasks.length - backend.pendingTaskCount))
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                        }
                    }
                    Item { Layout.fillWidth: true }
                    RowLayout {
                        spacing: 4
                        Repeater {
                            model: ["Open", "Done", "All"]
                            delegate: BrutalButton {
                                required property string modelData
                                text: modelData
                                active: root.taskFilter === modelData
                                flat: root.taskFilter !== modelData
                                implicitHeight: 28
                                leftPadding: 12
                                rightPadding: 12
                                onClicked: root.taskFilter = modelData
                            }
                        }
                    }
                }

                // Inline Quick-Add Input Bar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    BrutalField {
                        id: quickDeadlineInput
                        Layout.fillWidth: true
                        implicitHeight: 38
                        placeholderText: qsTr("Add a deadline and press Enter")
                        onAccepted: {
                            if (text.trim().length > 0) {
                                var choices = root.quickCourseChoices();
                                var cid = quickDeadlineCourse.currentIndex >= 0 ? choices[quickDeadlineCourse.currentIndex].id : "";
                                var due = Qt.formatDate(new Date(), "yyyy-MM-dd") + "T23:59";
                                if (backend.addTask(cid, text.trim(), "Assignment", due).length > 0)
                                    text = "";
                            }
                        }
                    }
                    BrutalDropdown {
                        id: quickDeadlineCourse
                        Layout.preferredWidth: 120
                        implicitHeight: 38
                        model: root.quickCourseChoices()
                        textRole: "label"
                    }
                }

                // Task List
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    readonly property var list: root.filteredTasks(0)

                    Text {
                        visible: parent.list.length === 0
                        Layout.topMargin: 16
                        text: qsTr("No deadlines in this filter.")
                        color: win.inkMuted
                        font.family: win.uiFont
                        font.pixelSize: 13
                    }

                    Repeater {
                        model: parent.list
                        delegate: Item {
                            required property var modelData
                            Layout.fillWidth: true
                            height: 60
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                            HoverHandler { id: dlHover }

                            RowLayout {
                                anchors.fill: parent
                                spacing: 14

                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 4
                                    color: modelData.completed ? win.inkSafe : "transparent"
                                    border.width: 1
                                    border.color: modelData.completed ? win.inkSafe : (modelData.overdue ? win.inkDanger : win.ruleStrong)
                                    Text {
                                        visible: modelData.completed
                                        anchors.centerIn: parent
                                        text: "✓"
                                        color: "#09090B"
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                    TapHandler { onTapped: backend.toggleTask(modelData.id) }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.title
                                        color: win.inkPrimary
                                        font.family: win.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        font.strikeout: modelData.completed
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.courseCode + " · " + modelData.kindLabel
                                        color: win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                }

                                DeadlineStatus {
                                    task: modelData
                                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                }

                                Text {
                                    opacity: dlHover.hovered && !modelData.completed ? 1 : 0
                                    enabled: opacity > 0
                                    text: qsTr("▶ Focus")
                                    color: focDlHover.hovered ? win.inkSafe : win.inkSecondary
                                    font.family: win.monoFont
                                    font.pixelSize: 11
                                    HoverHandler { id: focDlHover }
                                    TapHandler { onTapped: backend.startFocusForCourse(modelData.courseId, -1, modelData.id) }
                                }
                                Text {
                                    opacity: dlHover.hovered ? 1 : 0
                                    enabled: opacity > 0
                                    text: "×"
                                    color: win.inkMuted
                                    font.pixelSize: 14
                                    TapHandler { onTapped: backend.deleteTask(modelData.id) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // SUB-TAB 3: MAIL (Master-Detail Reader)
    // =========================================================================
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: win.uiPad
        visible: (!backend.isEmpty || backend.mailItems.length > 0) && root.activeSubTab === "mail"
        spacing: 20

        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                spacing: 4
                Text { text: qsTr("Mail"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 22; font.weight: Font.DemiBold }
                Text {
                    Layout.fillWidth: true
                    text: backend.mailDigest.length > 0 ? backend.mailDigest : qsTr("Academic mail summarized from Gmail")
                    color: win.inkMuted
                    font.family: win.uiFont
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }
            Item { Layout.fillWidth: true }
            BrutalButton {
                visible: backend.mailItems.length > 0
                text: backend.aiBusy ? qsTr("Summarizing...") : qsTr("Summarize")
                flat: true
                enabled: !backend.aiBusy
                onClicked: backend.summarizeMailWithAi()
            }
            BrutalButton {
                text: qsTr("Open Gmail")
                flat: true
                onClicked: root.openPortalUrl("", "gmail")
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                visible: backend.mailItems.length === 0
                spacing: 12
                Text {
                    text: qsTr("No emails synced yet. Open Gmail once to extract your inbox gist.")
                    color: win.inkMuted
                    font.family: win.uiFont
                    font.pixelSize: 13
                }
                AccentButton {
                    Layout.alignment: Qt.AlignHCenter
                    text: qsTr("Open Gmail")
                    onClicked: root.openPortalUrl("", "gmail")
                }
            }

            RowLayout {
                anchors.fill: parent
                visible: backend.mailItems.length > 0
                spacing: 28

                // Left Mail List (38%)
                ListView {
                    Layout.preferredWidth: Math.round(parent.width * 0.38)
                    Layout.fillHeight: true
                    spacing: 4
                    clip: true
                    model: backend.mailItems
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                    delegate: Rectangle {
                        required property var modelData
                        readonly property var cur: root.activeMailObj()
                        readonly property bool active: cur !== null && cur.id === modelData.id
                        width: ListView.view.width
                        implicitHeight: mailRowCol.implicitHeight + 24
                        radius: 10
                        color: active ? win.bgCard : (mHover.hovered ? "#121216" : "transparent")
                        border.width: active ? 1 : 0
                        border.color: win.ruleStrong
                        HoverHandler { id: mHover }

                        ColumnLayout {
                            id: mailRowCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.sender
                                    color: modelData.unread ? win.inkPrimary : win.inkSecondary
                                    font.family: win.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: modelData.dateLabel
                                    color: win.inkMuted
                                    font.family: win.monoFont
                                    font.pixelSize: 10
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Rectangle {
                                    visible: modelData.unread
                                    width: 5
                                    height: 5
                                    radius: 3
                                    color: modelData.category === "EXAM" ? win.inkDanger : "#60A5FA"
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.subject
                                    color: active ? win.inkPrimary : win.inkSecondary
                                    font.family: win.uiFont
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                text: modelData.category
                                color: modelData.category === "EXAM" ? win.inkDanger
                                     : (modelData.category === "DEADLINE" ? win.inkWarn : win.inkMuted)
                                font.family: win.uiFont
                                font.pixelSize: 10
                            }
                        }

                        TapHandler { onTapped: root.selectedMailId = modelData.id }
                    }
                }

                // Right Mail Detail Reader (62%)
                ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: availableWidth
                    clip: true

                    ColumnLayout {
                        id: mailReaderCol
                        width: parent.width
                        readonly property var m: root.activeMailObj()
                        visible: m !== null
                        spacing: 14

                        Text {
                            text: mailReaderCol.m ? (mailReaderCol.m.category + " · " + mailReaderCol.m.dateLabel) : ""
                            color: (mailReaderCol.m && mailReaderCol.m.category === "EXAM") ? win.inkDanger : win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }

                        Text {
                            Layout.fillWidth: true
                            text: mailReaderCol.m ? mailReaderCol.m.subject : ""
                            color: win.inkPrimary
                            font.family: win.uiFont
                            font.pixelSize: 18
                            font.weight: Font.DemiBold
                            wrapMode: Text.WordWrap
                        }

                        Text {
                            text: mailReaderCol.m ? mailReaderCol.m.sender : ""
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.topMargin: 6
                            text: mailReaderCol.m ? (mailReaderCol.m.summary + (mailReaderCol.m.snippet && mailReaderCol.m.snippet !== mailReaderCol.m.summary ? "\n\n" + mailReaderCol.m.snippet : "")) : ""
                            color: "#D4D4D8"
                            font.family: win.uiFont
                            font.pixelSize: 13
                            lineHeight: 1.55
                            wrapMode: Text.WordWrap
                        }

                        RowLayout {
                            Layout.topMargin: 10
                            spacing: 16

                            BrutalButton {
                                text: (mailReaderCol.m && mailReaderCol.m.convertedToTask) ? qsTr("Added as deadline") : qsTr("+ Add as deadline")
                                flat: true
                                enabled: mailReaderCol.m !== null && !mailReaderCol.m.convertedToTask
                                onClicked: if (mailReaderCol.m) backend.convertMailToTask(mailReaderCol.m.id)
                            }
                            BrutalButton {
                                text: (mailReaderCol.m && mailReaderCol.m.syllabusExtracted) ? qsTr("Syllabus Added ✓") : qsTr("+ Extract Syllabus")
                                flat: true
                                enabled: mailReaderCol.m !== null && !backend.syllabusBusy
                                onClicked: if (mailReaderCol.m) backend.extractSyllabusFromMail(mailReaderCol.m.id, win.selectedCourseId)
                            }
                            BrutalButton {
                                text: qsTr("Archive")
                                flat: true
                                onClicked: if (mailReaderCol.m) backend.dismissMailItem(mailReaderCol.m.id)
                            }
                            BrutalButton {
                                visible: mailReaderCol.m !== null && mailReaderCol.m.threadUrl.length > 0
                                text: qsTr("Open thread ↗")
                                flat: true
                                onClicked: if (mailReaderCol.m) root.openPortalUrl(mailReaderCol.m.threadUrl, "gmail")
                            }
                        }
                    }
                }
            }
        }
    }

    // POPUP: Add Alarm
    Popup {
        id: addAlarmPopup
        parent: Overlay.overlay
        modal: true
        focus: true
        anchors.centerIn: parent
        width: Math.min(400, parent ? parent.width - 28 : 400)
        padding: 22
        enter: Transition {}
        exit: Transition {}
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        Overlay.modal: Rectangle { color: "#A8000000" }

        onOpened: {
            alarmTitleInput.text = "";
            alarmTimeInput.text = "08:00";
            alarmTitleInput.forceInputFocus();
        }

        background: Rectangle { color: win.bgCard; border.color: win.ruleStrong; border.width: 1; radius: 12 }

        ColumnLayout {
            width: parent.width
            spacing: 12
            Text { text: qsTr("New Study Alarm"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold }
            BrutalField { id: alarmTitleInput; Layout.fillWidth: true; placeholderText: qsTr("Alarm label") }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalField { id: alarmTimeInput; Layout.preferredWidth: 110; text: "08:00"; placeholderText: "HH:MM" }
                BrutalDropdown { id: alarmRepeatDrop; Layout.fillWidth: true; model: ["daily", "weekdays", "once"] }
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                BrutalButton { text: qsTr("Cancel"); flat: true; onClicked: addAlarmPopup.close() }
                AccentButton {
                    text: qsTr("Set Alarm")
                    onClicked: {
                        if (backend.addAlarm(alarmTitleInput.text, alarmTimeInput.text, alarmRepeatDrop.currentText, "").length > 0)
                            addAlarmPopup.close();
                    }
                }
            }
        }
    }
}
