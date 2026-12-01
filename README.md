# Sketchybar-pP

A macOS [SketchyBar](https://github.com/FelixKratz/SketchyBar) configuration written primarily in Lua with [SbarLua](https://github.com/FelixKratz/SbarLua). Native C helpers provide system events, while a standalone Swift/AppKit overlay renders and continuously scrolls the spaces row.

![SketchyBar configuration](assets/sketchybar.png)
## Features

- Fixed-width native spaces overlay with explicit clipping and no layout feedback loop.
- Application icons on occupied spaces and only the space number on empty spaces.
- Continuous trackpad scrolling with native pixel deltas and momentum.
- Launchd Mach-service activation independent of the Homebrew SketchyBar service.
- Application menus, active-application label, calendar, a system monitor that switches between CPU, memory, energy, disk, and network, Wi-Fi details, volume controls, battery status, and media controls.
- Popup controls for the system monitor, network details, audio devices, battery information, and media playback. A click outside a popup closes it.
- Automatic compilation of native helper binaries when the configuration loads.

## Requirements

### Required

- macOS with **Displays have separate Spaces** enabled in System Settings.
- [Homebrew](https://brew.sh/) in `/opt/homebrew` (Apple silicon).
- [SketchyBar](https://github.com/FelixKratz/SketchyBar).
- [Lua](https://www.lua.org/), which runs `sketchybarrc`.
- [SbarLua](https://github.com/FelixKratz/SbarLua), installed under `~/.local/share/sketchybar_lua/`.
- Xcode Command Line Tools for compiling the native C and Swift helpers.
- SF Pro and SF Mono (Homebrew casks `font-sf-pro` and `font-sf-mono`), as configured in `helpers/default_font.lua`.
- [yabai](https://github.com/asmvik/yabai), installed with Homebrew at `/opt/homebrew/bin/yabai`. The spaces overlay reads every display, space, and window from yabai and focuses spaces and windows through it; without yabai it has nothing to show. Destroying a space with a right-click and `rearrange_spaces` also need yabai's [scripting addition](https://github.com/asmvik/yabai/wiki/Disabling-System-Integrity-Protection), which requires System Integrity Protection to be partially disabled.

### Optional Integrations

- [nowplaying-cli](https://github.com/kirtan-shah/nowplaying-cli) for previous, play/pause, and next media actions.
- [switchaudio-osx](https://github.com/deweller/switchaudio-osx) for listing and selecting output devices through `SwitchAudioSource`.

The rest of the bar still loads without these optional tools, but their related data and actions are unavailable.

## Installation

### Quick Install

`install.sh` checks every dependency, installs what is missing with Homebrew, puts the configuration in `~/.config/sketchybar`, links yabai's configuration to it, builds the native helpers, and starts yabai, the spaces overlay, and SketchyBar:

```sh
git clone https://github.com/vision360deg/Sketchybar-pP.git ~/.config/sketchybar
~/.config/sketchybar/install.sh
```

Without a clone, it clones the repository into `~/.config/sketchybar` itself:

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/vision360deg/Sketchybar-pP/main/install.sh)"
```

The script runs in bash and zsh, and running it again is safe: every step skips what is already set up. It asks before each choice that is yours:

- Install the optional `nowplaying-cli` and `switchaudio-osx`.
- Back up an existing `~/.config/sketchybar` or `~/.config/yabai/yabairc` before replacing it.
- Turn on "Displays have separate Spaces", keep Spaces in a fixed order, and hide the macOS menu bar automatically, when these are off.
- Turn on the Mission Control "Switch to Desktop N" shortcuts that clicking an empty space's card relies on.
- Reorder spaces by dragging their cards (`rearrange_spaces`). This needs yabai's scripting addition, which only loads with System Integrity Protection partially disabled. The installer explains the trade-off and shows the steps; once SIP is partially disabled, running it again adds the Apple silicon boot argument and a sudoers entry for `yabai --load-sa`, then turns the option on.

`--dry-run` prints what would change without changing anything; `--yes` takes the default answer to every question.

To install by hand instead, follow the steps below.

### 1. Place the Configuration

Clone this repository so that its root is `~/.config/sketchybar`:

```sh
git clone https://github.com/vision360deg/Sketchybar-pP.git ~/.config/sketchybar
```

SketchyBar then finds the entry point at `~/.config/sketchybar/sketchybarrc`.

### 2. Install SketchyBar and Build Tools

```sh
brew tap FelixKratz/formulae
brew install sketchybar lua
xcode-select --install
```

If the Command Line Tools are already installed, `xcode-select` reports that no additional installation is necessary.

### 3. Install SbarLua

```sh
(git clone https://github.com/FelixKratz/SbarLua.git /tmp/SbarLua && cd /tmp/SbarLua && make install && rm -rf /tmp/SbarLua)
```

This configuration extends Lua's module path to load `~/.local/share/sketchybar_lua/sketchybar.so`.

### 4. Install Fonts

The default text configuration expects SF Pro and SF Mono:

```sh
brew install --cask font-sf-pro font-sf-mono
```

To use another installed font, edit `settings.lua`. A JetBrainsMono Nerd Font example is already included there.

### 5. Install Optional Commands

```sh
brew install nowplaying-cli switchaudio-osx
```

### 6. Install yabai and Its Configuration

```sh
brew install asmvik/formulae/yabai
```

The repository includes `yabai/config/yabairc` because the floating-window guard and the spaces overlay are driven by yabai signals. This copy is the master: link yabai's standard configuration path to it, so yabai always runs the repository's version:

```sh
mkdir -p ~/.config/yabai
ln -s ~/.config/sketchybar/yabai/config/yabairc ~/.config/yabai/yabairc
```

If `~/.config/yabai/yabairc` already exists, move your own rules into `yabai/config/yabairc` first, then replace the file with the link (`ln -sf`). Make later yabai changes in the repository copy, never in `~/.config/yabai/yabairc`. The spaces signals must live in `yabairc`: yabai forgets signals added at runtime whenever it restarts. Start yabai, or restart it after changing the file:

```sh
yabai --start-service    # first installation
yabai --restart-service  # yabai already running
```

### 7. Build Native Helpers

```sh
make -C ~/.config/sketchybar/helpers
```

`helpers/init.lua` also runs the helper build whenever the configuration loads, so changed C sources are rebuilt automatically.

### 8. Start SketchyBar

```sh
brew services start sketchybar
sketchybar --reload
```

After editing the configuration, apply changes with:

```sh
sketchybar --reload
```

## Configuration

The main user-facing options are in `settings.lua`:

| Setting | Behavior |
| --- | --- |
| `paddings` | General item padding. |
| `group_paddings` | Spacing between grouped bar items. |
| `spaces_overlay_width` | Optional exact overlay width. Leave unset to consume all safe space before the right-side widgets. |
| `spaces_max_width` | Legacy fallback used when `spaces_overlay_width` is unset. |
| `spaces_fallback_width` | Final fallback width used when neither overlay-width setting is configured. |
| `icons` | Selects the configured icon set, such as `sf-symbols` or Nerd Font icons. |
| `font` | Selects the text and number font configuration. |

`helpers/spaces_overlay/config.lua` has one more option, `rearrange_spaces` (off by default). Set it to `true` to reorder spaces by dragging their cards; this moves spaces through `yabai -m space --move`, so it needs yabai's scripting addition. `install.sh` sets the scripting addition up and turns the option on when you ask it to.

The spaces overlay reads displays, spaces, and windows from yabai in one query whenever SketchyBar reports a space, display, or window change and whenever a `sketchybar_spaces_*` signal from `yabairc` fires. Only one query runs at a time; a failed or partial reply keeps the last state and retries every two seconds. The overlay appears on every display, with each display showing only its own spaces; the focused space selects its card on its own display. Windows that yabai holds no Accessibility reference for are left out: yabai cannot focus them, and some are helper windows that never get one. Item loading order is controlled by `items/init.lua`.

### Floating Windows and SketchyBar

`yabai -m config external_bar all:32:0` reserves the bar's 30 points plus a 2-point gap for BSP and stack layouts. Float spaces do not use that managed layout region, so this configuration also provides `helpers/float_window_guard.sh` and labelled yabai signals in `yabai/config/yabairc`.

The guard keeps ordinary floating windows below a 33-point inset (`TOP_INSET` in `helpers/float_window_guard.sh`): the bar's 30 points (`28` height plus `2` y-offset) and a 3-point gap. It reacts when windows are created, focused, moved, resized, or deminimized, and it rechecks windows after space or display changes. Native fullscreen windows are ignored.

After changing the helper or yabai configuration:

```sh
chmod +x ~/.config/sketchybar/helpers/float_window_guard.sh
yabai --restart-service
sketchybar --reload
```

Run the helper manually against all known windows with:

```sh
~/.config/sketchybar/helpers/float_window_guard.sh all
```

## Controls

### Spaces and Menus

| Input | Action |
| --- | --- |
| Left-click a space | Switch to the space: focus its display, then its last focused window through `yabai`. A space without a window yabai can focus is switched with Mission Control's "Switch to Desktop N" shortcut, which must be enabled in System Settings (see [TROUBLESHOOTING.md](TROUBLESHOOTING.md)). |
| Right-click a space | Destroy the space through `yabai`. This needs yabai's scripting addition (System Integrity Protection partially disabled); without it the click does nothing. |
| Hover a space card for one second | Show a scrollable carousel of that space's windows. |
| Click the selected space's card | Show its carousel right away; click again to close it. Hovering does not reopen a carousel closed this way until the pointer leaves the card. Clicking another space's card switches spaces without showing one. |
| Click a carousel window | Focus its space and bring that window forward. |
| Horizontal or vertical trackpad scroll over the spaces overlay | Scroll continuously using the native pixel delta and momentum. |
| Click the spaces indicator | Toggle between spaces and application menus. |
| Right-click the spaces indicator | Switch it to "Reload"; right-click it again or click anywhere else to cancel. |
| Click the spaces indicator while it shows "Reload" | Hard reload (`helpers/hard_reload.sh`): restart yabai only if it stopped answering or lost the Accessibility references of windows on a visible space, restart the overlay service, and reload SketchyBar. |
| Click the front-app label | Toggle between spaces and application menus. |
| Click anywhere on a display's bar | Focus that display through `yabai`; the clicked item still performs its own action. Clicks on the spaces overlay leave focusing to the overlay. |

The native overlay receives scrolling only inside its clipped placeholder. It performs no paging, thresholding, snapping, or per-scroll IPC.

### Widgets

- **Calendar:** Click to open the Calendar app.
- **System Monitor:** Click the current CPU, Memory, Energy, Disk, or Network metric to open the switcher. Selecting a metric replaces the bar item and persists across reloads. Network uses blue inbound and red outbound packet-history lines instead of byte-rate numbers. Select **Open Activity Monitor** to open the app on the matching tab.
- **Wi-Fi:** Click the icon or transfer indicators to toggle network details. Click a detail value to copy it to the clipboard, or select **Open Network Settings** to open System Settings.
- **Volume:** Click to open audio controls, scroll to change volume, or select an output device when `SwitchAudioSource` is installed.
- **Battery:** Click to toggle remaining-time and charging details.
- **Media:** Click the artwork to toggle playback controls. The transport buttons require `nowplaying-cli`.

#### Standalone System Metrics

Each system metric can also be loaded directly in `single` mode. It creates its own bracket and padding, and clicking it opens the matching Activity Monitor tab:

```lua
local memory = require("items.widgets.memory").new({
  mode = "single",
  name = "widgets.memory",
  position = "right",
})
```

Use `mode = "embedded"` when another module owns the bracket, padding, and click behavior. The default `items/widgets/system_monitor.lua` switcher uses this mode for all five metrics.

When Activity Monitor is already running, immediate tab selection uses macOS accessibility UI scripting. If it only activates without changing tabs, grant SketchyBar Accessibility permission in **System Settings → Privacy & Security → Accessibility**.

## Native Spaces Service

The spaces overlay is a standalone LaunchAgent. Build and install it once:

```sh
make -C ~/.config/sketchybar/helpers/spaces_overlay install-service
sketchybar --reload
```

The service advertises `com.vision3.sketchybar.spaces` through launchd and starts on the first SketchyBar sync event. It does not modify the Homebrew installation and does not require Input Monitoring because scrolling is handled directly by the AppKit view.

Remove it with:

```sh
make -C ~/.config/sketchybar/helpers/spaces_overlay uninstall-service
```

## Project Structure

| Path | Purpose |
| --- | --- |
| `sketchybarrc` | Executable Lua entry point loaded by SketchyBar. |
| `init.lua` | Initializes SbarLua, loads the bar modules, and starts the event loop. |
| `bar.lua` | Configures the main bar geometry and appearance. |
| `default.lua` | Defines default item styling. |
| `settings.lua` | Contains user-facing spacing, viewport, icon, and font settings. |
| `colors.lua` | Defines the color palette. |
| `icons.lua` | Defines symbols used throughout the bar. |
| `items/` | Contains spaces, menus, front-app, calendar, media, and widget modules. |
| `helpers/` | Contains Lua helpers, application-icon mappings, native source code, and build files. |
| `helpers/event_providers/` | Contains native event providers for CPU load, network traffic, horizontal scrolling, and global mouse clicks. |
| `helpers/menus/` | Contains the native application-menu helper. |
| `helpers/switch_desktop/` | Contains the native helper that presses Mission Control's "Switch to Desktop N" shortcut. |
| `helpers/spaces_overlay/` | Contains the Swift/AppKit renderer, launchd Mach receiver, and service template. |
| `helpers/hard_reload.sh` | Performs the hard reload behind the spaces indicator's "Reload" state. |
| `helpers/float_window_guard.sh` | Keeps floating windows below the bar. |
| `yabai/config/yabairc` | yabai configuration with the signals this bar depends on. |
| `tests/` | Regression tests. `zsh tests/run_all.sh` runs all of them. |
| `install.sh` | Installs the dependencies and sets everything up (see Quick Install). |

The item modules are loaded from `items/init.lua` in their intended bar order.

## Troubleshooting

### Rebuild and Reload

Rebuild every native helper and reload the configuration:

```sh
make -C ~/.config/sketchybar/helpers
sketchybar --reload
```

### Inspect SketchyBar Errors

When SketchyBar runs as a Homebrew service, follow its error log with:

```sh
tail -f "$(brew --prefix)/var/log/sketchybar/sketchybar.err.log"
```

### Native Spaces Overlay Does Not Appear

- Run `make -C ~/.config/sketchybar/helpers/spaces_overlay install-service`.
- Inspect `launchctl print gui/$(id -u)/com.vision3.sketchybar.spaces`.
- Check `~/Library/Logs/SketchyBar/spaces-overlay.err.log` for Mach or AppKit failures.
- Reload SketchyBar so Lua publishes a fresh full-state snapshot.

### Spaces Width Needs Adjustment

- Leave `spaces_overlay_width` unset for automatic sizing, or set it to the exact clipped width you want SketchyBar to reserve.
- Rebuilds do not change this width; only `settings.lua` controls it.

### Optional Actions Do Nothing

Verify that the corresponding executable is available:

```sh
command -v yabai
command -v nowplaying-cli
command -v SwitchAudioSource
```

Missing optional commands do not prevent the rest of the bar from running.

### Carousel Shows Placeholders Instead of Thumbnails

Grant Screen Recording permission at **System Settings → Privacy & Security → Screen Recording** to enable real window thumbnails. Without it, the carousel still opens with app/title placeholders.

### Wi-Fi Details Are Empty

The Wi-Fi details popup queries interface `en0`. Check the active hardware ports with:

```sh
networksetup -listallhardwareports
```

If Wi-Fi uses another interface, replace `en0` in the `ipconfig` commands in `items/widgets/wifi.lua`. The Network metric adds up traffic on all non-loopback interfaces, so it needs no change.

### Icons or Text Are Missing

- Confirm that SF Pro and SF Mono are installed.
- Reload SketchyBar after installing fonts.
- If using a Nerd Font, update both `icons` and `font` in `settings.lua`.

## Credits

This configuration is based on and inspired by [Felix Kratz's dotfiles](https://github.com/FelixKratz/dotfiles), especially the Lua/SbarLua SketchyBar setup and native helper architecture. Thanks to Felix Kratz and the SketchyBar community for the original work and examples that made this configuration possible.

## License

The configuration is licensed under the GNU General Public License v3.0 ([LICENCE.md](LICENCE.md)). It is based on Felix Kratz's dotfiles, which use the same licence, so its own terms allow commercial use.

Two separate programs in this repository are licensed under the [PolyForm Noncommercial License 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0), which allows any noncommercial use, copying, and modification, but no commercial use:

- `helpers/spaces_overlay/`, the spaces overlay app ([licence](helpers/spaces_overlay/LICENCE.md)).
- `helpers/switch_desktop/`, the Switch to Desktop helper ([licence](helpers/switch_desktop/LICENCE.md)).

Both are standalone programs: the configuration runs them or sends them messages but never loads their code, and neither contains code from Felix Kratz's dotfiles.

## Troubleshooting Manual

For detailed spaces-overlay, yabai, Accessibility, Screen Recording, and window-carousel recovery steps, see [TROUBLESHOOTING.md](TROUBLESHOOTING.md).
