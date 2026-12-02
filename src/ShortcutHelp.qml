import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Popup {
    id: overlay
    parent: Overlay.overlay
    modal: true
    focus: true
    width: Math.min(520, parent ? parent.width - 28 : 520)
    height: Math.min(490, parent ? parent.height - 28 : 490)
    padding: 18
    enter: Transition {}
    exit: Transition {}
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    Overlay.modal: Rectangle { color: "#A8000000" }

    signal requestClose()
    onClosed: requestClose()

    background: Rectangle {
        color: win.bgCard
        border.color: win.ruleStrong
        border.width: 1
        radius: 12
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: qsTr("Keyboard Shortcuts")
                color: win.inkPrimary
                font.family: win.uiFont
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            Item { Layout.fillWidth: true }
            BrutalButton {
                text: "×"
                flat: true
                implicitWidth: 28
                implicitHeight: 28
                leftPadding: 0
                rightPadding: 0
                onClicked: overlay.requestClose()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: win.ruleColor
        }

        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true

            ColumnLayout {
                width: parent.width
                spacing: 0

                Repeater {
                    model: [
                        { key: "1 – 6", desc: qsTr("Switch Gist, Timetable, Courses, Study Studio, Portal, Blu AI") },
                        { key: "1 – 4 (Flipped)", desc: qsTr("Rate active flashcard (Again, Hard, Good, Easy)") },
                        { key: "B", desc: qsTr("Toggle Blu AI Tutor & Optimizer quick drawer") },
                        { key: "Ctrl+K", desc: qsTr("Open global command palette (jump anywhere)") },
                        { key: "Space", desc: qsTr("Check in next class, toggle task, or flip flashcard") },
                        { key: "N", desc: qsTr("Add task, slot, course, or note for current tab") },
                        { key: "F", desc: qsTr("Start or pause focus study timer") },
                        { key: "M / E", desc: qsTr("Open Moodle or Gmail in system browser") },
                        { key: "P", desc: qsTr("Open settings (profile, sync, Blu, alarms)") },
                        { key: "W", desc: qsTr("Toggle weekend columns in Timetable") },
                        { key: "J / K", desc: qsTr("Step selection in Courses, Notes, or Flashcards") },
                        { key: "/", desc: qsTr("Search course notes") },
                        { key: "Ctrl+S", desc: qsTr("Save active note & sync Q:/A: flashcards") },
                        { key: "Ctrl+Z / Ctrl+Y", desc: qsTr("Undo / Redo") },
                        { key: "?", desc: qsTr("Toggle this shortcut overlay") },
                        { key: "Q", desc: qsTr("Quit Sapphire") }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 28
                        color: "transparent"

                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 1
                            color: win.ruleColor
                        }

                        RowLayout {
                            anchors.fill: parent
                            spacing: 12
                            Text {
                                Layout.preferredWidth: 135
                                text: modelData.key
                                color: win.activeAccent
                                font.family: win.monoFont
                                font.pixelSize: 11
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.desc
                                color: win.inkSecondary
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
}
