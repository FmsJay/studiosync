-- One record per project and object (docs/rt/rt-sync2.md 5d, rt-sync2 phase 9, rt-sync2k). mirror kept each per-object flag or note in a
-- table of its own, keyed tostring(proj) .. oid (unsent, the drift marks, a chain's notes ...), and most were never emptied: a flag outlived
-- its object, or its project's tab, and a new tab at the same address took it over (what commits 29, 33, 44 and 46 fixed one table at a time).
-- Here they are one store: an object's record is its row across the store's tables, and recs.drop / recs.drop_project take every field of
-- an object, or of a project, at once.
--
-- The old tables stay as they were, as views (mirror.unsent = recs.view("unsent")): the same key shape, the same reads, writes, pairs and
-- next, so callers and tests don't change. A view is the field's own plain table, not a metatable over the rows:
-- - the key can't be split back into (proj, oid) reliably: a test's project is a plain string ("P1", so "P1I-2"), and a pointer's printed
--   width differs by platform, so a project's records are the keys that start with its tostring (as every old prefix loop did);
-- - the quick look reads these flags for every object it looks at, and walks unsent and auto each pass: a metamethod per read costs there,
--   and pairs must keep the order it had (tools/soak/detcheck.py compares every byte a computer writes against the commit before).
-- Pure but for its own state. A store per mirror (objrec.new), as a test that loads mirror again gets fresh tables.
local objrec = {}

function objrec.new()
  local V = {} -- field -> { [tostring(proj) .. oid] = value }
  local recs = { V = V }
  -- The field's table (made on first use). Its keys are tostring(proj) .. oid, or longer (anchor_seen adds the known hash after the oid).
  function recs.view(field)
    local t = V[field]
    if not t then t = {}; V[field] = t end
    return t
  end
  -- An object's record: { field = value } for every field it has, or nil when it has none. A copy: writes go through the views.
  function recs.get(proj, oid)
    local k, r = tostring(proj) .. oid, nil
    for field, t in pairs(V) do
      if t[k] ~= nil then r = r or {}; r[field] = t[k] end
    end
    return r
  end
  -- The object left (neither in REAPER nor known to the band): every field of it goes.
  function recs.drop(proj, oid)
    local k = tostring(proj) .. oid
    for _, t in pairs(V) do t[k] = nil end
  end
  -- The project's tab closed: every field of each of its objects goes. Keys that only start like it are another project's ("userdata: 0x12"
  -- starts "userdata: 0x123..."), so the rest must read as an oid (a kind letter, a dash: mirror.new_oid) or the key is left.
  function recs.drop_project(proj)
    local pk = tostring(proj)
    local n = #pk
    for _, t in pairs(V) do
      for k in pairs(t) do
        if type(k) == "string" and k:sub(1, n) == pk and k:find("^%a%-", n + 1) then t[k] = nil end
      end
    end
  end
  return recs
end

return objrec
