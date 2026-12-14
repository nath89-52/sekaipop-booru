import QtQuick
import QtTest
import "stubs/Canned.js" as Canned

// Runs the plugin's real Popup.qml / Key.qml / Service.qml in a QML engine, with a fake
// `host` and a stand-in for Quickshell.Io (tests/stubs). From the plugin folder:
//   QT_QPA_PLATFORM=offscreen qmltestrunner -input tests/tst_booru.qml -import tests/stubs
TestCase {
    id: tc
    name: "booru"
    when: windowShown
    visible: true   // a TestCase is invisible by default, and so are its children
    width: 800
    height: 900

    readonly property string dir: Qt.resolvedUrl("..").toString()
    readonly property string pic: Qt.resolvedUrl("stubs/pic.png").toString()

    QtObject {
        id: theme
        readonly property color pSurfaceDivider: "#eeeeee"
        readonly property color pSurfaceHover: "#dddddd"
        readonly property color pLineShadow: "#223355"
        readonly property color colBorder: "#223355"
        readonly property color accentMint: "#66ddaa"
        readonly property color accentCyan: "#66ccee"
        readonly property color pInk: "#111111"
        readonly property color pInkSub: "#666666"
        readonly property color chipFill: "#ffffff"
        readonly property color chipInk: "#111111"
        readonly property string fontFamily: "Sans"
        readonly property string iconFont: "Sans"
        readonly property int borderWidth: 2
        readonly property int shadowOffset: 4
    }

    // One host per service, so a test can set its own settings and keys.
    function makeHost(settings, secrets) {
        const h = Qt.createQmlObject('import QtQuick; QtObject { property var settings; property var secrets; function setSetting(k, v) { const s = Object.assign({}, settings); s[k] = v; settings = s; return true } }', tc)
        // the shell merges the manifest's defaults into what is saved
        h.settings = Object.assign({ provider: "danbooru", limit: 20, popupCentered: true, nsfw: false, allowAi: false }, settings || {})
        h.secrets = secrets || {}
        return h
    }

    QtObject {
        id: popupApi
        property bool open: false
        property real maxHeight: 800
        property int closes: 0
        function close() { closes++ }
    }

    function makePosts(n) {
        const out = []
        for (let i = 1; i <= n; i++)
            out.push({ id: i, width: 400, height: i % 2 ? 600 : 300, ratio: i % 2 ? 0.667 : 1.333,
                       tags: "tag_a tag_b", preview: tc.pic, sample: tc.pic,
                       file: "https://cdn.donmai.us/original/aa/bb/file" + i + ".png",
                       postUrl: "https://danbooru.donmai.us/posts/" + i })
        return out
    }

    function makeService(settings, secrets) {
        const c = Qt.createComponent(tc.dir + "/Service.qml")
        compare(c.status, Component.Ready, c.errorString())
        const host = makeHost(settings, secrets)
        const s = c.createObject(tc, { host: host })
        verify(s !== null)
        return s
    }

    function makePopup(svc, centered) {
        const hostSettings = { provider: "danbooru", limit: 20, popupCentered: centered, nsfw: false, allowAi: false }
        const hostObj = Qt.createQmlObject('import QtQuick; QtObject { property var theme; property var settings; property var service; property var popup }', tc)
        hostObj.theme = theme
        hostObj.settings = hostSettings
        hostObj.service = svc
        hostObj.popup = popupApi
        const c = Qt.createComponent(tc.dir + "/Popup.qml")
        compare(c.status, Component.Ready, c.errorString())
        const p = c.createObject(tc, { host: hostObj })
        verify(p !== null, "Popup.qml could be created")
        p.width = p.implicitWidth
        p.height = p.implicitHeight
        return p
    }

    function key(k) { return { key: k, accepted: false } }

    function test_bar_loads() {
        const c = Qt.createComponent(tc.dir + "/Bar.qml")
        compare(c.status, Component.Ready, c.errorString())
        const hostObj = Qt.createQmlObject('import QtQuick; QtObject { property var theme; property var bar }', tc)
        hostObj.theme = theme
        hostObj.bar = Qt.createQmlObject('import QtQuick; QtObject { property color ink: "#000" }', hostObj)
        const b = c.createObject(tc, { host: hostObj })
        verify(b !== null)
        compare(b.tip, "Booru")
        compare(b.implicitWidth, 18)
    }

    function test_service_defaults() {
        const s = makeService()
        compare(s.provider, "danbooru")
        compare(s.limit, 20)
        compare(s.posts.length, 0)
        compare(s.downloadDir, "~/Pictures/homework")
        s.setProvider("gelbooru")
        compare(s.host.settings.provider, "gelbooru")
        compare(s.provider, "gelbooru")
        s.setProvider("e621")     // not a provider: ignored
        s.setProvider("konachancom")
        compare(s.provider, "gelbooru")
        s.setProvider("waifuim"); compare(s.provider, "gelbooru")   // not a provider (removed)
        s.setProvider("zerochan"); compare(s.provider, "gelbooru")   // not a provider (removed)
        s.setProvider("rule34"); compare(s.provider, "rule34")
        s.destroy()
    }

    function test_gelbooru_without_keys_is_blocked_with_a_message() {
        const s = makeService({ provider: "gelbooru" }, {})
        s.search("miku")
        compare(s.loading, false)
        verify(s.error.indexOf("Gelbooru") >= 0, s.error)
        compare(s.posts.length, 0)
        // the same with only one of the two
        const half = makeService({ provider: "gelbooru" }, { gelbooruKey: "k" })
        half.search("miku")
        compare(half.loading, false)
        verify(half.error.indexOf("Gelbooru") >= 0)
        s.destroy(); half.destroy()
    }

    function test_the_other_sites_still_use_the_normal_request() {
        Canned.set([])
        const s = makeService({ provider: "danbooru" }, {})
        s.search("miku")
        compare(s.loading, true)
        s.destroy()
    }

    function test_gelbooru_with_keys_sends_the_request() {
        const s = makeService({ provider: "gelbooru" }, { gelbooruUser: "u1", gelbooruKey: "k1" })
        s.search("miku")
        compare(s.error, "")
        compare(s.loading, true)   // in flight (no network here, so no answer is checked)
        s.destroy()
    }

    function test_danbooru_yandere_konachan_need_no_keys() {
        for (const id of ["danbooru", "yandere", "konachan"]) {
            const s = makeService({ provider: id }, {})
            s.search("miku")
            compare(s.error, "", id)
            compare(s.loading, true, id)
            s.destroy()
        }
    }

    function test_keys_typed_in_settings_are_used_when_there_is_no_secret() {
        const s = makeService({ gelbooruUser: "  u9  ", gelbooruKey: "fieldkey" }, {})
        compare(s.auth.gelbooruUser, "u9")          // trimmed
        compare(s.auth.gelbooruKey, "fieldkey")
        compare(s.auth.danbooruKey, "")
        // and a site that has what it needs is no longer blocked
        s.setProvider("gelbooru")
        s.search("x")
        compare(s.error, "")
        compare(s.loading, true)
        s.destroy()
    }

    function test_a_saved_secret_wins_over_the_settings_field() {
        const s = makeService({ gelbooruKey: "from-field", gelbooruUser: "fu" }, { gelbooruKey: "from-file" })
        compare(s.auth.gelbooruKey, "from-file")
        compare(s.auth.gelbooruUser, "fu")          // no file for this one: the field
        s.destroy()
    }

    function test_a_blank_field_counts_as_missing() {
        const s = makeService({ provider: "gelbooru", gelbooruUser: "   ", gelbooruKey: "k" }, {})
        s.search("x")
        verify(s.error.indexOf("Gelbooru") >= 0)
        compare(s.loading, false)
        s.destroy()
    }

    function test_secrets_reach_the_service() {
        const s = makeService({}, { gelbooruUser: "u1", gelbooruKey: "k1", danbooruLogin: "me", danbooruKey: "dk" })
        compare(s.auth.gelbooruUser, "u1"); compare(s.auth.gelbooruKey, "k1")
        compare(s.auth.danbooruLogin, "me"); compare(s.auth.danbooruKey, "dk")
        const none = makeService({}, {})
        compare(none.auth.gelbooruKey, "")
        s.destroy(); none.destroy()
    }

    function test_narrow_popup_two_columns() {
        const s = makeService()
        const p = makePopup(s, false)
        compare(p.implicitWidth, 440)
        compare(p.nCols, 2)
        s.posts = makePosts(6)
        compare(p.cols.length, 2)
        compare(p.cols[0].length + p.cols[1].length, 6)
        p.destroy(); s.destroy()
    }

    function test_wide_popup_three_columns() {
        const s = makeService()
        const p = makePopup(s, true)
        compare(p.implicitWidth, 720)
        compare(p.nCols, 3)
        s.posts = makePosts(9)
        compare(p.cols.length, 3)
        compare(p.cols[0].length + p.cols[1].length + p.cols[2].length, 9)
        p.destroy(); s.destroy()
    }

    function test_provider_keys_wrap_in_a_narrow_card_and_fit_in_a_wide_one() {
        const s = makeService()
        const narrow = makePopup(s, false)
        const wide = makePopup(s, true)
        const rowN = findChild(narrow, "providers"), rowW = findChild(wide, "providers")
        verify(rowN && rowW)
        // Five keys: they now fit on one row even in the narrow card (they wrapped with six).
        verify(rowN.height <= 40, "five keys fit on one row at 440 (height " + rowN.height + ")")
        verify(rowW.height <= 40, "and on one row at 720 (height " + rowW.height + ")")
        narrow.destroy(); wide.destroy(); s.destroy()
    }

    function test_asked_wide_but_shell_gives_480() {
        // Without the shell patch the card is held at 480: two columns, nothing breaks.
        const s = makeService()
        const p = makePopup(s, true)
        p.width = 480
        compare(p.nCols, 2)
        s.posts = makePosts(4)
        compare(p.cols[0].length + p.cols[1].length, 4)
        p.destroy(); s.destroy()
    }

    function videoPosts() {
        const posts = makePosts(3)
        posts[0].video = true; posts[0].file = "https://cdn.example/v/1.mp4"
        posts[1].video = true; posts[1].file = "https://cdn.example/fail/2.mp4"
        return posts
    }

    function test_v_fetches_the_video_then_shows_it_in_the_viewer() {
        Canned.set([])
        const s = makeService()
        const p = makePopup(s, true)
        p.videoPaneUrl = tc.dir + "/tests/stubs/FakePane.qml"
        s.posts = videoPosts()
        p.openViewer(s.posts[0])
        p.handleKey({ key: Qt.Key_V, accepted: false })
        compare(p.previewing, true)
        tryVerify(function () { return s.videoStatus(s.posts[0]) === "done" }, 1000)
        const loader = findChild(p, "videoLoader")
        tryVerify(function () { return loader.item !== null }, 1000)
        compare(String(loader.item.source), "file:///cache/danbooru-1-v.mp4")
        p.handleKey({ key: Qt.Key_Space, accepted: false })
        compare(loader.item.toggles, 1)
        p.handleKey({ key: Qt.Key_Escape, accepted: false })   // stops the preview, stays in the viewer
        compare(p.previewing, false)
        verify(p.viewing !== null)
        p.handleKey({ key: Qt.Key_Escape, accepted: false })   // now back to the grid
        compare(p.viewing, null)
        p.destroy(); s.destroy()
    }

    function test_v_twice_stops_the_preview_and_leaving_the_post_stops_it_too() {
        Canned.set([])
        const s = makeService()
        const p = makePopup(s, true)
        p.videoPaneUrl = tc.dir + "/tests/stubs/FakePane.qml"
        s.posts = videoPosts()
        p.openViewer(s.posts[0])
        p.handleKey({ key: Qt.Key_V, accepted: false })
        compare(p.previewing, true)
        p.handleKey({ key: Qt.Key_V, accepted: false })
        compare(p.previewing, false)
        p.handleKey({ key: Qt.Key_V, accepted: false })
        compare(p.previewing, true)
        p.handleKey({ key: Qt.Key_Right, accepted: false })
        compare(p.previewing, false)
        p.destroy(); s.destroy()
    }

    function test_the_video_not_being_fetched_says_so_and_mpv_stays_offered() {
        Canned.set([])
        const s = makeService()
        const p = makePopup(s, true)
        p.videoPaneUrl = tc.dir + "/tests/stubs/FakePane.qml"
        s.posts = videoPosts()
        p.openViewer(s.posts[1])
        p.handleKey({ key: Qt.Key_V, accepted: false })
        tryVerify(function () { return s.videoStatus(s.posts[1]) === "fail" }, 1000)
        compare(s.videoUrl(s.posts[1]), "")
        compare(findChild(p, "videoLoader").item, null)   // nothing loaded: the fetch failed
        p.destroy(); s.destroy()
    }

    function test_without_qt_multimedia_the_preview_falls_back_to_a_message() {
        Canned.set([])
        const s = makeService()
        const p = makePopup(s, true)
        p.videoPaneUrl = tc.dir + "/tests/stubs/DoesNotExist.qml"
        s.posts = videoPosts()
        p.openViewer(s.posts[0])
        p.handleKey({ key: Qt.Key_V, accepted: false })
        tryVerify(function () { return p.previewNote !== "" }, 1000)
        compare(p.previewing, false)
        verify(p.previewNote.indexOf("mpv") >= 0, p.previewNote)
        p.destroy(); s.destroy()
    }

    // The real VideoPane with a real (2 s, 320x240) clip. Skipped where Qt Multimedia is missing.
    function test_the_real_video_pane_plays_pauses_and_reports_a_missing_file() {
        const c = Qt.createComponent(tc.dir + "/VideoPane.qml")
        if (c.status !== Component.Ready)
            skip("Qt Multimedia is not available: " + c.errorString())
        const pane = c.createObject(tc, { width: 320, height: 240 })
        let failures = []
        pane.failed.connect(function (why) { failures.push(why) })
        pane.source = tc.dir + "/tests/stubs/clip.webm"
        tryVerify(function () { return pane.mediaPlayer.playbackState === 1 }, 5000)   // 1 = playing
        tryVerify(function () { return pane.mediaPlayer.position > 100 }, 5000)
        pane.toggle()
        compare(pane.mediaPlayer.playbackState, 2)                                     // 2 = paused
        pane.toggle()
        compare(pane.mediaPlayer.playbackState, 1)
        compare(failures.length, 0)
        pane.source = tc.dir + "/tests/stubs/missing.webm"
        tryVerify(function () { return failures.length > 0 }, 5000)
        pane.destroy()
    }

    function test_v_on_a_picture_does_nothing() {
        Canned.set([])
        const s = makeService()
        const p = makePopup(s, true)
        s.posts = makePosts(2)
        p.openViewer(s.posts[0])
        p.handleKey({ key: Qt.Key_V, accepted: false })
        compare(p.previewing, false)
        compare(p.previewNote, "")
        compare(s.fetchVideo(s.posts[0]), false)
        p.destroy(); s.destroy()
    }

    function test_p_plays_a_video_in_mpv_and_closes_the_popup() {
        Canned.set([])
        const s = makeService()
        const p = makePopup(s, true)
        const posts = makePosts(2)
        posts[0].video = true; posts[0].file = "https://cdn.example/v/1.mp4"
        s.posts = posts
        p.openViewer(s.posts[0])
        const before = p.host.popup.closes
        p.handleKey({ key: Qt.Key_P, accepted: false })
        compare(p.host.popup.closes, before + 1)
        tryVerify(function () { const l = Canned.lastCommand(); return !!l && l[0] === "mpv" }, 1000)
        const c = Canned.lastCommand()
        compare(c[c.length - 1], "https://cdn.example/v/1.mp4")
        verify(c.indexOf("--ytdl=no") >= 0)
        p.destroy(); s.destroy()
    }

    function test_p_on_a_picture_does_nothing() {
        Canned.set([])
        const s = makeService()
        const p = makePopup(s, true)
        s.posts = makePosts(2)
        p.openViewer(s.posts[0])
        const before = p.host.popup.closes
        p.handleKey({ key: Qt.Key_P, accepted: false })
        compare(p.host.popup.closes, before)
        compare(s.play(s.posts[0]), false)
        p.destroy(); s.destroy()
    }

    function test_mpv_failing_leaves_a_message() {
        const s = makeService()
        const post = { id: 9, video: true, file: "https://cdn.example/fail/9.mp4", postUrl: "https://x/9" }
        compare(s.play(post), true)
        tryVerify(function () { return s.error.indexOf("mpv could not play") >= 0 }, 1000)
        s.destroy()
    }

    function test_the_play_key_is_only_there_for_a_video() {
        const s = makeService()
        const p = makePopup(s, true)
        const posts = makePosts(2)
        posts[0].video = true
        s.posts = posts
        const key = findChild(p, "playKey")
        verify(key !== null)
        p.openViewer(s.posts[0])
        compare(key.visible, true)
        p.openViewer(s.posts[1])
        compare(key.visible, false)
        p.destroy(); s.destroy()
    }

    function test_viewer_open_navigate_close() {
        const s = makeService()
        const p = makePopup(s, true)
        s.posts = makePosts(3)
        const grid = findChild(p, "gridFace"), view = findChild(p, "viewFace")
        verify(grid && view)
        compare(p.viewing, null)
        compare(grid.visible, true)
        compare(view.visible, false)

        p.openViewer(s.posts[0])
        compare(p.viewing.id, 1)
        compare(grid.visible, false)
        compare(view.visible, true)

        p.step(1);  compare(p.viewing.id, 2)
        p.step(1);  compare(p.viewing.id, 3)
        p.step(1);  compare(p.viewing.id, 3, "stays on the last one")
        p.step(-1); compare(p.viewing.id, 2)

        let e = key(Qt.Key_Left);  p.handleKey(e); compare(p.viewing.id, 1); compare(e.accepted, true)
        e = key(Qt.Key_Right);     p.handleKey(e); compare(p.viewing.id, 2)
        e = key(Qt.Key_Escape);    p.handleKey(e); compare(p.viewing, null); compare(e.accepted, true)
        compare(grid.visible, true)

        // Keys do nothing on the grid.
        e = key(Qt.Key_Right); p.handleKey(e); compare(e.accepted, false)
        e = key(Qt.Key_D);     p.handleKey(e); compare(e.accepted, false)
        p.destroy(); s.destroy()
    }

    function test_download_flow_from_viewer_key() {
        const s = makeService()
        const p = makePopup(s, true)
        s.posts = makePosts(2)
        p.openViewer(s.posts[1])
        compare(p.dlLabel(s.posts[1]), "Download")
        compare(p.dlDone(s.posts[1]), false)

        p.handleKey(key(Qt.Key_D))
        compare(p.dlLabel(s.posts[1]), "Saving…")
        tryVerify(function () { const st = s.dlState(s.posts[1]); return !!st && st.status === "done" }, 2000)
        compare(p.dlLabel(s.posts[1]), "Saved")
        compare(p.dlDone(s.posts[1]), true)
        compare(s.dlState(s.posts[1]).path, "~/Pictures/homework/danbooru-2.png")
        // the other post is untouched
        compare(p.dlLabel(s.posts[0]), "Download")
        p.destroy(); s.destroy()
    }

    function test_download_goes_to_the_folder_setting() {
        const s = makeService({ downloadDir: "/data/pics" })
        compare(s.downloadDir, "/data/pics")
        const post = makePosts(1)[0]
        s.download(post)
        tryVerify(function () { const st = s.dlState(post); return !!st && st.status === "done" }, 2000)
        compare(s.dlState(post).path, "/data/pics/danbooru-1.png")
        // an empty setting falls back to the default
        const e = makeService({ downloadDir: "   " })
        compare(e.downloadDir, "~/Pictures/homework")
        s.destroy(); e.destroy()
    }

    function test_download_name_follows_the_provider() {
        const s = makeService({ provider: "yandere" })
        const post = { id: 7, file: "https://files.yande.re/x.webp", preview: "", sample: "", tags: "", postUrl: "" }
        s.download(post)
        tryVerify(function () { const st = s.dlState(post); return !!st && st.status === "done" }, 2000)
        compare(s.dlState(post).path, "~/Pictures/homework/yandere-7.webp")
        s.destroy()
    }

    function test_download_refuses_non_https() {
        const s = makeService()
        const bad = { id: 9, file: "http://insecure/x.png" }
        s.download(bad)
        compare(s.dlState(bad).status, "fail")
        s.destroy()
    }

    function test_download_runs_and_finishes() {
        const s = makeService()
        const post = makePosts(1)[0]
        s.download(post)
        compare(s.dlState(post).status, "busy")
        tryVerify(function () { const st = s.dlState(post); return !!st && st.status === "done" }, 2000)
        s.destroy()
    }

    // ---------------------------------------------------------------- pictures
    function pics(n, extra) {
        const out = []
        for (let i = 1; i <= n; i++)
            out.push({ id: i, ratio: 1, tags: "", postUrl: "",
                       preview: "https://cdn.example.org/p/" + i + ".jpg", sample: "https://cdn.example.org/s/" + i + ".jpg", file: "" })
        return out
    }

    function done(s, post, kind) {
        const e = s.imgs[nameOf(s, post, kind)]
        return !!e && e.status === "done"
    }

    function nameOf(s, post, kind) {
        return s.provider + "-" + post.id + "-" + kind + ".jpg"
    }

    function test_picture_is_fetched_then_shown_from_the_cache() {
        const s = makeService()
        const post = pics(1)[0]
        compare(s.imageUrl(post, "p"), "")                       // nothing yet: the frame stays empty
        s.want(post, "p", false)
        compare(s.imgs[nameOf(s, post, "p")].status, "busy")
        tryVerify(function () { return done(s, post, "p") }, 2000)
        compare(s.imageUrl(post, "p"), "file:///cache/danbooru-1-p.jpg")
        compare(s.imageUrl(post, "s"), "")                       // the big one was not asked for
        s.destroy()
    }

    function test_at_most_four_fetches_at_once_and_the_rest_wait() {
        const s = makeService()
        const list = pics(10)
        for (const post of list)
            s.want(post, "p", false)
        compare(s.imgRunning, 4)
        compare(s.queue.length, 6)
        tryVerify(function () { return list.every(p => done(s, p, "p")) }, 3000)
        compare(s.imgRunning, 0)
        compare(s.queue.length, 0)
        s.destroy()
    }

    function test_asking_twice_fetches_once() {
        const s = makeService()
        const post = pics(1)[0]
        s.want(post, "p", false); s.want(post, "p", false)
        compare(s.imgRunning, 1)
        tryVerify(function () { return done(s, post, "p") }, 2000)
        s.want(post, "p", false)                                  // already there
        compare(s.imgRunning, 0)
        s.destroy()
    }

    function test_the_big_picture_goes_ahead_of_the_queue() {
        const s = makeService()
        const list = pics(8)
        for (const post of list)
            s.want(post, "p", false)
        s.want(list[7], "s", true)
        compare(s.queue[0].name, "danbooru-8-s.jpg")
        tryVerify(function () { return done(s, list[7], "s") }, 3000)
        s.destroy()
    }

    function test_a_new_search_drops_what_had_not_started() {
        const s = makeService()
        const list = pics(10)
        for (const post of list)
            s.want(post, "p", false)
        compare(s.queue.length, 6)
        s.search("anything")                       // drops the 6 waiting (and starts a request, no network here)
        compare(s.queue.length, 0)
        compare(s.imgs["danbooru-10-p.jpg"], undefined, "a dropped picture can be asked for again later")
        s.want(list[9], "p", false)
        verify(s.imgs["danbooru-10-p.jpg"] !== undefined)
        s.destroy()
    }

    function test_when_curl_fails_qt_tries_the_address_itself() {
        const s = makeService()
        const post = { id: 3, ratio: 1, preview: "https://cdn.example.org/fail/3.jpg", sample: "https://cdn.example.org/fail/3s.jpg", tags: "", postUrl: "" }
        s.want(post, "p", false)
        tryVerify(function () { const e = s.imgs["danbooru-3-p.jpg"]; return !!e && e.status === "fail" }, 2000)
        compare(s.imageUrl(post, "p"), "https://cdn.example.org/fail/3.jpg")
        compare(s.imageUrl(post, "s"), "")                       // never asked
        s.want(post, "s", true)
        tryVerify(function () { const e = s.imgs["danbooru-3-s.jpg"]; return !!e && e.status === "fail" }, 2000)
        compare(s.imageUrl(post, "s"), "https://cdn.example.org/fail/3s.jpg")
        compare(s.imgRunning, 0, "a failure frees its place")
        s.destroy()
    }

    function test_only_https_pictures_are_fetched() {
        const s = makeService()
        s.want({ id: 1, preview: "http://insecure/p.jpg", sample: "file:///etc/passwd" }, "p", false)
        s.want({ id: 2, preview: "http://insecure/p.jpg", sample: "file:///etc/passwd" }, "s", false)
        compare(s.imgRunning, 0)
        compare(s.queue.length, 0)
        s.destroy()
    }

    function test_opening_the_viewer_asks_for_the_big_picture() {
        const s = makeService()
        const p = makePopup(s, true)
        const list = pics(2)
        s.posts = list
        p.openViewer(list[1])
        verify(s.imgs["danbooru-2-s.jpg"] !== undefined, "the big picture was asked for")
        p.step(-1)
        verify(s.imgs["danbooru-1-s.jpg"] !== undefined, "and the neighbour's when moving")
        tryVerify(function () { return done(s, list[0], "s") }, 2000)
        p.destroy(); s.destroy()
    }

    function test_tiles_ask_for_their_small_picture() {
        const s = makeService()
        const p = makePopup(s, false)
        s.posts = pics(3)
        tryVerify(function () { return s.imgs["danbooru-3-p.jpg"] !== undefined }, 2000)
        verify(s.imgs["danbooru-1-p.jpg"] !== undefined && s.imgs["danbooru-2-p.jpg"] !== undefined)
        p.destroy(); s.destroy()
    }


    // ---------------------------------------------------------------- NSFW / AI switches
    function dapi(rows) { return JSON.stringify(rows) }
    function row(id, rating, tags) {
        return { id: id, rating: rating, width: 10, height: 10, tags: tags || "a b",
                 preview_url: "https://p.example/p" + id + ".jpg", sample_url: "https://p.example/s" + id + ".jpg", file_url: "https://p.example/f" + id + ".jpg" }
    }
    // Send an answer to the service the way a finished request does (for the request it just made).
    function deliver(s, rows, page) {
        s.answer(s.ticket, s.endpoint, page || 1, 200, dapi(rows), s.opts)
    }

    function test_switch_defaults_off() {
        const s = makeService()
        compare(s.opts.nsfw, false)
        compare(s.switchOn, false)
        compare(s.control, "nsfw")
        s.destroy()
    }

    function test_switch_is_saved_and_survives_a_restart() {
        const s = makeService()
        s.setSwitch(true)
        compare(s.host.settings.nsfw, true)               // written through the shell's setSetting
        compare(s.opts.nsfw, true)
        compare(s.switchOn, true)
        // "a restart": a new service on the settings as they were saved
        const again = makeService(s.host.settings)
        compare(again.opts.nsfw, true)
        again.setSwitch(false)
        compare(again.host.settings.nsfw, false)
        compare(again.switchOn, false)
        s.destroy(); again.destroy()
    }

    function test_each_provider_gets_its_own_control() {
        const want = { danbooru: "nsfw", gelbooru: "nsfw", yandere: "nsfw", konachan: "nsfw", rule34: "ai" }
        for (const id in want) {
            const s = makeService({ provider: id })
            compare(s.control, want[id], id)
            s.destroy()
        }
    }

    function test_on_rule34_the_switch_is_the_ai_one_and_leaves_nsfw_alone() {
        const s = makeService({ provider: "rule34" }, { rule34User: "u", rule34Key: "k" })
        compare(s.opts.nsfw, true)                         // adult throughout: every rating
        compare(s.opts.allowAi, false)
        compare(s.switchOn, false)
        s.setSwitch(true)
        compare(s.host.settings.allowAi, true)
        compare(s.host.settings.nsfw, false, "the NSFW setting is not touched")
        compare(s.opts.allowAi, true)
        compare(s.switchOn, true)
        s.destroy()
    }

    function test_the_two_switches_are_independent() {
        const s = makeService({ provider: "danbooru" })
        s.setSwitch(true)                                  // NSFW on danbooru
        s.setProvider("rule34")
        compare(s.opts.allowAi, false, "the NSFW switch did not turn AI art on")
        s.setSwitch(true)                                  // AI art on rule34
        s.setProvider("danbooru")
        compare(s.opts.nsfw, true, "and the AI switch did not turn NSFW off")
        compare(s.host.settings.allowAi, true)
        s.destroy()
    }

    function test_konachan_goes_to_the_adult_site_only_with_nsfw_on() {
        const s = makeService({ provider: "konachan" })
        compare(s.endpoint, "konachan")
        s.setSwitch(true)
        compare(s.endpoint, "konachancom")
        s.setSwitch(false)
        compare(s.endpoint, "konachan")
        s.destroy()
    }

    function test_safe_mode_shows_only_safe_results() {
        const s = makeService({ provider: "yandere" })
        s.search("x")
        deliver(s, [row(1, "s"), row(2, "q"), row(3, "e")])
        compare(s.posts.length, 1)
        compare(s.posts[0].id, 1)
        compare(s.posts[0].nsfw, false)
        s.destroy()
    }

    function test_nsfw_mode_shows_every_rating_and_flags_them() {
        const s = makeService({ provider: "yandere", nsfw: true })
        s.search("x")
        deliver(s, [row(1, "s"), row(2, "q"), row(3, "e")])
        compare(s.posts.length, 3)
        compare(s.posts[0].nsfw, false)
        compare(s.posts[1].nsfw, true)
        compare(s.posts[2].nsfw, true)
        s.destroy()
    }

    function test_turning_the_switch_on_searches_again_and_what_was_shown_is_replaced() {
        const s = makeService({ provider: "yandere" })
        s.search("x")
        deliver(s, [row(1, "s"), row(2, "e")])
        compare(s.posts.length, 1)                          // the safe one
        const old = s.ticket
        s.setSwitch(true)                                   // a new request, the old list is gone
        compare(s.posts.length, 0)
        verify(s.ticket > old)
        deliver(s, [row(1, "s"), row(2, "e")])
        compare(s.posts.length, 2)
        s.setSwitch(false)
        compare(s.posts.length, 0, "nothing from NSFW mode stays on screen")
        s.destroy()
    }

    function test_an_older_answer_can_not_overwrite_a_newer_search() {
        const s = makeService({ provider: "yandere", nsfw: true })
        s.search("first")
        const firstTicket = s.ticket
        s.search("second")
        deliver(s, [row(20, "s")])                          // the answer to "second"
        compare(s.posts[0].id, 20)
        // the answer to "first" arrives late: it is dropped
        s.answer(firstTicket, s.endpoint, 1, 200, dapi([row(10, "s"), row(11, "e")]), s.opts)
        compare(s.posts.length, 1)
        compare(s.posts[0].id, 20)
        // and so is one that arrives after the switch changed the search under it
        const beforeSwitch = s.ticket
        s.setSwitch(false)
        s.answer(beforeSwitch, "yandere", 1, 200, dapi([row(30, "e")]), { nsfw: true })
        compare(s.posts.length, 0)
        s.destroy()
    }

    function test_blocked_tags_never_appear_in_any_mode() {
        for (const nsfw of [false, true]) {
            const s = makeService({ provider: "gelbooru", nsfw: nsfw }, { gelbooruUser: "u", gelbooruKey: "k" })
            s.search("miku")
            s.answer(s.ticket, s.endpoint, 1, 200, JSON.stringify({ post: [
                row(1, "general", "miku maid"), row(2, "general", "miku loli"), row(3, "general", "shota x"), row(4, "general", "toddler"), row(5, "general", "child a") ] }), s.opts)
            compare(s.posts.length, 1, "nsfw=" + nsfw)
            compare(s.posts[0].id, 1)
            s.destroy()
        }
    }

    function test_a_search_for_a_blocked_tag_is_refused_without_a_request() {
        const s = makeService({ provider: "yandere" })
        s.search("miku loli")
        compare(s.loading, false)
        compare(s.posts.length, 0)
        verify(s.error.indexOf("not available") >= 0, s.error)
        s.search("miku")                                      // a normal search right after works
        compare(s.error, "")
        compare(s.loading, true)
        s.destroy()
    }

    function test_rule34_without_keys_is_blocked_and_with_keys_goes_out() {
        const none = makeService({ provider: "rule34" }, {})
        none.search("miku")
        compare(none.loading, false)
        verify(none.error.indexOf("Rule34") >= 0, none.error)
        const half = makeService({ provider: "rule34" }, { rule34User: "7" })
        half.search("miku")
        verify(half.error.indexOf("Rule34") >= 0)
        const ok = makeService({ provider: "rule34" }, { rule34User: "7", rule34Key: "k" })
        ok.search("miku")
        compare(ok.error, "")
        compare(ok.loading, true)
        const typed = makeService({ provider: "rule34", rule34User: " 7 ", rule34Key: "fieldkey" }, {})
        compare(typed.auth.rule34User, "7")
        compare(typed.auth.rule34Key, "fieldkey")
        none.destroy(); half.destroy(); ok.destroy(); typed.destroy()
    }

    function test_rule34_errors_arrive_as_a_200_with_text_and_are_reported() {
        const s = makeService({ provider: "rule34" }, { rule34User: "7", rule34Key: "bad" })
        s.search("miku")
        s.answer(s.ticket, s.endpoint, 1, 200, "Missing authentication. Go to https://rule34.xxx/index.php?page=account&s=options", s.opts)
        verify(s.error.indexOf("API key") >= 0, s.error)
        compare(s.posts.length, 0)
        compare(s.loading, false)
        s.search("miku")
        s.answer(s.ticket, s.endpoint, 1, 200, "", s.opts)               // no result: empty body
        compare(s.error, "Nothing found for these tags.")
        s.search("miku")
        s.answer(s.ticket, s.endpoint, 1, 429, "", s.opts)
        verify(s.error.indexOf("Too many") >= 0)
        s.search("miku")
        s.answer(s.ticket, s.endpoint, 1, 403, "", s.opts)
        verify(s.error.indexOf("Rule34 refused") >= 0)
        s.destroy()
    }

    function test_rule34_ai_art_is_filtered_by_the_switch() {
        const rows = [row(1, "explicit", "miku"), row(2, "explicit", "miku ai_generated"), row(3, "explicit", "miku stable_diffusion"), row(4, "questionable", "miku")]
        const off = makeService({ provider: "rule34" }, { rule34User: "7", rule34Key: "k" })
        off.search("miku"); deliver(off, rows)
        compare(off.posts.map(p => p.id).join(","), "1,4")
        const on = makeService({ provider: "rule34", allowAi: true }, { rule34User: "7", rule34Key: "k" })
        on.search("miku"); deliver(on, rows)
        compare(on.posts.map(p => p.id).join(","), "1,2,3,4")
        // flipping the switch re-runs the search: the AI posts are gone again
        on.setSwitch(false)
        compare(on.posts.length, 0)
        deliver(on, rows)
        compare(on.posts.map(p => p.id).join(","), "1,4")
        off.destroy(); on.destroy()
    }

    function test_a_page_that_was_all_filtered_out_still_offers_the_next_one() {
        const s = makeService({ provider: "yandere" })
        s.search("x")
        deliver(s, [row(1, "e"), row(2, "q")])
        compare(s.posts.length, 0)
        compare(s.hasMore, true)
        verify(s.error.indexOf("filtered") >= 0, s.error)
        s.destroy()
    }

    // ---------------------------------------------------------------- downloads and the NSFW folder
    function test_a_nsfw_picture_is_downloaded_into_the_flame_folder() {
        const s = makeService({ provider: "yandere", nsfw: true })
        const hot = { id: 5, nsfw: true, file: "https://files.yande.re/a.png", preview: "", sample: "", tags: "", postUrl: "" }
        const plain = { id: 6, nsfw: false, file: "https://files.yande.re/b.png", preview: "", sample: "", tags: "", postUrl: "" }
        s.download(hot); s.download(plain)
        tryVerify(function () { const a = s.dlState(hot), b = s.dlState(plain); return !!a && !!b && a.status === "done" && b.status === "done" }, 3000)
        compare(s.dlState(hot).path, "~/Pictures/homework/\u{1F336}\uFE0F/yandere-5.png")
        compare(s.dlState(plain).path, "~/Pictures/homework/yandere-6.png")
        s.destroy()
    }

    function test_the_flame_folder_follows_the_download_folder_setting() {
        const s = makeService({ provider: "yandere", nsfw: true, downloadDir: "/data/pics" })
        const hot = { id: 8, nsfw: true, file: "https://files.yande.re/c.png", preview: "", sample: "", tags: "", postUrl: "" }
        s.download(hot)
        tryVerify(function () { const a = s.dlState(hot); return !!a && a.status === "done" }, 2000)
        compare(s.dlState(hot).path, "/data/pics/\u{1F336}\uFE0F/yandere-8.png")
        s.destroy()
    }

    function test_konachan_com_and_net_do_not_share_cache_or_download_names() {
        const s = makeService({ provider: "konachan" })
        const post = { id: 1, ratio: 1, nsfw: false, preview: "https://k.example/p.jpg", sample: "https://k.example/s.jpg", file: "https://k.example/f.jpg", tags: "", postUrl: "" }
        s.want(post, "p", false)
        verify(s.imgs["konachan-1-p.jpg"] !== undefined)
        s.setSwitch(true)                                   // .com: another id space
        s.want(post, "p", false)
        verify(s.imgs["konachancom-1-p.jpg"] !== undefined)
        compare(s.dlKey(post), "konachancom-1.jpg")
        s.destroy()
    }

    // ---------------------------------------------------------------- the popup's switch
    function test_popup_switch_is_there_with_the_right_label_and_follows_the_provider() {
        const s = makeService({ provider: "danbooru" })
        const p = makePopup(s, false)
        const sw = findChild(p, "modeSwitch")
        verify(sw !== null)
        compare(sw.visible, true)
        compare(sw.text, "NSFW")
        compare(sw.checked, false)
        s.setProvider("rule34")
        compare(sw.visible, true)
        compare(sw.text, "Allow AI art")
        s.setProvider("konachan")
        compare(sw.visible, true)
        compare(sw.text, "NSFW")
        p.destroy(); s.destroy()
    }

    function test_popup_switch_changes_and_saves_the_right_setting() {
        const s = makeService({ provider: "gelbooru" }, { gelbooruUser: "u", gelbooruKey: "k" })
        const p = makePopup(s, false)
        const sw = findChild(p, "modeSwitch")
        sw.toggled(true)                                    // what a click on it does
        compare(s.host.settings.nsfw, true)
        compare(sw.checked, true, "what is drawn is what is saved")
        sw.toggled(false)
        compare(s.host.settings.nsfw, false)
        compare(sw.checked, false)
        s.setProvider("rule34")
        sw.toggled(true)
        compare(s.host.settings.allowAi, true)
        compare(s.host.settings.nsfw, false)
        compare(sw.checked, true)
        p.destroy(); s.destroy()
    }

    function test_popup_hint_follows_the_mode() {
        const s = makeService({ provider: "danbooru" })
        const p = makePopup(s, false)
        s.setSwitch(true)
        compare(s.switchOn, true)
        s.setProvider("rule34")
        compare(s.control, "ai")
        p.destroy(); s.destroy()
    }

    function test_the_popup_survives_a_service_that_did_not_load_with_the_new_switch() {
        const p = makePopup(null, false)
        const sw = findChild(p, "modeSwitch")
        compare(sw.visible, false)
        sw.toggled(true)                                    // no service: nothing happens, no error
        p.destroy()
    }

    function test_popup_survives_missing_service() {
        const p = makePopup(null, false)
        compare(p.cols.length, 2)
        compare(p.dlLabel({ id: 1 }), "Download")
        p.openViewer({ id: 1, preview: "", sample: "", tags: "", postUrl: "" })
        p.step(1)          // no service: nothing happens, no error
        p.handleKey(key(Qt.Key_D))
        p.destroy()
    }

}
