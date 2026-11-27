import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    signal openAddTask()
    signal openAddCourse()
    signal openCourseDetails(string courseId)
    signal openPortalUrl(string url, string serviceKey)
    signal openSettings()
    signal openAnalytics()
    signal openBlu()
    signal syncMoodleAttendance()

    property string leftTab: "classes"   // "classes" | "alarms"
    property string rightTab: "mail"     // "mail" | "dates"
    property string mailFilter: "All"    // "All" | "Unread" | "Exam" | "Deadline" | "Faculty"
    property string taskFilter: "Open"   // "Open" | "All" | "Exams" | "Done"
    property var selectedMail: null

    function filteredTasks() {
        var out = [];
        for (var i = 0; i < backend.tasks.length; i++) {
            var t = backend.tasks[i];
            if (taskFilter === "All") out.push(t);
            else if (taskFilter === "Open" && !t.completed) out.push(t);
            else if (taskFilter === "Exams" && t.kind === "Exam" && !t.completed) out.push(t);
            else if (taskFilter === "Done" && t.completed) out.push(t);
        }
        return out;
    }

    function filteredMails() {
        var out = [];
        for (var i = 0; i < backend.mailItems.length; i++) {
            var m = backend.mailItems[i];
            if (mailFilter === "All") out.push(m);
            else if (mailFilter === "Unread" && m.unread) out.push(m);
            else if (m.category === mailFilter.toUpperCase()) out.push(m);
        }
        return out;
    }

    function attendanceMarginLine() {
        if (backend.courses.length === 0)
            return qsTr("No courses yet");
        var atRisk = 0;
        var minSkip = 999;
        var totalMust = 0;
        for (var i = 0; i < backend.courses.length; i++) {
            var c = backend.courses[i];
            if (c.status === "danger") {
                atRisk++;
                totalMust += c.mustAttend;
            } else if (c.totalClasses > 0) {
                minSkip = Math.min(minSkip, c.safeToSkip);
            }
        }
        if (atRisk > 0)
            return qsTr("Attend %1 more to reach %2%").arg(totalMust).arg(backend.defaultMinAttendance);
        if (minSkip < 999)
            return qsTr("Safe to skip %1").arg(minSkip);
        return qsTr("%n courses", "", backend.courses.length);
    }

    // Clean Onboarding Card when workspace has no courses/tasks/emails
    Item {
        anchors.fill: parent
        visible: backend.isEmpty && backend.mailItems.length === 0

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(520, parent.width - 64)
            height: emptyCol.implicitHeight + 64
            radius: 12
            color: win.bgCard
            border.width: 1
            border.color: win.ruleColor

            ColumnLayout {
                id: emptyCol
                anchors.centerIn: parent
                width: parent.width - 64
                spacing: 16

                RowLayout {
                    spacing: 12
                    Image {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        Layout.maximumWidth: 22
                        Layout.maximumHeight: 22
                        width: 22
                        height: 22
                        sourceSize: Qt.size(44, 44)
                        source: "qrc:/sapphire.png"
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                    }
                    Text {
                        text: qsTr("Welcome to Sapphire")
                        color: win.inkPrimary
                        font.family: win.uiFont
                        font.pixelSize: 20
                        font.weight: Font.Bold
                    }
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: win.inkSecondary
                    font.family: win.uiFont
                    font.pixelSize: 13
                    lineHeight: 1.5
                    text: qsTr("Sync your SICSR timetable or sign in to Moodle and Gmail to see your daily schedule, attendance margin, and mail summary.")
                }

                RowLayout {
                    Layout.topMargin: 4
                    spacing: 10
                    AccentButton { text: qsTr("Sync SICSR"); onClicked: root.openSettings() }
                    BrutalButton { text: qsTr("Sync Attendance"); onClicked: root.syncMoodleAttendance() }
                    BrutalButton { text: qsTr("Open Gmail"); onClicked: root.openPortalUrl("", "gmail") }
                    BrutalButton { text: qsTr("Ask Blu"); onClicked: root.openBlu() }
                }
            }
        }
    }

    // Active Gist Dashboard (Calm, Legible, Scrollable)
    ScrollView {
        id: todayScrollRoot
        anchors.fill: parent
        visible: !backend.isEmpty || backend.mailItems.length > 0
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

        Item {
            width: todayScrollRoot.availableWidth
            height: Math.max(todayScrollRoot.height, dashboardCol.implicitHeight + win.uiPad * 2)

            ColumnLayout {
                id: dashboardCol
                anchors.fill: parent
                anchors.margins: win.uiPad
                spacing: 14

                // Top 3 Compact KPI Cards (strict height cap so Today/Mail never vanish)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    Layout.minimumHeight: 90
                    Layout.preferredHeight: 96
                    Layout.maximumHeight: 104
                    spacing: 12

            // Card 1: Next Class
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 42
                Layout.fillHeight: true
                radius: 10
                color: win.bgCard
                border.width: 1
                border.color: win.ruleColor

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 14

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: qsTr("Next Class")
                            color: win.inkSecondary
                            font.family: win.uiFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Text {
                            Layout.fillWidth: true
                            text: backend.nextClassSummary
                            color: win.inkPrimary
                            font.family: win.uiFont
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            visible: backend.nextClassCountdown.length > 0
                            text: backend.nextClassCountdown
                            color: win.activeAccent
                            font.family: win.uiFont
                            font.pixelSize: 12
                        }
                    }

                    AccentButton {
                        visible: backend.nextSlotId.length > 0
                        text: qsTr("Check In")
                        onClicked: backend.primaryAction()
                    }
                }
            }

            // Card 2: Attendance Margin
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 26
                Layout.fillHeight: true
                radius: 10
                color: win.bgCard
                border.width: 1
                border.color: win.ruleColor

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 4

                    Text {
                        text: qsTr("Attendance")
                        color: win.inkSecondary
                        font.family: win.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                    Text {
                        text: (translator.language ? Number(backend.overallAttendance).toLocaleString(Qt.locale(), 'f', 1) : "") + "%"
                        color: backend.overallAttendance >= backend.defaultMinAttendance ? win.inkSafe : win.inkDanger
                        font.family: win.monoFont
                        font.pixelSize: 24
                        font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.attendanceMarginLine()
                        color: win.inkSecondary
                        font.family: win.uiFont
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }
            }

            // Card 3: Focus & Goal
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 32
                Layout.fillHeight: true
                radius: 10
                color: win.bgCard
                border.width: 1
                border.color: backend.focusRunning ? win.inkSafe : win.ruleColor

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: qsTr("Focus · %1/%2m").arg(backend.focusMinutesToday).arg(backend.dailyStudyGoalMinutes)
                            color: win.inkSecondary
                            font.family: win.uiFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Text {
                            text: {
                                var m = Math.floor(backend.focusSecondsLeft / 60);
                                var s = backend.focusSecondsLeft % 60;
                                return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s;
                            }
                            color: backend.focusRunning ? win.inkSafe : win.inkPrimary
                            font.family: win.monoFont
                            font.pixelSize: 24
                            font.bold: true
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            height: 3
                            radius: 2
                            color: win.ruleColor
                            Rectangle {
                                width: parent.width * Math.min(1.0, Math.max(0.0, backend.dailyGoalProgress))
                                height: parent.height
                                radius: 2
                                color: backend.dailyGoalProgress >= 1.0 ? win.inkSafe : win.activeAccent
                                Behavior on width { NumberAnimation { duration: 220 } }
                            }
                        }
                    }

                    ColumnLayout {
                        spacing: 6
                        AccentButton {
                            text: backend.focusRunning ? qsTr("Pause") : qsTr("Start")
                            implicitHeight: 30
                            onClicked: backend.startPauseFocus()
                        }
                        BrutalButton {
                            text: qsTr("Timer ▾")
                            flat: true
                            implicitHeight: 24
                            onClicked: focusPopover.open()
                        }
                    }
                }
            }
        }

        // Main 2 Clean Cards (Classes/Alarms on Left | Mail/Dates on Right)
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 320
            spacing: 14

            // =================================================================
            // LEFT CARD: TODAY'S CLASSES / ALARMS
            // =================================================================
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 46
                radius: 10
                color: win.bgCard
                border.width: 1
                border.color: win.ruleColor

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Card Header
                    Item {
                        Layout.fillWidth: true
                        height: 52

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 8

                            BrutalButton {
                                text: qsTr("Today (%1)").arg(backend.todaySlots.length)
                                active: root.leftTab === "classes"
                                flat: root.leftTab !== "classes"
                                implicitHeight: 30
                                onClicked: root.leftTab = "classes"
                            }
                            BrutalButton {
                                text: qsTr("Alarms (%1)").arg(backend.alarms.length)
                                active: root.leftTab === "alarms"
                                flat: root.leftTab !== "alarms"
                                implicitHeight: 30
                                onClicked: root.leftTab = "alarms"
                            }
                            Item { Layout.fillWidth: true }
                            BrutalButton {
                                visible: root.leftTab === "alarms"
                                text: qsTr("Test")
                                flat: true
                                implicitHeight: 30
                                onClicked: backend.triggerTestAlarm()
                            }
                            AccentButton {
                                visible: root.leftTab === "alarms"
                                text: qsTr("+ Alarm")
                                implicitHeight: 30
                                onClicked: addAlarmPopup.open()
                            }
                        }

                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                    }

                    // Classes List
                    ScrollView {
                        visible: root.leftTab === "classes"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: availableWidth
                        clip: true
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                        ColumnLayout {
                            width: parent.width
                            spacing: 0

                            Text {
                                visible: backend.todaySlots.length === 0
                                Layout.fillWidth: true
                                Layout.margins: 28
                                text: qsTr("No classes scheduled today.")
                                color: win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 13
                            }

                            Repeater {
                                model: backend.todaySlots
                                delegate: Item {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 66

                                    Rectangle {
                                        anchors.fill: parent
                                        color: modelData.isNow ? win.bgCardHover : "transparent"
                                    }
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 18
                                        anchors.rightMargin: 18
                                        spacing: 14

                                        ColumnLayout {
                                            Layout.preferredWidth: 96
                                            spacing: 2
                                            Text {
                                                text: backend.formatClockTime(modelData.startTime)
                                                color: modelData.isNow ? win.activeAccent : win.inkPrimary
                                                font.family: win.monoFont
                                                font.pixelSize: 12
                                                font.bold: true
                                            }
                                            Text {
                                                text: modelData.room ? modelData.room : "—"
                                                color: win.inkMuted
                                                font.family: win.uiFont
                                                font.pixelSize: 11
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.courseName
                                                color: win.inkPrimary
                                                font.family: win.uiFont
                                                font.pixelSize: 14
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                                TapHandler { onTapped: root.openCourseDetails(modelData.courseId) }
                                            }
                                            Text {
                                                text: modelData.courseCode + (modelData.isNow ? " · Now" : "")
                                                color: modelData.isNow ? win.activeAccent : win.inkSecondary
                                                font.family: win.uiFont
                                                font.pixelSize: 12
                                            }
                                        }

                                        // Clean Check-In Pills
                                        Rectangle {
                                            height: 28
                                            width: segRow.implicitWidth
                                            radius: 6
                                            color: win.bgBase
                                            border.color: win.ruleColor
                                            border.width: 1

                                            RowLayout {
                                                id: segRow
                                                anchors.fill: parent
                                                spacing: 0

                                                Repeater {
                                                    model: [
                                                        { id: "present", label: "P", fg: "#0A0A0A", bg: win.inkSafe },
                                                        { id: "absent", label: "A", fg: "#0A0A0A", bg: win.inkDanger },
                                                        { id: "cancelled", label: "Off", fg: win.inkPrimary, bg: "#2E2E38" }
                                                    ]
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        required property int index
                                                        readonly property bool active: parent.parent.parent.parent.modelData.todayStatus === modelData.id
                                                        Layout.fillHeight: true
                                                        implicitWidth: segTxt.implicitWidth + 14
                                                        radius: 5
                                                        color: active ? modelData.bg : "transparent"

                                                        Text {
                                                            id: segTxt
                                                            anchors.centerIn: parent
                                                            text: modelData.label
                                                            color: active ? modelData.fg : win.inkSecondary
                                                            font.family: win.uiFont
                                                            font.pixelSize: 11
                                                            font.weight: active ? Font.Bold : Font.Normal
                                                        }
                                                        TapHandler {
                                                            onTapped: backend.markSlotToday(
                                                                parent.parent.parent.parent.modelData.id,
                                                                modelData.id)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Alarms List
                    ScrollView {
                        visible: root.leftTab === "alarms"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: availableWidth
                        clip: true
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                        ColumnLayout {
                            width: parent.width
                            spacing: 0

                            Text {
                                visible: backend.alarms.length === 0
                                Layout.fillWidth: true
                                Layout.margins: 28
                                text: qsTr("No alarms set.")
                                color: win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 13
                            }

                            Repeater {
                                model: backend.alarms
                                delegate: Item {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 62
                                    opacity: modelData.enabled ? 1.0 : 0.45
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 18
                                        anchors.rightMargin: 16
                                        spacing: 14

                                        Text {
                                            text: backend.formatClockTime(modelData.timeHHMM)
                                            color: modelData.enabled ? win.inkPrimary : win.inkMuted
                                            font.family: win.monoFont
                                            font.pixelSize: 16
                                            font.bold: true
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
                                                text: modelData.repeat
                                                color: win.inkSecondary
                                                font.family: win.uiFont
                                                font.pixelSize: 11
                                            }
                                        }
                                        BrutalButton {
                                            text: modelData.enabled ? qsTr("On") : qsTr("Off")
                                            active: modelData.enabled
                                            activeBorderColor: win.inkSafe
                                            activeTextColor: win.inkSafe
                                            implicitHeight: 28
                                            onClicked: backend.toggleAlarm(modelData.id)
                                        }
                                        BrutalButton {
                                            text: "×"
                                            flat: true
                                            implicitHeight: 28
                                            implicitWidth: 28
                                            leftPadding: 0
                                            rightPadding: 0
                                            onClicked: backend.deleteAlarm(modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Slim Next Alarm Footer (only if an alarm exists)
                    Rectangle {
                        visible: backend.alarms.length > 0
                        Layout.fillWidth: true
                        height: 38
                        color: "transparent"
                        Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: win.ruleColor }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 16
                            Text {
                                Layout.fillWidth: true
                                text: qsTr("Next alarm: %1").arg(backend.nextAlarmSummary)
                                color: win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            // =================================================================
            // RIGHT CARD: MAIL GIST / IMPORTANT DATES
            // =================================================================
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 54
                radius: 10
                color: win.bgCard
                border.width: 1
                border.color: win.ruleColor

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Card Header
                    Item {
                        Layout.fillWidth: true
                        height: 52

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 8

                            BrutalButton {
                                text: backend.unreadMailCount > 0 ? qsTr("Mail (%1)").arg(backend.unreadMailCount) : qsTr("Mail")
                                active: root.rightTab === "mail"
                                flat: root.rightTab !== "mail"
                                implicitHeight: 30
                                onClicked: root.rightTab = "mail"
                            }
                            BrutalButton {
                                text: qsTr("Dates (%1)").arg(backend.pendingTaskCount)
                                active: root.rightTab === "dates"
                                flat: root.rightTab !== "dates"
                                implicitHeight: 30
                                onClicked: root.rightTab = "dates"
                            }

                            Item { Layout.fillWidth: true }

                            BrutalDropdown {
                                visible: root.rightTab === "mail" && backend.mailItems.length > 0
                                Layout.preferredWidth: 112
                                implicitHeight: 30
                                model: ["All", "Unread", "Exam", "Deadline", "Faculty"]
                                onActivated: root.mailFilter = currentText
                            }
                            BrutalButton {
                                visible: root.rightTab === "mail" && backend.mailItems.length > 0
                                text: backend.aiBusy ? qsTr("AI...") : qsTr("Summarize")
                                enabled: !backend.aiBusy
                                implicitHeight: 30
                                onClicked: backend.summarizeMailWithAi()
                            }
                            BrutalButton {
                                visible: root.rightTab === "mail"
                                text: qsTr("Sync Gmail")
                                implicitHeight: 30
                                onClicked: root.openPortalUrl("", "gmail")
                            }

                            BrutalDropdown {
                                visible: root.rightTab === "dates"
                                Layout.preferredWidth: 106
                                implicitHeight: 30
                                model: ["Open", "All", "Exams", "Done"]
                                onActivated: root.taskFilter = currentText
                            }
                            AccentButton {
                                visible: root.rightTab === "dates"
                                text: qsTr("+ Task")
                                implicitHeight: 30
                                onClicked: root.openAddTask()
                            }
                        }

                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                    }

                    // Optional 1-line AI Digest Banner (shown ONLY when mail digest exists)
                    Rectangle {
                        visible: root.rightTab === "mail" && backend.mailDigest.length > 0
                        Layout.fillWidth: true
                        implicitHeight: digestText.implicitHeight + 22
                        color: win.bgBase
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                        Text {
                            id: digestText
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18
                            anchors.topMargin: 11
                            anchors.bottomMargin: 11
                            text: backend.mailDigest
                            color: win.inkPrimary
                            font.family: win.uiFont
                            font.pixelSize: 13
                            wrapMode: Text.WordWrap
                            lineHeight: 1.4
                        }
                    }

                    // Mail List
                    ScrollView {
                        visible: root.rightTab === "mail"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: availableWidth
                        clip: true
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                        ColumnLayout {
                            width: parent.width
                            spacing: 0

                            readonly property var visibleMails: root.filteredMails()

                            ColumnLayout {
                                visible: parent.visibleMails.length === 0
                                Layout.fillWidth: true
                                Layout.margins: 28
                                spacing: 12
                                Text {
                                    text: qsTr("No emails synced yet. Open Gmail once to extract your inbox gist.")
                                    color: win.inkSecondary
                                    font.family: win.uiFont
                                    font.pixelSize: 13
                                    wrapMode: Text.WordWrap
                                    Layout.fillWidth: true
                                }
                                RowLayout {
                                    spacing: 8
                                    AccentButton { text: qsTr("Open Gmail"); onClicked: root.openPortalUrl("", "gmail") }
                                    BrutalButton { text: qsTr("AI Settings"); onClicked: root.openSettings() }
                                }
                            }

                            Repeater {
                                model: parent.visibleMails
                                delegate: Item {
                                    required property var modelData
                                    readonly property bool urgent: modelData.category === "EXAM" || modelData.category === "DEADLINE"
                                    Layout.fillWidth: true
                                    implicitHeight: mailCol.implicitHeight + 24

                                    Rectangle { anchors.fill: parent; color: mailHover.hovered ? win.bgCardHover : "transparent" }
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                                    HoverHandler { id: mailHover }

                                    ColumnLayout {
                                        id: mailCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.leftMargin: 18
                                        anchors.rightMargin: 18
                                        anchors.topMargin: 12
                                        spacing: 3

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            Rectangle {
                                                visible: modelData.unread
                                                width: 6
                                                height: 6
                                                radius: 3
                                                color: urgent ? win.inkDanger : win.activeAccent
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.sender
                                                color: modelData.unread ? win.inkPrimary : win.inkSecondary
                                                font.family: win.uiFont
                                                font.pixelSize: 12
                                                font.weight: modelData.unread ? Font.DemiBold : Font.Normal
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                visible: urgent
                                                text: modelData.category
                                                color: win.inkDanger
                                                font.family: win.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.Bold
                                            }
                                            Text {
                                                text: modelData.dateLabel
                                                color: win.inkMuted
                                                font.family: win.uiFont
                                                font.pixelSize: 11
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.subject
                                            color: win.inkPrimary
                                            font.family: win.uiFont
                                            font.pixelSize: 14
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.summary
                                            color: win.inkSecondary
                                            font.family: win.uiFont
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }
                                    }

                                    TapHandler {
                                        onTapped: {
                                            root.selectedMail = modelData;
                                            mailDetailPopup.open();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Important Dates & Deadlines List
                    ScrollView {
                        visible: root.rightTab === "dates"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: availableWidth
                        clip: true
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                        ColumnLayout {
                            width: parent.width
                            spacing: 0

                            readonly property var visibleTasks: root.filteredTasks()

                            Text {
                                visible: parent.visibleTasks.length === 0
                                Layout.fillWidth: true
                                Layout.margins: 28
                                text: qsTr("No deadlines or exams.")
                                color: win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 13
                            }

                            Repeater {
                                model: parent.visibleTasks
                                delegate: Item {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 64
                                    opacity: modelData.completed ? 0.45 : 1.0

                                    Rectangle { anchors.fill: parent; color: taskHover.hovered ? win.bgCardHover : "transparent" }
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                                    HoverHandler { id: taskHover }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 18
                                        anchors.rightMargin: 16
                                        spacing: 12

                                        Rectangle {
                                            width: 18
                                            height: 18
                                            radius: 5
                                            color: modelData.completed ? win.inkSafe : "transparent"
                                            border.color: modelData.completed ? win.inkSafe : (modelData.overdue ? win.inkDanger : win.ruleStrong)
                                            border.width: 1.5

                                            Text {
                                                visible: modelData.completed
                                                anchors.centerIn: parent
                                                text: "✓"
                                                color: "#0A0A0A"
                                                font.pixelSize: 11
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
                                                font.pixelSize: 14
                                                font.weight: Font.Medium
                                                font.strikeout: modelData.completed
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                text: modelData.courseCode + " · " + modelData.kindLabel + " · " + modelData.dueLabel
                                                color: modelData.overdue ? win.inkDanger : (modelData.kind === "Exam" ? win.inkWarn : win.inkSecondary)
                                                font.family: win.uiFont
                                                font.pixelSize: 12
                                            }
                                        }

                                        BrutalButton {
                                            visible: modelData.url.length > 0
                                            text: "↗"
                                            flat: true
                                            implicitHeight: 28
                                            implicitWidth: 28
                                            leftPadding: 0
                                            rightPadding: 0
                                            onClicked: root.openPortalUrl(modelData.url, modelData.url.indexOf("mail.google") !== -1 ? "gmail" : "moodle")
                                        }
                                        BrutalButton {
                                            text: "×"
                                            flat: true
                                            implicitHeight: 28
                                            implicitWidth: 28
                                            leftPadding: 0
                                            rightPadding: 0
                                            onClicked: backend.deleteTask(modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
            }
        }
    }

    // POPUP 1: Focus Timer Slider
    Popup {
        id: focusPopover
        parent: Overlay.overlay
        modal: true
        focus: true
        anchors.centerIn: parent
        width: Math.min(400, parent ? parent.width - 28 : 400)
        height: Math.min(340, parent ? parent.height - 28 : 340)
        padding: 20
        enter: Transition {}
        exit: Transition {}
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        onOpened: {
            focusSlider.value = backend.focusDurationMinutes;
            var idx = 0;
            for (var i = 0; i < backend.courses.length; i++) {
                if (backend.courses[i].id === backend.focusCourseId) {
                    idx = i + 1;
                    break;
                }
            }
            focusCourseDrop.currentIndex = idx;
        }

        background: Rectangle { color: win.bgCard; border.color: win.ruleStrong; border.width: 1; radius: 10 }

        ColumnLayout {
            width: parent.width
            spacing: 16

            RowLayout {
                Layout.fillWidth: true
                Text { text: qsTr("Focus Timer"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 16; font.weight: Font.Bold }
                Item { Layout.fillWidth: true }
                BrutalButton { text: "×"; flat: true; implicitWidth: 26; implicitHeight: 26; leftPadding: 0; rightPadding: 0; onClicked: focusPopover.close() }
            }

            BrutalSlider {
                id: focusSlider
                Layout.fillWidth: true
                label: qsTr("Duration")
                from: 5
                to: 90
                stepSize: 5
                suffix: " min"
                onMoved: function(val) { backend.setFocusMinutes(Math.round(val)); }
            }

            BrutalDropdown {
                id: focusCourseDrop
                Layout.fillWidth: true
                textRole: "label"
                model: {
                    var list = [{ id: "", label: qsTr("General Study") }];
                    for (var i = 0; i < backend.courses.length; i++) {
                        var c = backend.courses[i];
                        list.push({ id: c.id, label: c.code + " — " + c.name });
                    }
                    return list;
                }
                onActivated: function(idx) {
                    var m = focusCourseDrop.model;
                    if (idx >= 0 && idx < m.length) backend.setFocusCourseId(m[idx].id);
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalButton { text: qsTr("Reset"); onClicked: backend.resetFocus() }
                BrutalButton { text: qsTr("+ Log 25m"); onClicked: { backend.logStudySession(backend.focusCourseId, 25); focusPopover.close(); } }
                Item { Layout.fillWidth: true }
                AccentButton { text: backend.focusRunning ? qsTr("Pause") : qsTr("Start"); onClicked: { backend.startPauseFocus(); focusPopover.close(); } }
            }
        }
    }

    // POPUP 2: Add Alarm
    Popup {
        id: addAlarmPopup
        parent: Overlay.overlay
        modal: true
        focus: true
        anchors.centerIn: parent
        width: Math.min(420, parent ? parent.width - 28 : 420)
        padding: 20
        enter: Transition {}
        exit: Transition {}
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        onOpened: {
            alarmTitleInput.text = "";
            alarmTimeInput.text = "08:00";
            alarmTitleInput.forceInputFocus();
        }

        background: Rectangle { color: win.bgCard; border.color: win.ruleStrong; border.width: 1; radius: 10 }

        ColumnLayout {
            width: parent.width
            spacing: 14

            Text { text: qsTr("New Study Alarm"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 16; font.weight: Font.Bold }
            BrutalField { id: alarmTitleInput; Layout.fillWidth: true; placeholderText: qsTr("Alarm label") }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalField { id: alarmTimeInput; Layout.preferredWidth: 110; text: "08:00"; placeholderText: "HH:MM" }
                BrutalDropdown { id: alarmRepeatDrop; Layout.fillWidth: true; model: ["daily", "weekdays", "once"] }
            }
            BrutalDropdown {
                id: alarmCourseDrop
                Layout.fillWidth: true
                textRole: "label"
                model: {
                    var list = [{ id: "", label: qsTr("General Reminder") }];
                    for (var i = 0; i < backend.courses.length; i++) {
                        var c = backend.courses[i];
                        list.push({ id: c.id, label: c.code + " — " + c.name });
                    }
                    return list;
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                BrutalButton { text: qsTr("Cancel"); flat: true; onClicked: addAlarmPopup.close() }
                AccentButton {
                    text: qsTr("Set Alarm")
                    onClicked: {
                        var cid = alarmCourseDrop.currentIndex >= 0 ? alarmCourseDrop.model[alarmCourseDrop.currentIndex].id : "";
                        if (backend.addAlarm(alarmTitleInput.text, alarmTimeInput.text, alarmRepeatDrop.currentText, cid).length > 0)
                            addAlarmPopup.close();
                    }
                }
            }
        }
    }

    // POPUP 3: Mail Detail Modal
    Popup {
        id: mailDetailPopup
        parent: Overlay.overlay
        modal: true
        focus: true
        anchors.centerIn: parent
        width: Math.min(540, parent ? parent.width - 28 : 540)
        padding: 20
        enter: Transition {}
        exit: Transition {}
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle { color: win.bgCard; border.color: win.ruleStrong; border.width: 1; radius: 10 }

        ColumnLayout {
            width: parent.width
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    text: root.selectedMail ? root.selectedMail.sender : ""
                    color: win.activeAccent
                    font.family: win.uiFont
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                Text { text: root.selectedMail ? root.selectedMail.dateLabel : ""; color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12 }
                BrutalButton { text: "×"; flat: true; implicitWidth: 26; implicitHeight: 26; leftPadding: 0; rightPadding: 0; onClicked: mailDetailPopup.close() }
            }

            Text {
                Layout.fillWidth: true
                text: root.selectedMail ? root.selectedMail.subject : ""
                color: win.inkPrimary
                font.family: win.uiFont
                font.pixelSize: 17
                font.weight: Font.Bold
                wrapMode: Text.WordWrap
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: sumTxt.implicitHeight + 24
                color: win.bgBase
                radius: 8
                border.width: 1
                border.color: win.ruleColor
                Text {
                    id: sumTxt
                    anchors.fill: parent
                    anchors.margins: 12
                    text: root.selectedMail ? root.selectedMail.summary : ""
                    color: win.inkPrimary
                    font.family: win.uiFont
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap
                    lineHeight: 1.45
                }
            }

            Text {
                visible: root.selectedMail !== null && root.selectedMail.snippet.length > 0
                Layout.fillWidth: true
                text: root.selectedMail ? root.selectedMail.snippet : ""
                color: win.inkSecondary
                font.family: win.uiFont
                font.pixelSize: 12
                wrapMode: Text.WordWrap
                lineHeight: 1.45
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalButton {
                    text: qsTr("Dismiss")
                    flat: true
                    onClicked: {
                        if (root.selectedMail) backend.dismissMailItem(root.selectedMail.id);
                        mailDetailPopup.close();
                    }
                }
                BrutalButton {
                    visible: root.selectedMail !== null && root.selectedMail.threadUrl.length > 0
                    text: qsTr("Open in Gmail")
                    onClicked: {
                        var u = root.selectedMail.threadUrl;
                        mailDetailPopup.close();
                        root.openPortalUrl(u, "gmail");
                    }
                }
                Item { Layout.fillWidth: true }
                AccentButton {
                    text: (root.selectedMail && root.selectedMail.convertedToTask) ? qsTr("Task Added") : qsTr("Add to Tasks")
                    enabled: root.selectedMail !== null && !root.selectedMail.convertedToTask
                    onClicked: {
                        if (root.selectedMail) backend.convertMailToTask(root.selectedMail.id);
                        mailDetailPopup.close();
                    }
                }
            }
        }
    }
}
