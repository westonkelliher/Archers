#!/bin/bash
# Run Archers locally with GameCube controllers (USB adapter in Wii U/Switch mode).
#   ./play.sh            adapter read by wii-u-gc-adapter (tools/bin), 1 joypad per port
#   ./play.sh --sdl      skip that driver; let Godot's built-in SDL driver read the adapter
# One-time setup (already done on pop-os): tools/setup-gamecube.sh
cd "$(dirname "$0")"
if [ "$1" = "--sdl" ]; then
  shift
  export SDL_JOYSTICK_HIDAPI=1 SDL_JOYSTICK_HIDAPI_GAMECUBE=1
else
  export SDL_JOYSTICK_HIDAPI_GAMECUBE=0
  if ! pgrep -f tools/bin/wii-u-gc-adapter >/dev/null; then
    tools/bin/wii-u-gc-adapter >/tmp/archers-gc-adapter.log 2>&1 &
    trap "kill $! 2>/dev/null" EXIT
  fi
fi
godot --path . "$@"
