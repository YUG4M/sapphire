import QtQuick
import QtQuick.Controls

Button {
    id: control
    implicitHeight: 34
    leftPadding: 14
    rightPadding: 14
    topPadding: 0
    bottomPadding: 0
    font.family: win.uiFont
    font.pixelSize: 12
    font.weight: control.active ? Font.DemiBold : Font.Medium

    property bool active: false
    property color activeBorderColor: win.activeAccent
    property color activeTextColor: win.inkPrimary

    contentItem: Text {
        text: control.text
        font: control.font
        color: !control.enabled ? win.inkMuted
             : control.active ? control.activeTextColor
             : control.hovered ? win.inkPrimary : win.inkSecondary
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    background: Rectangle {
        radius: 7
        color: control.pressed ? "#1E1E24"
             : control.hovered ? win.bgCardHover
             : (control.active ? "#18181C" : (control.flat ? "transparent" : win.bgCard))
        border.width: control.flat && !control.active && !control.hovered ? 0 : 1
        border.color: control.active ? control.activeBorderColor
                    : control.hovered ? win.ruleStrong : win.ruleColor

        Behavior on color { ColorAnimation { duration: 110 } }
        Behavior on border.color { ColorAnimation { duration: 110 } }
    }
}
