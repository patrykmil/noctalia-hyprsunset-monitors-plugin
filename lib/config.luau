--!nonstrict
-- Persistent state in ~/.config/monitors.toml. Small TOML subset: top-level
-- scalars + one table per monitor. Requires plugin_api 22 for require().

local M = {}
local function path() return noctalia.expandPath("~/.config/monitors.toml") end

local DEFAULTS = { gamma = 67, temp = 5500, monitors = {} }

local function escape(value)
  return (tostring(value):gsub('\\', '\\\\'):gsub('"', '\\"'))
end

local function trim(value)
  return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Pure parser: no file or Noctalia access, so test.luau can check it.
function M.parse(raw)
  local cfg = { gamma = DEFAULTS.gamma, temp = DEFAULTS.temp, primary = nil, monitors = {} }
  if raw == nil then return cfg end

  local section = nil
  for line in raw:gmatch("[^\n]+") do
    line = trim(line)
    if line ~= "" and line:sub(1, 1) ~= "#" then
      if line:sub(1, 1) == "[" then
        section = line:match('^%[monitors%.%s*"(.-)"%s*%]$')
          or line:match("^%[monitors%.%s*([%w%-_]+)%s*%]$")
      else
        local key, value = line:match("^([%w_]+)%s*=%s*(.+)$")
        if key ~= nil and value ~= nil then
          value = trim(value)
          if section == nil then
            if key == "gamma" or key == "temp" then
              cfg[key] = tonumber(value) or cfg[key]
            elseif key == "primary" then
              cfg.primary = value:match('^"(.*)"$') or value
            end
          else
            local monitor = cfg.monitors[section]
            if monitor == nil then
              monitor = {}
              cfg.monitors[section] = monitor
            end
            if key == "enabled" then
              monitor.enabled = value == "true"
            elseif key == "position" then
              monitor.position = value:match('^"(.*)"$') or value
            elseif key == "scale" then
              monitor.scale = tonumber(value) or monitor.scale
            elseif key == "mode" then
              monitor.mode = value:match('^"(.*)"$') or value
            end
          end
        end
      end
    end
  end
  return cfg
end

function M.load()
  return M.parse(noctalia.readFile(path()))
end

-- Pure serializer, the inverse of parse().
function M.dump(cfg)
  local lines = {
    "# Managed by the Noctalia monitors plugin",
    "gamma = " .. tostring(cfg.gamma),
    "temp = " .. tostring(cfg.temp),
  }
  if cfg.primary ~= nil then
    table.insert(lines, 'primary = "' .. escape(cfg.primary) .. '"')
  end
  table.insert(lines, "")
  local names = {}
  for name in pairs(cfg.monitors) do table.insert(names, name) end
  table.sort(names)
  for _, name in ipairs(names) do
    local monitor = cfg.monitors[name]
    table.insert(lines, '[monitors."' .. escape(name) .. '"]')
    table.insert(lines, "enabled = " .. (monitor.enabled and "true" or "false"))
    table.insert(lines, 'position = "' .. escape(monitor.position or "auto") .. '"')
    table.insert(lines, "scale = " .. tostring(monitor.scale or 1))
    if monitor.mode ~= nil then
      table.insert(lines, 'mode = "' .. escape(monitor.mode) .. '"')
    end
    table.insert(lines, "")
  end
  return table.concat(lines, "\n")
end

function M.save(cfg)
  return noctalia.writeFile(path(), M.dump(cfg))
end

return M
