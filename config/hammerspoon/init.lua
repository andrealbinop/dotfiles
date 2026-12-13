-- Hammerspoon configuration
-- Instant window operations (zero animation / WindowServer overhead)
hs.window.animationDuration = 0

local mod = { "cmd", "alt" }
local savedFrames = {}

local function framesMatch(a, b)
  return math.abs(a.x - b.x) <= 2
    and math.abs(a.y - b.y) <= 2
    and math.abs(a.w - b.w) <= 2
    and math.abs(a.h - b.h) <= 2
end

-- Cmd+Option+F: Toggle maximize (without entering macOS Full Screen)
hs.hotkey.bind(mod, "f", function()
  local win = hs.window.focusedWindow()
  if not win then
    return
  end

  local id = win:id()
  local current = win:frame()
  local entry = savedFrames[id]

  if entry and entry.max and framesMatch(current, entry.max) then
    win:setFrame(entry.prev)
    savedFrames[id] = nil
    return
  end

  local prev = current:copy()
  win:maximize()
  savedFrames[id] = {
    prev = prev,
    max = win:frame():copy(),
  }
end)

-- Cmd+Option+L: Cycle current window to next monitor
hs.hotkey.bind(mod, "l", function()
  local win = hs.window.focusedWindow()
  if not win or #hs.screen.allScreens() < 2 then
    return
  end

  savedFrames[win:id()] = nil
  win:moveToScreen(win:screen():next(), false, true)
end)
