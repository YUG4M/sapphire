import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    signal openAddSlot()
    signal openPortals()
    signal openCourseDetails(string courseId)

    property bool showWeekend: false

    readonly property int todayDow: (new Date()).getDay() === 0 ? 7 : (new Date()).getDay()
    readonly property var daysModel: showWeekend
        ? [
            { dow: 1, name: qsTr("Monday") }, { dow: 2, name: qsTr("Tuesday") },
            { dow: 3, name: qsTr("Wednesday") }, { dow: 4, name: qsTr("Thursday") },
            { dow: 5, name: qsTr("Friday") }, { dow: 6, name: qsTr("Saturday") },
            { dow: 7, name: qsTr("Sunday") }
          ]
        : [
            { dow: 1, name: qsTr("Monday") }, { dow: 2, name: qsTr("Tuesday") },
            { dow: 3, name: qsTr("Wednesday") }, { dow: 4, name: qsTr("Thursday") },
            { dow: 5, name: qsTr("Friday") }
          ]

    function slotsForDay(dow) {
        var list = [];
        for (var i = 0; i < backend.timetableSlots.length; i++) {
            var s = backend.timetableSlots[i];
            if (s.dayOfWeek === dow)
                list.push(s);
        }
        return list;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: win.uiPad
        spacing: 14

        // Top Clean Toolbar
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                visible: backend.sicsrBatches.length > 0
                text: qsTr("SICSR Batches: %1").arg(backend.sicsrBatches.join(", "))
                color: win.inkSecondary
                font.family: win.uiFont
                font.pixelSize: 12
            }
            Item { Layout.fillWidth: true }

            BrutalButton {
                text: qsTr("Weekends")
                active: root.showWeekend
                implicitHeight: 32
                onClicked: root.showWeekend = !root.showWeekend
            }
            BrutalButton {
                text: backend.busy ? qsTr("Syncing...") : qsTr("Sync SICSR")
                enabled: !backend.busy
                implicitHeight: 32
                onClicked: backend.sicsrBatches.length > 0 ? backend.syncSicsrTimetable() : root.openPortals()
            }
            BrutalButton {
                id: ttMoreBtn
                text: qsTr("More ▾")
                flat: true
                implicitHeight: 32
                onClicked: ttMenu.open()
                Menu {
                    id: ttMenu
                    y: ttMoreBtn.height + 4
                    width: 190
                    background: Rectangle { color: win.bgCard; border.width: 1; border.color: win.ruleStrong; radius: 8 }
                    MenuItem { text: qsTr("Import .ics File"); onTriggered: backend.pickAndImportIcs() }
                    MenuItem { text: qsTr("Sync Moodle Feed"); onTriggered: backend.moodleFeedUrl ? backend.syncMoodleFeed() : root.openPortals() }
                    MenuItem { text: qsTr("Select SICSR Batches"); onTriggered: root.openPortals() }
                }
            }
            AccentButton {
                text: qsTr("+ Slot")
                implicitHeight: 32
                onClicked: root.openAddSlot()
            }
        }

        // Day Cards Matrix (Horizontally & vertically scrollable)
        ScrollView {
            id: matrixScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: availableHeight
            contentWidth: Math.max(availableWidth, root.daysModel.length * 195)
            clip: true
            ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded; height: 6 }

            RowLayout {
                width: matrixScroll.contentWidth
                height: matrixScroll.availableHeight
                spacing: 10

            Repeater {
                model: root.daysModel
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isToday: modelData.dow === root.todayDow
                    readonly property var daySlots: root.slotsForDay(modelData.dow)
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: win.bgCard
                    border.width: 1
                    border.color: isToday ? win.activeAccent : win.ruleColor

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        Item {
                            Layout.fillWidth: true
                            height: 44
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                Text {
                                    text: modelData.name
                                    color: isToday ? win.activeAccent : win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: isToday ? qsTr("Today") : (daySlots.length > 0 ? String(daySlots.length) : "")
                                    color: isToday ? win.activeAccent : win.inkMuted
                                    font.family: win.uiFont
                                    font.pixelSize: 11
                                }
                            }
                        }

                        ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            contentWidth: availableWidth
                            clip: true
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                            ColumnLayout {
                                width: parent.width
                                spacing: 8
                                Layout.margins: 10

                                Item { height: 2 }

                                Repeater {
                                    model: daySlots
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 10
                                        Layout.rightMargin: 10
                                        implicitHeight: slotCol.implicitHeight + 20
                                        radius: 8
                                        color: slotHover.hovered ? win.bgCardHover : win.bgBase
                                        border.width: 1
                                        border.color: modelData.isNow ? win.inkSafe : win.ruleColor
                                        HoverHandler { id: slotHover }

                                        ColumnLayout {
                                            id: slotCol
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: 10
                                            spacing: 4

                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: backend.formatClockTime(modelData.startTime) + "–" + backend.formatClockTime(modelData.endTime)
                                                    color: modelData.isNow ? win.inkSafe : win.inkSecondary
                                                    font.family: win.monoFont
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                }
                                                Text {
                                                    visible: slotHover.hovered
                                                    text: "×"
                                                    color: win.inkMuted
                                                    font.pixelSize: 13
                                                    TapHandler { onTapped: backend.deleteSlot(modelData.id) }
                                                }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.courseName || modelData.courseCode
                                                color: win.inkPrimary
                                                font.family: win.uiFont
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                                TapHandler { onTapped: root.openCourseDetails(modelData.courseId) }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.kindLabel + (modelData.room ? " · " + modelData.room : "")
                                                color: win.inkSecondary
                                                font.family: win.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: daySlots.length === 0
                                    text: qsTr("No classes")
                                    color: win.inkMuted
                                    font.family: win.uiFont
                                    font.pixelSize: 12
                                    Layout.topMargin: 24
                                    Layout.alignment: Qt.AlignHCenter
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
