package.path = "./?.lua;./?/init.lua;" .. package.path
local M = require("content_repurpose_ratio")
local lua = arg and arg[-1] or "lua"
local fails = 0
local function check(name, ok) print((ok and "ok   " or "FAIL ") .. name); if not ok then fails = fails + 1 end end
local H = "asset_id,kind,derived_from\n"

-- hand check: 2 originals, 3 derived pieces -> ratio 1.5
local a = M.analyze(H .. "o1,article,\no2,video,\np1,post,o1\np2,post,o1\np3,clip,o2\n")
check("counts", a.assets == 5 and #a.originals == 2 and a.derived == 3)
check("ratio 3 / 2 = 1.5", a.ratio == 1.5 and M.render(a):match("repurpose ratio: 1%.50 ") ~= nil)

-- children of children are counted as descendants, depth is the longest chain
local d = M.analyze(H .. "o,article,\nc1,post,o\nc2,post,o\ng1,quote,c1\ng2,quote,g1\n")
check("direct children 2", d.originals[1].children == 2)
check("descendants 4 (children of children counted)", d.originals[1].descendants == 4)
check("longest chain 3 (o -> c1 -> g1 -> g2)", d.originals[1].depth == 3)

-- order: descendants desc, then asset_id
local s = M.analyze(H .. "b,x,\na,x,\nc,x,\nb1,y,b\nb2,y,b\na1,y,a\nc1,y,c\n")
check("sorted by descendants then asset_id", s.originals[1].id == "b" and s.originals[2].id == "a" and s.originals[3].id == "c")

-- not repurposed
local n = M.analyze(H .. "o1,x,\no2,x,\no3,x,\no4,x,\np1,y,o1\n")
check("not repurposed list, sorted", #n.not_repurposed == 3 and n.not_repurposed[1] == "o2" and n.not_repurposed[3] == "o4")
check("share not repurposed 3 of 4 = 75.0%", M.render(n):match("%(3 of 4 originals, 75%.0%%%)") ~= nil)
local all = M.analyze(H .. "o1,x,\np1,y,o1\n")
check("none when every original has a child", #all.not_repurposed == 0 and M.render(all):match("not repurposed: none") ~= nil)

-- kinds of derived pieces: case-insensitive, first spelling shown, count desc then name
local k = M.analyze(H .. "o,Article,\np1,Post,o\np2,post,o\np3,clip,o\np4,POST,o\n")
check("kind first spelling, case-insensitive count", k.kinds[1].name == "Post" and k.kinds[1].count == 3)
check("kind share 3 of 4 = 75.0%", M.render(k):match("Post: 3 %(75%.0%%%)") ~= nil and M.render(k):match("clip: 1 %(25%.0%%%)") ~= nil)
check("originals are not in the kind table", #k.kinds == 2)
local nk = M.analyze(H .. "o,article,\n")
check("no derived pieces: ratio 0.00 and none", nk.ratio == 0 and M.render(nk):match("repurpose ratio: 0%.00") and M.render(nk):match("derived pieces by kind: none"))

-- header case and column order, quoted cells, empty kind
local h = M.analyze("Derived_From,Kind,Asset_ID\n,\"long, form\",o\no,post,p\n")
check("any header case and order, quoted kind", h.assets == 2 and h.originals[1].kind == "long, form")
local ek = M.analyze("asset_id,kind,derived_from\no,,\n")
check("empty kind is labelled", ek.originals[1].kind == "(no kind)")

-- the README sample, worked by hand: 9 assets, 3 originals (a1 a2 a3), 6 derived, ratio 2.00
local fh = assert(io.open("sample.csv")); local sm = M.analyze(fh:read("a")); fh:close()
check("sample counts 9 / 3 / 6", sm.assets == 9 and #sm.originals == 3 and sm.derived == 6)
check("sample ratio 2.00", sm.ratio == 2 and M.render(sm):match("repurpose ratio: 2%.00 ") ~= nil)
check("sample a1 has 3 children, 5 descendants, chain 2", sm.originals[1].id == "a1" and sm.originals[1].children == 3 and sm.originals[1].descendants == 5 and sm.originals[1].depth == 2)
check("sample a2 has 1 child, 1 descendant, chain 1", sm.originals[2].id == "a2" and sm.originals[2].children == 1 and sm.originals[2].descendants == 1 and sm.originals[2].depth == 1)
check("sample a3 not repurposed, 33.3%", sm.not_repurposed[1] == "a3" and M.render(sm):match("%(1 of 3 originals, 33%.3%%%)") ~= nil)
check("sample kinds post 3, then clip, quote, video 1 each", sm.kinds[1].name == "post" and sm.kinds[1].count == 3 and sm.kinds[2].name == "clip" and sm.kinds[3].name == "quote" and sm.kinds[4].name == "video")

-- errors
local ok, err = pcall(M.analyze, H .. "o,x,\np,y,missing\n")
check("unknown parent names the row", not ok and err:match("row 2: derived_from 'missing'"))
ok, err = pcall(M.analyze, H .. "o,x,\np,y,p\n")
check("self derivation names the row", not ok and err:match("row 2: asset 'p' derives from itself"))
ok, err = pcall(M.analyze, H .. "o,x,\nb,y,c\nc,y,d\nd,y,b\n")
check("cycle is named, smallest id first", not ok and err:match("cycle: b %-> c %-> d %-> b"))
ok, err = pcall(M.analyze, H .. "o,x,\nz,y,a\na,y,z\n")
check("two asset cycle", not ok and err:match("cycle: a %-> z %-> a"))
ok, err = pcall(M.analyze, H .. "o,x,\no,y,\n")
check("duplicate asset_id names it", not ok and err:match("duplicate asset_id 'o'") and err:match("row 2"))
ok, err = pcall(M.analyze, H .. ",x,\n")
check("empty asset_id names the row", not ok and err:match("row 1: empty asset_id"))
ok, err = pcall(M.analyze, "asset_id,kind\no,x\n")
check("missing column", not ok and err:match("missing column: derived_from"))
ok, err = pcall(M.analyze, H)
check("header only", not ok and err:match("no rows"))
ok, err = pcall(M.analyze, "")
check("empty input", not ok and err:match("empty input"))

-- command line: exit codes and messages
local function run(args)
  local p = io.popen(lua .. " bin/content-repurpose-ratio " .. args .. " 2>&1")
  local out = p:read("a")
  local _, _, code = p:close()
  return code, out
end
local c0, o0 = run("sample.csv")
check("cli exits 0 on the sample", c0 == 0 and o0:match("repurpose ratio: 2%.00") ~= nil)
local c1, o1 = run("no-such-file.csv")
check("cli exits 1 on a missing file with a message", c1 == 1 and o1:match("^error: ") ~= nil)
local c2, o2 = run("sample.csv --bogus")
check("cli exits 1 on an unknown option", c2 == 1 and o2:match("unknown option %-%-bogus") ~= nil)

os.exit(fails == 0 and 0 or 1)
