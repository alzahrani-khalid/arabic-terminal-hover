-- Read the focused terminal only when requested. Rex 1.0.1 returns long
-- histories in chunks, so fetch just the tail instead of walking every page.
local function recentText()
  local terminal = "com.superlogical.terminal"
  local limit = 65536
  local screen = rex.block.call(terminal, "format", {
    format = "text", trim = true, unwrap = true, max_bytes = limit,
  })
  if not screen.id then return screen.content end

  local offset = math.max(0, screen.total - limit)
  local tail = rex.block.call(terminal, "blob_read", {
    id = screen.id, offset = offset, max_bytes = limit * 6,
  }).data
  if offset > 0 then tail = tail:gsub("^[^\n]*\n", "", 1) end
  return tail
end

-- Rex uses Lua 5.1. Match UTF-8 bytes for the Arabic, Supplement and
-- Extended-A/B blocks. Keep the original characters in logical order.
local function arabic(text)
  return text:find("[\216-\219][\128-\191]")
      or text:find("\221[\144-\191]")
      or text:find("\224\161[\176-\191]")
      or text:find("\224[\162-\163][\128-\191]")
end

local function phrases(line)
  local parts, number = {}, nil
  local gap = false
  for word in line:gmatch("%S+") do
    if arabic(word) or (word:match("^%d+$") and not gap and #parts > 0) then
      if gap and #parts > 0 then parts[#parts + 1] = "·" end
      if number then parts[#parts + 1] = number end
      parts[#parts + 1] = word:gsub("^[%p]+", ""):gsub("[%p]+$", "")
      gap, number = false, nil
    else
      gap, number = true, word:match("^%d+$")
    end
  end
  return table.concat(parts, " ")
end

-- Show the unabridged source on Return, wrapping at word boundaries.
local function showContext(line)
  local rows, width = {}, 0
  for word in line:gmatch("%S+") do
    local _, size = word:gsub("[^\128-\191]", "")
    if width == 0 or width + size + 1 > 48 then
      rows[#rows + 1] = { id = tostring(#rows + 1), title = word }
      width = size
    else
      rows[#rows].title = rows[#rows].title .. " " .. word
      width = width + size + 1
    end
  end
  rex.ui.pick{ title = "Original line", items = rows }
end

rex.action{
  name = "arabic_preview",
  title = "Arabic Preview · معاينة العربية",
  run = function()
    local ok, text = pcall(recentText)
    local lines, items = {}, {}
    if ok then
      for line in text:gmatch("[^\r\n]+") do
        if arabic(line) then
          line = line:gsub("^%s+", ""):gsub("^├─%s*", ""):gsub("^│%s*", ""):gsub("^•%s+", "")
          lines[#lines + 1] = line
        end
      end
    end
    for i = #lines, math.max(1, #lines - 49), -1 do
      local label = phrases(lines[i])
      items[#items + 1] = {
        id = tostring(i), title = label,
        subtitle = label ~= lines[i] and lines[i] or nil,
      }
    end
    if #items == 0 then
      items[1] = { id = "empty", title = ok and "No Arabic in recent output" or "Could not read the focused terminal" }
    end
    local choice = rex.ui.pick{
      title = "Arabic Preview · معاينة العربية",
      placeholder = "Filter · ↵ Context",
      items = items,
    }
    if choice and choice ~= "empty" then showContext(lines[tonumber(choice)]) end
  end,
}

rex.bind("alt+cmd+a", "arabic_preview")
