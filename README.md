# Monitors

Hyprland monitor controls as a Noctalia Control Center shortcut + panel.

- Turn every connected output on/off.
- Pick the primary display (stored in the config).
  This is the plugin's reference for "mirror primary"; Hyprland has no runtime   dispatcher to change its own primary monitor.
- Place a secondary output with Hyprland's `auto-left` / `auto-right` /  `auto-up` / `auto-down`, or mirror the primary. No manual pixel offsets.
- Per-display scale selector with only values that divide that display's resolution into whole pixels.
- Current resolution and integer refresh rate shown for every display.
- Brightness and temperature through `hyprsunset`.
- All settings (gamma, temperature, primary, per-monitor on/off, position and scale) live in `~/.config/monitors.toml`.
- All colors are Noctalia palette roles, so the panel follows the active theme.

## Setup

1. Add `patrykmil/monitors` to `[plugins] enabled` in `noctalia.toml` (done here).
2. Add the tile once: **Settings → Control Center → Shortcuts → Monitors**.
3. Open it from the Control Center Home tile, or:

   ```sh
   noctalia msg panel-toggle patrykmil/monitors:panel
   ```

Requires `hyprland` and `hyprsunset` on PATH.

The primary is always pinned at `0x0`; other displays are placed relative to it with `auto-*` keywords. A headless service watches Hyprland's `configreloaded` event (fired when the wallpaper-derived theme reloads the config) and re-applies the saved layout and brightness, so a wallpaper change cannot reset monitor positions.
Each command preserves the display's current mode and refresh rate. Requires plugin API 54 (Noctalia 5.6.0).
