import QtQuick
// Stand-in for VideoPane.qml in the tests (the real one needs Qt Multimedia and a real file).
Item {
    property url source: ""
    property int toggles: 0
    signal failed(string why)
    function toggle() { toggles++ }
}
