import QtQuick
import QtQuick.Controls

Button {
    id: control
    implicitHeight: 32
    leftPadding: 16
    rightPadding: 16
    topPadding: 0
    bottomPadding: 0
    font.family: win.uiFont
    font.pixelSize: 12
    font.weight: Font.Medium

    contentItem: Text {
        text: control.text
        font: control.font
        color: control.enabled ? win.activeAccentFg : win.inkMuted
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    background: Rectangle {
        radius: 8
        color: !control.enabled ? "#19191F"
             : control.pressed ? Qt.darker(win.activeAccent, 1.12)
             : control.hovered ? Qt.lighter(win.activeAccent, 1.08)
             : win.activeAccent

        Behavior on color { ColorAnimation { duration: 100 } }
    }
}
