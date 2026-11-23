--!nonstrict
-- Re-seat the saved layout after Hyprland reloads its config. The shell's
-- theme/template reload on a wallpaper change triggers `configreloaded`, which
-- otherwise drops all runtime hl.monitor positions back to config defaults.
noctalia.compositor.subscribe(nil, function(event)
  if event == "configreloaded" or event == "reset" then
    noctalia.state.set("monitors.reload", (noctalia.state.get("monitors.reload") or 0) + 1)
  end
end)
