import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// True edge-to-edge fullscreen takeover alarm overlay with pulsing urgent red/bone border.
Item {
    id: alarmOverlay
    anchors.fill: parent
    z: 999
    visible: backend.hasActiveAlarm

    property bool pulseHigh: false

    Timer {
        interval: 650
        running: alarmOverlay.visible
        repeat: true
        onTriggered: alarmOverlay.pulseHigh = !alarmOverlay.pulseHigh
    }

    // Absorb all clicks/keys behind the alarm takeover
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {}
    }

    Shortcut {
        sequence: "Return"
        enabled: alarmOverlay.visible
        context: Qt.ApplicationShortcut
        onActivated: backend.dismissActiveAlarm()
    }
    Shortcut {
        sequence: "Escape"
        enabled: alarmOverlay.visible
        context: Qt.ApplicationShortcut
        onActivated: backend.dismissActiveAlarm()
    }
    Shortcut {
        sequence: "Space"
        enabled: alarmOverlay.visible
        context: Qt.ApplicationShortcut
        onActivated: backend.snoozeActiveAlarm(5)
    }

    Rectangle {
        anchors.fill: parent
        color: "#070708"
        border.width: 4
        border.color: alarmOverlay.pulseHigh ? win.inkDanger : win.inkPrimary

        Behavior on border.color {
            ColorAnimation { duration: 280 }
        }

        // Top warning telemetry strip
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 40
            color: alarmOverlay.pulseHigh ? win.inkDanger : win.bgElevated
            Behavior on color { ColorAnimation { duration: 280 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                Text {
                    text: qsTr("SAPPHIRE // FULLSCREEN ALARM TAKEOVER")
                    color: alarmOverlay.pulseHigh ? "#0A0A0A" : win.inkDanger
                    font.family: win.monoFont
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 1.6
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: ((backend.activeAlarm.kind || "ALARM") + " · SOUND: " + (backend.activeAlarm.soundProfile || backend.alarmSoundProfile)).toUpperCase()
                    color: alarmOverlay.pulseHigh ? "#0A0A0A" : win.inkPrimary
                    font.family: win.monoFont
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 1.4
                }
            }
        }

        // Center alarm panel
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(680, parent.width - 64)
            height: alarmCol.implicitHeight + 64
            color: win.bgCard
            radius: 12
            border.width: 2
            border.color: win.inkDanger

            ColumnLayout {
                id: alarmCol
                anchors.centerIn: parent
                width: parent.width - 64
                spacing: 18

                Text {
                    text: backend.formatClockTime(backend.activeAlarm.timeLabel || Qt.formatTime(new Date(), "HH:mm"))
                    color: win.inkDanger
                    font.family: win.monoFont
                    font.pixelSize: 72
                    font.bold: true
                    font.letterSpacing: 2.0
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: win.ruleStrong
                }

                Text {
                    Layout.fillWidth: true
                    text: backend.activeAlarm.title || qsTr("Study Reminder")
                    color: win.inkPrimary
                    font.family: win.uiFont
                    font.pixelSize: 24
                    font.weight: Font.DemiBold
                    wrapMode: Text.WordWrap
                }

                Text {
                    Layout.fillWidth: true
                    visible: (backend.activeAlarm.subtitle || "").length > 0
                    text: backend.activeAlarm.subtitle || ""
                    color: win.inkSecondary
                    font.family: win.uiFont
                    font.pixelSize: 14
                    lineHeight: 1.4
                    wrapMode: Text.WordWrap
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: win.ruleColor
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    BrutalButton {
                        text: qsTr("Snooze +5m (Space)")
                        implicitHeight: 38
                        onClicked: backend.snoozeActiveAlarm(5)
                    }
                    BrutalButton {
                        text: qsTr("Snooze +10m")
                        implicitHeight: 38
                        onClicked: backend.snoozeActiveAlarm(10)
                    }
                    BrutalButton {
                        text: qsTr("Snooze +15m")
                        implicitHeight: 38
                        onClicked: backend.snoozeActiveAlarm(15)
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        implicitWidth: dismissTxt.implicitWidth + 32
                        implicitHeight: 38
                        radius: 8
                        color: dismissHover.hovered ? win.inkPrimary : win.inkDanger
                        Text {
                            id: dismissTxt
                            anchors.centerIn: parent
                            text: qsTr("Dismiss (Enter / Esc)")
                            color: "#000000"
                            font.family: win.uiFont
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        HoverHandler { id: dismissHover }
                        TapHandler { onTapped: backend.dismissActiveAlarm() }
                    }
                }
            }
        }
    }
}
