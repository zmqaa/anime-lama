import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Button {
    id: button
    property string emphasis: "plain" // plain | outline | primary | danger
    property string iconName: ""
    property string trailingIcon: ""
    property int iconSize: 16
    property string hint: ""
    property string tooltip: ""
    property bool compact: false

    readonly property bool iconOnly: text === "" && iconName !== ""
    readonly property color fgColor: {
        if (!enabled) return "#77777F"
        if (emphasis === "primary") return "#FFFFFF"
        if (emphasis === "danger" && hovered) return "#FFA5A5"
        if (checked) return "#B7CFFF"
        return hovered ? "#FAFAFA" : "#D4D4DA"
    }

    Accessible.name: text || tooltip
    hoverEnabled: true
    focusPolicy: Qt.NoFocus
    font.pixelSize: compact ? 12 : 13
    font.weight: (emphasis === "primary" || button.checked) ? Font.DemiBold : Font.Medium
    leftPadding: iconOnly ? 0 : (compact ? 10 : 12)
    rightPadding: iconOnly ? 0 : (compact ? 10 : 12)
    implicitHeight: compact ? 30 : 34
    implicitWidth: iconOnly ? implicitHeight : (contentItem.implicitWidth + leftPadding + rightPadding)

    ToolTip.visible: button.hovered && button.tooltip !== ""
    ToolTip.text: button.tooltip
    ToolTip.delay: 450

    contentItem: RowLayout {
        spacing: button.compact ? 5 : 7
        Item { Layout.fillWidth: true; visible: true }
        VectorIcon {
            visible: button.iconName !== ""
            name: button.iconName
            color: button.fgColor
            implicitWidth: button.iconSize
            implicitHeight: button.iconSize
            Layout.alignment: Qt.AlignVCenter
        }
        Label {
            visible: button.text !== ""
            text: button.text
            font: button.font
            color: button.fgColor
            Layout.alignment: Qt.AlignVCenter
        }
        Label {
            visible: button.hint !== ""
            text: button.hint
            font.family: "Segoe UI"
            font.pixelSize: 11
            color: "#A3A3AD"
            Layout.leftMargin: 5
            Layout.alignment: Qt.AlignVCenter
        }
        VectorIcon {
            visible: button.trailingIcon !== ""
            name: button.trailingIcon
            color: button.fgColor
            implicitWidth: 13
            implicitHeight: 13
            Layout.alignment: Qt.AlignVCenter
        }
        Item { Layout.fillWidth: true; visible: true }
    }

    background: Rectangle {
        radius: 5
        color: {
            if (button.emphasis === "primary") {
                if (!button.enabled) return "#2B2B30"
                return button.down ? "#3857AA" : button.hovered ? "#5678D6" : "#4669C7"
            }
            if (button.checked) return "#2D3953"
            if (button.enabled && button.hovered && button.emphasis === "danger") return "#40272B"
            if (button.down) return "#38383D"
            if (button.enabled && button.hovered) return "#303035"
            if (button.emphasis === "outline") return "#232326"
            return "transparent"
        }
        border.width: button.emphasis === "outline" ? 1 : 0
        border.color: button.hovered ? "#55555E" : "#39393F"
        Behavior on color { ColorAnimation { duration: 80 } }
    }
}
