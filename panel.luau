--!nonstrict
-- The "page": Hyprland monitor on/off + layout + scale, and hyprsunset brightness.
-- Every color is a palette role token, so the panel follows the Noctalia theme.

local config = require("./lib/config.luau")
local tr = noctalia.tr

local isOpen = false
local monitors = {}
local primary = nil
local cfg = config.load()
local gamma, temperature = cfg.gamma, cfg.temp
local render

-- argv form of runAsync avoids shell quoting of monitor names and values.
local function run(argv, done)
  noctalia.runAsync(argv, function() if done then done() end end)
end

local function eval(code, done)
  run({ "hyprctl", "eval", code }, done)
end

local function scaleOf(name)
  local saved = cfg.monitors[name]
  if saved ~= nil and saved.scale ~= nil then return saved.scale end
  for _, m in ipairs(monitors) do
    if m.name == name then return m.scale end
  end
  return 1
end

-- One command shape for every change. Keep the monitor's current mode so the
-- refresh rate is not silently replaced by "preferred", pin the primary at
-- 0x0 (auto-* would drift it), and place the others with Hyprland's keywords.
-- `mirror = ""` is needed to clear a previous mirror.
local function monitorCode(m, scale)
  local name = m.name
  -- A disabled monitor reports 0x0; fall back to its advertised preferred
  -- mode so re-enabling sends a valid one.
  local mode = "preferred"
  if m.width > 0 and m.height > 0 then
    mode = string.format("%dx%d@%d", m.width, m.height, math.floor(m.refreshRate + 0.5))
  elseif m.availableModes[1] ~= nil then
    mode = (m.availableModes[1]:gsub("Hz$", ""))
  end
  if primary ~= nil and name == primary.name then
    return string.format(
      'hl.monitor({ output = "%s", mode = "%s", position = "0x0", scale = %.2f, mirror = "", disabled = false })',
      name, mode, scale
    )
  end
  local position = (cfg.monitors[name] or {}).position or "auto"
  if position == "mirror" then
    if primary == nil then
      position = "auto"
    else
      return string.format(
        'hl.monitor({ output = "%s", mode = "%s", position = "auto", scale = %.2f, mirror = "%s", disabled = false })',
        name, mode, scale, primary.name
      )
    end
  end
  if position == "auto" then
    return string.format(
      'hl.monitor({ output = "%s", mode = "%s", position = "auto", scale = %.2f, mirror = "", disabled = false })',
      name, mode, scale
    )
  end
  return string.format(
    'hl.monitor({ output = "%s", mode = "%s", position = "auto-%s", scale = %.2f, mirror = "", disabled = false })',
    name, mode, position, scale
  )
end

local function disableCode(name)
  return string.format('hl.monitor({ output = "%s", disabled = true })', name)
end

local function reapplyAll(done)
  if primary == nil then
    if done then done() end
    return
  end
  local others = {}
  for _, m in ipairs(monitors) do
    if m.name ~= primary.name and not m.disabled then table.insert(others, m) end
  end
  -- One batch: the others leave the layout first so the new primary can take
  -- 0x0 without an overlap warning, then they are seated again. A single
  -- process cannot be cut short by the panel closing mid-chain.
  local parts = {}
  for _, m in ipairs(others) do
    table.insert(parts, "eval " .. disableCode(m.name))
  end
  table.insert(parts, "eval " .. monitorCode(primary, scaleOf(primary.name)))
  for _, m in ipairs(others) do
    table.insert(parts, "eval " .. monitorCode(m, scaleOf(m.name)))
  end
  run({ "hyprctl", "--batch", table.concat(parts, "; ") }, done)
end

local function applyPosition(monitor, _value, done)
  eval(monitorCode(monitor, scaleOf(monitor.name)), function()
    run({ "hyprctl", "dispatch", "dpms", "on", monitor.name }, done)
  end)
end

local function applyScale(monitor, scale, done)
  eval(monitorCode(monitor, scale), done)
end

local function refreshMonitors(after)
  noctalia.runAsync({ "hyprctl", "monitors", "all", "-j" }, function(result)
    if result.exitCode ~= 0 then return end
    local list = noctalia.json.decode(result.stdout)
    if type(list) ~= "table" then return end

    monitors = {}
    for _, m in ipairs(list) do
      table.insert(monitors, {
        name = m.name,
        x = m.x or 0,
        y = m.y or 0,
        width = m.width or 0,
        height = m.height or 0,
        scale = (m.scale or 1) > 0 and m.scale or 1,
        refreshRate = m.refreshRate or m.hz or 0,
        availableModes = m.availableModes or {},
        disabled = m.disabled == true,
      })
    end

    local function enabled(name)
      for _, m in ipairs(monitors) do
        if m.name == name and not m.disabled then return m end
      end
      return nil
    end
    primary = (cfg.primary and enabled(cfg.primary)) or nil
    if primary == nil then
      for _, m in ipairs(monitors) do
        if not m.disabled then primary = m break end
      end
    end
    if primary ~= nil then cfg.primary = primary.name end

    for _, m in ipairs(monitors) do
      if cfg.monitors[m.name] == nil then
        cfg.monitors[m.name] = {
          enabled = not m.disabled,
          position = (primary ~= nil and m.name ~= primary.name) and "right" or "auto",
          scale = m.scale,
        }
      end
    end
    if after then after() else render() end
  end)
end

local function applyBrightness()
  run({ "hyprctl", "hyprsunset", "gamma", tostring(gamma) })
  run({ "hyprctl", "hyprsunset", "temperature", tostring(temperature) })
  cfg.gamma, cfg.temp = gamma, temperature
  config.save(cfg)
end

-- The service signals config reloads (wallpaper/theme changes). Re-read the
-- saved file, then re-seat the layout and restore gamma in one go.
noctalia.state.watch("monitors.reload", function(value)
  if value == nil then return end
  cfg = config.load()
  gamma, temperature = cfg.gamma, cfg.temp
  refreshMonitors(function()
    reapplyAll(function()
      applyBrightness()
      render()
    end)
  end)
end)

local function setEnabled(monitor, enabled)
  local saved = cfg.monitors[monitor.name] or { position = "right" }
  saved.enabled = enabled
  cfg.monitors[monitor.name] = saved
  config.save(cfg)
  if not enabled then
    eval(disableCode(monitor.name), refreshMonitors)
  else
    applyPosition(monitor, saved.position or "right", refreshMonitors)
  end
end

local function setPrimary(name)
  for _, m in ipairs(monitors) do
    if m.name == name and not m.disabled then
      primary = m
      cfg.primary = name
      config.save(cfg)
      reapplyAll(render)
      return
    end
  end
end

local function heading(text)
  return ui.label({ text = text, fontSize = 14, fontWeight = "bold", color = "primary" })
end

local function sliderRow(labelText, value, min, max, step, key, onChanged, onDone)
  -- Fixed-width wrappers: ui.label ignores `width`, so without these the
  -- longer label shifts its slider right of the others.
  return ui.row({ gap = 8, align = "center" }, {
    ui.row({ width = 92 }, {
      ui.label({ text = labelText, fontSize = 13, color = "on_surface_variant" }),
    }),
    ui.slider({
      key = key,
      min = min,
      max = max,
      step = step,
      value = value,
      controlSize = "sm",
      width = 250,
      onChange = onChanged,
      onDragEnd = onDone,
    }),
    ui.row({ width = 44, justify = "end" }, {
      ui.label({ text = tostring(value), fontSize = 13, color = "on_surface" }),
    }),
  })
end

-- Hyprland warns and substitutes a scale when width/scale or height/scale is
-- not a whole number. Offer only scales this display actually accepts.
local function scaleOptions(m)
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

local function monitorCard(m)
  local isPrimary = primary ~= nil and m.name == primary.name
  local on = not m.disabled
  local modeText = on
    and string.format("%dx%d@%d", m.width, m.height, math.floor(m.refreshRate + 0.5))
    or "Off"
  local rows = {
    ui.row({ gap = 10, align = "center" }, {
      ui.glyph({ name = "device-desktop", size = 18, color = on and "primary" or "on_surface_variant" }),
      ui.column({ gap = 1, flexGrow = 1 }, {
        ui.label({ text = m.name, fontSize = 14, color = on and "on_surface" or "on_surface_variant" }),
        ui.label({ text = modeText, fontSize = 11, color = "on_surface_variant" }),
      }),
      ui.toggle({
        key = "power-" .. m.name,
        checked = on,
        onChange = function(value) setEnabled(m, value == "true") end,
      }),
    }),
    ui.row({ gap = 8, align = "center", justify = "space_between" }, {
      ui.label({ text = "Primary", fontSize = 12, color = "on_surface_variant" }),
      ui.toggle({
        key = "primary-" .. m.name,
        checked = isPrimary,
        onChange = function(value) if value == "true" then setPrimary(m.name) end end,
      }),
    }),
  }
  if on then
    local saved = cfg.monitors[m.name] or {}
    local scale = saved.scale or m.scale
    local values, labels = scaleOptions(m)
    local selected = 0
    for i, value in ipairs(values) do
      if math.abs(value - scale) < 0.001 then selected = i - 1 end
    end
    table.insert(rows, ui.row({ gap = 8, align = "center", justify = "space_between" }, {
      ui.label({ text = "Scale", fontSize = 12, color = "on_surface_variant" }),
      ui.select({
        key = "scale-" .. m.name,
        options = labels,
        selectedIndex = selected,
        controlSize = "sm",
        width = 172,
        onChange = function(index)
          local value = values[(tonumber(index) or 0) + 1]
          if value == nil then return end
          saved.scale = value
          cfg.monitors[m.name] = saved
          config.save(cfg)
          applyScale(m, value, refreshMonitors)
        end,
      }),
    }))
  end
  if on and not isPrimary then
    local values = { "left", "right", "up", "down", "mirror" }
    -- Literals: translation bundles are loaded at plugin load, so newly added
    -- keys would show as raw ids until the plugin is re-enabled.
    local labels = { "Left of primary", "Right of primary", "Above primary", "Below primary", "Mirror primary" }
    local saved = cfg.monitors[m.name] or {}
    local selected = 0
    for i, value in ipairs(values) do
      if saved.position == value then selected = i - 1 end
    end
    table.insert(rows, ui.row({ gap = 8, align = "center", justify = "space_between" }, {
      ui.label({ text = "Layout", fontSize = 12, color = "on_surface_variant" }),
      ui.select({
        key = "pos-" .. m.name,
        options = labels,
        selectedIndex = selected,
        controlSize = "sm",
        width = 172,
        onChange = function(index)
          local value = values[(tonumber(index) or 0) + 1]
          saved.position = value
          saved.enabled = true
          cfg.monitors[m.name] = saved
          config.save(cfg)
          applyPosition(m, value, refreshMonitors)
        end,
      }),
    }))
  end
  return ui.column({ gap = 8, padding = 10, fill = "surface_container", radius = 10 }, rows)
end

render = function()
  if not isOpen then return end

  local content = {
    ui.row({ gap = 10, align = "center" }, {
      ui.glyph({ name = "device-desktop", size = 20, color = "primary" }),
      ui.label({ text = tr("title"), fontSize = 18, fontWeight = "bold", flexGrow = 1 }),
      ui.button({ glyph = "x", variant = "ghost", controlSize = "sm", onClick = function() panel.close() end }),
    }),
    ui.separator({ color = "outline_variant" }),
    heading(tr("monitors.title")),
  }
  for _, m in ipairs(monitors) do
    table.insert(content, monitorCard(m))
  end
  table.insert(content, ui.separator({ color = "outline_variant" }))
  table.insert(content, heading(tr("brightness.title")))
  table.insert(content, sliderRow(tr("brightness.gamma"), gamma, 0, 100, 1, "gamma",
    function(value) gamma = tonumber(value) or gamma; render() end,
    applyBrightness))
  table.insert(content, sliderRow(tr("brightness.temp"), temperature, 1000, 10000, 100, "temp",
    function(value) temperature = tonumber(value) or temperature; render() end,
    applyBrightness))
  table.insert(content, ui.row({ gap = 10, align = "center" }, {
    ui.button({
      text = tr("brightness.reset"),
      glyph = "rotate-ccw",
      variant = "secondary",
      controlSize = "sm",
      onClick = function()
        gamma, temperature = 67, 5500
        applyBrightness()
        render()
      end,
    }),
    ui.label({ text = tr("brightness.file"), fontSize = 11, color = "on_surface_variant", flexGrow = 1 }),
  }))

  panel.render(ui.scroll({ gap = 12, padding = 16, flexGrow = 1 }, content))
end

function onOpen()
  isOpen = true
  -- The CLI can change the file while the panel is closed.
  cfg = config.load()
  gamma, temperature = cfg.gamma, cfg.temp
  refreshMonitors()
  render()
end

function onClose()
  isOpen = false
end
