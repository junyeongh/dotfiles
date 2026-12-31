{ pkgs, pkgs-unstable, ... }:

# https://search.nixos.org/packages
(with pkgs; [ ])
++ (with pkgs-unstable; [
  dotter
  exiftool
  fnm
  neovim
  resvg
  tmux
  unzip

  # nix related
  nil
  nixd
  nixfmt

  # monitoring tools
  btop
  ctop
  iftop
  iotop

  strace
  ltrace

  # networking tools
  ethtool

  # system tools
  lsof # list open files
  pciutils # lspci
  usbutils # lsusb
])
