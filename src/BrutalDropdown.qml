import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ComboBox {
    id: control
    implicitHeight: 32
    font.family: win.uiFont
    font.pixelSize: 12

    delegate: ItemDelegate {
        required property var model
        required property int index
        width: control.width
        height: 32
        highlighted: control.highlightedIndex === index

        contentItem: Text {
            text: control.textRole.length > 0 ? model[control.textRole] : (model.modelData !== undefined ? model.modelData : "")
            color: highlighted ? win.activeAccentFg : win.inkPrimary
            font: control.font
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 6
            color: highlighted ? win.activeAccent : "transparent"
        }
    }

    indicator: Text {
        x: control.width - width - 10
        y: (control.height - height) / 2
        text: "▾"
        color: win.inkSecondary
        font.family: win.uiFont
        font.pixelSize: 11
    }

    contentItem: Text {
        leftPadding: 12
        rightPadding: 26
        text: control.displayText
        font: control.font
        color: win.inkPrimary
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        color: win.bgElevated
        border.width: 1
        border.color: control.pressed || control.popup.visible ? win.ruleStrong : win.ruleColor
        radius: 8
    }

    popup: Popup {
        y: control.height + 4
        width: control.width
        implicitHeight: Math.min(260, contentItem.implicitHeight + 8)
        padding: 4
        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: control.popup.visible ? control.delegateModel : null
            currentIndex: control.highlightedIndex
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }
        }
        background: Rectangle {
            color: win.bgCard
            border.width: 1
            border.color: win.ruleStrong
            radius: 8
        }
    }
}
