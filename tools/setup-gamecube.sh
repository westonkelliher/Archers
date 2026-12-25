#!/bin/bash
# One-time: udev access for the GameCube adapter + build the uinput driver.
set -e
cd "$(dirname "$0")"
sudo cp 51-gamecube-adapter.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules && sudo udevadm trigger
if [ ! -x bin/wii-u-gc-adapter ]; then
  sudo apt-get install -y libusb-1.0-0-dev libudev-dev
  tmp=$(mktemp -d)
  git clone --depth 1 https://github.com/ToadKing/wii-u-gc-adapter "$tmp"
  make -C "$tmp"
  mkdir -p bin && cp "$tmp/wii-u-gc-adapter" bin/
fi
echo "ok - replug the adapter"
