-- My time / their time (lib/rtmode.lua's ways), Produce, and the panel's producer lines. SonoBus's own controls (Mute per person, Their time's
-- delay and measured line, the SonoBus-only guest and its extras) went with decision D2 (docs/rt/rt-wp79.md). The mechanics are lib/hear.lua and lib/guest.lua.
local band = require("band")
local hear, guest = require("hear"), require("guest")
local page = {}

local function ext(proj, k) return select(2, reaper.GetProjExtState(proj, band.SECTION, k)) end
-- Beside the last item if `label` (plus a box or field `extra` wide) still fits, else on the next line: the docked
-- panel's columns are narrow, and a SameLine past their edge is just cut off (laptop, 0.33.0: the hear button, "Guest").
function page.fit(ctx, ImGui, label, extra)
  ImGui.SameLine(ctx, 0, 6)
  local pad = 2 * select(1, ImGui.GetStyleVar(ctx, ImGui.StyleVar_FramePadding)) + ImGui.GetFrameHeight(ctx) + 4
  if ImGui.GetContentRegionAvail(ctx) < ImGui.CalcTextSize(ctx, label) + pad + (extra or 0) then ImGui.NewLine(ctx) end
end

-- My time / their time (Home's Real time choices since 0.59.4; the Play/Jam page's radios): `their` true delays your backing so the others line up.
function page.their_time_on(proj) return ext(proj, "hear their time") == "1" end
function page.set_their_time(proj, their)
  if their == page.their_time_on(proj) then return end
  if not their then
    reaper.SetProjExtState(proj, band.SECTION, "hear their time", "")
    hear.set_delay(proj, 0)
    return band.log("you hear in your own time again: your backing on time, the others as they arrive")
  end
  reaper.SetProjExtState(proj, band.SECTION, "hear their time", "1")
  local want = guest.on(proj) and guest.delay(proj) or require("latency").delay(proj) or tonumber(ext(proj, "their ms")) or 100
  hear.set_delay(proj, want)
  band.log(string.format("you hear in their time: your backing %d ms later, so the others line up with it (listening, not playing)", want))
end
-- Produce `name`, or stop producing them when you are (another one you produce stops first). -> ok, why not. (The panel's button and the
-- web view's Play page: rt-play2.)
function page.produce(proj, cfg, b, name)
  local producer = require("producer")
  if producer.who(proj) == name then producer.stop(proj, cfg, b); return true end
  if producer.who(proj) then producer.stop(proj, cfg, b) end
  return producer.start(proj, cfg, b, name)
end
-- Beside a person, in Who's here.
function page.produce_button(ctx, ImGui, proj, cfg, b, name)
  local producer = require("producer")
  local on = producer.who(proj) == name
  if on then ImGui.PushStyleColor(ctx, ImGui.Col_Button, require("theme").ACCENT) end
  if ImGui.SmallButton(ctx, (on and "Producing" or "Produce") .. "##produce" .. name) then
    local ok, why = page.produce(proj, cfg, b, name)
    if not ok then band.msg(tostring(why)) end
  end
  if on then ImGui.PopStyleColor(ctx) end
  -- (in plainer words, and what you choose: James found it confusing, 0.59.32)
  ImGui.SetItemTooltip(ctx, on and ("You're producing " .. name .. ". Click to stop.") or
    ("Produce " .. name .. ": you hear them as they record, lined up with your copy of the project. Yours plays a moment behind theirs, so what they play lands in time on your grid.\n\n" ..
    "You choose who runs their transport (on Home, under Producing): you (Play, Record, Stop and the loop, from your cursor) or them." ..
    (producer.via(proj) == "stamp" and " You can talk to them between takes." or "") .. " They needn't set anything up."))
end

-- ReaNINJAM's window stays out of sight (lib/live.lua): what it says about its connection, here instead. Read once a second: it walks the window's controls.
local njm_at, njm_said = -math.huge, nil
function page.ninjam_line(ctx, ImGui)
  if reaper.time_precise() - njm_at > 1 then njm_at, njm_said = reaper.time_precise(), require("live").status() end
  if not njm_said then return end
  ImGui.TextDisabled(ctx, "NINJAM: " .. njm_said)
  ImGui.SetItemTooltip(ctx, "ReaNINJAM runs hidden: StudioSync connects it for you.")
end

-- On Home, while producing or being produced.
function page.producer(ctx, ImGui, proj, cfg, b, rows)
  local producer, theme = require("producer"), require("theme")
  local by = reaper.GetExtState(band.SECTION, "produced by " .. tostring(proj))
  if by ~= "" then
    ImGui.TextColored(ctx, theme.ACCENT, by .. " is producing you")
    ImGui.SetItemTooltip(ctx, "They hear what you record on their grid, a moment behind you. Nothing changes for you: record as usual.")
    -- (the producer chooses who runs your transport: lib/producer.lua producer.ctl. James, 0.59.32)
    local ctl = producer.lets_for(proj)
    ImGui.TextDisabled(ctx, ctl and (ctl .. " starts, stops and loops your transport") or "You start and stop your transport")
    ImGui.SetItemTooltip(ctx, ctl and ("While producing you, " .. ctl .. " presses Play, Record and Stop for your REAPER, from where their cursor is, and your loop follows theirs. They chose it (Produce > who controls the transport); it ends when they stop producing you.")
      or (by .. " hears you on their grid but leaves Play, Record and Stop to you. They chose it, and can change it."))
    page.ninjam_line(ctx, ImGui)
    for _, st in ipairs(require("presence").peers(cfg, b.song, b.room)) do
      if st.produce == cfg.user and st.playing and reaper.GetPlayStateEx(proj) & 1 == 0 then
        ImGui.TextDisabled(ctx, st.user .. " is still listening to the end of that")
      end
    end
  end
  local name = producer.who(proj)
  if not name then return end
  local them
  for _, r in ipairs(rows) do if r.user == name or r.name == name then them = r end end
  local playing = reaper.GetPlayStateEx(proj) & 1 == 1
  if select(2, ImGui.GetContentRegionAvail(ctx)) > 130 then ImGui.SeparatorText(ctx, "Producing") end -- (in a short docker, its row is the one Talk and Stop need; "Following..." says it)
  local colour = { ok = theme.GREEN, wait = theme.YELLOW, bad = theme.RED }
  for _, l in ipairs(producer.lines(proj, name, them, require("stamp").status(), playing)) do ImGui.TextColored(ctx, colour[l[2]] or theme.GREEN, l[1]) end
  -- (first in the row, under a line either route has: it moved from under the pointer otherwise, onto the lag drag. Mac, 0.58.10)
  if producer.via(proj) == "ninjam" then page.ninjam_line(ctx, ImGui) end
  local via = producer.via(proj)
  if via == "live" then -- (the studio's own live audio: no route to pick, talkback built in. rt-sonox)
    ImGui.TextDisabled(ctx, "Through the studio's live audio")
    ImGui.SetItemTooltip(ctx, "Their takes stream onto your grid as they record (Settings > Options, Parts play: not Show only), their live playing is quiet here meanwhile, and between takes you hear them live. Nothing to set up on their side.")
    local la = require("liveaudio")
    local held, to = la.held(reaper.GetExtState(band.SECTION, "live audio talkback"), reaper.time_precise())
    local talking = held and to == name
    page.fit(ctx, ImGui, "Talking")
    if talking then ImGui.PushStyleColor(ctx, ImGui.Col_Button, theme.RED) end
    if ImGui.SmallButton(ctx, talking and "Talking##prodtb" or "Talk##prodtb") then la.hold("talkback", not talking and "latch" or nil, name) end
    if talking then ImGui.PopStyleColor(ctx) end
    ImGui.SetItemTooltip(ctx, "Talkback: your talk mic to " .. name .. " only, until you press it again. It reaches them at once, even mid-take; nothing of it is recorded here.")
  else
  if ImGui.SmallButton(ctx, via == "stamp" and "Through SonoBus" or "Through a NINJAM server") then
    producer.talk(proj, false)
    local name = producer.who(proj)
    producer.stop(proj, cfg, b) -- (it took effect only on the next Produce, with the old route still running: Mac, 0.58.7)
    producer.set_via(proj, via == "stamp" and "ninjam" or "stamp")
    local ok, why = producer.start(proj, cfg, b, name)
    if not ok then band.msg(why) end
  end
  ImGui.SetItemTooltip(ctx, "How their sound reaches you. SonoBus needs no server. A NINJAM server is a steadier route with no talkback, reached over Tailscale; StudioSync starts the server if nobody has. ReaNINJAM connects by itself on both computers.")
  page.fit(ctx, ImGui, "No talkback")
  if producer.via(proj) == "stamp" then
    local talking = producer.talking(proj)
    if talking then ImGui.PushStyleColor(ctx, ImGui.Col_Button, theme.RED) end
    if ImGui.SmallButton(ctx, talking and "Talking" or "Talk") then producer.talk(proj, not talking) end
    if talking then ImGui.PopStyleColor(ctx) end
    ImGui.SetItemTooltip(ctx, "Your first input goes to " .. name .. " right away, while you press this. It reaches them in a moment, even mid-take: \"hold on\" stops them.")
  else
    ImGui.TextDisabled(ctx, "No talkback")
    ImGui.SetItemTooltip(ctx, "A NINJAM server only plays sound as each interval reaches it, so talking between takes needs the SonoBus route.")
  end
  end -- (via live)
  page.fit(ctx, ImGui, "", 110)
  ImGui.SetNextItemWidth(ctx, 110)
  local ch, v = ImGui.DragDouble(ctx, "##producelag", producer.lag(proj), 0.05, producer.MIN_LAG, producer.MAX_LAG, "%.1f s behind")
  if ch then producer.set_lag(proj, v) end
  ImGui.SetItemTooltip(ctx, "How far behind them your project runs. More gives a bad connection room; less is closer to them. It takes effect on their next start.")
  page.fit(ctx, ImGui, "Stop")
  if ImGui.SmallButton(ctx, "Stop") then producer.stop(proj, cfg, b) end
  ImGui.SetItemTooltip(ctx, "Back to your own transport.")
  -- who runs their transport: your choice (lib/producer.lua producer.ctl)
  ImGui.AlignTextToFramePadding(ctx)
  ImGui.TextDisabled(ctx, "Transport:")
  for _, c in ipairs({ { "producer", "I control it", "You press Play, Record and Stop for " .. name .. ", from your cursor, and their loop follows yours. They see that you do." },
      { "them", name .. " controls it", name .. " starts and stops their own transport; you follow a moment behind." } }) do
    page.fit(ctx, ImGui, c[2], 26)
    if ImGui.RadioButton(ctx, c[2] .. "##prodctl", producer.ctl(proj) == c[1]) then producer.set_ctl(proj, c[1]) end
    ImGui.SetItemTooltip(ctx, c[3])
  end
  -- their transport, from here, once their computer has taken your choice (lib/producer.lua producer.remote)
  if them and producer.has(them.lets, cfg.user) then
    ImGui.AlignTextToFramePadding(ctx)
    ImGui.TextDisabled(ctx, name .. "'s transport:")
    local armed = #(them.armed or {}) > 0
    for _, btn in ipairs({ { "Play##rplay", "start", false, "Plays " .. name .. "'s project from your cursor. Yours follows a moment behind, as always." },
        { "Record##rrec", "start", true, armed and ("Records " .. name .. " from your cursor, on what they have armed (" .. table.concat(them.armed, ", ") .. ").")
          or ("Nothing is armed on " .. name .. "'s side, so this records nothing. Ask them to arm a track.") },
        { "Stop##rstop", "stop", false, "Stops " .. name .. "'s transport." } }) do
      page.fit(ctx, ImGui, btn[1]:match("^[^#]+"))
      if ImGui.SmallButton(ctx, btn[1]) then
        local ok, why = producer.remote(proj, cfg, b, btn[2], btn[3])
        if not ok then band.log(tostring(why)) end
      end
      ImGui.SetItemTooltip(ctx, btn[4])
    end
    if not armed then ImGui.SameLine(ctx); ImGui.TextDisabled(ctx, "(nothing armed)") end
  elseif them and producer.ctl(proj) == "producer" then
    ImGui.TextDisabled(ctx, "Waiting for " .. name .. "'s computer to hand you their transport...")
  end
end

return page
