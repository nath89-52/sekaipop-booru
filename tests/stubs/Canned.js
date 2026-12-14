.pragma library
// Canned answers for the stand-in curl: the first rule whose `match` is in the url wins.
var list = []
var seen = []
function set(rules) { list = rules; seen = [] }
function note(command) { seen.push(command) }
function lastCommand() { return seen.length ? seen[seen.length - 1] : null }
function respond(url) {
    for (var i = 0; i < list.length; i++)
        if (String(url).indexOf(list[i].match) >= 0)
            return list[i]
    return { status: 0, body: "" }
}
