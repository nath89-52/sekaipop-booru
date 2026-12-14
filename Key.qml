import QtQuick

// A key drawn like the shell's own: an outline, a fill and a hard shadow straight down;
// it sinks onto its shadow when pressed.
Item {
    id: root

    required property var theme

    property string text: ""
    property string icon: ""
    property bool active: false
    property real fontSize: 12

    signal clicked()

    readonly property real lift: area.pressed ? 0 : root.theme.shadowOffset / 2

    implicitWidth: row.implicitWidth + 20
    implicitHeight: 30 + root.theme.shadowOffset / 2

    // The hard shadow.
    Rectangle {
        x: 0
        y: root.theme.shadowOffset / 2
        width: parent.width
        height: 30
        radius: 10
        color: root.theme.pLineShadow
    }

    // The face.
    Rectangle {
        id: face
        x: 0
        y: root.theme.shadowOffset / 2 - root.lift
        width: parent.width
        height: 30
        radius: 10
        color: root.active ? root.theme.accentMint : (area.containsMouse ? root.theme.pSurfaceHover : root.theme.pSurfaceDivider)
        border.width: root.theme.borderWidth
        border.color: root.theme.colBorder

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 5

            Text {
                visible: root.icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.icon
                font.family: root.theme.iconFont
                font.pixelSize: root.fontSize + 5
                color: root.theme.pInk
            }

            Text {
                visible: root.text !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.text
                font.family: root.theme.fontFamily
                font.pixelSize: root.fontSize
                font.weight: Font.Bold
                color: root.theme.pInk
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
