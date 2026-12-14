import QtQuick
import "Booru.js" as Booru

// The card under the bar entry (or in the middle of the screen, see README). The shell
// draws the card itself (outline, ring, shadow, pop in); this is only what is inside.
// Two faces: the grid (site keys, search field, suggestions, pictures) and the viewer
// (one picture, big, with Download and the post's page).
Item {
    id: root

    required property var host

    readonly property var theme: root.host.theme
    // null when Service.qml did not load; the card then says so.
    readonly property var svc: root.host.service

    // Wide when the shell is asked to open it in the middle of the screen (the patch in
    // README); the shell keeps a bar popup at 480 or less whatever is asked here.
    readonly property bool wide: root.host.settings.popupCentered === true

    readonly property real pad: 14
    readonly property real gap: 8
    readonly property int nCols: Booru.columnsFor(root.width)
    readonly property real colW: Math.max(100, (root.width - 2 * root.pad - (root.nCols - 1) * root.gap) / root.nCols)
    readonly property var cols: Booru.splitColumns(root.svc ? root.svc.posts : [], root.nCols, root.colW, root.gap)

    // The post being looked at; null = the grid.
    property var viewing: null

    // The inline video preview (VideoPane.qml, loaded only when asked). previewNote says why it is
    // not showing; videoPaneUrl can be pointed elsewhere (the tests do).
    property bool previewing: false
    property string previewNote: ""
    property url videoPaneUrl: Qt.resolvedUrl("VideoPane.qml")

    implicitWidth: root.wide ? 720 : 440
    implicitHeight: Math.min(root.host.popup.maxHeight, root.wide ? 780 : 620)

    // ===== viewer =====
    function openViewer(post) {
        root.viewing = post
        keyScope.forceActiveFocus()
    }

    // Whatever is being looked at, its big picture is fetched ahead of the grid's.
    onViewingChanged: {
        root.previewing = false
        root.previewNote = ""
        if (root.viewing && root.svc)
            root.svc.want(root.viewing, "s", true)
    }

    // V: the video is fetched, then played in the viewer (no sound). V again stops it.
    function previewViewing() {
        if (root.previewing) {
            root.previewing = false
            return
        }
        if (!root.svc || !root.viewing || root.viewing.video !== true)
            return
        if (!root.svc.fetchVideo(root.viewing)) {
            root.previewNote = "This video has no address the preview can fetch. Use mpv (P)."
            return
        }
        root.previewNote = ""
        root.previewing = true
    }

    function previewFailed(why) {
        root.previewing = false
        root.previewNote = "The preview did not work (" + why + "). mpv (P) still plays it."
    }

    function closeViewer() {
        root.viewing = null
        field.forceActiveFocus()
    }

    function step(dir) {
        if (!root.viewing || !root.svc)
            return
        const next = Booru.neighbor(root.svc.posts, root.viewing.id, dir)
        if (next)
            root.viewing = next
        // Reaching the end of what is loaded: fetch the next page, and stay.
        else if (dir > 0 && root.svc.hasMore)
            root.svc.loadMore()
    }

    // The viewer's keys: Left / Right between pictures, D downloads, P plays a video in mpv,
    // V previews it here, Space pauses the preview, Escape stops it, then goes back to the grid.
    function handleKey(event) {
        if (root.viewing === null)
            return
        if (event.key === Qt.Key_Escape) {
            if (root.previewing)
                root.previewing = false
            else
                root.closeViewer()
            event.accepted = true
        } else if (event.key === Qt.Key_Left) {
            root.step(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_Right) {
            root.step(1)
            event.accepted = true
        } else if (event.key === Qt.Key_D) {
            if (root.svc)
                root.svc.download(root.viewing)
            event.accepted = true
        } else if (event.key === Qt.Key_P) {
            root.playViewing()
            event.accepted = true
        } else if (event.key === Qt.Key_V) {
            root.previewViewing()
            event.accepted = true
        } else if (event.key === Qt.Key_Space && root.previewing && videoLoader.item) {
            videoLoader.item.toggle()
            event.accepted = true
        }
    }

    // mpv opens a window of its own, and the popup (above the windows) would hide it: the popup is
    // closed once mpv is launched. Reopen it from the bar when you are done.
    function playViewing() {
        if (root.svc && root.viewing && root.viewing.video === true && root.svc.play(root.viewing))
            root.host.popup.close()
    }

    // Keys the shell hands on (PluginPopup.qml) when it holds the keyboard itself.
    function keyed(event) {
        root.handleKey(event)
    }

    Item {
        id: keyScope
        Keys.onPressed: event => root.handleKey(event)
    }

    function doSearch() {
        if (root.svc)
            root.svc.search(field.text)
        field.forceActiveFocus()
    }

    // Typing in the field first: the suggestions wait a moment for the next letter.
    Timer {
        id: suggestTimer
        interval: 250
        onTriggered: if (root.svc) root.svc.suggest(field.text)
    }

    // Opening the card puts the keyboard where it is wanted.
    Connections {
        target: root.host.popup
        function onOpenChanged() {
            if (!root.host.popup.open)
                return
            if (root.viewing !== null)
                keyScope.forceActiveFocus()
            else
                field.forceActiveFocus()
        }
    }

    Component.onCompleted: field.forceActiveFocus()

    // What the Download key says, for a post.
    function dlLabel(post) {
        const st = root.svc ? root.svc.dlState(post) : null
        if (!st)
            return "Download"
        return st.status === "busy" ? "Saving…" : (st.status === "done" ? "Saved" : "Failed, retry")
    }

    function dlDone(post) {
        const st = root.svc ? root.svc.dlState(post) : null
        return !!st && st.status === "done"
    }

    // =====================================================================
    // The grid
    // =====================================================================
    Item {
        id: gridFace
        objectName: "gridFace"
        anchors.fill: parent
        visible: root.viewing === null

        // ----- header: the title and one key per site -----
        Item {
            id: header
            x: root.pad
            y: root.pad
            width: root.width - 2 * root.pad
            height: 32 + root.theme.shadowOffset / 2

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Booru"
                font.family: root.theme.fontFamily
                font.pixelSize: 18
                font.weight: Font.Bold
                color: root.theme.pInk
            }

            // NSFW on the sites that have a rating; on Rule34, which is adult throughout, the same
            // place holds "Allow AI art".
            Toggle {
                id: modeSwitch
                objectName: "modeSwitch"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                theme: root.theme
                visible: !!root.svc && root.svc.control !== "none"
                text: root.svc && root.svc.control === "ai" ? "Allow AI art" : "NSFW"
                checked: !!root.svc && root.svc.switchOn
                onToggled: value => {
                    if (root.svc)
                        root.svc.setSwitch(value)
                }
            }
        }

        // ----- one key per site; wraps under itself when the card is narrow -----
        Flow {
            id: providers
            objectName: "providers"
            x: root.pad
            y: header.y + header.height + 4
            width: root.width - 2 * root.pad
            spacing: 6

            Repeater {
                model: Booru.providerIds()

                Key {
                    required property string modelData
                    theme: root.theme
                    fontSize: 11
                    text: Booru.providerName(modelData)
                    active: !!root.svc && root.svc.provider === modelData
                    onClicked: if (root.svc) root.svc.setProvider(modelData)
                }
            }
        }

        // ----- search field -----
        Rectangle {
            id: box
            x: root.pad
            y: providers.y + providers.height + 8
            width: root.width - 2 * root.pad - searchKey.width - 8
            height: 34
            radius: 12
            color: root.theme.pSurfaceDivider
            border.width: root.theme.borderWidth
            border.color: root.theme.colBorder

            TextInput {
                id: field
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                selectByMouse: true
                font.family: root.theme.fontFamily
                font.pixelSize: 13
                color: root.theme.pInk
                selectionColor: root.theme.accentCyan
                selectedTextColor: root.theme.pInk

                onTextChanged: suggestTimer.restart()
                onAccepted: root.doSearch()
                Keys.onEscapePressed: root.host.popup.close()

                Text {
                    visible: field.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: "tags, e.g. hatsune_miku scenery"
                    font.family: root.theme.fontFamily
                    font.pixelSize: 13
                    color: root.theme.pInkSub
                }
            }
        }

        Key {
            id: searchKey
            theme: root.theme
            x: root.width - root.pad - width
            y: box.y
            icon: "search"
            onClicked: root.doSearch()
        }

        // ----- tag suggestions -----
        Flow {
            id: chips
            x: root.pad
            y: box.y + box.height + 8
            width: root.width - 2 * root.pad
            spacing: 6
            visible: !!root.svc && root.svc.suggestions.length > 0

            Repeater {
                model: root.svc ? root.svc.suggestions.slice(0, 8) : []

                Key {
                    required property var modelData
                    theme: root.theme
                    fontSize: 11
                    text: modelData.name
                    onClicked: {
                        field.text = root.svc.pick(modelData.name, field.text)
                        field.forceActiveFocus()
                        field.cursorPosition = field.text.length
                    }
                }
            }
        }

        // ----- one line of status -----
        Text {
            id: status
            x: root.pad
            y: (chips.visible ? chips.y + chips.height : box.y + box.height) + 8
            width: root.width - 2 * root.pad
            wrapMode: Text.Wrap
            font.family: root.theme.fontFamily
            font.pixelSize: 12
            color: root.theme.pInkSub
            visible: text !== ""
            text: {
                if (!root.svc)
                    return "The plugin's service did not load (see the shell's log)."
                if (root.svc.error !== "")
                    return root.svc.error
                if (root.svc.loading && root.svc.posts.length === 0)
                    return "Searching…"
                if (root.svc.posts.length === 0)
                    if (root.svc.control === "ai")
                        return root.svc.switchOn ? "Rule34: every rating, AI art included. Type tags and press Enter." : "Rule34: every rating, AI art left out. Type tags and press Enter."
                    if (root.svc.control === "nsfw")
                        return root.svc.switchOn ? "NSFW is on: every rating is shown. Type tags and press Enter." : "Safe pictures only. Type tags and press Enter."
                    return "Type tags and press Enter."
                return ""
            }
        }

        // ----- the pictures -----
        Flickable {
            id: scroller
            x: root.pad
            y: (status.visible ? status.y + status.height : (chips.visible ? chips.y + chips.height : box.y + box.height)) + 10
            width: root.width - 2 * root.pad
            height: Math.max(0, root.height - y - root.pad)
            clip: true
            contentWidth: width
            contentHeight: grid.height + footer.height
            boundsBehavior: Flickable.StopAtBounds

            // Near the end: the next page.
            onContentYChanged: {
                if (root.svc && root.svc.hasMore && !root.svc.loading && contentHeight > 0
                        && contentY + height > contentHeight - 240)
                    root.svc.loadMore()
            }

            Row {
                id: grid
                spacing: root.gap

                Repeater {
                    model: root.cols

                    Column {
                        id: colView

                        required property var modelData

                        width: root.colW
                        spacing: root.gap

                        Repeater {
                            model: colView.modelData
                            Tile {}
                        }
                    }
                }
            }

            Item {
                id: footer
                y: grid.height
                width: scroller.width
                height: 50

                Key {
                    anchors.centerIn: parent
                    theme: root.theme
                    visible: !!root.svc && root.svc.hasMore
                    text: root.svc && root.svc.loading ? "Loading…" : "Load more"
                    onClicked: if (root.svc) root.svc.loadMore()
                }
            }
        }
    }

    // =====================================================================
    // The viewer
    // =====================================================================
    Item {
        id: viewFace
        objectName: "viewFace"
        anchors.fill: parent
        visible: root.viewing !== null

        Item {
            id: viewHeader
            x: root.pad
            y: root.pad
            width: root.width - 2 * root.pad
            height: 32 + root.theme.shadowOffset / 2

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Key {
                    theme: root.theme
                    icon: "arrow_back"
                    text: "Back"
                    onClicked: root.closeViewer()
                }

                Key {
                    theme: root.theme
                    icon: "chevron_left"
                    onClicked: root.step(-1)
                }

                Key {
                    theme: root.theme
                    icon: "chevron_right"
                    onClicked: root.step(1)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 4
                    text: root.viewing ? "#" + root.viewing.id : ""
                    font.family: root.theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: root.theme.pInk
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Key {
                    theme: root.theme
                    icon: "download"
                    text: root.viewing ? root.dlLabel(root.viewing) : ""
                    active: !!root.viewing && root.dlDone(root.viewing)
                    onClicked: if (root.svc && root.viewing) root.svc.download(root.viewing)
                }

                Key {
                    objectName: "previewKey"
                    theme: root.theme
                    icon: "smart_display"
                    text: root.previewing ? "Stop" : "Preview"
                    visible: !!root.viewing && root.viewing.video === true
                    onClicked: root.previewViewing()
                }

                Key {
                    objectName: "playKey"
                    theme: root.theme
                    icon: "play_arrow"
                    text: "mpv"
                    visible: !!root.viewing && root.viewing.video === true
                    onClicked: root.playViewing()
                }

                Key {
                    theme: root.theme
                    icon: "open_in_new"
                    text: "Page"
                    onClicked: if (root.viewing) Qt.openUrlExternally(root.viewing.postUrl)
                }
            }
        }

        // What is under the header: the picture, then its tags and where it was saved.
        Item {
            id: viewBody
            x: root.pad
            y: viewHeader.y + viewHeader.height + 10
            width: root.width - 2 * root.pad
            height: Math.max(0, root.height - y - root.pad)

            readonly property real infoH: info.implicitHeight

            Rectangle {
                id: frame
                width: parent.width
                height: Math.max(0, parent.height - viewBody.infoH - 8)
                radius: 8
                color: root.theme.pSurfaceDivider
                border.width: root.theme.borderWidth
                border.color: root.theme.colBorder
                clip: true

                // The small one is there at once, the big one fades in over it.
                Image {
                    anchors.fill: parent
                    anchors.margins: root.theme.borderWidth
                    asynchronous: true
                    fillMode: Image.PreserveAspectFit
                    source: root.viewing && root.svc ? root.svc.imageUrl(root.viewing, "p") : ""
                }

                Image {
                    id: big
                    anchors.fill: parent
                    anchors.margins: root.theme.borderWidth
                    asynchronous: true
                    fillMode: Image.PreserveAspectFit
                    source: root.viewing && root.svc ? root.svc.imageUrl(root.viewing, "s") : ""
                    opacity: big.status === Image.Ready ? 1 : 0
                    onStatusChanged: if (big.status === Image.Error) console.warn("[booru] cannot show " + big.source)
                }

                Loader {
                    id: videoLoader
                    objectName: "videoLoader"
                    anchors.fill: parent
                    anchors.margins: root.theme.borderWidth
                    active: root.previewing && !!root.svc && root.svc.videoStatus(root.viewing) === "done"
                    source: root.videoPaneUrl
                    onLoaded: {
                        item.failed.connect(root.previewFailed)
                        item.source = root.svc.videoUrl(root.viewing)
                    }
                    onStatusChanged: if (videoLoader.status === Loader.Error) root.previewFailed("Qt Multimedia is not available")
                }

                Text {
                    anchors.centerIn: parent
                    visible: root.previewing && !!root.svc && root.svc.videoStatus(root.viewing) === "busy"
                    text: "Fetching the video…"
                    font.family: root.theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: root.theme.pInk
                }

                Text {
                    anchors.centerIn: parent
                    visible: big.status === Image.Loading || (big.status === Image.Null && !!root.viewing)
                    text: "Loading…"
                    font.family: root.theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: root.theme.pInk
                }

                Text {
                    anchors.centerIn: parent
                    visible: big.status === Image.Error
                    text: "The picture could not be loaded."
                    font.family: root.theme.fontFamily
                    font.pixelSize: 12
                    color: root.theme.pInkSub
                }
            }

            Column {
                id: info
                y: frame.height + 8
                width: parent.width
                spacing: 4

                Text {
                    width: parent.width
                    visible: !!root.viewing && root.viewing.video === true
                    wrapMode: Text.Wrap
                    text: "This is a video: the picture is its thumbnail. Preview (V) plays it here without sound, mpv (P) opens it in a window, Page opens the site, Download saves it."
                    font.family: root.theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: root.theme.pInk
                }

                Text {
                    width: parent.width
                    visible: root.previewNote !== ""
                    wrapMode: Text.Wrap
                    text: root.previewNote
                    font.family: root.theme.fontFamily
                    font.pixelSize: 11
                    color: root.theme.pInkSub
                }

                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    text: root.viewing ? root.viewing.tags : ""
                    font.family: root.theme.fontFamily
                    font.pixelSize: 11
                    color: root.theme.pInkSub
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    wrapMode: Text.WrapAnywhere
                    text: {
                        const st = root.viewing && root.svc ? root.svc.dlState(root.viewing) : null
                        if (!st)
                            return ""
                        if (st.status === "done")
                            return "Saved to " + st.path
                        if (st.status === "fail")
                            return "The download failed (is curl installed, and the site reachable?)"
                        return ""
                    }
                    font.family: root.theme.fontFamily
                    font.pixelSize: 11
                    color: root.theme.pInk
                }
            }
        }
    }

    // One picture. Click opens it big; the key in its corner downloads it.
    component Tile: Item {
        id: tile

        required property var modelData

        readonly property var dlst: root.svc ? root.svc.dlState(tile.modelData) : null

        width: root.colW
        height: Booru.tileHeight(tile.modelData, root.colW)

        Component.onCompleted: if (root.svc) root.svc.want(tile.modelData, "p", false)

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: root.theme.pSurfaceDivider
            border.width: root.theme.borderWidth
            border.color: root.theme.colBorder
            clip: true

            Image {
                id: thumb
                anchors.fill: parent
                anchors.margins: root.theme.borderWidth
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                source: root.svc ? root.svc.imageUrl(tile.modelData, "p") : tile.modelData.preview
                sourceSize.width: Math.ceil(root.colW * 2)
                // In `qs -c sekaipop log`: which picture could not be shown, and why.
                onStatusChanged: if (thumb.status === Image.Error) console.warn("[booru] cannot show " + thumb.source)
            }

            Text {
                anchors.centerIn: parent
                visible: thumb.status === Image.Error
                text: "broken_image"
                font.family: root.theme.iconFont
                font.pixelSize: 26
                color: root.theme.pInkSub
            }

            // Marks: not rated safe (it will be saved in the NSFW folder), and video.
            Rectangle {
                visible: tile.modelData.nsfw === true
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.margins: 6
                radius: 5
                color: root.theme.chipFill
                width: nsfwLabel.implicitWidth + 10
                height: nsfwLabel.implicitHeight + 4

                Text {
                    id: nsfwLabel
                    anchors.centerIn: parent
                    text: "NSFW"
                    font.family: root.theme.fontFamily
                    font.pixelSize: 9
                    font.weight: Font.Bold
                    color: root.theme.chipInk
                }
            }

            Text {
                visible: tile.modelData.video === true
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 6
                text: "play_circle"
                font.family: root.theme.iconFont
                font.pixelSize: 22
                color: root.theme.chipInk
            }

            // The post's number, on hover.
            Rectangle {
                visible: tileArea.containsMouse || dlArea.containsMouse
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: 6
                radius: 6
                color: root.theme.chipFill
                width: label.implicitWidth + 14
                height: label.implicitHeight + 6

                Text {
                    id: label
                    anchors.centerIn: parent
                    text: "#" + tile.modelData.id
                    font.family: root.theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: root.theme.chipInk
                }
            }
        }

        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openViewer(tile.modelData)
        }

        // Download, on hover (and kept showing once it was saved or failed).
        Rectangle {
            visible: tileArea.containsMouse || dlArea.containsMouse || !!tile.dlst
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 6
            width: 28
            height: 28
            radius: 9
            color: tile.dlst && tile.dlst.status === "done" ? root.theme.accentMint : root.theme.chipFill
            border.width: root.theme.borderWidth
            border.color: root.theme.colBorder

            Text {
                anchors.centerIn: parent
                text: !tile.dlst ? "download" : (tile.dlst.status === "busy" ? "hourglass_top" : (tile.dlst.status === "done" ? "check" : "error"))
                font.family: root.theme.iconFont
                font.pixelSize: 17
                color: root.theme.chipInk
            }

            MouseArea {
                id: dlArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.svc) root.svc.download(tile.modelData)
            }
        }
    }
}
