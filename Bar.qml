import QtQuick

// The entry's face: only the icon. The shell draws the pill around it and opens Popup.qml
// on a click.
Item {
    id: root

    required property var host

    readonly property string tip: "Booru"

    implicitWidth: 18
    implicitHeight: 18

    Text {
        anchors.centerIn: parent
        text: "image_search"
        font.family: root.host.theme.iconFont
        font.pixelSize: 18
        color: root.host.bar.ink
    }
}
