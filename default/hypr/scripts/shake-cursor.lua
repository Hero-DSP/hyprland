#!/usr/bin/env lua

local theme = os.getenv("XCURSOR_THEME") or "default"
local normal_size = tonumber(os.getenv("XCURSOR_SIZE")) or 24
local big_size = 96

local poll_sec = 0.05
local min_delta = 15
local window_sec = 0.6
local needed_flips = 4
local hold_sec = 1.0

local function get_x()
  local h = io.popen("hyprctl cursorpos 2>/dev/null")
  if not h then
    return nil
  end
  local out = h:read("*l")
  h:close()
  if not out then
    return nil
  end
  local x = out:match("(%-?%d+),")
  return tonumber(x)
end

local function set_cursor(size)
  os.execute(string.format("hyprctl setcursor %q %d >/dev/null 2>&1", theme, size))
end

local last_x = get_x()
local last_dir = 0
local flips = {}
local is_big = false
local reset_at = 0
local now = 0

while true do
  local x = get_x()
  if x and last_x then
    local dx = x - last_x
    if math.abs(dx) >= min_delta then
      local dir = dx > 0 and 1 or -1
      if last_dir ~= 0 and dir ~= last_dir then
        flips[#flips + 1] = now
      end
      last_dir = dir
    end
    last_x = x
  elseif x then
    last_x = x
  end

  local fresh = {}
  for i = 1, #flips do
    if now - flips[i] <= window_sec then
      fresh[#fresh + 1] = flips[i]
    end
  end
  flips = fresh

  if #flips >= needed_flips then
    if not is_big then
      set_cursor(big_size)
      is_big = true
    end
    reset_at = now + hold_sec
    flips = {}
  elseif is_big and now >= reset_at then
    set_cursor(normal_size)
    is_big = false
  end

  os.execute("sleep " .. tostring(poll_sec))
  now = now + poll_sec
end
