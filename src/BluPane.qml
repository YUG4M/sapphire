import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Dedicated Full Blu AI Tutor, Coursework Summarizer, Moodle Attendance & Schedule Optimizer Workspace
Item {
    id: root
    signal syncMoodleAttendance()
    signal openCourseDetails(string courseId)
    signal openSettings()

    property string selectedCourseId: ""

    function courseChoices() {
        var out = [{ id: "", label: qsTr("All Courses (Full Context)") }];
        for (var i = 0; i < backend.courses.length; i++) {
            var c = backend.courses[i];
            out.push({ id: c.id, label: c.code + " · " + c.name });
        }
        return out;
    }

    Connections {
        target: backend
        function onBluChanged() {
            studioChatList.positionViewAtEnd();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: win.uiPad
        spacing: 16

        // Top Blu Mascot Banner + One-Click Intelligence Actions
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: heroRow.implicitHeight + 32
            radius: 10
            color: win.bgCard
            border.width: 1
            border.color: win.ruleColor

            RowLayout {
                id: heroRow
                anchors.fill: parent
                anchors.margins: 16
                spacing: 16

                BluOrb {
                    orbSize: 44
                    mood: backend.bluStatusMood
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: qsTr("Blu")
                        color: win.inkPrimary
                        font.family: win.uiFont
                        font.pixelSize: 16
                        font.weight: Font.Bold
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: win.inkSecondary
                        font.family: win.uiFont
                        font.pixelSize: 12
                        text: backend.lmsAttendanceLastSynced.length > 0
                              ? qsTr("%1 courses · %2 notes · %3 docs synced")
                                    .arg(backend.courses.length).arg(backend.notes.length).arg(backend.documents.length)
                              : qsTr("Course mentor, coursework brief & schedule optimizer")
                    }
                }

                BrutalButton {
                    text: qsTr("Caveman")
                    active: backend.bluCavemanMode
                    activeBorderColor: win.inkWarn
                    activeTextColor: win.inkWarn
                    onClicked: backend.bluCavemanMode = !backend.bluCavemanMode
                }
                BrutalButton {
                    text: qsTr("Sync Attendance")
                    onClicked: root.syncMoodleAttendance()
                }
                BrutalButton {
                    text: backend.bluBusy ? qsTr("Working...") : qsTr("Summarize Coursework")
                    enabled: !backend.bluBusy
                    onClicked: backend.summarizeCourseworkWithBlu(root.selectedCourseId)
                }
                AccentButton {
                    text: backend.bluBusy ? qsTr("Optimizing...") : qsTr("Optimize Schedule")
                    enabled: !backend.bluBusy
                    onClicked: backend.optimizeScheduleWithBlu()
                }
            }
        }

        // Main Split: Left (Coursework Brief + Optimized Schedule + LMS Standing) | Right (Interactive Teacher Chat)
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16

            // LEFT 50%: Coursework Summary + Optimized Schedule + Moodle Standing
            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 50
                contentWidth: availableWidth
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                ColumnLayout {
                    width: parent.width
                    spacing: 14

                    // Coursework Brief Card
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: briefCol.implicitHeight + 32
                        radius: 10
                        color: win.bgCard
                        border.width: 1
                        border.color: win.ruleColor

                        ColumnLayout {
                            id: briefCol
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: qsTr("Coursework & Exam Brief")
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }
                                Item { Layout.fillWidth: true }
                                BrutalButton {
                                    text: qsTr("Refresh")
                                    flat: true
                                    implicitHeight: 26
                                    enabled: !backend.bluBusy
                                    onClicked: backend.summarizeCourseworkWithBlu(root.selectedCourseId)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: backend.bluSummary.length > 0
                                      ? backend.bluSummary
                                      : qsTr("No coursework brief generated yet. Click Summarize Coursework to let Blu digest your syllabus units, notes, attached PDFs, deadlines, and attendance margins.")
                                textFormat: backend.bluSummary.length > 0 ? Text.MarkdownText : Text.PlainText
                                wrapMode: Text.WordWrap
                                color: backend.bluSummary.length > 0 ? win.inkPrimary : win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 13
                                lineHeight: 1.45
                            }
                        }
                    }

                    // Optimized Schedule Card
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: planCol.implicitHeight + 32
                        radius: 10
                        color: win.bgCard
                        border.width: 1
                        border.color: win.ruleColor

                        ColumnLayout {
                            id: planCol
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: qsTr("Optimized Study Schedule")
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    visible: backend.bluLastOptimized.length > 0
                                    text: "· " + backend.bluLastOptimized
                                    color: win.inkMuted
                                    font.family: win.uiFont
                                    font.pixelSize: 11
                                }
                                Item { Layout.fillWidth: true }
                                AccentButton {
                                    visible: backend.bluSchedulePlan.length > 0
                                    text: qsTr("Apply All")
                                    implicitHeight: 28
                                    onClicked: backend.applyAllBluScheduleBlocks()
                                }
                            }

                            Text {
                                visible: backend.bluSchedulePlan.length === 0
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 13
                                text: qsTr("Click Optimize Schedule to generate conflict-free study blocks in your open timetable gaps, weighted by attendance risk and upcoming exams.")
                            }

                            Repeater {
                                model: backend.bluSchedulePlan
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    implicitHeight: blkCol.implicitHeight + 20
                                    radius: 8
                                    color: win.bgBase
                                    border.width: 1
                                    border.color: modelData.priority === "high" ? win.inkDanger : win.ruleColor

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 12

                                        ColumnLayout {
                                            Layout.preferredWidth: 88
                                            spacing: 2
                                            Text {
                                                text: modelData.dayLabel || "Today"
                                                color: win.activeAccent
                                                font.family: win.uiFont
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                            }
                                            Text {
                                                text: (modelData.startTime || "16:00") + " · " + (modelData.durationMin || 45) + "m"
                                                color: win.inkSecondary
                                                font.family: win.monoFont
                                                font.pixelSize: 10
                                            }
                                        }

                                        ColumnLayout {
                                            id: blkCol
                                            Layout.fillWidth: true
                                            spacing: 3
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                Text {
                                                    text: modelData.courseCode || "STUDY"
                                                    color: "#7DD3FC"
                                                    font.family: win.monoFont
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.title || ""
                                                    color: win.inkPrimary
                                                    font.family: win.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                    elide: Text.ElideRight
                                                }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.reason || ""
                                                color: win.inkSecondary
                                                font.family: win.uiFont
                                                font.pixelSize: 11
                                                wrapMode: Text.WordWrap
                                            }
                                        }

                                        BrutalButton {
                                            text: modelData.applied ? qsTr("Added ✓") : qsTr("Apply")
                                            enabled: !modelData.applied
                                            implicitHeight: 28
                                            onClicked: backend.applyBluScheduleBlock(index)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Course Attendance Standing (Synced from Moodle Source of Truth)
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: attCol.implicitHeight + 32
                        radius: 10
                        color: win.bgCard
                        border.width: 1
                        border.color: win.ruleColor

                        ColumnLayout {
                            id: attCol
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: qsTr("Attendance Watch")
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: qsTr("Overall %1%").arg(Number(backend.overallAttendance).toLocaleString(Qt.locale(), 'f', 1))
                                    color: backend.overallAttendance >= backend.defaultMinAttendance ? win.inkSafe : win.inkDanger
                                    font.family: win.monoFont
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                            }

                            Text {
                                visible: backend.courses.length === 0
                                text: qsTr("No courses yet. Sync SICSR timetable or Moodle Attendance.")
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 12
                            }

                            Repeater {
                                model: backend.courses
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 44
                                    radius: 8
                                    color: win.bgBase

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        Text {
                                            Layout.preferredWidth: 74
                                            text: modelData.code
                                            color: win.inkPrimary
                                            font.family: win.monoFont
                                            font.pixelSize: 11
                                            font.bold: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: win.inkSecondary
                                            font.family: win.uiFont
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: modelData.status === "danger"
                                                  ? qsTr("Need %1").arg(modelData.mustAttend)
                                                  : (modelData.totalClasses > 0 ? qsTr("Skip %1").arg(modelData.safeToSkip) : "0/0")
                                            color: modelData.status === "danger" ? win.inkDanger : win.inkMuted
                                            font.family: win.uiFont
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            Layout.preferredWidth: 48
                                            horizontalAlignment: Text.AlignRight
                                            text: Math.round(modelData.attendancePercent) + "%"
                                            color: modelData.status === "danger" ? win.inkDanger
                                                 : (modelData.status === "warning" ? win.inkWarn : win.inkSafe)
                                            font.family: win.monoFont
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                    }
                                    TapHandler { onTapped: root.openCourseDetails(modelData.id) }
                                }
                            }
                        }
                    }
                }
            }

            // RIGHT 50%: Interactive Teacher Chat with Blu
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 50
                radius: 10
                color: win.bgCard
                border.width: 1
                border.color: win.ruleColor

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Chat Toolbar
                    Rectangle {
                        Layout.fillWidth: true
                        height: 52
                        color: win.bgBase
                        radius: 10
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 10; color: win.bgBase }
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 10

                            Text {
                                text: qsTr("Ask Blu")
                                color: win.inkPrimary
                                font.family: win.uiFont
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                            }

                            BrutalDropdown {
                                id: courseScopeDrop
                                Layout.fillWidth: true
                                model: root.courseChoices()
                                textRole: "label"
                                onActivated: function(idx) {
                                    root.selectedCourseId = model[idx].id;
                                }
                            }

                            BrutalButton {
                                text: qsTr("AI Settings")
                                flat: true
                                implicitHeight: 28
                                onClicked: root.openSettings()
                            }
                            BrutalButton {
                                text: qsTr("Clear")
                                flat: true
                                implicitHeight: 28
                                visible: backend.bluMessages.length > 0
                                onClicked: backend.clearBluChat()
                            }
                        }
                    }

                    // Messages List
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: Math.min(420, parent.width - 48)
                            visible: backend.bluMessages.length === 0
                            spacing: 12

                            BluOrb {
                                Layout.alignment: Qt.AlignHCenter
                                orbSize: 58
                                mood: backend.bluStatusMood
                            }
                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: qsTr("Your Sapphire Study Mentor")
                                color: win.inkPrimary
                                font.family: win.uiFont
                                font.pixelSize: 16
                                font.weight: Font.Bold
                            }
                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                color: win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 12
                                lineHeight: 1.45
                                text: qsTr("Ask Blu to teach concepts from your attached PDFs & notes, quiz you with flashcards, or suggest what classes to prioritize.")
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 8
                                Repeater {
                                    model: [
                                        qsTr("Quiz me from my notes"),
                                        qsTr("What should I study right now?"),
                                        qsTr("Explain active Doing syllabus topics"),
                                        qsTr("Debug DevTools / uploaded code or screenshot")
                                    ]
                                    delegate: BrutalButton {
                                        required property string modelData
                                        text: modelData
                                        enabled: !backend.bluBusy
                                        implicitHeight: 30
                                        onClicked: backend.askBlu(modelData, root.selectedCourseId)
                                    }
                                }
                            }
                        }

                        ListView {
                            id: studioChatList
                            anchors.fill: parent
                            anchors.margins: 16
                            visible: backend.bluMessages.length > 0
                            spacing: 12
                            clip: true
                            model: backend.bluMessages
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool isUser: modelData.role === "user"
                                readonly property var msgAttachments: modelData.attachments || []
                                width: ListView.view.width
                                implicitHeight: sMsgCol.implicitHeight + 22
                                radius: 10
                                color: isUser ? win.bgCardHover : win.bgBase
                                border.width: 1
                                border.color: isUser ? win.ruleStrong : (modelData.isError ? win.inkDanger : "#1F3447")

                                ColumnLayout {
                                    id: sMsgCol
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 6

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: isUser ? qsTr("You") : qsTr("Blu")
                                            color: isUser ? win.inkSecondary : "#7DD3FC"
                                            font.family: win.uiFont
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                        }
                                        Item { Layout.fillWidth: true }
                                        Text {
                                            text: modelData.time || ""
                                            color: win.inkMuted
                                            font.family: win.monoFont
                                            font.pixelSize: 10
                                        }
                                    }

                                    Flow {
                                        visible: msgAttachments.length > 0
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Repeater {
                                            model: msgAttachments
                                            delegate: Rectangle {
                                                required property var modelData
                                                width: attBubbleRow.implicitWidth + 14
                                                height: modelData.isImage ? 48 : 28
                                                radius: 6
                                                color: win.bgElevated
                                                border.width: 1
                                                border.color: win.ruleStrong
                                                RowLayout {
                                                    id: attBubbleRow
                                                    anchors.centerIn: parent
                                                    spacing: 6
                                                    Image {
                                                        visible: modelData.isImage
                                                        source: modelData.previewUrl || ""
                                                        Layout.preferredWidth: 36
                                                        Layout.preferredHeight: 36
                                                        fillMode: Image.PreserveAspectCrop
                                                    }
                                                    Text {
                                                        text: modelData.name || ""
                                                        color: win.inkPrimary
                                                        font.family: win.monoFont
                                                        font.pixelSize: 11
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.text || ""
                                        textFormat: isUser ? Text.PlainText : Text.MarkdownText
                                        wrapMode: Text.WordWrap
                                        color: modelData.isError ? win.inkDanger : win.inkPrimary
                                        font.family: win.uiFont
                                        font.pixelSize: 13
                                        lineHeight: 1.45
                                    }
                                }
                            }
                        }

                        DropArea {
                            id: studioDropArea
                            anchors.fill: parent
                            onDropped: function(drop) {
                                if (drop.hasUrls) {
                                    for (var i = 0; i < drop.urls.length; i++)
                                        backend.addBluAttachment(drop.urls[i].toString());
                                }
                            }
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 8
                                visible: studioDropArea.containsDrag
                                radius: 10
                                color: "#D9050506"
                                border.width: 2
                                border.color: win.activeAccent
                                Text {
                                    anchors.centerIn: parent
                                    text: qsTr("Drop images, PDFs, HAR, logs, or source files for Blu")
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }
                            }
                        }
                    }

                    // Staged Attachments Strip
                    Rectangle {
                        visible: backend.bluAttachments.length > 0 || backend.bluLastContext7Lib.length > 0
                        Layout.fillWidth: true
                        implicitHeight: studioAttachFlow.implicitHeight + 14
                        color: win.bgBase
                        Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: win.ruleColor }

                        Flow {
                            id: studioAttachFlow
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            Rectangle {
                                visible: backend.bluLastContext7Lib.length > 0
                                height: 26
                                width: c7PillTxt.implicitWidth + 16
                                radius: 6
                                color: win.bgElevated
                                border.width: 1
                                border.color: "#1F3447"
                                Text {
                                    id: c7PillTxt
                                    anchors.centerIn: parent
                                    text: "Context7: " + backend.bluLastContext7Lib
                                    color: "#7DD3FC"
                                    font.family: win.monoFont
                                    font.pixelSize: 10
                                }
                            }

                            Repeater {
                                model: backend.bluAttachments
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    height: modelData.isImage ? 36 : 26
                                    width: stAttRow.implicitWidth + 14
                                    radius: 6
                                    color: win.bgElevated
                                    border.width: 1
                                    border.color: win.ruleStrong

                                    RowLayout {
                                        id: stAttRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Image {
                                            visible: modelData.isImage
                                            source: modelData.previewUrl || ""
                                            Layout.preferredWidth: 26
                                            Layout.preferredHeight: 26
                                            fillMode: Image.PreserveAspectCrop
                                        }
                                        Text {
                                            text: (modelData.name || "") + " (" + (modelData.sizeLabel || "") + ")"
                                            color: win.inkPrimary
                                            font.family: win.monoFont
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            text: "×"
                                            color: win.inkSecondary
                                            font.pixelSize: 13
                                            TapHandler { onTapped: backend.removeBluAttachment(index) }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Bottom Chat Input
                    Rectangle {
                        Layout.fillWidth: true
                        height: 60
                        color: win.bgBase
                        radius: 10
                        Rectangle { anchors.top: parent.top; width: parent.width; height: 10; color: win.bgBase }
                        Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: win.ruleColor }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 8

                            BrutalButton {
                                text: qsTr("+ File")
                                implicitHeight: 34
                                enabled: !backend.bluBusy
                                onClicked: backend.pickBluAttachment()
                            }

                            BrutalField {
                                id: studioInput
                                Layout.fillWidth: true
                                placeholderText: qsTr("Ask Blu about courses, screenshots, DevTools bugs, or /docs <lib>...")
                                onAccepted: {
                                    if ((text.trim().length > 0 || backend.bluAttachments.length > 0) && !backend.bluBusy) {
                                        backend.askBlu(text.trim(), root.selectedCourseId);
                                        text = "";
                                    }
                                }
                            }

                            AccentButton {
                                text: backend.bluBusy ? qsTr("Thinking...") : qsTr("Send")
                                enabled: (studioInput.text.trim().length > 0 || backend.bluAttachments.length > 0) && !backend.bluBusy
                                onClicked: {
                                    backend.askBlu(studioInput.text.trim(), root.selectedCourseId);
                                    studioInput.text = "";
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
