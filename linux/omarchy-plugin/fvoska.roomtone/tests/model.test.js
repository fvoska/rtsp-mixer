// node --test tests/   (from the plugin folder)
const test = require("node:test")
const assert = require("node:assert/strict")
const M = require("../Model.js")

const line = (o) => JSON.stringify(o)
const fiona = { id: "fiona", name: "Fiona", status: "live", volume: 72, muted: false, level: 0.41 }
const porch = { id: "porch", name: "Porch", status: "reconnecting", volume: 40, muted: true, level: 0 }

test("parses a status reply", () => {
  const s = M.parseStatus(line({ ok: true, monitoring: true, cameras: [fiona, porch] }))
  assert.equal(s.monitoring, true)
  assert.deepEqual(s.ids, ["fiona", "porch"])
  assert.deepEqual(s.byId.fiona, fiona)
  assert.equal(s.byId.porch.muted, true)
})

test("ignores replies that are not a status", () => {
  assert.equal(M.parseStatus(line({ ok: true })), null)
  assert.equal(M.parseStatus(line({ ok: false, error: "unknown camera" })), null)
  assert.equal(M.parseStatus("not json"), null)
  assert.equal(M.parseStatus(""), null)
})

test("clamps and bounds untrusted values", () => {
  const s = M.parseStatus(line({ ok: true, monitoring: true, cameras: [
    { id: "a", name: "x".repeat(500), status: "weird", volume: 999, muted: "yes", level: 7 },
    { id: 5, name: "no id" },
    { id: "b", name: "B", status: "live", volume: -4, muted: false, level: -1 },
  ] }))
  assert.deepEqual(s.ids, ["a", "b"])
  assert.equal(s.byId.a.name.length, 64)
  assert.equal(s.byId.a.status, "idle")
  assert.equal(s.byId.a.volume, 100)
  assert.equal(s.byId.a.muted, false)
  assert.equal(s.byId.a.level, 1)
  assert.equal(s.byId.b.volume, 0)
  assert.equal(s.byId.b.level, 0)
})

test("keeps at most 16 cameras and drops duplicate ids", () => {
  const cams = []
  for (let i = 0; i < 30; i++) cams.push({ id: "c" + (i % 20), name: "C", status: "live" })
  const s = M.parseStatus(line({ ok: true, monitoring: true, cameras: cams }))
  assert.equal(s.ids.length, 16)
  assert.equal(new Set(s.ids).size, 16)
})

test("markup in camera names is neutralised", () => {
  const s = M.parseStatus(line({ ok: true, monitoring: true, cameras: [
    { id: "x", name: '<img src="https://example.invalid/t">Nursery', status: "live" },
  ] }))
  assert.ok(!s.byId.x.name.includes("<"))
  assert.ok(!s.byId.x.name.includes(">"))
  const sum = M.summarize(s, true)
  assert.ok(sum.names.every((n) => !n.includes("<") && !n.includes(">")))
})

test("summary: off, live and problem", () => {
  assert.equal(M.summarize(M.emptyStatus(), false).mode, "off")
  const idle = M.parseStatus(line({ ok: true, monitoring: false, cameras: [] }))
  assert.equal(M.summarize(idle, true).mode, "off")

  const live = M.parseStatus(line({ ok: true, monitoring: true, cameras: [fiona] }))
  const a = M.summarize(live, true)
  assert.equal(a.mode, "live")
  assert.deepEqual(a.names, ["Fiona"])

  const bad = M.parseStatus(line({ ok: true, monitoring: true, cameras: [fiona, porch] }))
  const b = M.summarize(bad, true)
  assert.equal(b.mode, "problem")
  assert.deepEqual(b.troubled, ["Porch"])

  const starting = M.parseStatus(line({ ok: true, monitoring: true,
    cameras: [{ ...fiona, status: "connecting" }] }))
  assert.equal(M.summarize(starting, true).mode, "live")
})

test("a stale status reads as off once the app is unreachable", () => {
  const live = M.parseStatus(line({ ok: true, monitoring: true, cameras: [fiona] }))
  assert.equal(M.summarize(live, false).mode, "off")
})

test("requests are single JSON lines", () => {
  assert.deepEqual(JSON.parse(M.statusRequest()), { op: "status" })
  assert.deepEqual(JSON.parse(M.setVolumeRequest("fiona", 55.6)), { op: "setVolume", id: "fiona", volume: 56 })
  assert.deepEqual(JSON.parse(M.toggleMuteRequest("fiona")), { op: "toggleMute", id: "fiona" })
  assert.ok(!M.setVolumeRequest('a"\nb', 5).includes("\n"))
})

test("sameIds only changes when the camera set changes", () => {
  assert.equal(M.sameIds(["a", "b"], ["a", "b"]), true)
  assert.equal(M.sameIds(["a", "b"], ["b", "a"]), false)
  assert.equal(M.sameIds(["a"], ["a", "b"]), false)
})
