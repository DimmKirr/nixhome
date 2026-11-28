# Linux-only packages
{
  pkgs,
  pkgsEdge,
  ...
}:
with pkgs; [
  # Clipboard utilities
  xclip          # X11 clipboard
  wl-clipboard   # Wayland clipboard
  xdg-utils      # Default apps and desktop integration

  watch          # procps — linux-only (moved from common.nix)

  # System utilities
  rofi           # App launcher (like raycast)
  ddcutil        # Monitor control

  # Remote desktop
  tigervnc       # vncviewer (broken on darwin)

  # Virtualization
  # Stock edge QEMU (11.1.2+, binary cache)
  pkgsEdge.qemu
  pkgsEdge.qemu-user  # qemu-x86_64: run x86_64 Linux binaries on aarch64

  # Additional Linux tools
  alsa-utils     # Audio control
  pciutils       # lspci
  usbutils       # lsusb
]
