import QtQuick
import Quickshell.Io
import "Booru.js" as Booru

// The plugin's one service, shared by the bar entry and the popup (host.service).
// It does the requests; Popup.qml only draws what is here.
QtObject {
    id: root

    required property var host

    // ===== state the popup reads =====
    readonly property string provider: Booru.isProvider(root.host.settings.provider) ? root.host.settings.provider : "danbooru"

    // The two switches as they apply to this site (NSFW; on Rule34, allow AI art), and the site
    // the requests go to (Konachan is one site in safe mode and another in NSFW mode).
    readonly property var opts: Booru.effectiveOpts(root.provider, root.host.settings)
    readonly property string endpoint: Booru.resolve(root.provider, root.opts)
    // Which switch the popup shows: "nsfw", "ai" or "none".
    readonly property string control: Booru.controlFor(root.provider)
    readonly property bool switchOn: root.control === "ai" ? root.opts.allowAi : root.opts.nsfw
    property string query: ""
    property var posts: []
    property int page: 0
    property bool loading: false
    property bool hasMore: false
    property string error: ""
    property var suggestions: []

    // The last request that was asked for; an older answer arriving late is dropped.
    property int ticket: 0
    property var postRequest: null
    property var tagRequest: null

    // The keys and names: a file or variable (set-key.sh, the shell's secrets) first, then the
    // field in the plugin's Settings. A site that does not need one never sees it.
    function credential(name) {
        const fromSecret = root.host.secrets[name]
        if (typeof fromSecret === "string" && fromSecret !== "")
            return fromSecret
        const fromField = root.host.settings[name]
        return typeof fromField === "string" ? fromField.trim() : ""
    }

    readonly property var auth: ({
        danbooruLogin: root.credential("danbooruLogin"),
        danbooruKey: root.credential("danbooruKey"),
        gelbooruUser: root.credential("gelbooruUser"),
        gelbooruKey: root.credential("gelbooruKey"),
        rule34User: root.credential("rule34User"),
        rule34Key: root.credential("rule34Key")
    })
    readonly property string downloadDir: (typeof root.host.settings.downloadDir === "string" && root.host.settings.downloadDir.trim() !== "")
        ? root.host.settings.downloadDir.trim() : Booru.DEFAULT_DOWNLOAD_DIR
    readonly property int limit: Math.max(10, Math.min(40, Math.floor(root.host.settings.limit) || 20))

    // ===== pictures =====
    // Each picture is fetched with curl (the site as Referer) into ~/.cache/sekaipop-booru and shown
    // from there; see Booru.js. name -> { status: "busy" | "done" | "fail", path }.
    property var imgs: ({})
    property var queue: []
    property int imgRunning: 0
    readonly property int imgMax: 4

    function setImg(name, value) {
        const next = Object.assign({}, root.imgs)
        next[name] = value
        root.imgs = next
    }

    // What an Image should load now. "" while it is on its way (the grid shows its empty frame).
    // If curl could not get it, the picture's own address: Qt may still manage on its own.
    function imageUrl(post, kind) {
        const e = root.imgs[Booru.cacheName(root.endpoint, post, kind)]
        if (e && e.status === "done" && e.path !== "")
            return "file://" + e.path
        if (e && e.status === "fail")
            return kind === "s" ? post.sample : post.preview
        return ""
    }

    // Ask for a picture; `first` puts it ahead of the others (the one being looked at).
    function want(post, kind, first) {
        const name = Booru.cacheName(root.endpoint, post, kind)
        const url = kind === "s" ? post.sample : post.preview
        if (!Booru.isHttps(url))
            return
        const known = root.imgs[name]
        if (known && known.status !== "queued")
            return
        const item = { name: name, url: url }
        const q = root.queue.filter(x => x.name !== name)
        if (first)
            q.unshift(item)
        else
            q.push(item)
        root.queue = q
        root.setImg(name, { status: "queued", path: "" })
        root.pump()
    }

    function pump() {
        while (root.imgRunning < root.imgMax && root.queue.length > 0) {
            const q = root.queue.slice()
            const item = q.shift()
            root.queue = q
            root.imgRunning++
            root.setImg(item.name, { status: "busy", path: "" })
            root.imgComp.createObject(root, {
                name: item.name,
                command: ["sh", "-c", Booru.CACHE_SCRIPT, "sh", Booru.userAgent(root.endpoint, root.auth), item.name, item.url, Booru.siteOf(root.endpoint)],
                running: true
            })
        }
    }

    // A new search drops what had not started yet.
    function dropQueue() {
        const next = Object.assign({}, root.imgs)
        for (const it of root.queue)
            delete next[it.name]
        root.imgs = next
        root.queue = []
    }

    property Component imgComp: Component {
        Process {
            id: iproc

            property string name: ""
            property string path: ""
            property int exitCode: -1
            property bool streamDone: false

            // The process ending and its output being read arrive in either order: conclude
            // when both are in.
            function conclude() {
                if (!root || iproc.exitCode < 0 || !iproc.streamDone)
                    return
                root.imgRunning = Math.max(0, root.imgRunning - 1)
                root.setImg(iproc.name, {
                    status: iproc.exitCode === 0 && iproc.path !== "" ? "done" : "fail",
                    path: iproc.path
                })
                root.pump()
                iproc.destroy(2000)
            }

            stdout: StdioCollector {
                onStreamFinished: {
                    iproc.path = text.trim()
                    iproc.streamDone = true
                    iproc.conclude()
                }
            }

            onExited: (code, status) => {
                iproc.exitCode = code
                iproc.conclude()
            }
        }
    }

    // ===== video previews =====
    // A video is fetched whole (curl, the site as Referer) into the same cache, then played from
    // there by VideoPane.qml. name -> { status: "busy" | "done" | "fail", path }.
    property var vids: ({})

    function setVid(name, value) {
        const next = Object.assign({}, root.vids)
        next[name] = value
        root.vids = next
    }

    // "none" | "busy" | "done" | "fail"
    function videoStatus(post) {
        if (!post)
            return "none"
        const e = root.vids[Booru.videoName(root.endpoint, post)]
        return e ? e.status : "none"
    }

    // file:// address of the fetched video, "" if it is not there.
    function videoUrl(post) {
        if (!post)
            return ""
        const e = root.vids[Booru.videoName(root.endpoint, post)]
        return e && e.status === "done" && e.path !== "" ? "file://" + e.path : ""
    }

    // Starts fetching (once). false if this is not a video with an https file.
    function fetchVideo(post) {
        if (!post || post.video !== true || !Booru.isHttps(post.file))
            return false
        const name = Booru.videoName(root.endpoint, post)
        const known = root.vids[name]
        if (known && (known.status === "busy" || known.status === "done"))
            return true
        root.setVid(name, { status: "busy", path: "" })
        root.vidComp.createObject(root, {
            name: name,
            command: ["sh", "-c", Booru.VIDEO_SCRIPT, "sh", Booru.userAgent(root.endpoint, root.auth), name, post.file, Booru.siteOf(root.endpoint)],
            running: true
        })
        return true
    }

    property Component vidComp: Component {
        Process {
            id: vproc

            property string name: ""
            property string path: ""
            property int exitCode: -1
            property bool streamDone: false

            function conclude() {
                if (!root || vproc.exitCode < 0 || !vproc.streamDone)
                    return
                root.setVid(vproc.name, {
                    status: vproc.exitCode === 0 && vproc.path !== "" ? "done" : "fail",
                    path: vproc.path
                })
                vproc.destroy(2000)
            }

            stdout: StdioCollector {
                onStreamFinished: {
                    vproc.path = text.trim()
                    vproc.streamDone = true
                    vproc.conclude()
                }
            }

            onExited: (code, status) => {
                vproc.exitCode = code
                vproc.conclude()
            }
        }
    }

    // ===== downloads =====
    // file name -> { status: "busy" | "done" | "fail", path }. Replaced whole on every
    // change, so what reads it updates.
    property var dl: ({})

    function dlKey(post) {
        return Booru.downloadName(root.endpoint, post)
    }

    function dlState(post) {
        return root.dl[root.dlKey(post)] || null
    }

    function setDl(key, value) {
        const next = Object.assign({}, root.dl)
        next[key] = value
        root.dl = next
    }

    function download(post) {
        const key = root.dlKey(post)
        const cur = root.dl[key]
        if (cur && cur.status === "busy")
            return
        if (!Booru.isHttps(post.file)) {
            root.setDl(key, { status: "fail", path: "" })
            return
        }
        root.setDl(key, { status: "busy", path: "" })
        root.dlComp.createObject(root, {
            key: key,
            command: ["sh", "-c", Booru.DOWNLOAD_SCRIPT, "sh", Booru.userAgent(root.endpoint, root.auth), key, post.file, Booru.siteOf(root.endpoint), root.downloadDir,
                // pictures not rated safe go in a sub-folder of their own
                post.nsfw === true ? Booru.NSFW_FOLDER : ""],
            running: true
        })
    }

    // One curl per download; the script prints the saved path.
    property Component dlComp: Component {
        Process {
            id: proc

            property string key: ""
            property string path: ""

            stdout: StdioCollector {
                onStreamFinished: {
                    if (!root)
                        return
                    proc.path = text.trim()
                    const cur = root.dl[proc.key]
                    if (cur)
                        root.setDl(proc.key, { status: cur.status, path: proc.path })
                }
            }

            onExited: (code, status) => {
                if (!root)
                    return
                const cur = root.dl[proc.key]
                root.setDl(proc.key, {
                    status: code === 0 ? "done" : "fail",
                    path: proc.path !== "" ? proc.path : (cur ? cur.path : "")
                })
                // A moment later, so the last of its output is read first.
                proc.destroy(2000)
            }
        }
    }

    // Plays a video in mpv (a window of its own). false if this is not a video with an https file.
    function play(post) {
        if (!post || post.video !== true || !Booru.isHttps(post.file))
            return false
        root.playComp.createObject(root, {
            command: Booru.playCommand(post.file, Booru.siteOf(root.endpoint), Booru.userAgent(root.endpoint, root.auth)),
            running: true
        })
        return true
    }

    // One mpv per video. 0 is a normal end; 4 is mpv stopped by a signal.
    property Component playComp: Component {
        Process {
            id: mproc

            onExited: (code, status) => {
                if (!root)
                    return
                if (code !== 0 && code !== 4)
                    root.error = "mpv could not play this video (exit code " + code + ")."
                mproc.destroy(2000)
            }
        }
    }

    function setProvider(id) {
        if (!Booru.isProvider(id) || id === root.provider)
            return
        root.host.setSetting("provider", id)
        root.suggestions = []
        // Same words on the other site, if there was a search.
        if (root.query !== "" || root.posts.length > 0)
            root.search(root.query)
    }

    // The switch the popup shows: NSFW, or on Rule34 AI art. Saved with the plugin's settings,
    // so it keeps across openings and restarts; the search is made again so that what is on
    // screen is never from the other setting.
    function setSwitch(on) {
        if (root.control === "none")
            return
        root.host.setSetting(root.control === "ai" ? "allowAi" : "nsfw", on === true)
        root.suggestions = []
        if (root.query !== "" || root.posts.length > 0)
            root.search(root.query)
    }

    function search(text) {
        root.dropQueue()
        root.query = String(text || "").trim()
        root.posts = []
        root.page = 0
        root.hasMore = false
        root.error = ""
        root.suggestions = []
        // A request for a blocked tag is not made at all.
        if (Booru.asksForBlocked(root.query)) {
            root.ticket++
            root.loading = false
            root.error = "That tag is not available in this plugin."
            return
        }
        root.fetchPage(1)
    }

    function loadMore() {
        if (root.loading || !root.hasMore)
            return
        root.fetchPage(root.page + 1)
    }

    function fetchPage(page) {
        if (root.postRequest)
            root.postRequest.abort()
        const my = ++root.ticket
        const id = root.endpoint
        const opts = root.opts
        const missing = Booru.missingCredentials(root.provider, root.auth)
        if (missing !== "") {
            root.loading = false
            root.error = missing
            return
        }
        const url = Booru.buildUrl(id, root.query, page, root.limit, root.auth, opts)
        if (url === "")
            return
        root.loading = true

        const xhr = new XMLHttpRequest()
        root.postRequest = xhr
        xhr.open("GET", url)
        xhr.onreadystatechange = function () {
            // (a reply that comes after the plugin was reloaded has nobody to go to)
            if (root && xhr.readyState === XMLHttpRequest.DONE)
                root.answer(my, id, page, xhr.status, xhr.responseText, opts)
        }
        try {
            xhr.setRequestHeader("User-Agent", Booru.userAgent(id, root.auth))
        } catch (e) {
        }
        xhr.send()
    }

    // The answer of a posts request. An older one is dropped.
    function answer(my, id, page, status, text, opts) {
        if (my !== root.ticket)
            return
        root.postRequest = null
        root.loading = false
        if (status !== 200) {
            console.log("[booru] " + id + " answered " + status + ": " + Booru.snippet(text))
            root.error = Booru.failMessage(status, text, id)
            return
        }
        const r = Booru.parseAnswer(id, text, opts)
        if (r.error !== "") {
            console.log("[booru] " + id + " answer not readable (status " + status + "): " + Booru.snippet(text))
            root.error = r.error
            return
        }
        root.error = ""
        root.page = page
        // The site sent something: there may be a next page, even if all of it was filtered out.
        root.hasMore = r.raw > 0
        if (page === 1 && r.posts.length === 0)
            root.error = r.raw > 0 ? "Nothing to show on this page (all of it was filtered out): load more." : "Nothing found for these tags."
        root.posts = page === 1 ? r.posts : root.posts.concat(r.posts)
    }

    function suggest(text) {
        const word = Booru.lastWord(text)
        if (root.tagRequest) {
            root.tagRequest.abort()
            root.tagRequest = null
        }
        if (word.length < 2 || word.indexOf(":") >= 0) {
            root.suggestions = []
            return
        }
        const id = root.endpoint
        if (Booru.missingCredentials(root.provider, root.auth) !== "") {
            root.suggestions = []
            return
        }
        const url = Booru.tagUrl(id, word, root.auth)
        if (url === "") {
            root.suggestions = []
            return
        }
        const xhr = new XMLHttpRequest()
        root.tagRequest = xhr
        xhr.open("GET", url)
        xhr.onreadystatechange = function () {
            if (!root || xhr.readyState !== XMLHttpRequest.DONE || xhr !== root.tagRequest)
                return
            root.tagRequest = null
            if (xhr.status !== 200)
                return
            try {
                root.suggestions = Booru.mapTags(id, JSON.parse(xhr.responseText))
            } catch (e) {
            }
        }
        try {
            xhr.setRequestHeader("User-Agent", Booru.userAgent(id, root.auth))
        } catch (e) {
        }
        xhr.send()
    }

    function pick(tag, text) {
        root.suggestions = []
        return Booru.replaceLastWord(text, tag)
    }

    Component.onDestruction: {
        if (root.postRequest)
            root.postRequest.abort()
        if (root.tagRequest)
            root.tagRequest.abort()
    }
}
