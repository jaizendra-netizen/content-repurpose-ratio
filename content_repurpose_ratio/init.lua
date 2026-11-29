-- Count how many pieces of content were derived from each original, from a list of assets
-- and the asset each one was derived from. It reads your list; it judges nothing about quality.
local M = {}

local function trim(s) return (s:match("^%s*(.-)%s*$")) end

-- Split one CSV line on commas; a field may be wrapped in double quotes ("" is a quote).
local function split(line)
  local out, i, n = {}, 1, #line
  while true do
    local field
    while line:sub(i, i):match("[ \t]") do i = i + 1 end
    if line:sub(i, i) == '"' then
      local buf = {}
      i = i + 1
      while i <= n do
        local c = line:sub(i, i)
        if c == '"' then
          if line:sub(i + 1, i + 1) == '"' then buf[#buf + 1] = '"'; i = i + 2
          else i = i + 1; break end
        else buf[#buf + 1] = c; i = i + 1 end
      end
      field = table.concat(buf)
      while i <= n and line:sub(i, i) ~= "," do i = i + 1 end
    else
      local j = line:find(",", i, true) or (n + 1)
      field = trim(line:sub(i, j - 1))
      i = j
    end
    out[#out + 1] = field
    if i > n then break end
    i = i + 1
    if i > n then out[#out + 1] = ""; break end
  end
  return out
end

local function pct(a, b)
  if b == 0 then return "n/a" end
  return string.format("%.1f%%", a * 100 / b)
end

-- text: CSV with columns asset_id, kind, derived_from (asset_id of the parent, empty for an original).
function M.analyze(text)
  if text:sub(1, 3) == "\239\187\191" then text = text:sub(4) end
  local head, idx = nil, {}
  local n, assets, byid = 0, {}, {}
  for raw in text:gmatch("[^\r\n]+") do
    if raw:match("%S") then
      local cells = split(raw)
      if not head then
        head = cells
        for i, h in ipairs(head) do
          local key = h:lower()
          if not idx[key] then idx[key] = i end
        end
        local missing = {}
        for _, need in ipairs({ "asset_id", "kind", "derived_from" }) do
          if not idx[need] then missing[#missing + 1] = need end
        end
        if #missing > 0 then error("missing column: " .. table.concat(missing, ", "), 0) end
      else
        n = n + 1
        local id = cells[idx.asset_id] or ""
        if id == "" then error(string.format("row %d: empty asset_id", n), 0) end
        if byid[id] then
          error(string.format("row %d: duplicate asset_id '%s' (first seen in row %d)", n, id, byid[id].row), 0)
        end
        local kind = cells[idx.kind] or ""
        if kind == "" then kind = "(no kind)" end
        local a = { id = id, kind = kind, parent = cells[idx.derived_from] or "", row = n, children = {} }
        if a.parent == "" then a.parent = nil end
        assets[#assets + 1] = a
        byid[id] = a
      end
    end
  end
  if not head then error("empty input", 0) end
  if n == 0 then error("no rows found", 0) end

  -- parents must exist and must not be the asset itself
  for _, a in ipairs(assets) do
    if a.parent then
      if a.parent == a.id then
        error(string.format("row %d: asset '%s' derives from itself", a.row, a.id), 0)
      end
      local p = byid[a.parent]
      if not p then
        error(string.format("row %d: derived_from '%s' is not an asset_id in the file", a.row, a.parent), 0)
      end
      p.children[#p.children + 1] = a
    end
  end

  -- cycles: follow the parent chain from every asset; a repeat inside one walk is a cycle
  local done = {}
  for _, a in ipairs(assets) do
    if not done[a.id] then
      local path, pos, cur = {}, {}, a
      while cur and not done[cur.id] and not pos[cur.id] do
        path[#path + 1] = cur
        pos[cur.id] = #path
        cur = cur.parent and byid[cur.parent] or nil
      end
      if cur and pos[cur.id] then
        local ids = {}
        for i = pos[cur.id], #path do ids[#ids + 1] = path[i].id end
        local lowest = 1
        for i = 2, #ids do if ids[i] < ids[lowest] then lowest = i end end
        local ordered = {}
        for i = 0, #ids - 1 do ordered[#ordered + 1] = ids[(lowest - 1 + i) % #ids + 1] end
        ordered[#ordered + 1] = ordered[1]
        error("cycle: " .. table.concat(ordered, " -> ") .. " (each asset derives from the next)", 0)
      end
      for _, p in ipairs(path) do done[p.id] = true end
    end
  end

  local first_kind = {}
  for _, a in ipairs(assets) do
    local key = a.kind:lower()
    if not first_kind[key] then first_kind[key] = a.kind end
  end

  local r = {
    assets = #assets, originals = {}, derived = 0, kinds = {}, not_repurposed = {},
  }
  local kinds = {}
  for _, a in ipairs(assets) do
    if a.parent then
      r.derived = r.derived + 1
      local key = a.kind:lower()
      local k = kinds[key]
      if not k then
        k = { name = first_kind[key], count = 0 }
        kinds[key] = k
        r.kinds[#r.kinds + 1] = k
      end
      k.count = k.count + 1
    end
  end
  table.sort(r.kinds, function(x, y)
    if x.count ~= y.count then return x.count > y.count end
    return x.name:lower() < y.name:lower()
  end)

  -- descendants and longest chain below each original (iterative walk of the children lists)
  for _, a in ipairs(assets) do
    if not a.parent then
      local count, depth = 0, 0
      local stack = { { a, 0 } }
      while #stack > 0 do
        local top = table.remove(stack)
        local node, d = top[1], top[2]
        if d > depth then depth = d end
        for _, c in ipairs(node.children) do
          count = count + 1
          stack[#stack + 1] = { c, d + 1 }
        end
      end
      local o = { id = a.id, kind = first_kind[a.kind:lower()], children = #a.children, descendants = count, depth = depth }
      r.originals[#r.originals + 1] = o
      if #a.children == 0 then r.not_repurposed[#r.not_repurposed + 1] = a.id end
    end
  end
  table.sort(r.originals, function(x, y)
    if x.descendants ~= y.descendants then return x.descendants > y.descendants end
    return x.id < y.id
  end)
  table.sort(r.not_repurposed)
  if #r.originals == 0 then r.ratio = nil else r.ratio = r.derived / #r.originals end
  return r
end

function M.render(r)
  local out = {
    string.format("assets: %d", r.assets),
    string.format("originals: %d", #r.originals),
    string.format("derived pieces: %d", r.derived),
    string.format("repurpose ratio: %s (derived pieces / originals)", r.ratio and string.format("%.2f", r.ratio) or "n/a"),
    "per original (most descendants first):",
  }
  for _, o in ipairs(r.originals) do
    out[#out + 1] = string.format("  %s (%s): direct children %d, all descendants %d, longest chain %d",
      o.id, o.kind, o.children, o.descendants, o.depth)
  end
  if #r.not_repurposed == 0 then
    out[#out + 1] = "not repurposed: none"
  else
    out[#out + 1] = string.format("not repurposed: %s (%d of %d originals, %s)",
      table.concat(r.not_repurposed, ", "), #r.not_repurposed, #r.originals, pct(#r.not_repurposed, #r.originals))
  end
  if #r.kinds == 0 then
    out[#out + 1] = "derived pieces by kind: none"
  else
    out[#out + 1] = "derived pieces by kind:"
    for _, k in ipairs(r.kinds) do
      out[#out + 1] = string.format("  %s: %d (%s)", k.name, k.count, pct(k.count, r.derived))
    end
  end
  return table.concat(out, "\n") .. "\n"
end

return M
