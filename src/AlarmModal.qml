import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Kinetic peripheral-vision fullscreen alarm takeover with high-speed edge scanners, beacon rings & waveform visualizer.
Item {
    id: alarmOverlay
    anchors.fill: parent
    z: 999
    visible: backend.hasActiveAlarm

    property bool strobeHigh: false
    property real scanProgress: 0.0
    property real ringOneScale: 0.65
    property real ringOneOpacity: 0.7
    property real ringTwoScale: 0.65
    property real ringTwoOpacity: 0.7
    property real cardBreath: 1.0
    property int waveTick: 0

    // Rapid 220ms high-contrast outer strobe for immediate peripheral attention
    Timer {
        interval: 220
        running: alarmOverlay.visible
        repeat: true
        onTriggered: {
            alarmOverlay.strobeHigh = !alarmOverlay.strobeHigh;
            alarmOverlay.waveTick = (alarmOverlay.waveTick + 1) % 64;
        }
    }

    // Perimeter racing scanner beam (top -> right -> bottom -> left continuous kinetic loop)
    NumberAnimation on scanProgress {
        from: 0.0
        to: 1.0
        duration: 900
        loops: Animation.Infinite
        running: alarmOverlay.visible
    }

    // Dual expanding sonar rings behind the center panel
    SequentialAnimation {
        running: alarmOverlay.visible
        loops: Animation.Infinite
        ParallelAnimation {
            NumberAnimation { target: alarmOverlay; property: "ringOneScale"; from: 0.65; to: 1.55; duration: 950; easing.type: Easing.OutCubic }
            NumberAnimation { target: alarmOverlay; property: "ringOneOpacity"; from: 0.65; to: 0.0; duration: 950; easing.type: Easing.OutQuad }
        }
    }
    SequentialAnimation {
        running: alarmOverlay.visible
        loops: Animation.Infinite
        PauseAnimation { duration: 475 }
        ParallelAnimation {
            NumberAnimation { target: alarmOverlay; property: "ringTwoScale"; from: 0.65; to: 1.55; duration: 950; easing.type: Easing.OutCubic }
            NumberAnimation { target: alarmOverlay; property: "ringTwoOpacity"; from: 0.65; to: 0.0; duration: 950; easing.type: Easing.OutQuad }
        }
    }

    // Subtle kinetic scale throb on card
    SequentialAnimation {
        running: alarmOverlay.visible
        loops: Animation.Infinite
        NumberAnimation { target: alarmOverlay; property: "cardBreath"; from: 1.0; to: 1.022; duration: 240; easing.type: Easing.OutQuad }
        NumberAnimation { target: alarmOverlay; property: "cardBreath"; from: 1.022; to: 1.0; duration: 360; easing.type: Easing.InQuad }
    }

    // Absorb all clicks behind the alarm takeover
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
        onActivated: backend.snoozeActiveAlarm(backend.defaultSnoozeMinutes)
    }

    Rectangle {
        anchors.fill: parent
        color: alarmOverlay.strobeHigh ? "#110305" : "#000000"
        border.width: 5
        border.color: alarmOverlay.strobeHigh ? "#FFFFFF" : win.inkDanger
        Behavior on color { ColorAnimation { duration: 90 } }
        Behavior on border.color { ColorAnimation { duration: 90 } }

        // Top racing scanner beam
        Rectangle {
            height: 6
            width: parent.width * 0.28
            radius: 3
            anchors.top: parent.top
            x: (parent.width + width) * ((alarmOverlay.scanProgress * 2.0) % 1.0) - width
            color: alarmOverlay.strobeHigh ? "#FFFFFF" : win.inkDanger
            opacity: 0.95
        }
        // Bottom racing scanner beam (opposite direction)
        Rectangle {
            height: 6
            width: parent.width * 0.28
            radius: 3
            anchors.bottom: parent.bottom
            x: parent.width - ((parent.width + width) * ((alarmOverlay.scanProgress * 2.0) % 1.0))
            color: alarmOverlay.strobeHigh ? win.inkDanger : "#FFFFFF"
            opacity: 0.95
        }
        // Left & right vertical chase bars
        Rectangle {
            width: 6
            height: parent.height * 0.30
            radius: 3
            anchors.left: parent.left
            y: (parent.height + height) * ((alarmOverlay.scanProgress * 2.0 + 0.5) % 1.0) - height
            color: alarmOverlay.strobeHigh ? win.inkDanger : win.activeAccent
            opacity: 0.9
        }
        Rectangle {
            width: 6
            height: parent.height * 0.30
            radius: 3
            anchors.right: parent.right
            y: parent.height - ((parent.height + height) * ((alarmOverlay.scanProgress * 2.0 + 0.5) % 1.0))
            color: alarmOverlay.strobeHigh ? win.activeAccent : win.inkDanger
            opacity: 0.9
        }

        // Top rapid-flash status banner
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 5
            anchors.leftMargin: 5
            anchors.rightMargin: 5
            height: 44
            color: alarmOverlay.strobeHigh ? win.inkDanger : "#140406"
            Behavior on color { ColorAnimation { duration: 90 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                Text {
                    text: "● " + qsTr("SAPPHIRE // ACTIVE ALARM TAKEOVER")
                    color: alarmOverlay.strobeHigh ? "#000000" : win.inkDanger
                    font.family: win.monoFont
                    font.pixelSize: 12
                    font.bold: true
                    font.letterSpacing: 1.4
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: ((backend.activeAlarm.kind || "ALARM") + " · " + (backend.activeAlarm.soundProfile || backend.alarmSoundProfile) + " · " + backend.alarmVolumePercent + "%").toUpperCase()
                    color: alarmOverlay.strobeHigh ? "#000000" : win.inkPrimary
                    font.family: win.monoFont
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 1.2
                }
            }
        }

        // Dual concentric peripheral pulse rings behind center panel
        Rectangle {
            anchors.centerIn: centerPanel
            width: centerPanel.width
            height: centerPanel.height
            radius: 18
            color: "transparent"
            border.width: 3
            border.color: win.inkDanger
            scale: alarmOverlay.ringOneScale
            opacity: alarmOverlay.ringOneOpacity
        }
        Rectangle {
            anchors.centerIn: centerPanel
            width: centerPanel.width
            height: centerPanel.height
            radius: 18
            color: "transparent"
            border.width: 2
            border.color: win.activeAccent
            scale: alarmOverlay.ringTwoScale
            opacity: alarmOverlay.ringTwoOpacity
        }

        // Center kinetic alarm card
        Rectangle {
            id: centerPanel
            anchors.centerIn: parent
            width: Math.min(680, parent.width - 72)
            height: alarmCol.implicitHeight + 64
            color: "#09090B"
            radius: 14
            scale: alarmOverlay.cardBreath
            border.width: 2
            border.color: alarmOverlay.strobeHigh ? "#FFFFFF" : win.inkDanger

            ColumnLayout {
                id: alarmCol
                anchors.centerIn: parent
                width: parent.width - 64
                spacing: 16

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    Text {
                        text: backend.formatClockTime(backend.activeAlarm.timeLabel || Qt.formatTime(new Date(), "HH:mm"))
                        color: alarmOverlay.strobeHigh ? "#FFFFFF" : win.inkDanger
                        font.family: win.monoFont
                        font.pixelSize: 68
                        font.bold: true
                        font.letterSpacing: 2.0
                    }

                    Item { Layout.fillWidth: true }

                    // Animated 14-bar kinetic waveform visualizer
                    Row {
                        spacing: 4
                        Layout.alignment: Qt.AlignVCenter
                        Repeater {
                            model: 14
                            delegate: Rectangle {
                                required property int index
                                readonly property real phase: Math.abs(Math.sin((alarmOverlay.waveTick * 0.65) + index * 0.55))
                                width: 5
                                height: 10 + Math.round(phase * 38)
                                radius: 2
                                anchors.verticalCenter: parent.verticalCenter
                                color: (index % 3 === 0 && alarmOverlay.strobeHigh) ? "#FFFFFF"
                                     : (index % 2 === 0 ? win.inkDanger : win.activeAccent)
                                Behavior on height { NumberAnimation { duration: 140 } }
                            }
                        }
                    }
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
                    font.weight: Font.Bold
                    wrapMode: Text.WordWrap
                }

                Text {
                    Layout.fillWidth: true
                    visible: (backend.activeAlarm.subtitle || "").length > 0
                    text: backend.activeAlarm.subtitle || ""
                    color: win.inkSecondary
                    font.family: win.uiFont
                    font.pixelSize: 14
                    lineHeight: 1.45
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
                        text: qsTr("Snooze +%1m (Space)").arg(backend.defaultSnoozeMinutes)
                        implicitHeight: 38
                        onClicked: backend.snoozeActiveAlarm(backend.defaultSnoozeMinutes)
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
                    AccentButton {
                        visible: (backend.activeAlarm.id || "") === "focus-done" && backend.focusBreakMinutes > 0
                        text: qsTr("Start %1m Break").arg(backend.focusBreakMinutes)
                        implicitHeight: 38
                        onClicked: {
                            backend.dismissActiveAlarm();
                            backend.startBreakPhase();
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        implicitWidth: dismissTxt.implicitWidth + 34
                        implicitHeight: 38
                        radius: 8
                        color: dismissHover.hovered ? "#FFFFFF" : (alarmOverlay.strobeHigh ? "#F87171" : win.inkDanger)
                        Text {
                            id: dismissTxt
                            anchors.centerIn: parent
                            text: qsTr("Dismiss (Enter / Esc)")
                            color: "#000000"
                            font.family: win.uiFont
                            font.pixelSize: 13
                            font.weight: Font.Bold
                        }
                        HoverHandler { id: dismissHover }
                        TapHandler { onTapped: backend.dismissActiveAlarm() }
                    }
                }
            }
        }
    }
}
