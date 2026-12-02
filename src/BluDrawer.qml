import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Quick-access slide-over Blu mascot AI tutor drawer (shortcut: B or top bar Blu orb)
Popup {
    id: drawer
    parent: Overlay.overlay
    modal: true
    focus: true
    x: parent ? parent.width - width - 16 : 0
    y: 16
    width: Math.min(440, parent ? parent.width - 32 : 440)
    height: parent ? parent.height - 32 : 760
    padding: 0
    enter: Transition { NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 130 } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 100 } }
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    Overlay.modal: Rectangle { color: win.bgVoid; opacity: 0.68 }

    signal openFullBluTab()
    signal syncMoodleAttendance()
    signal openStudyNote(string noteId, string courseId, string externalPath)
    property string selectedCourseId: ""

    function courseLabel() {
        var id = backend.bluActiveCourseId;
        if (!id) return qsTr("All Courses");
        var courses = backend.courses || [];
        for (var i = 0; i < courses.length; i++)
            if (courses[i].id === id) return courses[i].code + " · " + courses[i].name;
        return qsTr("Selected course");
    }

    onOpened: {
        chatField.forceActiveFocus();
        chatList.positionViewAtEnd();
    }

    Connections {
        target: backend
        function onBluChanged() {
            chatList.positionViewAtEnd();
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

        // Header
        Rectangle {
            Layout.fillWidth: true
            height: 78
            color: win.bgVoid
            radius: 12
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 12; color: win.bgVoid }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                spacing: 10

                BluOrb {
                    orbSize: 32
                    mood: backend.bluStatusMood
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 4
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: qsTr("Blu · Course Mentor")
                        color: win.inkPrimary
                        font.family: win.uiFont
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: drawer.courseLabel()
                        color: win.inkSecondary
                        font.family: win.uiFont
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    BluStatusBadge {
                        text: backend.bluBusy ? qsTr("Thinking…") : backend.bluConnectionStatus
                        Layout.minimumWidth: 0
                        Layout.maximumWidth: Math.max(80, drawer.width - 220)
                    }
                }

                BrutalButton {
                    text: (backend.bluDrafts || []).length > 0
                          ? qsTr("Review drafts (%1)").arg((backend.bluDrafts || []).length)
                          : qsTr("Open Blu")
                    flat: true
                    implicitHeight: 28
                    onClicked: {
                        drawer.close();
                        drawer.openFullBluTab();
                    }
                }

                BrutalButton {
                    text: "×"
                    flat: true
                    implicitWidth: 28
                    implicitHeight: 28
                    leftPadding: 0
                    rightPadding: 0
                    onClicked: drawer.close()
                }
            }
        }

        // Quick Action Strip
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: quickFlow.implicitHeight + 16
            color: win.bgBase
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

            Flow {
                id: quickFlow
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

                BrutalButton {
                    text: qsTr("Caveman")
                    active: backend.bluCavemanMode
                    activeBorderColor: win.inkWarn
                    activeTextColor: win.inkWarn
                    implicitHeight: 28
                    onClicked: backend.bluCavemanMode = !backend.bluCavemanMode
                }
                BrutalButton {
                    text: qsTr("+ File")
                    enabled: !backend.bluBusy
                    implicitHeight: 28
                    onClicked: backend.pickBluAttachment()
                }
                BrutalButton {
                    text: qsTr("Sync Moodle")
                    implicitHeight: 28
                    onClicked: {
                        drawer.close();
                        drawer.syncMoodleAttendance();
                    }
                }
                BrutalButton {
                    text: qsTr("Summarize Courses")
                    enabled: !backend.bluBusy
                    implicitHeight: 28
                    onClicked: backend.summarizeCourseworkWithBlu(drawer.selectedCourseId)
                }
                BrutalButton {
                    text: qsTr("Optimize Schedule")
                    enabled: !backend.bluBusy
                    implicitHeight: 28
                    onClicked: backend.optimizeScheduleWithBlu()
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

        // Chat Feed
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - 48
                visible: backend.bluMessages.length === 0
                spacing: 12

                BluOrb {
                    Layout.alignment: Qt.AlignHCenter
                    orbSize: 52
                    mood: backend.bluStatusMood
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("Hey, I'm Blu")
                    color: win.inkPrimary
                    font.family: win.uiFont
                    font.pixelSize: 17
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
                    text: qsTr("I can use your synced coursework, timetable, attendance when your Moodle site allows it, notes, PDFs, and college mail. Ask me to explain topics, quiz you, or plan your study day.")
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 6
                    Repeater {
                        model: [
                            qsTr("Make study notes for my weakest course"),
                            qsTr("Which classes can I safely skip vs must attend?"),
                            qsTr("Summarize my pending coursework and exam priorities."),
                            qsTr("Build a realistic study plan for today's free slots.")
                        ]
                        delegate: BrutalButton {
                            required property string modelData
                            Layout.fillWidth: true
                            text: modelData
                            enabled: !backend.bluBusy
                            onClicked: backend.askBlu(modelData, drawer.selectedCourseId)
                        }
                    }
                }
            }

            ListView {
                id: chatList
                anchors.fill: parent
                anchors.margins: 14
                visible: backend.bluMessages.length > 0
                spacing: 10
                clip: true
                model: backend.bluMessages
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isUser: modelData.role === "user"
                    readonly property var msgAttachments: modelData.attachments || []
                    width: ListView.view.width
                    implicitHeight: msgCol.implicitHeight + 20
                    radius: 10
                    color: isUser ? win.bgCardHover : win.bgCard
                    border.width: 1
                                border.color: isUser ? win.ruleStrong : (modelData.isError ? win.inkDanger : win.ruleColor)

                    ColumnLayout {
                        id: msgCol
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: isUser ? qsTr("You") : qsTr("Blu")
                                color: isUser ? win.inkSecondary : win.activeAccent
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
                            spacing: 6
                            Repeater {
                                model: msgAttachments
                                delegate: Rectangle {
                                    required property var modelData
                                    width: drwAttRow.implicitWidth + 12
                                    height: modelData.isImage ? 40 : 24
                                    radius: 5
                                    color: win.bgElevated
                                    border.width: 1
                                    border.color: win.ruleStrong
                                    RowLayout {
                                        id: drwAttRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Image {
                                            visible: modelData.isImage
                                            source: modelData.previewUrl || ""
                                            Layout.preferredWidth: 30
                                            Layout.preferredHeight: 30
                                            fillMode: Image.PreserveAspectCrop
                                        }
                                        Text {
                                            text: modelData.name || ""
                                            color: win.inkPrimary
                                            font.family: win.monoFont
                                            font.pixelSize: 10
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
                            lineHeight: 1.4
                        }
                        Flow {
                            visible: !isUser && !modelData.isError && !modelData.isDraftNotice && (modelData.text || "").length > 0
                            Layout.fillWidth: true
                            spacing: 10
                            Text {
                                visible: !!(modelData.noteId && modelData.noteId.length > 0)
                                text: qsTr("Open in Study Studio ↗")
                                color: win.activeAccent
                                font.family: win.uiFont
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                TapHandler {
                                    onTapped: {
                                        drawer.close();
                                        drawer.openStudyNote(modelData.noteId, modelData.courseId, modelData.externalPath || "");
                                    }
                                }
                            }
                            Text {
                                visible: !!(modelData.externalPath && modelData.externalPath.length > 0)
                                text: qsTr("Open .md")
                                color: win.inkSafe
                                font.family: win.uiFont
                                font.pixelSize: 11
                                TapHandler { onTapped: backend.openLocalPath(modelData.externalPath) }
                            }
                            Text {
                                visible: !(modelData.noteId && modelData.noteId.length > 0)
                                text: qsTr("Save as Note")
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 11
                                TapHandler {
                                    onTapped: {
                                        var messageCourseId = modelData.courseId;
                                        var nid = backend.saveBluResponseAsNote(messageCourseId, "", modelData.text);
                                        if (nid.length > 0) {
                                            drawer.close();
                                            drawer.openStudyNote(nid, messageCourseId, "");
                                        }
                                    }
                                }
                            }
                            Text {
                                visible: !(modelData.externalPath && modelData.externalPath.length > 0)
                                text: qsTr("Save .md File")
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 11
                                TapHandler { onTapped: backend.exportStudyGuideFile(modelData.courseId, modelData.noteTitle || "", modelData.text, true) }
                            }
                        }
                    }
                }
            }

            DropArea {
                id: drawerDropArea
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
                    visible: drawerDropArea.containsDrag
                    radius: 10
                    color: win.bgVoid
                    opacity: 0.86
                    border.width: 2
                    border.color: win.activeAccent
                    Text {
                        anchors.centerIn: parent
                        text: qsTr("Drop image, PDF, or code file for Blu")
                        color: win.inkPrimary
                        font.family: win.uiFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                }
            }
        }

        // Staged Attachments Bar
        Rectangle {
            visible: backend.bluAttachments.length > 0
            Layout.fillWidth: true
            implicitHeight: drawerAttachFlow.implicitHeight + 12
            color: win.bgBase
            Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: win.ruleColor }

            Flow {
                id: drawerAttachFlow
                anchors.fill: parent
                anchors.margins: 6
                spacing: 6
                Repeater {
                    model: backend.bluAttachments
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        height: modelData.isImage ? 34 : 24
                        width: drwStRow.implicitWidth + 12
                        radius: 6
                        color: win.bgElevated
                        border.width: 1
                        border.color: win.ruleStrong
                        RowLayout {
                            id: drwStRow
                            anchors.centerIn: parent
                            spacing: 6
                            Image {
                                visible: modelData.isImage
                                source: modelData.previewUrl || ""
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                fillMode: Image.PreserveAspectCrop
                            }
                            Text {
                                text: modelData.name || ""
                                color: win.inkPrimary
                                font.family: win.monoFont
                                font.pixelSize: 10
                            }
                            Text {
                                text: "×"
                                color: win.inkSecondary
                                font.pixelSize: 12
                                TapHandler { onTapped: backend.removeBluAttachment(index) }
                            }
                        }
                    }
                }
            }
        }

        // Composer
        Rectangle {
            Layout.fillWidth: true
            height: 62
            color: win.bgVoid
            radius: 12
            Rectangle { anchors.top: parent.top; width: parent.width; height: 12; color: win.bgVoid }
            Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: win.ruleColor }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                BrutalField {
                    id: chatField
                    Layout.fillWidth: true
                    placeholderText: qsTr("Ask Blu about courses, screenshots, DevTools bugs...")
                    onAccepted: {
                        if ((text.trim().length > 0 || backend.bluAttachments.length > 0) && !backend.bluBusy) {
                            backend.askBlu(text.trim(), drawer.selectedCourseId);
                            text = "";
                        }
                    }
                }

                AccentButton {
                    text: backend.bluBusy ? qsTr("...") : qsTr("Ask")
                    enabled: (chatField.text.trim().length > 0 || backend.bluAttachments.length > 0) && !backend.bluBusy
                    onClicked: {
                        backend.askBlu(chatField.text.trim(), drawer.selectedCourseId);
                        chatField.text = "";
                    }
                }
            }
        }
    }
}
