import QtQuick
import QtQuick.Controls

Button {
    id: control
    implicitHeight: 32
    leftPadding: 14
    rightPadding: 14
    topPadding: 0
    bottomPadding: 0
    font.family: win.uiFont
    font.pixelSize: 12
    font.weight: control.active ? Font.Medium : Font.Normal

    property bool active: false
    property color activeBorderColor: win.ruleStrong
    property color activeTextColor: win.inkPrimary

    contentItem: Text {
        text: control.text
        font: control.font
        color: !control.enabled ? win.inkMuted
             : control.active ? control.activeTextColor
             : control.hovered ? win.inkPrimary : win.inkSecondary
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        radius: 8
        color: control.pressed ? "#222228"
             : control.hovered ? "#1D1D23"
             : (control.active ? "#19191F" : (control.flat ? "transparent" : win.bgCard))
        border.width: control.flat && !control.active && !control.hovered ? 0 : 1
        border.color: control.active ? control.activeBorderColor
                    : control.hovered ? win.ruleStrong : win.ruleColor

        Behavior on color { ColorAnimation { duration: 100 } }
        Behavior on border.color { ColorAnimation { duration: 100 } }
    }
}
