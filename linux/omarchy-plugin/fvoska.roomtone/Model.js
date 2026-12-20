// Pure logic for the Roomtone bar widget: parsing the app's status reply,
// the bar summary and the request lines. No QML here, so tests/model.test.js
// runs it under node.
//
// Everything read from the socket is treated as untrusted: lengths are
// capped, numbers clamped, and markup characters in names replaced, since
// names reach Omarchy-owned tooltips whose text format the widget can't set.

var MAX_CAMERAS = 16
var MAX_NAME = 64
var STATUSES = ["live", "connecting", "reconnecting", "failed", "idle"]

function emptyStatus() {
  return { monitoring: false, ids: [], byId: {} }
}

function clamp(v, lo, hi) {
  var n = Number(v)
  if (!isFinite(n)) return lo
  return Math.min(hi, Math.max(lo, n))
}

// Replace characters that could make Qt's AutoText treat a name as rich text.
function safeText(s) {
  return String(s).slice(0, MAX_NAME).replace(/</g, "‹").replace(/>/g, "›").replace(/&/g, "+")
}

function parseStatus(text) {
  var o
  try { o = JSON.parse(String(text)) } catch (e) { return null }
  if (!o || typeof o !== "object" || o.ok !== true || !Array.isArray(o.cameras)) return null
  var out = { monitoring: o.monitoring === true, ids: [], byId: {} }
  for (var i = 0; i < o.cameras.length && out.ids.length < MAX_CAMERAS; i++) {
    var c = o.cameras[i]
    if (!c || typeof c.id !== "string" || c.id === "" || c.id.length > 256) continue
    if (out.byId[c.id]) continue
    out.ids.push(c.id)
    out.byId[c.id] = {
      id: c.id,
      name: safeText(typeof c.name === "string" && c.name !== "" ? c.name : c.id),
      status: STATUSES.indexOf(c.status) >= 0 ? c.status : "idle",
      volume: Math.round(clamp(c.volume, 0, 100)),
      muted: c.muted === true,
      level: clamp(c.level, 0, 1),
    }
  }
  return out
}

function isTrouble(status) {
  return status === "reconnecting" || status === "failed"
}

// mode: "off" (app unreachable or not monitoring), "live", or "problem".
function summarize(status, reachable) {
  if (!reachable || !status || !status.monitoring || status.ids.length === 0) {
    return { mode: "off", names: [], troubled: [] }
  }
  var names = [], troubled = []
  for (var i = 0; i < status.ids.length; i++) {
    var c = status.byId[status.ids[i]]
    names.push(c.name)
    if (isTrouble(c.status)) troubled.push(c.name)
  }
  return { mode: troubled.length > 0 ? "problem" : "live", names: names, troubled: troubled }
}

function sameIds(a, b) {
  if (a.length !== b.length) return false
  for (var i = 0; i < a.length; i++) if (a[i] !== b[i]) return false
  return true
}

function statusRequest() { return JSON.stringify({ op: "status" }) }
function setVolumeRequest(id, volume) {
  return JSON.stringify({ op: "setVolume", id: String(id), volume: Math.round(clamp(volume, 0, 100)) })
}
function toggleMuteRequest(id) { return JSON.stringify({ op: "toggleMute", id: String(id) }) }

if (typeof module !== "undefined") {
  module.exports = {
    emptyStatus: emptyStatus, parseStatus: parseStatus, summarize: summarize, safeText: safeText,
    isTrouble: isTrouble, sameIds: sameIds, statusRequest: statusRequest,
    setVolumeRequest: setVolumeRequest, toggleMuteRequest: toggleMuteRequest,
  }
}
