import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    property string label: ""
    property alias from: slider.from
    property alias to: slider.to
    property alias stepSize: slider.stepSize
    property alias value: slider.value
    property string suffix: ""
    signal moved(real newValue)

    implicitHeight: label.length > 0 ? 50 : 30
    implicitWidth: 260

    ColumnLayout {
        anchors.fill: parent
        spacing: 4

        RowLayout {
            visible: root.label.length > 0
            Layout.fillWidth: true
            Text {
                text: root.label
                color: win.inkSecondary
                font.family: win.uiFont
                font.pixelSize: 12
                font.weight: Font.Medium
            }
            Item { Layout.fillWidth: true }
            Text {
                text: (slider.stepSize > 0 && slider.stepSize < 1
                       ? Number(slider.value).toFixed(1)
                       : Math.round(slider.value)) + root.suffix
                color: win.inkPrimary
                font.family: win.monoFont
                font.pixelSize: 12
                font.bold: true
            }
        }

        Slider {
            id: slider
            Layout.fillWidth: true
            implicitHeight: 24
            snapMode: Slider.SnapAlways
            onMoved: root.moved(value)

            background: Rectangle {
                x: slider.leftPadding
                y: slider.topPadding + slider.availableHeight / 2 - height / 2
                implicitWidth: 200
                implicitHeight: 4
                width: slider.availableWidth
                height: 4
                radius: 2
                color: win.ruleStrong

                Rectangle {
                    width: slider.visualPosition * parent.width
                    height: parent.height
                    radius: 2
                    color: win.activeAccent
                }
            }

            handle: Rectangle {
                x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
                y: slider.topPadding + slider.availableHeight / 2 - height / 2
                implicitWidth: 16
                implicitHeight: 16
                radius: 8
                color: slider.pressed ? win.activeAccent : win.inkPrimary
                border.width: 2
                border.color: win.bgBase
            }
        }
    }
}
