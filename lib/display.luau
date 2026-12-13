--!nonstrict
-- Pure display math, kept out of the panel so test.luau can check it.

local M = {}

-- A disabled monitor reports 0x0: reuse the mode saved when it was turned
-- off, then its first advertised mode, so re-enabling sends a valid mode.
function M.modeOf(m, saved)
  if m.width > 0 and m.height > 0 then
    return string.format("%dx%d@%.2f", m.width, m.height, m.refreshRate)
  end
  if saved ~= nil and saved.mode ~= nil then return saved.mode end
  local modes = m.availableModes or {}
  if modes[1] ~= nil then return (modes[1]:gsub("Hz$", "")) end
  return "preferred"
end

-- Hyprland warns and substitutes a scale when width/scale or height/scale is
-- not a whole number. Offer only scales this display actually accepts.
function M.scaleOptions(m)
  local values, labels = {}, {}
  for i = 10, 40 do
    local scale = i / 20
    local w, h = m.width / scale, m.height / scale
    if math.abs(w - math.floor(w + 0.5)) < 0.001 and math.abs(h - math.floor(h + 0.5)) < 0.001 then
      table.insert(values, scale)
      table.insert(labels, (string.format("%.2f", scale):gsub("0+$", ""):gsub("%.$", "")))
    end
  end
  if #values == 0 then
    values, labels = { 1 }, { "1" }
  end
  return values, labels
end

return M
