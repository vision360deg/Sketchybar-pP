#!/bin/bash
# Installs Sketchybar-pP: checks and installs its dependencies, puts the
# configuration in place, and asks about the choices that are yours to make.
# Safe to re-run; every step skips what is already set up. Runs in bash
# (including macOS's /bin/bash 3.2) and in zsh.
#
# Usage: install.sh [--dry-run] [--yes]
#   --dry-run  show what would change; change nothing
#   --yes      take the default answer to every question

if [ -n "${ZSH_VERSION:-}" ]; then
  script_path=$0
  # Give zsh bash's semantics for the rest: 0-based arrays, word splitting.
  emulate ksh
else
  script_path=${BASH_SOURCE[0]:-$0}
fi
set -o pipefail

repo_url=https://github.com/vision360deg/Sketchybar-pP.git
config_dir=$HOME/.config/sketchybar
# items/spaces.lua and yabairc call yabai at this path.
yabai_bin=/opt/homebrew/bin/yabai
yabai_config=$HOME/.config/yabai/yabairc
sudoers_file=/private/etc/sudoers.d/yabai
overlay_service=com.vision3.sketchybar.spaces
activate_settings=/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings
sip_guide=https://github.com/asmvik/yabai/wiki/Disabling-System-Integrity-Protection
# Virtual key codes of the digit keys 1-9.
digit_keycodes=(18 19 20 21 23 22 26 28 25)
stamp=$(date +%Y%m%d-%H%M%S)

# The checkout this script runs from; `bash -c "$(curl ...)"` has none.
script_dir=$(cd "$(dirname "$script_path")" 2>/dev/null && pwd -P)
source_dir=
if [[ -f $script_dir/sketchybarrc && -f $script_dir/install.sh ]]; then
  source_dir=$script_dir
fi

dry_run=0
assume_yes=0
for argument in "$@"; do
  case $argument in
    --dry-run) dry_run=1 ;;
    --yes) assume_yes=1 ;;
    -h|--help)
      printf '%s\n' "usage: install.sh [--dry-run] [--yes]" \
        "  --dry-run  show what would change; change nothing" \
        "  --yes      take the default answer to every question"
      exit 0
      ;;
    *)
      printf "install.sh: unknown option '%s' (see --help)\n" "$argument" >&2
      exit 64
      ;;
  esac
done

if [[ -t 1 ]]; then
  bold=$'\e[1m' green=$'\e[32m' yellow=$'\e[33m' red=$'\e[31m' plain=$'\e[0m'
else
  bold= green= yellow= red= plain=
fi

repo_dir=$config_dir
yabai_config_changed=0
scripting_addition_changed=0
started_services=0
# What the user still has to do; listed again at the end.
pending=()

section() { printf '\n%s==> %s%s\n' "$bold" "$*" "$plain"; }
say() { printf '  %s\n' "$*"; }
ok() { printf '  %sok%s  %s\n' "$green" "$plain" "$*"; }
note() { printf '  %s!!%s  %s\n' "$yellow" "$plain" "$*"; }
die() { printf '  %serror%s %s\n' "$red" "$plain" "$*" >&2; exit 1; }
remember() { pending+=("$1"); note "$1"; }

join_by() {
  local separator=$1 result= item
  shift
  for item in "$@"; do result=${result:+$result$separator}$item; done
  printf '%s' "$result"
}

# run <command...>: runs a command that changes the system; --dry-run only prints it.
run() {
  local argument line='  +'
  for argument in "$@"; do
    case $argument in
      *\'*) line+=" $(printf '%q' "$argument")" ;;
      ''|*[!A-Za-z0-9_./:=@%+,-]*) line+=" '$argument'" ;;
      *) line+=" $argument" ;;
    esac
  done
  printf '%s\n' "$line"
  (( dry_run )) && return 0
  "$@"
}

can_ask() { (( ! assume_yes )) && { : </dev/tty; } 2>/dev/null; }

# ask <question> <y|n>: a yes/no question; --yes or no terminal takes the default.
ask() {
  local question=$1 default=$2 answer choices='[y/N]'
  [[ $default == y ]] && choices='[Y/n]'
  if ! can_ask; then
    printf '  ?   %s %s %s\n' "$question" "$choices" "$default"
    [[ $default == y ]]
    return
  fi
  while true; do
    printf '  ?   %s %s ' "$question" "$choices"
    read -r answer </dev/tty || answer=$default
    answer=$(printf '%s' "$answer" | tr '[:upper:]' '[:lower:]')
    case $answer in
      '') [[ $default == y ]]; return ;;
      y|yes) return 0 ;;
      n|no) return 1 ;;
    esac
  done
}

is_checkout() { [[ -f $1/sketchybarrc && -f $1/install.sh ]]; }

font_installed() {
  [[ $(osascript -l JavaScript -e "ObjC.import('AppKit'); \$.NSFontManager.sharedFontManager.availableFontFamilies.js.some(family => family.js === '$1')" 2>/dev/null) == true ]]
}

modifier_names() {
  local flags=$1 names=()
  (( flags & 262144 )) && names+=(Control)
  (( flags & 524288 )) && names+=(Option)
  (( flags & 131072 )) && names+=(Shift)
  (( flags & 1048576 )) && names+=(Command)
  (( ${#names[@]} )) || names=(Control)
  join_by - "${names[@]}"
}

check_platform() {
  [[ $(uname -s) == Darwin ]] || die "Sketchybar-pP runs on macOS only."
  (( EUID != 0 )) || die "Run install.sh as yourself, not with sudo; it asks for your password when a step needs it."
  if [[ $(uname -m) != arm64 ]]; then
    note "This configuration expects Homebrew in /opt/homebrew (Apple silicon) and calls $yabai_bin directly."
    ask "Continue anyway?" n || exit 1
  fi
  (( dry_run )) && note "Dry run: nothing is changed; commands are only printed."
  return 0
}

install_command_line_tools() {
  section "Xcode Command Line Tools"
  if xcode-select -p >/dev/null 2>&1; then
    ok "installed"
    return
  fi
  run xcode-select --install
  (( dry_run )) && return
  note "Finish the installer window that opened. Waiting for it (Ctrl-C to stop)..."
  until xcode-select -p >/dev/null 2>&1; do sleep 5; done
  ok "installed"
}

install_homebrew() {
  section "Homebrew"
  if [[ ! -x /opt/homebrew/bin/brew ]]; then
    ask "Homebrew is missing. Install it with its official installer?" y || die "Homebrew is required."
    say '+ /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
    (( dry_run )) && return
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" ||
      die "The Homebrew installer failed."
  fi
  export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
  ok "$(brew --version | head -1)"
}

place_configuration() {
  section "Configuration in $config_dir"
  if is_checkout "$config_dir" && { [[ -z $source_dir ]] || [[ $source_dir -ef $config_dir ]]; }; then
    ok "in place"
  else
    if [[ -e $config_dir || -L $config_dir ]]; then
      note "$config_dir holds another configuration."
      ask "Move it to $config_dir.backup-$stamp and install Sketchybar-pP there?" y ||
        die "Stopped: $config_dir is in use."
      run mv "$config_dir" "$config_dir.backup-$stamp" || die "Could not move $config_dir."
      remember "Your previous SketchyBar configuration is in $config_dir.backup-$stamp."
    fi
    run mkdir -p "${config_dir%/*}" || die "Could not create ${config_dir%/*}."
    if [[ -n $source_dir ]]; then
      run ln -s "$source_dir" "$config_dir" || die "Could not link $config_dir."
    else
      run git clone "$repo_url" "$config_dir" || die "Could not clone $repo_url."
    fi
  fi
  # A dry run changed nothing, so later checks read the checkout that exists.
  if (( dry_run )) && ! is_checkout "$config_dir"; then
    repo_dir=${source_dir:-$config_dir}
  fi
  return 0
}

install_packages() {
  section "Required packages"
  local formulae=() casks=()
  command -v lua >/dev/null || formulae+=(lua)  # runs sketchybarrc
  command -v sketchybar >/dev/null || formulae+=(FelixKratz/formulae/sketchybar)
  [[ -x $yabai_bin ]] || formulae+=(asmvik/formulae/yabai)
  command -v jq >/dev/null || formulae+=(jq)  # the yabai helper scripts
  font_installed "SF Pro" || casks+=(font-sf-pro)
  font_installed "SF Mono" || casks+=(font-sf-mono)
  if (( ! ${#formulae[@]} && ! ${#casks[@]} )); then
    ok "lua, sketchybar, yabai, jq, SF Pro, SF Mono"
    return
  fi
  if (( ${#formulae[@]} )); then
    run brew install "${formulae[@]}" || die "brew install failed."
  fi
  if (( ${#casks[@]} )); then
    run brew install --cask "${casks[@]}" || die "brew install --cask failed."
  fi
  return 0
}

install_sbarlua() {
  section "SbarLua"
  if [[ -f $HOME/.local/share/sketchybar_lua/sketchybar.so ]]; then
    ok "installed"
    return
  fi
  local build_dir=${TMPDIR:-/tmp}
  build_dir=${build_dir%/}/SbarLua-$stamp
  run git clone --depth 1 https://github.com/FelixKratz/SbarLua.git "$build_dir" || die "Could not clone SbarLua."
  run make -s -C "$build_dir" install || die "Could not build SbarLua."
  run rm -rf "$build_dir"
}

install_optional_tools() {
  section "Optional tools"
  local missing=()
  command -v nowplaying-cli >/dev/null || missing+=(nowplaying-cli)
  command -v SwitchAudioSource >/dev/null || missing+=(switchaudio-osx)
  if (( ! ${#missing[@]} )); then
    ok "nowplaying-cli, SwitchAudioSource"
    return
  fi
  say "nowplaying-cli drives the media controls; switchaudio-osx lists and switches audio outputs."
  if ask "Install $(join_by ' and ' "${missing[@]}")?" y; then
    run brew install "${missing[@]}" || note "brew install failed; the bar works without them."
  fi
  return 0
}

link_yabai_config() {
  section "yabai configuration"
  local master=$config_dir/yabai/config/yabairc
  if [[ -L $yabai_config && $yabai_config -ef $master ]]; then
    ok "$yabai_config links to the repository copy"
    return
  fi
  if [[ -e $yabai_config || -L $yabai_config ]]; then
    note "$yabai_config is a separate file. This configuration keeps yabai's settings in $master and links yabai to it."
    if ! ask "Move your file to $yabai_config.backup-$stamp and link yabai to the repository copy?" y; then
      remember "yabai doesn't run this configuration's yabairc, so the spaces overlay misses window and space changes until $yabai_config links to $master."
      return
    fi
    run mv "$yabai_config" "$yabai_config.backup-$stamp" || die "Could not move $yabai_config."
    remember "Your previous yabairc is in $yabai_config.backup-$stamp; move any rules you still want into $master."
  fi
  run mkdir -p "${yabai_config%/*}" || die "Could not create ${yabai_config%/*}."
  run ln -s "$master" "$yabai_config" || die "Could not link $yabai_config."
  yabai_config_changed=1
}

configure_macos() {
  section "macOS settings"
  if [[ $(defaults read com.apple.spaces spans-displays 2>/dev/null) == 1 ]]; then
    note "\"Displays have separate Spaces\" is off; the overlay shows each display's own spaces."
    if ask "Turn it on? (takes effect after you log out and back in)" y; then
      run defaults write com.apple.spaces spans-displays -bool false
      remember "Log out and back in so \"Displays have separate Spaces\" takes effect."
    fi
  else
    ok "Displays have separate Spaces"
  fi

  if [[ $(defaults read com.apple.dock mru-spaces 2>/dev/null) != 0 ]]; then
    note "macOS reorders Spaces by recent use, which shuffles the numbered space cards."
    if ask "Keep Spaces in a fixed order?" y; then
      run defaults write com.apple.dock mru-spaces -bool false
      run killall Dock
    fi
  else
    ok "Spaces keep a fixed order"
  fi

  if [[ $(defaults read NSGlobalDomain _HIHideMenuBar 2>/dev/null) != 1 ]]; then
    note "The macOS menu bar always shows, so it covers SketchyBar."
    if ask "Hide it automatically? (takes effect after you log out and back in)" y; then
      run defaults write NSGlobalDomain _HIHideMenuBar -bool true
      remember "Log out and back in so the macOS menu bar hides."
    fi
  else
    ok "The macOS menu bar hides automatically"
  fi
}

print_sip_steps() {
  if [[ $(uname -m) == arm64 ]]; then
    cat <<'EOF'

    1. Shut down the Mac. Press and hold the power button until "Loading startup
       options" appears, click Options, then Continue.
    2. In the menu bar choose Utilities > Terminal and run:
         csrutil enable --without fs --without debug --without nvram
    3. Restart, then run install.sh again. It adds the -arm64e_preview_abi boot
       argument (one more restart) and sets up the rest.

EOF
  else
    cat <<'EOF'

    1. Restart the Mac and hold Command-R until the Apple logo appears.
    2. In the menu bar choose Utilities > Terminal and run:
         csrutil disable --with kext --with dtrace --with nvram --with basesystem
    3. Restart, then run install.sh again to set up the rest.

EOF
  fi
  say "  Details: $sip_guide"
}

# yabai loads its scripting addition as root; yabairc does that with sudo -n.
install_sudoers_entry() {
  if sudo -n -l "$yabai_bin" --load-sa >/dev/null 2>&1; then
    ok "sudo may run yabai --load-sa without a password"
    return 0
  fi
  local entry entry_file result
  entry="$(id -un) ALL=(root) NOPASSWD: sha256:$(shasum -a 256 "$yabai_bin" | cut -d' ' -f1) $yabai_bin --load-sa"
  say "yabai loads its scripting addition as root every time it starts. A sudoers"
  say "entry, pinned to this yabai binary's checksum, lets it do that without a"
  say "password. A yabai upgrade changes the checksum; run install.sh again then."
  ask "Install $sudoers_file? (asks for your password)" y || return 1
  entry_file=$(mktemp) || return 1
  printf '%s\n' "$entry" >"$entry_file"
  if ! /usr/sbin/visudo -cf "$entry_file" >/dev/null; then
    rm -f "$entry_file"
    note "The sudoers entry failed validation; nothing was installed."
    return 1
  fi
  run sudo install -m 0440 -o root -g wheel "$entry_file" "$sudoers_file"
  result=$?
  rm -f "$entry_file"
  return $result
}

set_rearrange_spaces() {
  local config_file=$1 value=$2 other=true
  [[ $value == true ]] && other=false
  run sed -i '' "s/rearrange_spaces = $other/rearrange_spaces = $value/" "$config_file"
}

configure_space_reordering() {
  section "Reorder spaces by dragging (optional)"
  local config_file=$repo_dir/helpers/spaces_overlay/config.lua default=n boot_args
  grep -q 'rearrange_spaces = true' "$config_file" 2>/dev/null && default=y
  say "With this on, dragging a space card onto another moves that space there. It"
  say "needs yabai's scripting addition (so does right-clicking a card to destroy its"
  say "space), which only loads with System Integrity Protection (SIP) partially"
  say "disabled. That weakens a macOS security layer; yabai explains the trade-off:"
  say "$sip_guide"
  if ! ask "Turn on reordering spaces by dragging?" $default; then
    [[ $default == y ]] && set_rearrange_spaces "$config_file" false
    ok "off"
    return
  fi

  if csrutil status 2>/dev/null | grep -q 'status: enabled'; then
    note "SIP is enabled on this Mac, so yabai can't load its scripting addition yet."
    ask "Show the steps to partially disable it?" y && print_sip_steps
    remember "Once SIP is partially disabled, run install.sh again to finish turning on space reordering."
    return
  fi

  if [[ $(uname -m) == arm64 ]] && ! nvram boot-args 2>/dev/null | grep -q -- '-arm64e_preview_abi'; then
    boot_args=$(nvram boot-args 2>/dev/null | cut -f2-)
    note "On Apple silicon the scripting addition also needs the boot argument -arm64e_preview_abi."
    if ask "Add it now? (asks for your password; takes effect after a restart)" y; then
      run sudo nvram "boot-args=${boot_args:+$boot_args }-arm64e_preview_abi" || die "Could not set boot-args."
      remember "Restart your Mac, then run install.sh again to finish turning on space reordering."
    else
      remember "Space reordering stays off until -arm64e_preview_abi is in your boot arguments."
    fi
    return
  fi

  if ! install_sudoers_entry; then
    remember "Space reordering stays off: yabai can't load its scripting addition without the sudoers entry."
    return
  fi
  if ! run sudo "$yabai_bin" --load-sa; then
    note "yabai could not load its scripting addition; space reordering stays off."
    return
  fi
  set_rearrange_spaces "$config_file" true
  scripting_addition_changed=1
  ok "on"
}

wait_for_yabai() {
  local attempt
  for (( attempt = 0; attempt < 20; attempt++ )); do
    "$yabai_bin" -m query --displays >/dev/null 2>&1 && return 0
    sleep 0.5
  done
  return 1
}

build_and_start() {
  section "Build and start"
  run make -C "$config_dir/helpers" || die "Building the native helpers failed."
  if launchctl print "gui/$UID/$overlay_service" >/dev/null 2>&1; then
    ok "spaces overlay service is loaded"
  else
    run make -C "$config_dir/helpers/spaces_overlay" install-service ||
      die "Installing the spaces overlay service failed."
  fi

  if ! pgrep -xq yabai; then
    run "$yabai_bin" --start-service || die "Could not start yabai."
    started_services=1
  elif (( yabai_config_changed || scripting_addition_changed )); then
    run "$yabai_bin" --restart-service || die "Could not restart yabai."
  fi
  if (( ! dry_run )) && ! wait_for_yabai; then
    remember "yabai isn't answering. Allow it in System Settings > Privacy & Security > Accessibility, then run: yabai --restart-service"
  fi

  if pgrep -xq sketchybar; then
    run sketchybar --reload || note "sketchybar --reload failed."
  else
    run brew services start sketchybar || die "Could not start SketchyBar."
    started_services=1
  fi
}

enable_desktop_shortcuts() {
  section "Mission Control desktop shortcuts"
  local hotkeys spaces count modifiers n missing=()
  hotkeys=$(defaults export com.apple.symbolichotkeys - 2>/dev/null | plutil -convert json -o - - 2>/dev/null) ||
    hotkeys='{}'
  spaces=$("$yabai_bin" -m query --spaces 2>/dev/null | jq length 2>/dev/null)
  [[ $spaces =~ ^[1-9][0-9]*$ ]] || spaces=9
  count=$(( spaces < 9 ? spaces : 9 ))
  for (( n = 1; n <= count; n++ )); do
    [[ $(jq -r --arg id $(( 117 + n )) '.AppleSymbolicHotKeys[$id].enabled // false' <<<"$hotkeys") == true ]] ||
      missing+=("$n")
  done
  if (( spaces > 9 )); then
    note "Desktops above 9 have no number key; give them a shortcut in System Settings > Keyboard > Keyboard Shortcuts > Mission Control if you use them."
  fi
  if (( ! ${#missing[@]} )); then
    ok "Switch to Desktop 1-$count is on"
    return
  fi

  # Match the modifier keys of the shortcuts that are already on; default Control.
  modifiers=$(jq -r '[range(118; 134) as $id | .AppleSymbolicHotKeys[$id | tostring]
    | select(.enabled == true) | .value.parameters[2]] | first // 262144' <<<"$hotkeys")
  say "Clicking the card of an empty space switches to it with Mission Control's"
  say "\"Switch to Desktop N\" shortcut, which is off for desktop $(join_by ', ' "${missing[@]}")."
  if ! ask "Turn it on for them as $(modifier_names "$modifiers")-<number>?" y; then
    remember "Clicking the card of an empty desktop $(join_by ', ' "${missing[@]}") won't switch to it until its Switch to Desktop shortcut is on."
    return
  fi
  for n in "${missing[@]}"; do
    run defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add $(( 117 + n )) \
      "<dict><key>enabled</key><true/><key>value</key><dict><key>parameters</key><array><integer>65535</integer><integer>${digit_keycodes[n - 1]}</integer><integer>$modifiers</integer></array><key>type</key><string>standard</string></dict></dict>"
  done
  run "$activate_settings" -u
}

review_permissions() {
  section "Permissions"
  say "macOS asks for these when each part first needs them:"
  say "- Accessibility: yabai (focusing windows) and SketchyBar (Switch to Desktop shortcuts)"
  say "- Screen Recording: SpacesOverlay (window previews; without it they show placeholders)"
  local default=n
  (( started_services )) && default=y
  if ask "Open Privacy & Security settings to check them?" $default; then
    run open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    run open "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
  fi
  return 0
}

summarize() {
  section "Done"
  if (( ! ${#pending[@]} )); then
    ok "Sketchybar-pP is set up."
    return
  fi
  say "Still to do:"
  local item
  for item in "${pending[@]}"; do say "- $item"; done
}

main() {
  check_platform
  install_command_line_tools
  install_homebrew
  place_configuration
  install_packages
  install_sbarlua
  install_optional_tools
  link_yabai_config
  configure_macos
  configure_space_reordering
  build_and_start
  enable_desktop_shortcuts
  review_permissions
  summarize
}

# Sourcing the file (for tests) defines the steps without running them.
is_sourced() {
  if [ -n "${ZSH_VERSION:-}" ]; then
    [[ $ZSH_EVAL_CONTEXT == *:file* ]]
  else
    [[ -n ${BASH_SOURCE[0]:-} && ${BASH_SOURCE[0]} != "$0" ]]
  fi
}
is_sourced || main
