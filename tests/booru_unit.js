// node tests/booru_unit.js  (from the plugin folder)
const fs = require("fs"), path = require("path"), vm = require("vm"), assert = require("assert")
const src = fs.readFileSync(path.join(__dirname, "..", "Booru.js"), "utf8").replace(/^\.pragma library/m, "")
const B = {}
vm.runInNewContext(src + "\nthis.B = { PROVIDERS, providerIds, providerName, isProvider, siteOf, missingCredentials, userAgent, cleanTags, buildUrl, tagUrl, mapPosts, mapTags, lastWord, replaceLastWord, failMessage, tileHeight, splitColumns, isHttps, columnsFor, neighbor, downloadName, DEFAULT_DOWNLOAD_DIR, DOWNLOAD_SCRIPT, cacheName, CACHE_SCRIPT, controlFor, effectiveOpts, resolve, parseAnswer, snippet, playCommand, videoName, VIDEO_SCRIPT, asksForBlocked, isBlockedTag, BLOCKED, BLOCKED_QUERY, AI_TAGS, AI_QUERY, NSFW_FOLDER, hasAnyTag }", B)
const b = B.B
const eq = (a, c) => assert.strictEqual(JSON.stringify(a), JSON.stringify(c))
const dec = (u) => decodeURIComponent(u)
let n = 0; const t = (name, f) => { f(); n++; console.log("ok  " + name) }

const AUTH = { danbooruLogin: "me", danbooruKey: "k&1", gelbooruUser: "u42", gelbooruKey: "gk/9", rule34User: "r7", rule34Key: "rk/1" }

// ---------------------------------------------------------------- providers
t("five providers; e621 and removed ones are not among them; konachan.com is internal", () => {
  eq(b.providerIds(), ["danbooru", "gelbooru", "yandere", "konachan", "rule34"])
  for (const id of b.providerIds()) assert(b.isProvider(id), id)
  for (const id of ["e621", "zerochan", "konachancom", "waifuim", "__proto__", "constructor", "", null, 5]) assert(!b.isProvider(id), String(id))
  assert.strictEqual(b.providerName("yandere"), "yande.re") })
t("every provider has a site and an https api", () => { for (const id of b.providerIds()) { assert(/^https:\/\//.test(b.siteOf(id)), id); assert(/^https:\/\//.test(b.PROVIDERS[id].api), id) } })
t("konachan is the all-ages .net", () => assert.strictEqual(b.siteOf("konachan"), "https://konachan.net"))

// ---------------------------------------------------------------- credentials
t("gelbooru needs both a user id and a key", () => {
  assert(b.missingCredentials("gelbooru", {}).includes("Gelbooru"))
  assert(b.missingCredentials("gelbooru", { gelbooruUser: "u" }).includes("Gelbooru"))
  assert(b.missingCredentials("gelbooru", { gelbooruKey: "k" }).includes("Gelbooru"))
  assert.strictEqual(b.missingCredentials("gelbooru", { gelbooruUser: "u", gelbooruKey: "k" }), "") })
t("the others need nothing (danbooru's login is optional)", () => { for (const id of ["danbooru", "yandere", "konachan"]) assert.strictEqual(b.missingCredentials(id, {}), "", id); assert.notStrictEqual(b.missingCredentials("gelbooru", undefined), "") })
t("userAgent: the same plain agent for every site", () => { for (const id of b.providerIds()) assert(b.userAgent(id, AUTH).startsWith("sekaipop-booru-plugin"), id) })

// ---------------------------------------------------------------- request urls
t("rating typed by hand is stripped", () => eq(b.cleanTags("miku rating:e  -rating:g ~rating:q scenery"), ["miku", "scenery"]))
t("danbooru: rating:g, 1-indexed page, login only when both are given", () => {
  const u = b.buildUrl("danbooru", "hatsune_miku", 1, 20, {})
  assert(u.startsWith("https://danbooru.donmai.us/posts.json?")); assert(dec(u).includes("tags=hatsune_miku rating:g")); assert(u.includes("limit=20&page=1")); assert(!u.includes("api_key"))
  const a = b.buildUrl("danbooru", "x", 2, 20, AUTH); assert(a.includes("login=me&api_key=k%261")); assert(a.includes("page=2"))
  assert(!b.buildUrl("danbooru", "x", 1, 20, { danbooruLogin: "me" }).includes("login")) })
t("gelbooru: rating:general, 0-indexed pid, key and user id, one '?'", () => {
  const u = b.buildUrl("gelbooru", "cat_ears", 3, 40, AUTH)
  assert(u.startsWith("https://gelbooru.com/index.php?page=dapi&s=post&q=index&json=1&")); assert.strictEqual(u.split("?").length, 2)
  assert(dec(u).includes("tags=cat_ears rating:general")); assert(u.includes("pid=2")); assert(u.includes("limit=40"))
  assert(u.includes("api_key=gk%2F9&user_id=u42"))
  assert(b.buildUrl("gelbooru", "", 1, 40, AUTH).includes("pid=0")) })
t("yande.re / konachan: rating:safe", () => { assert(dec(b.buildUrl("yandere", "a b", 1, 30)).includes("tags=a b rating:safe")); const k = b.buildUrl("konachan", "", 1, 30); assert(k.startsWith("https://konachan.net/")); assert(dec(k).includes("tags=rating:safe")) })
t("a rating can not be pushed past the filter, for any site", () => { for (const id of b.providerIds()) assert(!/rating:(e|q|explicit|questionable|sensitive)/.test(dec(b.buildUrl(id, "rating:e -rating:g rating:explicit", 1, 20, AUTH))), id) })
t("limit and page are clamped; unknown provider -> empty", () => { assert(b.buildUrl("yandere", "x", -3, 9999).includes("limit=100&page=1")); assert.strictEqual(b.buildUrl("e621", "x", 1, 20), ""); assert.strictEqual(b.tagUrl("e621", "x"), "") })
t("tagUrl: gelbooru carries the key, danbooru the login", () => {
  const g = b.tagUrl("gelbooru", "mik", AUTH); assert(g.includes("name_pattern=mik%")); assert(g.includes("api_key=gk%2F9&user_id=u42"))
  assert(b.tagUrl("danbooru", "mik", AUTH).includes("login=me")); assert.strictEqual(b.tagUrl("danbooru", "", AUTH), "") })


// ---------------------------------------------------------------- modes: NSFW, Rule34, AI art
const TAGS = (u) => dec(u).match(/tags=([^&]*)/)[1]
t("controlFor: nsfw on the rated sites, ai on rule34", () => {
  for (const id of ["danbooru", "gelbooru", "yandere", "konachan"]) assert.strictEqual(b.controlFor(id), "nsfw", id)
  assert.strictEqual(b.controlFor("rule34"), "ai"); assert.strictEqual(b.controlFor("nope"), "none") })
t("effectiveOpts: off by default; rule34 is always NSFW and has its own AI switch", () => {
  eq(b.effectiveOpts("danbooru", {}), { nsfw: false, allowAi: true }); eq(b.effectiveOpts("danbooru", { nsfw: true }), { nsfw: true, allowAi: true })
  eq(b.effectiveOpts("danbooru", { nsfw: "yes" }), { nsfw: false, allowAi: true }, "only a real true counts")
  eq(b.effectiveOpts("rule34", {}), { nsfw: true, allowAi: false }); eq(b.effectiveOpts("rule34", { allowAi: true, nsfw: false }), { nsfw: true, allowAi: true })
  eq(b.effectiveOpts("konachan", undefined), { nsfw: false, allowAi: true }) })
t("the switches are independent: the AI switch changes nothing elsewhere, NSFW nothing on rule34", () => {
  eq(b.effectiveOpts("gelbooru", { allowAi: true }), b.effectiveOpts("gelbooru", {}))
  eq(b.effectiveOpts("rule34", { nsfw: true }), b.effectiveOpts("rule34", {})) })
t("resolve: konachan is .com only when NSFW is on", () => {
  assert.strictEqual(b.resolve("konachan", { nsfw: true }), "konachancom"); assert.strictEqual(b.resolve("konachan", { nsfw: false }), "konachan"); assert.strictEqual(b.resolve("konachan"), "konachan")
  assert.strictEqual(b.resolve("yandere", { nsfw: true }), "yandere"); assert.strictEqual(b.siteOf("konachancom"), "https://konachan.com") })
t("SAFE (the default): the safe rating is in the request of every rated site", () => {
  assert(TAGS(b.buildUrl("danbooru", "x", 1, 20, {})).includes("rating:g")); assert(TAGS(b.buildUrl("gelbooru", "x", 1, 20, AUTH)).includes("rating:general"))
  assert(TAGS(b.buildUrl("yandere", "x", 1, 20, {})).includes("rating:safe")); assert(TAGS(b.buildUrl("konachan", "x", 1, 20, {})).includes("rating:safe"))
  assert(TAGS(b.buildUrl("rule34", "x", 1, 20, AUTH, {})).includes("rating:safe"), "rule34 with NSFW left off is still safe") })
t("NSFW: no rating tag at all on the rated sites; the typed rating is still stripped", () => {
  const O = { nsfw: true }
  for (const [id, a] of [["danbooru", {}], ["gelbooru", AUTH], ["yandere", {}], ["konachancom", {}]]) { const tg = TAGS(b.buildUrl(id, "miku rating:e", 1, 20, a, O)); assert(!/rating:/.test(tg), id + ": " + tg); assert(tg.startsWith("miku"), id) } })
t("NSFW: the blocked tags are asked of the server as -tag, except on danbooru (2-tag limit)", () => {
  assert.strictEqual(TAGS(b.buildUrl("danbooru", "miku", 1, 20, {}, { nsfw: true })), "miku")
  for (const [id, a] of [["gelbooru", AUTH], ["yandere", {}], ["konachancom", {}], ["rule34", AUTH]]) { const tg = TAGS(b.buildUrl(id, "miku", 1, 20, a, { nsfw: true })); assert(tg.includes("-loli") && tg.includes("-shota"), id) } })
t("rule34 request: pid is 0-indexed, key and user id, newest first, AI tags left out unless allowed", () => {
  const off = b.buildUrl("rule34", "miku", 3, 40, AUTH, { nsfw: true, allowAi: false })
  assert(off.startsWith("https://api.rule34.xxx/index.php?page=dapi&s=post&q=index&json=1&")); assert.strictEqual(off.split("?").length, 2)
  assert(off.includes("pid=2")); assert(off.includes("limit=40")); assert(off.includes("api_key=rk%2F1&user_id=r7"))
  const tg = TAGS(off); for (const a of b.AI_QUERY) assert(tg.includes("-" + a), a); assert(tg.includes("sort:id:desc")); assert(!tg.includes("rating:"))
  assert(b.buildUrl("rule34", "", 1, 40, AUTH, { nsfw: true }).includes("pid=0"))
  const on = TAGS(b.buildUrl("rule34", "miku", 1, 40, AUTH, { nsfw: true, allowAi: true })); assert(!/-ai/.test(on), "AI allowed: nothing is excluded: " + on); assert(on.includes("-loli")) })
t("rule34 needs a key and a user id; tags autocomplete", () => {
  assert(b.missingCredentials("rule34", {}).includes("Rule34")); assert(b.missingCredentials("rule34", { rule34User: "1" }).includes("Rule34")); assert.strictEqual(b.missingCredentials("rule34", { rule34User: "1", rule34Key: "k" }), "")
  const u = b.tagUrl("rule34", "mik", AUTH); assert(u.startsWith("https://api.rule34.xxx/autocomplete.php?q=mik")); assert(u.includes("api_key=rk%2F1&user_id=r7")) })
t("konachan.com in NSFW mode", () => { const u = b.buildUrl("konachancom", "x", 1, 30, {}, { nsfw: true }); assert(u.startsWith("https://konachan.com/post.json?")); assert(b.buildUrl("konachancom", "x", 1, 30, {}, {}).includes("rating%3Asafe")) })

const R = (o) => Object.assign({ id: 1, width: 100, height: 200, tags: "a b", preview_url: "https://p/p.jpg", sample_url: "https://p/s.jpg", file_url: "https://p/f.jpg" }, o)
t("SAFE results: only the safe rating, on every kind (regression)", () => {
  eq(b.mapPosts("danbooru", [{ id: 1, rating: "g", preview_file_url: "https://p/p.jpg", file_url: "https://p/f.jpg" }, { id: 2, rating: "s", preview_file_url: "https://p/p.jpg" }, { id: 3, rating: "q", preview_file_url: "https://p/p.jpg" }, { id: 4, rating: "e", preview_file_url: "https://p/p.jpg" }]).map(p => p.id), [1])
  eq(b.mapPosts("yandere", [R({ id: 1, rating: "s" }), R({ id: 2, rating: "q" }), R({ id: 3, rating: "e" })]).map(p => p.id), [1])
  eq(b.mapPosts("gelbooru", { post: [R({ id: 1, rating: "general" }), R({ id: 2, rating: "sensitive" }), R({ id: 3, rating: "questionable" }), R({ id: 4, rating: "explicit" })] }).map(p => p.id), [1])
  eq(b.mapPosts("rule34", [R({ id: 1, rating: "safe" }), R({ id: 2, rating: "questionable" }), R({ id: 3, rating: "explicit" })]).map(p => p.id), [1]) })
t("NSFW results: every rating is shown, and each post says whether it is NSFW", () => {
  const O = { nsfw: true }
  const d = b.mapPosts("danbooru", [{ id: 1, rating: "g", preview_file_url: "https://p/1.jpg" }, { id: 2, rating: "s", preview_file_url: "https://p/2.jpg" }, { id: 3, rating: "q", preview_file_url: "https://p/3.jpg" }, { id: 4, rating: "e", preview_file_url: "https://p/4.jpg" }], O)
  eq(d.map(p => [p.id, p.nsfw]), [[1, false], [2, true], [3, true], [4, true]])
  eq(b.mapPosts("yandere", [R({ id: 1, rating: "s" }), R({ id: 2, rating: "q" }), R({ id: 3, rating: "e" })], O).map(p => [p.id, p.nsfw]), [[1, false], [2, true], [3, true]])
  eq(b.mapPosts("gelbooru", { post: [R({ id: 1, rating: "general" }), R({ id: 2, rating: "sensitive" }), R({ id: 3, rating: "explicit" })] }, O).map(p => [p.id, p.nsfw]), [[1, false], [2, true], [3, true]])
  eq(b.mapPosts("konachancom", [R({ id: 1, rating: "s" }), R({ id: 2, rating: "e" })], O).map(p => [p.id, p.nsfw]), [[1, false], [2, true]])
  assert.strictEqual(b.mapPosts("konachancom", [R({ id: 7, rating: "e" })], O)[0].postUrl, "https://konachan.com/post/show/7") })
t("rule34 results: every rating, page url, nsfw flag, plain array", () => {
  const r = b.mapPosts("rule34", [R({ id: 5, rating: "explicit", tags: "x y" }), R({ id: 6, rating: "safe" })], { nsfw: true, allowAi: true })
  eq(r.map(p => [p.id, p.nsfw]), [[5, true], [6, false]]); assert.strictEqual(r[0].postUrl, "https://rule34.xxx/index.php?page=post&s=view&id=5") })
t("rule34 AI art: left out unless allowed, found by any of the AI tags, not by a lookalike", () => {
  const posts = [R({ id: 1, rating: "explicit", tags: "miku ai_generated" }), R({ id: 2, rating: "explicit", tags: "miku stable_diffusion" }), R({ id: 3, rating: "explicit", tags: "miku novelai" }),
                 R({ id: 4, rating: "explicit", tags: "miku AI_Generated" }), R({ id: 5, rating: "explicit", tags: "miku maid kaiju" }), R({ id: 6, rating: "explicit", tags: "miku" }), R({ id: 7, rating: "explicit", tags: "ai" }), R({ id: 8, rating: "explicit", tags: "ai-created" })]
  eq(b.mapPosts("rule34", posts, { nsfw: true, allowAi: false }).map(p => p.id), [5, 6]); eq(b.mapPosts("rule34", posts, { nsfw: true, allowAi: true }).map(p => p.id), [1, 2, 3, 4, 5, 6, 7, 8])
  eq(b.mapPosts("rule34", [R({ id: 9, rating: "explicit", tags: "unclassified post" })], { nsfw: true, allowAi: false }).map(p => p.id), [9], "no tag, no way to tell: it is kept") })
t("the AI switch has no effect on the other sites", () => eq(b.mapPosts("gelbooru", { post: [R({ id: 1, rating: "general", tags: "ai_generated" })] }, { nsfw: false, allowAi: false }).map(p => p.id), [1]))
t("BLOCKED tags: never shown, in either mode, on every site", () => {
  for (const tag of b.BLOCKED) {
    for (const O of [{}, { nsfw: true, allowAi: true }]) {
      eq(b.mapPosts("danbooru", [{ id: 1, rating: "g", preview_file_url: "https://p/p.jpg", tag_string: "a " + tag + " b" }], O), [], "danbooru " + tag)
      eq(b.mapPosts("yandere", [R({ rating: "s", tags: tag })], O), [], "yandere " + tag)
      eq(b.mapPosts("gelbooru", { post: [R({ rating: "general", tags: "x " + tag })] }, O), [], "gelbooru " + tag)
      eq(b.mapPosts("rule34", [R({ rating: "safe", tags: tag + " x" })], Object.assign({ nsfw: true, allowAi: true }, O)), [], "rule34 " + tag) } }
  eq(b.mapPosts("yandere", [R({ id: 1, rating: "s", tags: "lolita_fashion child_(something) toddler_hat" })]).map(p => p.id), [1], "whole tags only") })
t("BLOCKED: a search for one is refused; a -tag that rules one out is not", () => {
  assert(b.asksForBlocked("loli")); assert(b.asksForBlocked("miku SHOTA")); assert(b.asksForBlocked("~child")); assert(b.asksForBlocked("a  toddlercon  b"))
  assert(!b.asksForBlocked("-loli")); assert(!b.asksForBlocked("miku scenery")); assert(!b.asksForBlocked("")); assert(!b.asksForBlocked("lolita")) })
t("BLOCKED tags are never suggested", () => { eq(b.mapTags("danbooru", [{ name: "miku", post_count: 1 }, { name: "loli", post_count: 9 }]).map(x => x.name), ["miku"]); eq(b.mapTags("rule34", [{ label: "shota (5)", value: "shota" }, { label: "miku (12)", value: "miku" }]), [{ name: "miku", count: 12 }]); assert(b.isBlockedTag("LOLI")); assert(!b.isBlockedTag("miku")) })
t("rule34 tag autocomplete: label (count) / value", () => { eq(b.mapTags("rule34", [{ label: "hatsune_miku (4321)", value: "hatsune_miku" }, { label: "x", value: "x" }, null, { value: "" }]), [{ name: "hatsune_miku", count: 4321 }, { name: "x", count: 0 }]) })
t("video posts: the big picture is the thumbnail, the file stays the file", () => {
  const v = b.mapPosts("rule34", [R({ id: 1, rating: "safe", sample_url: "https://p/v.mp4", file_url: "https://p/v.mp4" })], { nsfw: true, allowAi: true })[0]
  assert.strictEqual(v.video, true); assert.strictEqual(v.sample, "https://p/p.jpg"); assert.strictEqual(v.file, "https://p/v.mp4")
  assert.strictEqual(b.mapPosts("yandere", [R({ rating: "s" })])[0].video, false) })

// ---------------------------------------------------------------- parseAnswer
t("parseAnswer: rule34 answers an error with a 200 and text, and nothing for no result", () => {
  const O = { nsfw: true, allowAi: true }
  assert(b.parseAnswer("rule34", "Missing authentication. Go to https://rule34.xxx/index.php?page=account&s=options", O).error.includes("API key"))
  for (const empty of ["", "  ", "[]", null, undefined]) { const r = b.parseAnswer("rule34", empty, O); assert.strictEqual(r.error, "", String(empty)); assert.strictEqual(r.raw, 0) }
  const ok = b.parseAnswer("rule34", JSON.stringify([R({ id: 1, rating: "explicit" }), R({ id: 2, rating: "explicit", tags: "ai_generated" })]), { nsfw: true, allowAi: false })
  assert.strictEqual(ok.error, ""); assert.strictEqual(ok.raw, 2); eq(ok.posts.map(p => p.id), [1]) })
t("parseAnswer: raw counts what the site sent, so a fully filtered page can still have a next one", () => {
  const r = b.parseAnswer("yandere", JSON.stringify([R({ id: 1, rating: "e" }), R({ id: 2, rating: "e" })]), {}); assert.strictEqual(r.posts.length, 0); assert.strictEqual(r.raw, 2) })
t("parseAnswer: unreadable text is an error for every site but rule34's empty body", () => { for (const id of ["danbooru", "gelbooru", "yandere"]) assert(b.parseAnswer(id, "<html>", {}).error.includes("could not be read"), id); assert(b.parseAnswer("rule34", "<html>", {}).error.includes("could not be read")) })
t("nsfw folder", () => { assert.strictEqual(b.NSFW_FOLDER, "\u{1F336}\uFE0F"); assert(b.DOWNLOAD_SCRIPT.includes('$6')) })

// ---------------------------------------------------------------- answers
const D = (o) => Object.assign({ image_width: 10, image_height: 10, preview_file_url: "https://x/p.jpg", file_url: "https://x/o.jpg" }, o)
t("mapPosts danbooru: only rating g, with a picture, over https", () => {
  const r = b.mapPosts("danbooru", [
    D({ id: 1, rating: "g", image_width: 1000, image_height: 2000, preview_file_url: "https://cdn.donmai.us/p/1.jpg", large_file_url: "https://cdn.donmai.us/l/1.jpg", file_url: "https://cdn.donmai.us/o/1.png", tag_string: "a b" }),
    D({ id: 2, rating: "e" }), D({ id: 3, rating: "s" }), D({ id: 4, rating: "q" }), D({ id: 5, rating: undefined }),
    D({ id: 6, rating: "g", preview_file_url: undefined }), D({ id: 7, rating: "g", preview_file_url: "http://insecure/p.jpg" }), null, 5 ])
  assert.strictEqual(r.length, 1); assert.strictEqual(r[0].id, 1); assert.strictEqual(r[0].ratio, 0.5); assert.strictEqual(r[0].postUrl, "https://danbooru.donmai.us/posts/1"); assert.strictEqual(r[0].sample, "https://cdn.donmai.us/l/1.jpg") })
t("mapPosts moebooru: only rating s", () => {
  const r = b.mapPosts("yandere", [
    { id: 10, rating: "s", width: 400, height: 300, preview_url: "https://files.yande.re/p.jpg", sample_url: "https://files.yande.re/s.jpg", file_url: "https://files.yande.re/f.jpg", tags: "t1 t2" },
    { id: 11, rating: "q", width: 4, height: 3, preview_url: "https://f/p2.jpg" }, { id: 12, rating: "e", width: 4, height: 3, preview_url: "https://f/p3.jpg" }, { id: 13, width: 4, height: 3, preview_url: "https://f/p4.jpg" } ])
  assert.strictEqual(r.length, 1); assert.strictEqual(r[0].postUrl, "https://yande.re/post/show/10")
  assert.strictEqual(b.mapPosts("konachan", [{ id: 7, rating: "s", width: 1, height: 1, preview_url: "https://k/p.jpg" }])[0].postUrl, "https://konachan.net/post/show/7") })
t("mapPosts gelbooru: only 'general'; {post:[...]} or nothing", () => {
  const G = (o) => Object.assign({ width: 100, height: 200, tags: "a b", preview_url: "https://img3.gelbooru.com/p.jpg", sample_url: "", file_url: "https://img3.gelbooru.com/f.png" }, o)
  const r = b.mapPosts("gelbooru", { "@attributes": { count: 4 }, post: [G({ id: 1, rating: "general" }), G({ id: 2, rating: "sensitive" }), G({ id: 3, rating: "questionable" }), G({ id: 4, rating: "explicit" }), G({ id: 5 })] })
  assert.strictEqual(r.length, 1); assert.strictEqual(r[0].id, 1); assert.strictEqual(r[0].postUrl, "https://gelbooru.com/index.php?page=post&s=view&id=1"); assert.strictEqual(r[0].sample, "https://img3.gelbooru.com/f.png")
  eq(b.mapPosts("gelbooru", { "@attributes": { count: 0 } }), []); eq(b.mapPosts("gelbooru", []), []) })
t("mapPosts survives garbage", () => { for (const id of b.providerIds()) { eq(b.mapPosts(id, null), []); eq(b.mapPosts(id, "x"), []); eq(b.mapPosts(id, { message: "x" }), []) } eq(b.mapPosts("nope", []), []); assert.strictEqual(b.mapPosts("danbooru", [D({ id: 1, rating: "g", image_width: undefined })])[0].ratio, 1) })
t("mapPosts: file and sample only from https, else the preview", () => {
  const r = b.mapPosts("yandere", [{ id: 1, rating: "s", width: 1, height: 1, preview_url: "https://p/p.jpg", sample_url: "http://insecure/s.jpg", file_url: "http://insecure/f.png" }])
  assert.strictEqual(r[0].sample, "https://p/p.jpg"); assert.strictEqual(r[0].file, "https://p/p.jpg") })
t("mapTags per site", () => {
  eq(b.mapTags("danbooru", [{ name: "miku", post_count: 5 }, { name: "" }, null]), [{ name: "miku", count: 5 }])
  eq(b.mapTags("yandere", [{ name: "miku", count: 7 }]), [{ name: "miku", count: 7 }])
  eq(b.mapTags("gelbooru", { tag: [{ name: "miku", count: 9 }] }), [{ name: "miku", count: 9 }]); eq(b.mapTags("gelbooru", {}), []) })
t("last word / replace", () => { assert.strictEqual(b.lastWord("a hatsu"), "hatsu"); assert.strictEqual(b.lastWord("a "), ""); assert.strictEqual(b.replaceLastWord("a hatsu", "hatsune_miku"), "a hatsune_miku "); assert.strictEqual(b.replaceLastWord("", "x"), "x ") })
t("failMessage names the site and what to do", () => {
  assert(b.failMessage(0, "").includes("connection")); assert(b.failMessage(422, '{"message":"max 2 tags"}').includes("max 2 tags")); assert(b.failMessage(429, "").includes("Too many"))
  assert(b.failMessage(401, "", "gelbooru").includes("key")); assert(b.failMessage(403, "<html>", "danbooru").includes("set-key.sh")); assert(b.failMessage(403, "", "yandere").includes("403")) })

// ---------------------------------------------------------------- layout, viewer, download
t("splitColumns is greedy, stable when appending, and tiles are clamped", () => {
  const P = (id, ratio) => ({ id, ratio }), posts = [P(1, 1), P(2, 0.5), P(3, 2), P(4, 1), P(5, 0.1), P(6, 10)]
  const cols = b.splitColumns(posts, 2, 200, 8); assert.strictEqual(cols[0].length + cols[1].length, 6)
  const more = b.splitColumns(posts.concat([P(7, 1)]), 2, 200, 8)
  eq(more[0].slice(0, cols[0].length).map(p => p.id), cols[0].map(p => p.id)); eq(more[1].slice(0, cols[1].length).map(p => p.id), cols[1].map(p => p.id))
  assert(Math.abs(b.tileHeight(P(1, 0.1), 200) - 340) < 1e-9); assert(Math.abs(b.tileHeight(P(1, 10), 200) - 110) < 1e-9)
  assert.strictEqual(b.splitColumns(posts, 3, 150, 8).reduce((s, c) => s + c.length, 0), 6) })
t("columnsFor", () => { assert.strictEqual(b.columnsFor(440), 2); assert.strictEqual(b.columnsFor(480), 2); assert.strictEqual(b.columnsFor(720), 3) })
t("neighbor", () => { const L = [{ id: 1 }, { id: 2 }, { id: 3 }]; assert.strictEqual(b.neighbor(L, 2, 1).id, 3); assert.strictEqual(b.neighbor(L, 2, -1).id, 1); assert.strictEqual(b.neighbor(L, 3, 1), null); assert.strictEqual(b.neighbor(L, 1, -1), null); assert.strictEqual(b.neighbor(L, 99, 1), null) })
t("downloadName: site-id.ext, letters and digits only", () => {
  assert.strictEqual(b.downloadName("danbooru", { id: 123, file: "https://cdn.donmai.us/original/ab/cd/abcd.PNG" }), "danbooru-123.png")
  assert.strictEqual(b.downloadName("yandere", { id: 9, file: "https://files.yande.re/image/h/yande.re%209%20tag.jpg?x=1" }), "yandere-9.jpg")
  assert.strictEqual(b.downloadName("konachan", { id: 5, file: "https://x/noext" }), "konachan-5.jpg")
  assert.strictEqual(b.downloadName("danbooru", { id: "1/../../etc", file: "https://x/a.jpg" }), "danbooru-1etc.jpg")
  assert.strictEqual(b.downloadName("dan/../booru", { id: 1, file: "https://x/a.ex%2Fe" }), "danbooru-1.jpg")
  assert.strictEqual(b.downloadName("yandere", { id: 7, file: "https://files.yande.re/x.webp" }), "yandere-7.webp") })
t("download folder: the default is ~/Pictures/homework", () => assert.strictEqual(b.DEFAULT_DOWNLOAD_DIR, "~/Pictures/homework"))
t("download script: arguments only, .part file, prints the path, absolute folder only", () => {
  const S = b.DOWNLOAD_SCRIPT
  for (const k of ["$1", "$2", "$3", "$4", "$5"]) assert(S.includes(k), "argument " + k + " is used")
  assert(S.includes(".part")); assert(/printf "%s\\n" "\$f"/.test(S)); assert(/\*\) exit 1/.test(S)) })
t("cacheName: site-id-p|s.ext, built from the url that is fetched", () => {
  const P = { id: 12, preview: "https://cdn.donmai.us/180x180/ab/cd/abcd.webp", sample: "https://cdn.donmai.us/sample/ab/cd/sample-abcd.jpg?x=1" }
  assert.strictEqual(b.cacheName("danbooru", P, "p"), "danbooru-12-p.webp")
  assert.strictEqual(b.cacheName("danbooru", P, "s"), "danbooru-12-s.jpg")
  assert.strictEqual(b.cacheName("gelbooru", { id: 5, preview: "https://x/noext" }, "p"), "gelbooru-5-p.jpg")
  assert.strictEqual(b.cacheName("dan/../booru", { id: "1/../2", preview: "https://x/a.jp%2Fg" }, "p"), "danbooru-12-p.jpg")
  assert.notStrictEqual(b.cacheName("danbooru", P, "p"), b.cacheName("danbooru", P, "s")) })
t("cache script: arguments only, skips what is cached, .part file, prints the path", () => {
  const S = b.CACHE_SCRIPT
  for (const k of ["$1", "$2", "$3", "$4"]) assert(S.includes(k), "argument " + k + " is used")
  assert(S.includes(".part")); assert(S.includes('[ -s "$f" ]')); assert(/printf "%s\\n" "\$f"/.test(S)); assert(S.includes("XDG_CACHE_HOME")); assert(!/\$\{?[Uu]rl/.test(S)) })
t("isHttps", () => { assert(b.isHttps("https://a")); assert(!b.isHttps("http://a")); assert(!b.isHttps(null)) })

t("snippet: one line, short, safe on empty", () => {
  assert.strictEqual(b.snippet("  a\n\n b  "), "a b")
  assert.strictEqual(b.snippet(null), "")
  assert(b.snippet("x".repeat(500)).length <= 163) })


t("playCommand: mpv, the file last, referrer and agent, no yt-dlp, no terminal", () => {
  const c = b.playCommand("https://cdn.x/v.mp4", "https://danbooru.donmai.us", "ua-1")
  assert.strictEqual(c[0], "mpv"); assert.strictEqual(c[c.length - 1], "https://cdn.x/v.mp4")
  for (const a of ["--ytdl=no", "--no-terminal", "--referrer=https://danbooru.donmai.us", "--user-agent=ua-1", "--wayland-app-id=sekaipop-booru"]) assert(c.includes(a), a) })

t("videoName: <site>-<id>-v.<ext>, extension from the file, mp4 if unknown", () => {
  assert.strictEqual(b.videoName("danbooru", { id: 7, file: "https://x/y/z.webm?x=1" }), "danbooru-7-v.webm")
  assert.strictEqual(b.videoName("rule34", { id: 8, file: "https://x/y/z.MP4" }), "rule34-8-v.mp4")
  assert.strictEqual(b.videoName("gelbooru", { id: 9, file: "https://x/y/z" }), "gelbooru-9-v.mp4")
  assert.notStrictEqual(b.videoName("danbooru", { id: 7, file: "a.mp4" }), b.cacheName("danbooru", { id: 7, sample: "a.mp4" }, "s")) })
t("VIDEO_SCRIPT: the cache script with more time and a size limit, still arguments only", () => {
  assert(b.VIDEO_SCRIPT.includes("--max-time 300") && b.VIDEO_SCRIPT.includes("--max-filesize 157286400"))
  assert(!b.VIDEO_SCRIPT.includes("--max-time 60"))
  assert.strictEqual(b.VIDEO_SCRIPT.replace("--max-time 300 --max-filesize 157286400", "--max-time 60"), b.CACHE_SCRIPT) })

console.log("\n" + n + " tests passed")
