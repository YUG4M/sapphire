import QtQuick
import QtQuick.Controls

Item {
    id: fieldRoot
    property alias text: input.text
    property string placeholderText: ""
    property alias font: input.font
    property alias echoMode: input.echoMode
    property alias readOnly: input.readOnly
    property alias activeFocusOnInput: input.activeFocus
    property color borderColor: input.activeFocus ? win.activeAccent : win.ruleStrong
    property color fillColor: win.bgBase
    signal accepted()
    signal textEdited()

    implicitHeight: 38
    implicitWidth: 200

    function forceInputFocus() {
        input.forceActiveFocus();
    }

    Rectangle {
        anchors.fill: parent
        color: fieldRoot.fillColor
        border.width: 1
        border.color: fieldRoot.borderColor
        radius: 8

        Behavior on border.color { ColorAnimation { duration: 110 } }
    }

    Text {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        verticalAlignment: Text.AlignVCenter
        visible: input.text.length === 0
        text: fieldRoot.placeholderText
        color: win.inkSecondary
        font: input.font
        elide: Text.ElideRight
    }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        verticalAlignment: TextInput.AlignVCenter
        color: win.inkPrimary
        selectionColor: win.activeAccent
        selectedTextColor: win.activeAccentFg
        font.family: win.uiFont
        font.pixelSize: 13
        selectByMouse: true
        clip: true
        onAccepted: fieldRoot.accepted()
        onTextEdited: fieldRoot.textEdited()
    }
}
