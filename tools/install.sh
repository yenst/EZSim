#!/usr/bin/env bash
set -eu
project="$(cd "$(dirname "$0")/.." && pwd)"
addons="${1:-$HOME/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns}"
test -d "$addons"
ln -sT "$project" "$addons/EZSim"
