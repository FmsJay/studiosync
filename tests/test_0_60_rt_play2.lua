-- How we play in the web view (rt-play2, WP4 of docs/rt/rt-parity.md): the Real time switch and its ways, Their time's nudge (lib/webpages.lua
-- play_action, rt_model; the producer's seat isn't ported, decision D5), and live audio's join / leave, Mute me, Deafen, push-to-talk, Hold to talk,
-- talkback and Solo (lib/webcall.lua la_press, la_model). Each press goes through the panel's own call (spied here), with the panel's rules,
-- and a page on another device (StudioSync_WebUIPollHere ~= 1) is refused before any of them. Then the new model functions the panel calls too
-- (liveaudio.set_joined, page_hear.produce, rtmode.KINDS) and the page files' wiring. GPL-3.0-or-later.
package.path = "lib/?.lua;" .. package.path
local ext, pext, clock, here = {}, {}, 1000, 1
reaper = setmetatable({
  time_precise = function() return clock end,
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  DeleteExtState = function(s, k) ext[s .. "/" .. k] = nil end,
  GetProjExtState = function(p, s, k) return 1, pext[tostring(p) .. "/" .. k] or "" end,
  SetProjExtState = function(p, s, k, v) pext[tostring(p) .. "/" .. k] = v end,
  GetOS = function() return "Win64" end,
  GetPlayStateEx = function() return 0 end,
  StudioSync_WebUIPollHere = function() return here end,
}, { __index = function(_, k) if not tostring(k):find("^StudioSync_") then return function() end end end })
local band = require("band")
local logged = {}
band.log = function(s) logged[#logged + 1] = s end
band.msg = function(s) logged[#logged + 1] = "MSG " .. s end
local function K(k) return band.SECTION .. "/" .. k end

-- (the modules the presses reach, stood in for: what each was asked is recorded)
local calls = {}
local function spy(name, ret) return function(...) calls[#calls + 1] = { name, ... }; return ret end end
local function called(name) for _, c in ipairs(calls) do if c[1] == name then return c end end end
local function reset() for i = #calls, 1, -1 do calls[i] = nil end end
local gate, names, kind_now, builtin, ts_up, their_on = true, { ["bo-pc:1"] = "Bo", ["ann-mac:1"] = "Ann" }, nil, true, true, false
package.loaded.liveaudio = { available = function() return true end, can_gate = function() return gate end, names = function() return names end,
  set = spy("la.set"), set_joined = spy("la.set_joined"), hold = spy("la.hold"), joined = function() return ext[K("live audio left")] ~= "1" end,
  me = function() return { mute = true, deaf = true, ptt = false, talking = false, talkback = nil } end, apply = function() end,
  held = function() return false end }
package.loaded.livex = { set_solo = spy("livex.set_solo"), their_on = function() return their_on end, set_nudge = spy("livex.set_nudge"), NUDGE = 200,
  offered = function(k) return k end, nudge = function() return 0 end, their_line = function() return "line" end, THEIR_TIP = "their tip" }
package.loaded.services = { is_device_id = function(id) return type(id) == "string" and #id == 63 end, my_device_id = function() return ("A"):rep(63) end,
  tailscale_up = function() return ts_up end }
package.loaded.direct = { peers = function() return {}, {} end, send_live = spy("direct.send_live", true) }
local rt = { KINDS = {}, kind = function() return kind_now end, switch = spy("rt.switch", true), set_kind = spy("rt.set_kind", true) }
package.loaded.paneldo = { ready = function() return rt, {} end }
package.loaded.live = { builtin_audio = function() return builtin end, realtime_on = function() return false end }
local webcall, webpages = require("webcall"), require("webpages")
local cfg, b, P = { root = "R", user = "James" }, { song = "S", room = "main" }, "PROJ"

-- ---- live audio's presses (rtc { t = "la" }) ---------------------------------------------------------------------------------------------
local LA = {
  { { k = "mute", on = true }, "la.set" }, { { k = "deaf", on = false }, "la.set" }, { { k = "ptt", on = true }, "la.set" },
  { { k = "join", on = false }, "la.set_joined" }, { { k = "join", on = true }, "la.set_joined" },
  { { k = "hold", kind = "talking", how = true }, "la.hold" }, { { k = "hold", kind = "talking", how = "tail" }, "la.hold" },
  { { k = "hold", kind = "talkback", how = true, name = "Bo" }, "la.hold" }, { { k = "solo", name = "Ann" }, "livex.set_solo" },
  { { k = "solo", name = false }, "livex.set_solo" },
}
here = 0
for _, c in ipairs(LA) do
  reset()
  local a = { t = "la" }
  for k, v in pairs(c[1]) do a[k] = v end
  webcall.page(cfg, b, a, 100)
  assert(#calls == 0, "another device's page: " .. c[1].k .. " refused before any call")
end
here = 1
for _, c in ipairs(LA) do
  reset()
  local a = { t = "la" }
  for k, v in pairs(c[1]) do a[k] = v end
  webcall.page(cfg, b, a, 100)
  assert(called(c[2]) and not called("direct.send_live"), "this computer's page: " .. c[1].k .. " goes through " .. c[2] .. ", nothing over the link")
end
reset(); webcall.page(cfg, b, { t = "la", k = "hold", kind = "talking", how = true }, 100)
assert(called("la.hold")[2] == "talking" and called("la.hold")[3] == true and called("la.hold")[4] == nil, "Hold to talk: held, to everyone")
reset(); webcall.page(cfg, b, { t = "la", k = "hold", kind = "talking", how = false }, 100)
assert(called("la.hold")[3] == nil, "how false: off")
ext[K("live audio talkback to")] = nil
reset(); webcall.page(cfg, b, { t = "la", k = "hold", kind = "talkback", how = true, name = "Bo" }, 100)
assert(called("la.hold")[2] == "talkback" and called("la.hold")[4] == "Bo" and ext[K("live audio talkback to")] == "Bo", "talkback held to Bo: only Bo, and the talkback key points at Bo (the panel's Talk does the same)")
reset(); webcall.page(cfg, b, { t = "la", k = "solo", name = "Ann" }, 100)
assert(called("livex.set_solo")[2] == "Ann", "Solo Ann")
reset(); webcall.page(cfg, b, { t = "la", k = "solo", name = false }, 100)
assert(called("livex.set_solo")[2] == nil and #calls == 1, "Solo off: everyone")
reset(); webcall.page(cfg, b, { t = "la", k = "join", on = false }, 100)
assert(called("la.set_joined")[2] == false, "Leave")
for _, bad in ipairs({ { k = "hold", kind = "talkback", how = true, name = "Eve" }, { k = "hold", kind = "talkback", how = true }, { k = "solo", name = "Eve" },
    { k = "solo", name = 3 }, { k = "hold", kind = "shout", how = true }, { k = "hold", kind = "talking", how = "forever" }, { k = "hold", kind = "talkback", how = "latch", name = "Bo" }, { k = "join", on = "yes" },
    { k = "ptt", on = 1 }, { k = "volume", on = true }, { k = "solo", name = ("x"):rep(300) } }) do
  reset()
  local a = { t = "la" }
  for k, v in pairs(bad) do a[k] = v end
  webcall.page(cfg, b, a, 100)
  assert(#calls == 0, "refused: " .. tostring(bad.k) .. " " .. tostring(bad.name or bad.how or bad.on))
end
gate = false
for _, a in ipairs({ { t = "la", k = "hold", kind = "talking", how = true }, { t = "la", k = "ptt", on = true }, { t = "la", k = "hold", kind = "talkback", how = true, name = "Bo" } }) do
  reset(); webcall.page(cfg, b, a, 100)
  assert(#calls == 0, "an older extension (no gate): hold, talkback and push-to-talk on refused, as the panel greys them")
end
reset(); webcall.page(cfg, b, { t = "la", k = "ptt", on = false }, 100)
assert(called("la.set"), "push-to-talk off still goes (one left on can always be turned off)")
gate = true

-- the model the top bar and the Play page read
ext[K("live audio solo")], ext[K("live audio talkback to")] = "Ann", "Bo"
local m = webcall.la_model()
assert(m.mute and m.deaf and m.ptt == nil and m.gate and m.left == nil and m.solo == "Ann" and m.tb_to == "Bo", "la_model: flags, gate, solo, the talkback key's bandmate")
assert(table.concat(m.peers, ",") == "Ann,Bo", "the bandmates live audio knows, sorted")
assert(webcall.la_shown(false) == nil and webcall.la_shown(true), "not running: none in the top bar; running: there")
ext[K("live audio left")] = "1"
assert(webcall.la_model().left and webcall.la_shown(false).left, "left: the top bar shows it (for Join) though live audio isn't running")
ext[K("live audio left")] = nil

-- ---- How we play's presses (play) ---------------------------------------------------------------------------------------------------------
local PLAY = { { rt = true }, { rt = false }, { rt_kind = "intime" }, { rt_kind = "their" }, { rt_kind = "" }, { nudge = 12 } }
here = 0
their_on = true
for _, a in ipairs(PLAY) do
  reset()
  local x = { topic = "play" }
  for k, v in pairs(a) do x[k] = v end
  local said = webpages.action(P, cfg, b, x)
  assert(#calls == 0 and said and said:find("only from this computer's own page", 1, true), "another device's page refused: " .. next(a))
end
here = 1
local function press(a) reset(); local x = { topic = "play" } for k, v in pairs(a) do x[k] = v end return webpages.action(P, cfg, b, x) end
press({ rt = true }); assert(called("rt.switch")[2] == true, "the switch: rtmode.switch(true), as the panel's")
press({ rt = false }); assert(called("rt.set_kind") and called("rt.set_kind")[2] == nil, "off: rtmode.set_kind(nil)")
press({ rt_kind = "intime" }); assert(called("rt.set_kind")[2] == "intime", "In time")
press({ rt_kind = "their" }); assert(called("rt.set_kind")[2] == "their", "Their time (built in)")
local s = press({ rt_kind = "my" }); assert(#calls == 0 and s:find("not a way", 1, true), "SonoBus's My time isn't offered on the web (D2)")
builtin = false
s = press({ rt_kind = "their" }); assert(#calls == 0 and s:find("own live audio", 1, true), "Their time without the studio's own live audio: SonoBus's, the panel's")
press({ rt = true }); assert(called("rt.set_kind")[2] == "intime" and not called("rt.switch"), "the switch without built-in audio: In time, never SonoBus")
builtin = true
ts_up = false
s = press({ rt_kind = "intime" }); assert(#calls == 0 and s:find("Tailscale", 1, true), "In time without Tailscale: refused, as the panel greys it")
ts_up = true
rt.switch = function(...) calls[#calls + 1] = { "rt.switch", ... }; return "choose" end
s = press({ rt = true }); assert(s:find("pick a way", 1, true), "no way picked before: the page shows the ways")
press({ nudge = 12 }); assert(called("livex.set_nudge")[2] == P and called("livex.set_nudge")[3] == 12, "Their time's nudge")
their_on = false
s = press({ nudge = 5 }); assert(#calls == 0 and s:find("isn't on", 1, true), "nudge with Their time off: not changed")
for _, a in ipairs({ { produce = "Bo" }, { produce = false }, { prod_lag = 3 }, { prod_ctl = "them" }, { prod_go = "play" } }) do
  s = press(a); assert(#calls == 0 and s == nil, "the producer's seat has no web route (D5): " .. next(a))
end

-- ---- the models (pure) ------------------------------------------------------------------------------------------------------------------
local KINDS = { { "my", "My time", "t1", sonobus = true }, { "their", "Their time", "t2", builtin = true }, { "intime", "In time", "%s behind" } }
local rm = webpages.rt_model({ kind = nil, offered = KINDS, b = true, bars = 2 })
assert(#rm.kinds == 2 and rm.kinds[1].id == "their" and rm.kinds[2].tip == "2 bars behind" and not rm.on, "SonoBus's ways not offered; the bars in In time's words")
rm = webpages.rt_model({ kind = "my", offered = KINDS, b = true, no_ts = true, bars = 1 })
assert(#rm.kinds == 3 and rm.kinds[1].id == "my" and rm.on and rm.kinds[3].off and rm.kinds[3].tip:find("Tailscale", 1, true), "a SonoBus way on still shows (to turn it off); In time greyed without Tailscale")
rm = webpages.rt_model({ kind = "their", offered = KINDS, b = true, their = { line = "Your backing 120 ms later", nudge = -5 }, trouble = "slow", listeners = "Bo", choosing = true })
assert(rm.their.line == "Your backing 120 ms later" and rm.their.nudge == -5 and rm.their.max == 200 and rm.choosing == nil, "Their time's line and nudge; choosing ends once a way is on")
assert(rm.notes[1] == "slow" and rm.notes[2] == "Bo is listening to you", "the lines under the switch")
assert(webpages.rt_model({ offered = KINDS, choosing = true }).choosing, "pick a way")
local pl = webpages.play_model({ side = "", cursor = 1, rtm = rm, la = m, mic = { value = 1 } })
assert(pl.rtm == rm and pl.la == m and pl.mic.value == 1 and pl.prod == nil and pl.produce == nil and webpages.producer_model == nil, "the play topic carries How we play, no producer's seat")

-- ---- the new model functions, which the panel calls too -------------------------------------------------------------------------------
package.loaded.liveaudio, package.loaded.webcall = nil, nil
local la = require("liveaudio")
assert(la.joined(), "joined by default")
la.set_joined(false)
assert(not la.joined() and ext[K("live audio left")] == "1" and logged[#logged]:find("left it", 1, true), "Leave: kept for this REAPER only, said")
la.set_joined(true)
assert(la.joined() and ext[K("live audio left")] == nil, "Join")
assert(la.THEM.left and require("hub").NO_LA.left, "a computer that left: bandmates' Health says so, and it hosts nobody's live mix")
package.loaded.hear, package.loaded.guest = {}, {}
package.loaded.page_hear = nil
local ph = require("page_hear")
local who
package.loaded.producer = { who = function() return who end, stop = function() calls[#calls + 1] = { "stop", who }; who = nil end,
  start = function(_, _, _, n) calls[#calls + 1] = { "start", n }; who = n; return true end }
reset(); ph.produce(P, cfg, b, "Bo"); assert(who == "Bo" and #calls == 1, "Produce: start")
reset(); ph.produce(P, cfg, b, "Ann"); assert(who == "Ann" and calls[1][1] == "stop" and calls[2][2] == "Ann", "another: the first stops")
reset(); ph.produce(P, cfg, b, "Ann"); assert(who == nil and calls[1][1] == "stop", "again: stop")

-- ---- what the Play page is sent, read from the modules (webpages' play_more) ----------------------------------------------------------------
package.loaded.livex = { offered = function(k) return k end, their_on = function() return true end, nudge = function() return 7 end, NUDGE = 200,
  their_line = function(m, d, n) return "Your backing " .. d .. " ms later" end, THEIR_TIP = "tip" }
package.loaded.hear = { delay = function() return 120 end }
package.loaded.streams = { bars = function() return 2 end }
rt.KINDS, kind_now = KINDS, "their"
reaper.GetNumAudioInputs, reaper.GetPlayState = function() return 2 end, function() return 0 end
reaper.CountTracks = function() return 0 end
reaper.GetInputChannelName = function(i) return "In " .. (i + 1) end
local st = {}
webpages._play_more(st, P, cfg, b)
assert(st.rtm.on and st.rtm.kind == "their" and st.rtm.their.line == "Your backing 120 ms later" and st.rtm.their.nudge == 7, "Real time: on, Their time's line and nudge")
assert(type(st.la) == "table", "live audio's state (webcall.la_model)")
assert(st.mic and #st.mic.choices == 2 and st.mic.choices[2][2] == "In 2" and st.mic.value == 0, "the talk mic: Settings' talk_input choices")

-- ---- wiring ------------------------------------------------------------------------------------------------------------------------------
local function src(p) local f = assert(io.open(p, "rb")); local t = f:read("a"); f:close(); return t end
local panel, hear_src, la_src = src("StudioSync - Panel.lua"), src("lib/page_hear.lua"), src("lib/liveaudio.lua")
assert(panel:find("local RT_KINDS = rtmode.KINDS", 1, true) and src("lib/rtmode.lua"):find("rt.KINDS = {", 1, true), "the panel's ways are rtmode's")
assert(hear_src:find("local ok, why = page.produce(proj, cfg, b, name)", 1, true), "the panel's Produce calls page_hear.produce")
assert(la_src:find("liveaudio.set_joined(not joined)", 1, true) and la_src:find('not liveaudio.joined() then S.why, S.code = ', 1, true), "the panel's Leave / Join, and the tick stops a computer that left")
local pj, cj = src("lib/webui/play.js"), src("lib/webui/call.js")
for _, w in ipairs({ "send({ rt: rtBox.checked })", "send({ rt_kind: k.id })", "send({ nudge:", "ssTabs.act('rtc', Object.assign({ t: 'la' }, o))", "la({ k: 'join', on: !!laNow.left })",
    "la({ k: 'solo', name: a.solo === n ? false : n })", "holdButton('Talk', { kind: 'talkback', name: n })", "{ set: { id: 'talk_input', value: v } }",
    "ssEnv.where === 'remote'" }) do
  assert(pj:find(w, 1, true), "play.js: " .. w)
end
assert(not pj:find("innerHTML", 1, true), "play.js: names as text")
assert(not pj:find("send({ produce", 1, true) and not pj:find("prod_", 1, true) and not pj:find("pproduce", 1, true), "play.js: no producer's seat (D5)")
assert(cj:find("post({ t: 'la', k: 'join', on: true })", 1, true) and cj:find("post({ t: 'la', k: 'hold', kind: 'talking', how })", 1, true), "call.js: the top bar's Join and Hold to talk")
print("ok")
