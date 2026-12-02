import QtQuick
import QtQuick.Controls

Label {
    padding: 4
    leftPadding: 8
    rightPadding: 8
    color: "#C0D5ED"
    font.family: win.uiFont
    font.pixelSize: 11
    elide: Text.ElideRight

    background: Rectangle {
        color: "#182332"
        border.color: "#34495E"
        radius: height / 2
    }
}
