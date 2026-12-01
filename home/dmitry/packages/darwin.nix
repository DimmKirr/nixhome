# macOS-only Nix packages
{
  pkgs,
  pkgsUnstable,
  pkgsEdge,
  ...
}:
with pkgs; [
  # Wine and Winetricks come from homebrew.nix; this adds the WebView2 verb.
  (callPackage ../../../pkgs/winetricks-webview2 { })
  # mas # managed by homebrew (nix-darwin auto-installs via brew when masApps is non-empty)
  google-fonts
  defaultbrowser
  raycast
  hidden-bar # Menu bar icon hider (replaces Bartender)
  # ext4fuse — removed from nixpkgs (unmaintained, depends on fuse2, removed 2026-08-12)
  cocoapods
  fastlane
  # xquartz  # Using homebrew cask instead - nix build fails on 25.11
  # karabiner-elements  # Using homebrew - nix can't register app bundles with macOS properly

  docker-client
  docker-credential-helpers
  libvirt
  swtpm

  keepassxc
  seclists     # Large wordlist package - only on darwin, too big for devbox
] ++ (with pkgsUnstable; [
  discord
  jetbrains-toolbox
  tart
  # Stock edge QEMU (11.1.2+, binary cache)
  pkgsEdge.qemu
  # qemu-user: Linux-only (emulates Linux syscalls); use inside colima/lima VM instead
  lima
  krunkit  # Alternative colima VM backend: GPU passthrough + memory reclaim. Use manually: colima start --profile gpu --vm-type krunkit
  monitorcontrol
  betterdisplay
#  zoom-us # Disabled b/c of issues with permissions (doesn't recognize them, likely b/c of symlinks)
])
