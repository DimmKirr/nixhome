# Cross-platform packages (works on both macOS and Linux including aarch64-linux)
{
  pkgs,
  pkgsUnstable,
  pkgsEdge,
  pkgsLegacy,
  ...
}:
let
  # Stable channel packages
  stable = with pkgs; [
    coreutils
    findutils
    tree
    unzip
    cabextract
    wget
    zstd
    nixd
    ripgrep
    htop
    # watch — moved to linux.nix (procps, linux-only)
    gnutar
    tmux
    direnv
    nixfmt
    treefmt
    awscli2
    dive
    docker-compose
    gvproxy
    xz
    kubectl
    k6
    git
    git-filter-repo
    git-lfs
    git-secrets
    lazygit
    # mc is managed via programs.mc in home/programs/mc.nix
    pkgsLegacy.python2  # EOL, removed from nixpkgs 26.05; pinned to 24.11

    kubernetes-helm

    curl
    ets

    asciinema
    termtosvg
    agg

    # fonts
    noto-fonts-color-emoji
    cantarell-fonts
    source-code-pro
    gentium
    paratype-pt-sans
    literata

    inetutils

    # Java
    openjdk

    # Go
    go
    cobra-cli

    # Zig
    zig
    zls

    nil

    # Kubernetes
    kubent
    kubepug
    kube-capacity

    # qemu  # removed: conflicts with androidsdk's bundled qemu-img
    android-tools
    scrcpy
    spice
    freerdp
    virt-viewer

    vscode
    gh

    qrencode

    pandoc
    tectonic
    poppler-utils

    powershell

    # localstack # commented out while python-jose is vulnerable: https://github.com/advisories/GHSA-7jv8-hwmh-86qc
    aria2
    # agg, asciinema — duplicates, already listed above (lines 48-50)
    termsvg

    terraform-docs

    gdu
    dua
    dust
    yamllint
    yq-go
    nmap
    netcat-gnu
    fzf
    vifm
    yazi
    lf
    mitmproxy
    gitleaks

    # Yubikey support
    libfido2
    yubikey-manager
    yubikey-personalization
    openssh  # OpenSSH with FIDO2 support

    alejandra
    pkg-config
    autoconf
    autogen
    automake
    libtool
    postgresql
    mariadb.client
    gdbm

    # Build dependencies
    openssl
    zlib
    libusb1
    cmake
    gnumake
    ijhttp
    hurl
    fswatch
    home-assistant-cli
    shfmt
    ffmpeg
    mpv
    tmuxp
    aws-vault
    graphviz
    fribidi
    libraqm

    # Mobile UI testing
    maestro
    imagemagick
    # syslinux is x86-only; wimlib's build references it on Linux.
    # Override to null on non-x86 so the package still builds.
    (if pkgs.stdenv.hostPlatform.isx86
      then wimlib
      else (wimlib.override { syslinux = null; }))
    osslsigncode
  ];

  # Unstable channel packages
  unstable = with pkgsUnstable; [
    pre-commit # Uses the cached Darwin .NET VMR for its build-time tests.
    # jetbrains-toolbox: darwin.nix (Linux tarball for the pinned version is gone from the JetBrains CDN)
    vhs
    yt-dlp
    k9s
    t-rec
    goreleaser
    hcloud
    newman
    jira-cli-go
    secp256k1

    ffuf

    air
    expect
    hugo
    openai-whisper

    iodine
    postman
    drawio

    # vagrant — moved to homebrew (darwin) / linux.nix; libguestfs dep broken in nixpkgs 26.05
    packer
    # audacity — moved to homebrew cask (4.0.0 fails to build on macOS via nix)

    # tart — moved to darwin.nix (macOS-only)
    wireguard-tools
    opencode
    cloudflared
    pipx

    google-cloud-sdk  # gcloud CLI including gcloud run
    google-cloud-sql-proxy

#    codex # using brew for now as nix version needs an overlay for a newer version
    #lmstudio using native macos install for now.
  ];

  # Edge channel packages (nixpkgs master)
  edge = with pkgsEdge; [
    # seclists  # Moved to darwin.nix - too large for devbox container
    # libngspice  # Conflicts with ngspice from other dependencies
    claude-code
    go-task
    opencommit
    cliamp # Terminal Winamp - retro terminal music player
    obsidian # edge for newer releases (stable lags; macOS spellcheck bug forum#107878)
  ];
  # Local script: per-session tmux snapshot tool (replaces bash tmuxsave pipeline).
  # Tests live next to the script: home/scripts/tmux/snapshot/test_snapshot.py
  # flakeIgnore: skip all cosmetic pep8 (E*) and pep8-warnings (W*); pyflakes (F*) still runs.
  tmux-snapshot = pkgs.writers.writePython3Bin "tmux-snapshot" {
    flakeIgnore = [ "E" "W" ];
  } (
    builtins.readFile ../../scripts/tmux/snapshot/snapshot.py
  );
in
stable ++ unstable ++ edge ++ [ tmux-snapshot ]
