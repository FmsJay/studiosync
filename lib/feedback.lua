-- Bug reports, feedback and feature requests from inside StudioSync (James, 0.58.79: "a bug report/feedback button that saves either to
-- GitHub, or to our local folder or both, for you to take in feedback after our tests and other users' tests").
--   The studio's folder: <root>/_band/feedback/<kind>-<UTC>-<user>.md, one file each (one writer, so Syncthing never conflicts). It
--     reaches every computer in the studio, the developer's too, with what the computer was running and the last of its activity list.
--     With no studio yet: <StudioSync home>/feedback/, on this computer only.
--   GitHub: opens a new issue on github.com/FmsJay/studiosync in the browser, filled in (title, body, label), for the person to send with
--     their own GitHub account. Nothing is sent from here: no token, no account of ours.
-- GitHub needs a title: a blank subject takes the body's first line, a blank body says so. A report needs one or the other.
local band = require("band")
local feedback = {}

feedback.REPO = "https://github.com/FmsJay/studiosync"
feedback.KINDS = { { "bug", "Bug report", "bug", "What happened, and what you expected. Steps to make it happen again help most." },
  { "feedback", "Feedback", "feedback", "What works, what's confusing, what you'd change." },
  { "feature", "Feature request", "enhancement", "What you'd like it to do, and what for." } }
feedback.URL_MAX = 7000 -- (browsers and GitHub take about 8 KB of address: the rest is cut, saying so)

local function kind_of(k) for _, x in ipairs(feedback.KINDS) do if x[1] == k then return x end end return feedback.KINDS[1] end

-- The title and body a report goes out with. Pure. -> title, body, or nil + why.
function feedback.compose(kind, subject, body)
  subject, body = (subject or ""):match("^%s*(.-)%s*$"), (body or ""):match("^%s*(.-)%s*$")
  if subject == "" and body == "" then return nil, "Write a subject or what happened first." end
  if subject == "" then subject = body:match("^[^\r\n]*"):sub(1, 80) end
  if body == "" then body = "(no details: the subject says it)" end
  local tag = ({ bug = "[Bug] ", feedback = "[Feedback] ", feature = "[Feature] " })[kind] or ""
  return tag .. subject, body
end

-- %-encoding for a URL's query. Pure.
function feedback.encode(s) return (s:gsub("[^%w%-%._~]", function(c) return string.format("%%%02X", c:byte()) end)) end

-- The new-issue address for GitHub, kept under URL_MAX (the body cut from the end, saying so). Pure.
function feedback.issue_url(title, body, label)
  local function url(b)
    return feedback.REPO .. "/issues/new?title=" .. feedback.encode(title) .. "&labels=" .. feedback.encode(label) .. "&body=" .. feedback.encode(b)
  end
  local u = url(body)
  local cut = #body
  while #u > feedback.URL_MAX and cut > 0 do
    cut = math.floor(cut * 0.8)
    u = url(body:sub(1, cut) .. "\n\n(cut short: the full report is in the studio's _band/feedback folder)")
  end
  return u
end

-- What this computer runs, for the report.
function feedback.system(proj)
  local ok, have, mode = pcall(reaper.GetAudioDeviceInfo, "MODE")
  local lines = { "- StudioSync " .. band.VERSION, "- REAPER " .. reaper.GetAppVersion() .. " on " .. reaper.GetOS(),
    "- Audio: " .. ((ok and have and mode ~= "") and mode or "?") }
  local b = proj and band.binding(proj)
  if b then lines[#lines + 1] = "- Project: " .. tostring(b.song) .. " / " .. tostring(b.room) end
  return table.concat(lines, "\n")
end

-- Save it to the studio's folder (or this computer's, with no studio). -> path, or nil + why.
function feedback.save(cfg, kind, title, body, extra)
  local dir = (cfg and cfg.root and cfg.root ~= "") and (cfg.root .. "/_band/feedback") or (band.home() .. "/feedback")
  reaper.RecursiveCreateDirectory(dir, 0)
  local user = (cfg and cfg.user) or "someone"
  local path = string.format("%s/%s-%s-%s.md", dir, kind, os.date("!%Y%m%d-%H%M%SZ"), (user:gsub("[^%w%-_]", "_")))
  local text = "# " .. title .. "\n\n" .. kind_of(kind)[2] .. " from " .. user .. ", " .. os.date("!%Y-%m-%d %H:%M UTC") .. "\n\n" .. body .. "\n\n" .. (extra or "") .. "\n"
  local ok, why = pcall(band.write_atomic, path, text)
  if not ok then return nil, tostring(why) end
  return path
end

-- ---------------------------------------------------------------- the window
return feedback
