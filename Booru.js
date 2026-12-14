.pragma library

// Booru plugin: the pure part (providers, request URLs, mapping of the answers, masonry).
// No QML in here so it runs under node: see tests/booru_unit.js.
//
// Two modes, set by `opts` (see effectiveOpts): SAFE (the default, and what every function does
// when `opts` is left out) and NSFW. In SAFE, every request carries the site's safe filter, a
// `rating:` typed by the user is stripped, and every post that is not positively rated safe is
// dropped again after the answer arrives, whatever the server sent back. In NSFW the filter is
// off: all ratings are shown, and each post says whether it is NSFW (`nsfw`), which is what
// decides the download folder.
//
// Whatever the mode, on every site: tags that name children or childlike characters
// (BLOCKED below) are never shown and can not be searched for. This is not a setting.
// It is by tag, so it is only as good as the sites' tagging.
//
// A provider has a `kind`, which says how its API is spoken:
//   danbooru  /posts.json, rating g, tags limited to 2 without an account
//   moebooru  yande.re, Konachan: /post.json, rating s
//   gelbooru  dapi, rating "general", needs an API key and a user id
//   rule34    the same dapi, answered as a plain array; needs an API key and a user id; errors
//             come back as a 200 with a text body
//
// The control shown for a site (`controlFor`): "nsfw" (a NSFW switch), "ai" (Rule34: allow
// AI generated art, in place of the NSFW switch, Rule34 being adult throughout), or "none".

var PROVIDERS = {
    danbooru: {
        kind: "danbooru",
        name: "Danbooru",
        site: "https://danbooru.donmai.us",
        api: "https://danbooru.donmai.us/posts.json",
        limit: 20,
        safeTag: "rating:g",
        safeRating: "g",
        postPath: "/posts/",
        tagApi: "https://danbooru.donmai.us/tags.json?limit=10&search[order]=count&search[name_matches]={q}*"
    },
    gelbooru: {
        kind: "gelbooru",
        name: "Gelbooru",
        site: "https://gelbooru.com",
        api: "https://gelbooru.com/index.php?page=dapi&s=post&q=index&json=1",
        limit: 40,
        safeTag: "rating:general",
        safeRating: "general",
        postPath: "/index.php?page=post&s=view&id=",
        tagApi: "https://gelbooru.com/index.php?page=dapi&s=tag&q=index&json=1&orderby=count&limit=10&name_pattern={q}%"
    },
    yandere: {
        kind: "moebooru",
        name: "yande.re",
        site: "https://yande.re",
        api: "https://yande.re/post.json",
        limit: 30,
        safeTag: "rating:safe",
        safeRating: "s",
        postPath: "/post/show/",
        tagApi: "https://yande.re/tag.json?order=count&limit=10&name={q}*"
    },
    // .net is the all-ages Konachan; .com carries the adult one.
    konachan: {
        kind: "moebooru",
        name: "Konachan",
        site: "https://konachan.net",
        api: "https://konachan.net/post.json",
        limit: 30,
        safeTag: "rating:safe",
        safeRating: "s",
        postPath: "/post/show/",
        tagApi: "https://konachan.net/tag.json?order=count&limit=10&name={q}*"
    },
    // The adult Konachan. Not in ORDER: it is what "konachan" resolves to when NSFW is on.
    konachancom: {
        kind: "moebooru",
        name: "Konachan",
        site: "https://konachan.com",
        api: "https://konachan.com/post.json",
        limit: 30,
        safeTag: "rating:safe",
        safeRating: "s",
        postPath: "/post/show/",
        tagApi: "https://konachan.com/tag.json?order=count&limit=10&name={q}*"
    },
    rule34: {
        kind: "rule34",
        name: "Rule34",
        site: "https://rule34.xxx",
        api: "https://api.rule34.xxx/index.php?page=dapi&s=post&q=index&json=1",
        limit: 40,
        safeTag: "rating:safe",
        safeRating: "safe",
        postPath: "/index.php?page=post&s=view&id=",
        tagApi: "https://api.rule34.xxx/autocomplete.php?q={q}"
    }
}

var ORDER = ["danbooru", "gelbooru", "yandere", "konachan", "rule34"]

function providerIds() {
    return ORDER.slice()
}

function providerName(id) {
    return PROVIDERS[id] ? PROVIDERS[id].name : id
}

function isProvider(id) {
    return typeof id === "string" && ORDER.indexOf(id) >= 0
}

// Which control a site gets: "nsfw", "ai" or "none".
function controlFor(id) {
    if (id === "rule34")
        return "ai"
    if (!isProvider(id))
        return "none"
    return "nsfw"
}

// The two switches as saved (settings.nsfw, settings.allowAi) -> what applies to this site.
// Rule34 is adult throughout, so it has no NSFW switch and always shows every rating; the AI
// switch only means something there.
function effectiveOpts(id, settings) {
    var st = settings || {}
    var c = controlFor(id)
    return {
        nsfw: c === "nsfw" ? st.nsfw === true : id === "rule34",
        allowAi: c === "ai" ? st.allowAi === true : true
    }
}

// The site's id for this mode: Konachan has two (the all-ages .net, the adult .com), with
// ids of their own, so the picture cache and downloads must tell them apart.
function resolve(id, opts) {
    return id === "konachan" && opts && opts.nsfw === true ? "konachancom" : id
}

function siteOf(id) {
    return PROVIDERS[id] ? PROVIDERS[id].site : ""
}

// What a site needs from you before it answers at all. "" when it can be asked.
// auth: { danbooruLogin, danbooruKey, gelbooruUser, gelbooruKey, rule34User, rule34Key },
// all optional.
function missingCredentials(id, auth) {
    var a = auth || {}
    if (id === "gelbooru" && !(a.gelbooruUser && a.gelbooruKey))
        return "Gelbooru needs your API key and user id (Gelbooru > account settings > Options). Save them with set-key.sh, see the README."
    if (id === "rule34" && !(a.rule34User && a.rule34Key))
        return "Rule34 needs your API key and user id (rule34.xxx > Account > Options). Save them in the plugin's settings (Accounts) or with set-key.sh, see the README."
    return ""
}

// The command that plays a video file in mpv, in a window of its own (Hyprland can float it with a
// rule on the app id). ytdl off: mpv would ask yt-dlp about a plain file address.
function playCommand(file, site, agent) {
    return ["mpv", "--no-terminal", "--ytdl=no", "--force-window=yes", "--loop-file=inf",
            "--autofit-larger=70%x70%", "--wayland-app-id=sekaipop-booru", "--title=Booru",
            "--referrer=" + site, "--user-agent=" + agent, file]
}

// The User-Agent sent to a site.
function userAgent(id, auth) {
    return "sekaipop-booru-plugin/1.0 (quickshell)"
}

// ---- what is never shown, and the AI tags ----

// Tags naming children or childlike characters. Always, on every site, in both modes: such a
// post is dropped from every answer, such a tag is never suggested, and a search that asks for
// one is refused. Not a setting.
var BLOCKED = ["loli", "lolicon", "shota", "shotacon", "toddlercon", "toddler", "child",
               "female_child", "male_child", "infant", "underage", "underage_sex"]

// The two that are also asked of the server as `-tag` where the site's tag limit leaves room
// (not Danbooru: a free account may only search 2 tags, and the rating takes one).
var BLOCKED_QUERY = ["loli", "shota"]

// Rule34's AI tags: all of them are looked for in the answer, the first five (the ones
// expressive-pC asks for) are also asked of the server.
var AI_TAGS = ["ai", "ai_generated", "ai_assist", "ai_assisted", "ai_art", "ai-created",
               "stable_diffusion", "novelai", "midjourney"]
var AI_QUERY = ["ai", "ai_generated", "ai_assist", "ai_art", "ai-created"]

function tagTokens(tags) {
    var out = {}
    var parts = String(tags || "").toLowerCase().split(/\s+/)
    for (var i = 0; i < parts.length; i++)
        if (parts[i] !== "")
            out[parts[i]] = true
    return out
}

function hasAnyTag(tags, list) {
    var set = tagTokens(tags)
    for (var i = 0; i < list.length; i++)
        if (set[list[i]])
            return true
    return false
}

function isBlockedTag(name) {
    return BLOCKED.indexOf(String(name || "").toLowerCase()) >= 0
}

// True when what was typed asks for a blocked tag (a `-tag` that rules one out is fine).
function asksForBlocked(text) {
    var words = String(text || "").trim().split(/\s+/)
    for (var i = 0; i < words.length; i++) {
        var w = words[i].toLowerCase().replace(/^~/, "")
        if (w !== "" && w.charAt(0) !== "-" && BLOCKED.indexOf(w) >= 0)
            return true
    }
    return false
}

// What the user typed -> the tags that are sent. A rating chosen by hand is dropped (the
// safe one is added by buildUrl), and a tag is one word: spaces separate, so `_` stays.
function cleanTags(text) {
    var out = []
    var words = String(text || "").trim().split(/\s+/)
    for (var i = 0; i < words.length; i++) {
        var w = words[i]
        if (w === "")
            continue
        if (/^[-~]?rating:/i.test(w))
            continue
        out.push(w)
    }
    return out
}

function credQuery(id, auth) {
    var a = auth || {}
    if (id === "danbooru" && a.danbooruLogin && a.danbooruKey)
        return "login=" + encodeURIComponent(a.danbooruLogin) + "&api_key=" + encodeURIComponent(a.danbooruKey)
    if (id === "gelbooru" && a.gelbooruUser && a.gelbooruKey)
        return "api_key=" + encodeURIComponent(a.gelbooruKey) + "&user_id=" + encodeURIComponent(a.gelbooruUser)
    if (id === "rule34" && a.rule34User && a.rule34Key)
        return "api_key=" + encodeURIComponent(a.rule34Key) + "&user_id=" + encodeURIComponent(a.rule34User)
    return ""
}

// opts: { nsfw, allowAi } (see effectiveOpts). Left out = safe.
function buildUrl(id, text, page, limit, auth, opts) {
    var p = PROVIDERS[id]
    if (!p)
        return ""
    var o = opts || {}
    var words = cleanTags(text)
    var n = Math.max(1, Math.min(100, Math.floor(limit) || p.limit))
    var pg = Math.max(1, Math.floor(page) || 1)
    var cred = credQuery(id, auth)
    var q, k

    if (p.kind === "rule34") {
        // No rating filter: the site is adult throughout (and `rating:safe` is only added if a
        // caller leaves NSFW off). AI art is left out unless allowed. Newest first, as the site.
        if (o.nsfw !== true)
            words.push(p.safeTag)
        if (o.allowAi !== true)
            for (k = 0; k < AI_QUERY.length; k++)
                words.push("-" + AI_QUERY[k])
        for (k = 0; k < BLOCKED_QUERY.length; k++)
            words.push("-" + BLOCKED_QUERY[k])
        words.push("sort:id:desc")
    } else if (o.nsfw !== true) {
        words.push(p.safeTag)
    } else if (p.kind !== "danbooru") {
        // NSFW on: no rating tag, and the blocked tags asked of the server where the site's tag
        // limit leaves room (Danbooru's does not: those are dropped from the answer instead).
        for (k = 0; k < BLOCKED_QUERY.length; k++)
            words.push("-" + BLOCKED_QUERY[k])
    }

    q = ["tags=" + encodeURIComponent(words.join(" ")), "limit=" + n]
    if (p.kind === "gelbooru" || p.kind === "rule34")
        q.push("pid=" + (pg - 1))   // 0-indexed page number
    else
        q.push("page=" + pg)
    if (cred !== "")
        q.push(cred)
    // the dapi urls already have a "?" in them
    return p.api + (p.api.indexOf("?") >= 0 ? "&" : "?") + q.join("&")
}

function tagUrl(id, query, auth) {
    var p = PROVIDERS[id]
    if (!p || !p.tagApi || !query)
        return ""
    var url = p.tagApi.replace("{q}", encodeURIComponent(query))
    var cred = credQuery(id, auth)
    if (cred !== "")
        url += "&" + cred
    return url
}

function isHttps(u) {
    return typeof u === "string" && /^https:\/\//.test(u)
}

function num(v) {
    var n = Number(v)
    return isFinite(n) && n > 0 ? n : 0
}

var VIDEO_EXT = ["mp4", "webm", "mov", "mkv", "avi", "m4v"]

function extOf(url) {
    var path = String(url || "").split("?")[0]
    var seg = path.substring(path.lastIndexOf("/") + 1)
    var dot = seg.lastIndexOf(".")
    return dot >= 0 ? seg.substring(dot + 1).toLowerCase() : ""
}

function makePost(it, o) {
    var w = num(o.width), h = num(o.height)
    // A video can not be shown by an Image: its big picture is its thumbnail (the file itself
    // still downloads, and "Page" plays it).
    var video = VIDEO_EXT.indexOf(extOf(o.file)) >= 0 || VIDEO_EXT.indexOf(extOf(o.sample)) >= 0
    return {
        id: it.id,
        width: w,
        height: h,
        ratio: w > 0 && h > 0 ? w / h : 1,
        tags: o.tags || "",
        preview: o.preview,
        sample: !video && isHttps(o.sample) ? o.sample : o.preview,
        file: isHttps(o.file) ? o.file : (isHttps(o.sample) ? o.sample : o.preview),
        postUrl: o.postUrl,
        nsfw: o.nsfw === true,
        video: video
    }
}

// SAFE keeps only posts rated safe; NSFW keeps every rating. Returns the post's `nsfw` flag
// (not rated safe), or null when the post is not to be shown.
function gate(p, rating, opts) {
    var safe = rating === p.safeRating
    if (opts.nsfw !== true && !safe)
        return null
    return !safe
}

// How many posts the answer holds, before anything is filtered out.
function rawList(id, json) {
    var p = PROVIDERS[id]
    if (!p)
        return []
    if (p.kind === "gelbooru")
        return json && Array.isArray(json.post) ? json.post : []
    return Array.isArray(json) ? json : []
}

// The answer of the posts API -> [{ id, width, height, ratio, tags, preview, sample, file,
// postUrl, nsfw, video }]. opts: { nsfw, allowAi }, left out = safe.
function mapPosts(id, json, opts) {
    var p = PROVIDERS[id]
    if (!p)
        return []
    var op = opts || {}
    var list = rawList(id, json)

    var out = []
    for (var i = 0; i < list.length; i++) {
        var it = list[i]
        if (!it || typeof it !== "object")
            continue
        var o, nsfw
        if (p.kind === "danbooru") {
            nsfw = gate(p, it.rating, op)
            if (nsfw === null)
                continue
            o = { width: it.image_width, height: it.image_height, tags: it.tag_string,
                  preview: it.preview_file_url, sample: it.large_file_url || it.file_url, file: it.file_url,
                  postUrl: p.site + p.postPath + it.id }
        } else if (p.kind === "moebooru" || p.kind === "gelbooru" || p.kind === "rule34") {
            nsfw = gate(p, it.rating, op)
            if (nsfw === null)
                continue
            o = { width: it.width, height: it.height, tags: it.tags,
                  preview: it.preview_url, sample: it.sample_url || it.file_url, file: it.file_url,
                  postUrl: p.site + p.postPath + it.id }
        } else {
            continue
        }
        // Deleted, banned or gold-only posts come without a picture.
        if (!isHttps(o.preview))
            continue
        // Never shown, whatever the mode or the site.
        if (hasAnyTag(o.tags, BLOCKED))
            continue
        // Rule34: AI art, unless allowed.
        if (p.kind === "rule34" && op.allowAi !== true && hasAnyTag(o.tags, AI_TAGS))
            continue
        o.nsfw = nsfw
        out.push(makePost(it, o))
    }
    return out
}

// The start of an answer, on one line, for the log (a site's refusal is easier to understand
// from what it said than from its status alone).
function snippet(text) {
    var t = String(text === undefined || text === null ? "" : text).replace(/\s+/g, " ").trim()
    return t.length > 160 ? t.substring(0, 160) + "..." : t
}

// The text of a posts answer -> { error, posts, raw }. `raw` is how many posts the site
// sent, before filtering: more than 0 means there may be a next page even if all were filtered.
// Rule34 answers an error with a 200 and a text body, and nothing at all for no result.
function parseAnswer(id, text, opts) {
    var t = String(text === undefined || text === null ? "" : text).trim()
    var p = PROVIDERS[id]
    if (!p)
        return { error: "Unknown site.", posts: [], raw: 0 }
    if (p.kind === "rule34") {
        if (/missing authentication|invalid api|api key/i.test(t) && t.charAt(0) !== "[" && t.charAt(0) !== "{")
            return { error: "Rule34 refused the API key or user id. Check them (rule34.xxx > Account > Options).", posts: [], raw: 0 }
        if (t === "" || t === "[]")
            return { error: "", posts: [], raw: 0 }
    }
    var json
    try {
        json = JSON.parse(t)
    } catch (e) {
        return { error: "The site's answer could not be read.", posts: [], raw: 0 }
    }
    return { error: "", posts: mapPosts(id, json, opts), raw: rawList(id, json).length }
}

// [{ name, count }] from a tag search.
function mapTags(id, json) {
    var p = PROVIDERS[id]
    if (!p)
        return []
    var list
    if (p.kind === "gelbooru")
        list = json && Array.isArray(json.tag) ? json.tag : []
    else
        list = Array.isArray(json) ? json : []
    var out = []
    for (var i = 0; i < list.length; i++) {
        var t = list[i]
        var name, count
        if (p.kind === "rule34") {
            // autocomplete: [{ label: "tag (1234)", value: "tag" }]
            if (!t || typeof t.value !== "string" || t.value === "")
                continue
            var m = /\((\d+)\)\s*$/.exec(String(t.label || ""))
            name = t.value
            count = m ? num(m[1]) : 0
        } else {
            if (!t || typeof t.name !== "string" || t.name === "")
                continue
            name = t.name
            count = num(p.kind === "danbooru" ? t.post_count : t.count)
        }
        // A blocked tag is never suggested.
        if (isBlockedTag(name))
            continue
        out.push({ name: name, count: count })
    }
    return out
}

// The word being typed (what tag suggestions are for), and the text with it replaced.
function lastWord(text) {
    var m = /(\S*)$/.exec(String(text || ""))
    return m ? m[1] : ""
}

function replaceLastWord(text, tag) {
    return String(text || "").replace(/\S*$/, "") + tag + " "
}

// A plain sentence for a failed request, from the status and (maybe) the JSON body.
function failMessage(status, body, id) {
    var detail = ""
    try {
        var j = JSON.parse(body)
        if (j && typeof j.message === "string")
            detail = j.message
        else if (j && typeof j.reason === "string")
            detail = j.reason
    } catch (e) {
    }
    if (status === 0)
        return "No answer: check the connection."
    if (status === 401 || status === 403) {
        if (id === "gelbooru")
            return "Gelbooru refused the key or the user id (" + status + "). Check them."
        if (id === "danbooru")
            return "Danbooru refused the request (" + status + "). A login and API key (set-key.sh) get past its protection."
        if (id === "rule34")
            return "Rule34 refused the request (" + status + "). Check the API key and user id."
        return "The site refused the request (" + status + ")." + (detail ? " " + detail : "")
    }
    if (status === 422)
        return "The site did not accept these tags." + (detail ? " " + detail : "")
    if (status === 429)
        return "Too many requests: wait a moment."
    return "The site answered " + status + "." + (detail ? " " + detail : "")
}

// Masonry: put each post under the shortest column. Returns n arrays of posts, in order.
// colWidth is the tile width; a tile is clamped so a very tall or very flat picture does
// not take the whole card.
function tileHeight(post, colWidth) {
    var r = post.ratio > 0 ? post.ratio : 1
    return Math.max(colWidth * 0.55, Math.min(colWidth * 1.7, colWidth / r))
}

function splitColumns(posts, n, colWidth, gap) {
    var cols = []
    var heights = []
    for (var c = 0; c < n; c++) {
        cols.push([])
        heights.push(0)
    }
    for (var i = 0; i < posts.length; i++) {
        var best = 0
        for (var k = 1; k < n; k++)
            if (heights[k] < heights[best])
                best = k
        cols[best].push(posts[i])
        heights[best] += tileHeight(posts[i], colWidth) + gap
    }
    return cols
}

// Two columns in a bar-sized card, three in a wide one.
function columnsFor(width) {
    return width >= 600 ? 3 : 2
}

// The post next to `id` in the list (dir = -1 or 1), or null at either end.
function neighbor(posts, id, dir) {
    for (var i = 0; i < posts.length; i++) {
        if (posts[i].id === id) {
            var j = i + dir
            return j >= 0 && j < posts.length ? posts[j] : null
        }
    }
    return null
}

// The file name a download is saved under: <site>-<post id>.<extension of the file>.
// Letters and digits only, so it can be trusted as a file name.
function downloadName(id, post) {
    var path = String(post.file || "").split("?")[0]
    var seg = path.substring(path.lastIndexOf("/") + 1)
    var dot = seg.lastIndexOf(".")
    var ext = dot >= 0 ? seg.substring(dot + 1).toLowerCase() : ""
    if (!/^[a-z0-9]{2,5}$/.test(ext))
        ext = "jpg"
    return String(id).replace(/[^a-z0-9]/gi, "") + "-" + String(post.id).replace(/[^a-z0-9]/gi, "") + "." + ext
}

// Where downloads go when the setting is empty.
var DEFAULT_DOWNLOAD_DIR = "~/Pictures/homework"

// The sub-folder of the download folder where pictures rated NSFW are saved.
var NSFW_FOLDER = "\ud83c\udf36\ufe0f"

// Run as: sh -c SCRIPT sh <user agent> <file name> <url> <referer> <folder> <sub-folder>
// The values come in as arguments, never spliced into the script. The folder may start with
// "~/"; it is made if it is not there. The sub-folder is optional (empty = none) and is one
// plain name: no "/" and no "..". The file is written through a .part file so a half download
// never looks like a picture, and the script prints the path it saved to.
var DOWNLOAD_SCRIPT = 'd="$5"; case "$d" in "~") d="$HOME";; "~/"*) d="$HOME/${d#"~/"}";; esac; '
    + 'case "$d" in /*) ;; *) exit 1;; esac; '
    + 'if [ -n "$6" ]; then case "$6" in */*|*..*) exit 1;; esac; d="$d/$6"; fi; '
    + 'mkdir -p "$d" || exit 1; f="$d/$2"; '
    + 'curl -fsSL --max-time 300 -A "$1" -e "$4" -o "$f.part" "$3" || { rm -f "$f.part"; exit 1; }; '
    + 'mv -f "$f.part" "$f" && printf "%s\\n" "$f"'

// ---- pictures shown in the popup ----
// Qt's own image loader sends no Referer and a Qt User-Agent, which some sites turn away
// (Gelbooru's hotlink protection, Cloudflare in front of others) and the result is an empty
// frame. So every picture is fetched with curl, with the site as Referer, into a cache
// folder, and shown from there.

// The file a cached picture is saved under: <site>-<post id>-<p|s>.<extension>
// p = the small picture of the grid, s = the big one of the viewer.
function cacheName(id, post, kind) {
    var url = kind === "s" ? post.sample : post.preview
    var path = String(url || "").split("?")[0]
    var seg = path.substring(path.lastIndexOf("/") + 1)
    var dot = seg.lastIndexOf(".")
    var ext = dot >= 0 ? seg.substring(dot + 1).toLowerCase() : ""
    if (!/^[a-z0-9]{2,5}$/.test(ext))
        ext = "jpg"
    return String(id).replace(/[^a-z0-9]/gi, "") + "-" + String(post.id).replace(/[^a-z0-9]/gi, "")
        + "-" + (kind === "s" ? "s" : "p") + "." + ext
}

// The cache name of a video's own file: <site>-<id>-v.<ext>.
function videoName(id, post) {
    var ext = extOf(post.file)
    if (VIDEO_EXT.indexOf(ext) < 0)
        ext = "mp4"
    return String(id).replace(/[^a-z0-9]/gi, "") + "-" + String(post.id).replace(/[^a-z0-9]/gi, "") + "-v." + ext
}

// Run as: sh -c SCRIPT sh <user agent> <file name> <url> <referer>
// Saves into ~/.cache/sekaipop-booru (or $XDG_CACHE_HOME), skips what is already there, goes
// through a .part file, and prints the path. Values come in as arguments only.
var CACHE_SCRIPT = 'd="${XDG_CACHE_HOME:-$HOME/.cache}/sekaipop-booru"; mkdir -p "$d" || exit 1; f="$d/$2"; '
    + '[ -s "$f" ] && { printf "%s\\n" "$f"; exit 0; }; '
    + 'curl -fsSL --max-time 60 --retry 1 -A "$1" -e "$4" -o "$f.part" "$3" || { rm -f "$f.part"; exit 1; }; '
    + '[ -s "$f.part" ] || { rm -f "$f.part"; exit 1; }; '
    + 'mv -f "$f.part" "$f" && printf "%s\\n" "$f"'

// The same script for a video: more time, and nothing above 150 MB (use mpv for those).
var VIDEO_SCRIPT = CACHE_SCRIPT.replace("--max-time 60", "--max-time 300 --max-filesize 157286400")
