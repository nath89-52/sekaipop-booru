import QtQuick

// A switch with its label, drawn like the shell's keys: an outline, a track, a knob.
// `checked` is only shown here; the owner changes it (toggled(value)) and passes the new
// state back in, so what is drawn is always what is saved.
Item {
    id: root

    required property var theme

    property string text: ""
    property bool checked: false

    signal toggled(bool value)

    implicitWidth: row.implicitWidth
    implicitHeight: 30

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.family: root.theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.Bold
            color: root.theme.pInk
        }

        Rectangle {
            id: track
            anchors.verticalCenter: parent.verticalCenter
            width: 42
            height: 24
            radius: 12
            color: root.checked ? root.theme.accentMint : root.theme.pSurfaceDivider
            border.width: root.theme.borderWidth
            border.color: root.theme.colBorder

            Rectangle {
                id: knob
                width: 16
                height: 16
                radius: 8
                anchors.verticalCenter: parent.verticalCenter
                x: root.checked ? parent.width - width - 4 : 4
                color: root.theme.pInk

                Behavior on x {
                    NumberAnimation {
                        duration: 120
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled(!root.checked)
    }
}
