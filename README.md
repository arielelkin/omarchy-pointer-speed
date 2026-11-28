# Pointer Speed for Omarchy

An Omarchy Shell panel with a slider and numeric input for every connected
mouse and trackpad. Adjustments are saved per device. **Default** removes the
panel's override so the device uses your Hyprland configuration again.

## Demo

![The Bluetooth mouse speed changes while the built-in trackpad stays at its default speed.](docs/demo.gif)

## Install

Requires Lua-based Hyprland and Omarchy Shell's plugin system. Tested with
Hyprland 0.56.2. Install from a Git URL with
`omarchy plugin add https://github.com/arielelkin/omarchy-pointer-speed --enable`, or run the following from a clone:

```sh
plugin_dir="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/ariel.pointer-speed"
mkdir -p "$plugin_dir"
cp -r Panel.qml manifest.json devices.py settings.py i18n README.md "$plugin_dir/"
omarchy-shell shell rescanPlugins
omarchy plugin enable ariel.pointer-speed
```

To enable saved settings, initialize the module once:

```sh
python "${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/ariel.pointer-speed/settings.py" init
```

Near the top of `hyprland.lua`, before loading any device rules, add:

```lua
assert(loadfile((os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/pointer-speed.lua"))("capture")
```

This lets **Default** restore per-device sensitivity and acceleration rules.
At the end of your Hyprland `input.lua`, load the saved overrides:

```lua
dofile((os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/pointer-speed.lua")
```

Then run `hyprctl reload` and `omarchy-shell shell summon ariel.pointer-speed`.

## Use

Release a slider or press **Enter** in a value field to apply and save without reloading Hyprland.
Below `-1`, a mouse uses a custom motion curve. Returning to `-1` or higher
restores its configured acceleration profile while keeping the selected speed.

For a walkthrough with sample devices, run:

```sh
omarchy-shell shell summon ariel.pointer-speed '{"sample":true}'
```

To uninstall, remove both lines that load `pointer-speed.lua`, reload Hyprland, and run
`omarchy plugin remove ariel.pointer-speed`. Delete the generated
`hypr/pointer-speed.lua` if you also want to discard saved speeds.
