#!/bin/zsh
set -u

LABEL="com.codex.pet-energy-bars"
if launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1; then
  echo "Codex Pet Energy Bars is running."
else
  echo "Codex Pet Energy Bars is not running. Run the repository install script."
fi
