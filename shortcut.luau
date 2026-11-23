--!nonstrict
local function render()
  shortcut.setLabel(noctalia.tr("shortcut.label"))
  shortcut.setIcon("device-desktop")
  shortcut.setActive(false)
  shortcut.setEnabled(noctalia.commandExists("hyprctl"))
end

render()

function onClick()
  noctalia.togglePanel("patrykmil/monitors:panel")
end
