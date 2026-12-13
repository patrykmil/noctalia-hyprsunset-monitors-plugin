--!nonstrict
-- Run with: luau test.luau
-- Checks the config round-trip and the pure display math.

local config = require("./lib/config")
local display = require("./lib/display")

local cfg = {
  gamma = 43,
  temp = 4000,
  primary = "DP-3",
  monitors = {
    ["DP-3"] = { enabled = true, position = "right", scale = 1.25, mode = "1920x1080@165.00" },
    ["HDMI-A-3"] = { enabled = false, position = "mirror", scale = 1 },
  },
}
local loaded = config.parse(config.dump(cfg))
assert(loaded.gamma == 43, "gamma")
assert(loaded.temp == 4000, "temp")
assert(loaded.primary == "DP-3", "primary")
assert(loaded.monitors["DP-3"].scale == 1.25, "scale")
assert(loaded.monitors["DP-3"].mode == "1920x1080@165.00", "mode")
assert(loaded.monitors["HDMI-A-3"].enabled == false, "enabled")
assert(loaded.monitors["HDMI-A-3"].position == "mirror", "position")

local on = { width = 1920, height = 1080, refreshRate = 165.00301, availableModes = { "1920x1080@60.00Hz" } }
assert(display.modeOf(on, nil) == "1920x1080@165.00", "on keeps the exact refresh")
local off = { width = 0, height = 0, availableModes = { "1920x1080@60.00Hz" } }
assert(display.modeOf(off, nil) == "1920x1080@60.00", "off falls back to the first mode")
assert(display.modeOf(off, { mode = "1920x1080@165.00" }) == "1920x1080@165.00", "off prefers the saved mode")

local values = display.scaleOptions({ width = 1920, height = 1080 })
local function has(value)
  for _, v in ipairs(values) do
    if math.abs(v - value) < 0.001 then return true end
  end
  return false
end
assert(has(1.25), "1920x1080 accepts 1.25")
assert(not has(1.3), "1920x1080 rejects 1.3")

print("ok")
