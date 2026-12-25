#!/bin/bash
# Run Archers locally with GameCube controllers (USB adapter in Wii U/Switch mode).
#   ./play.sh            adapter read by wii-u-gc-adapter (one instance only), 1 joypad per port
#   ./play.sh --sdl      skip that driver; let Godot's built-in SDL driver read the adapter
# One-time setup (already done on pop-os): tools/setup-gamecube.sh
cd "$(dirname "$0")"
if [ "$1" = "--sdl" ]; then
  shift
  export SDL_JOYSTICK_HIDAPI=1 SDL_JOYSTICK_HIDAPI_GAMECUBE=1
else
  export SDL_JOYSTICK_HIDAPI_GAMECUBE=0
  # Exactly one driver may own the adapter: reuse any that is already running
  # (e.g. the one SumoSoccer's play.sh starts); two of them double every pad.
  if ! pgrep -f wii-u-gc-adapter >/dev/null; then
    tools/bin/wii-u-gc-adapter >/tmp/archers-gc-adapter.log 2>&1 &
    trap "kill $! 2>/dev/null" EXIT
    sleep 1
  fi
fi
# Same button map SumoSoccer uses for the driver's virtual pads.
export SDL_GAMECONTROLLERCONFIG="0300000057696920552047616d654300,Wii U GameCube Adapter Port 1,platform:Linux,x:b3,a:b0,b:b1,y:b2,start:b7,dpleft:b10,dpdown:b9,dpright:b11,dpup:b8,lefttrigger:a2,rightshoulder:b6,righttrigger:a5,leftx:a0,lefty:a1,rightx:a3,righty:a4,"
godot --path . "$@"
