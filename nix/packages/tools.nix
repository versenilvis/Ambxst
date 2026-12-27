# System tools and utilities
{ pkgs }:

with pkgs; [
  brightnessctl
  ddcutil
  fontconfig
  glib
  grim
  imagemagick
  jq
  litellm
  libnotify
  matugen
  (python3.withPackages (ps: [ ps.pygobject3 ]))
  libical
  power-profiles-daemon
  slurp
  sqlite
  upower
  wl-clip-persist
  wl-clipboard
  wlsunset
  wtype
  zbar
  zenity
  inetutils
  adw-gtk3
]
