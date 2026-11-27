import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property string label: ""
    property string hint: ""
    property bool checked: false
    signal toggled(bool value)

    implicitHeight: hint.length > 0 ? 46 : 34
    implicitWidth: 240

    RowLayout {
        anchors.fill: parent
        spacing: 14

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                Layout.fillWidth: true
                text: root.label
                color: win.inkPrimary
                font.family: win.uiFont
                font.pixelSize: 13
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            Text {
                visible: root.hint.length > 0
                Layout.fillWidth: true
                text: root.hint
                color: win.inkSecondary
                font.family: win.uiFont
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }

        Rectangle {
            width: 44
            height: 24
            radius: 12
            color: root.checked ? win.activeAccent : win.ruleStrong

            Behavior on color { ColorAnimation { duration: 120 } }

            Rectangle {
                width: 18
                height: 18
                radius: 9
                y: 3
                x: root.checked ? parent.width - width - 3 : 3
                color: root.checked ? win.activeAccentFg : win.inkPrimary
                Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
            }

            TapHandler {
                onTapped: {
                    root.checked = !root.checked;
                    root.toggled(root.checked);
                }
            }
        }
    }
}
