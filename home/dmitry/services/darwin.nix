# macOS-specific home-manager settings
{ config, lib, pkgs, pkgsUnstable, ... }: lib.mkIf pkgs.stdenv.isDarwin {

  # --- Colima: container runtime (Docker via lightweight VM) ---
  # Using krunkit (libkrun) backend for dynamic RAM reclaim + GPU passthrough.
  # Tradeoffs vs vz: no Rosetta (x86_64 falls back to slow qemu-user), 9P mounts
  # instead of virtiofs (slower I/O), no K3s support.
  services.colima = {
    enable = true;
    package = pkgsUnstable.colima;
    profiles.default = {
      isActive = true;
      isService = true;
      setDockerHost = true;
      settings = {
        cpu = 10;
        memory = 16;
        rootDisk = 120; # krunkit bug: secondary `disk` unmounts on restart (#1614)
        runtime = "docker";
        vmType = "krunkit";
        mounts = [
          { location = "/Users"; writable = true; }
          { location = "/Volumes"; writable = true; }
          # /tmp itself is a reserved guest path in lima; /private/tmp is the
          # real directory behind macOS's /tmp symlink
          { location = "/private/tmp"; writable = true; }
          { location = "/var/folders"; writable = true; }
        ];
        provision = [
          {
            mode = "system";
            script = ''
              #!/bin/bash
              set -eu
              if [ ! -f /swapfile ]; then
                fallocate -l 8G /swapfile
                chmod 600 /swapfile
                mkswap /swapfile
              fi
              swapon /swapfile 2>/dev/null || true

              # Bias toward reclaiming file cache over anonymous pages so freed
              # pages become reportable to libkrun's memory reclaim sooner.
              sysctl -w vm.swappiness=10

              # --- Balloon reclaim timer ---
              # libkrun's balloon only reclaims free 2 MiB blocks, but Linux
              # holds freed pages as file cache and fragments prevent reporting.
              # This timer evicts cold cache via cgroup memory.reclaim (LRU-aware,
              # keeps hot pages Docker containers need) and compacts memory so the
              # balloon can return pages to macOS. Without it the host footprint
              # creeps from ~16G back toward ~28G over hours.
              # Ref: agentbox#125, foreman#200, libkrun/krunkit#121.
              install -d /opt/balloon-reclaim
              cat > /opt/balloon-reclaim/reclaim.sh <<'SCRIPT'
              #!/bin/bash
              # Reclaim cold page cache via cgroup v2 memory.reclaim (kernel 5.19+).
              # Keeps 512M of cache warm; evicts the rest via LRU ordering.
              # Then compact memory so freed pages coalesce into 2 MiB blocks
              # the balloon can report to macOS.
              FLOOR=$((512 * 1024 * 1024))  # keep 512M cache
              CACHED=$(awk '/^Cached:/{print $2}' /proc/meminfo)
              CACHED_BYTES=$((CACHED * 1024))
              if [ "$CACHED_BYTES" -gt "$FLOOR" ]; then
                RECLAIM=$((CACHED_BYTES - FLOOR))
                echo "''${RECLAIM} swappiness=0" > /sys/fs/cgroup/memory.reclaim 2>/dev/null \
                  || echo 1 > /proc/sys/vm/drop_caches  # fallback if memory.reclaim unavailable
              fi
              echo 1 > /proc/sys/vm/compact_memory
              SCRIPT
              chmod +x /opt/balloon-reclaim/reclaim.sh

              printf '%s\n' \
                '[Unit]' \
                'Description=Evict cold page cache and compact memory for balloon reclaim' \
                "" \
                '[Service]' \
                'Type=oneshot' \
                'ExecStart=/opt/balloon-reclaim/reclaim.sh' \
                > /etc/systemd/system/balloon-reclaim.service

              printf '%s\n' \
                '[Unit]' \
                'Description=Periodic balloon reclaim (evict cold cache + compact)' \
                "" \
                '[Timer]' \
                'OnBootSec=2min' \
                'OnUnitActiveSec=5min' \
                'AccuracySec=1min' \
                "" \
                '[Install]' \
                'WantedBy=timers.target' \
                > /etc/systemd/system/balloon-reclaim.timer

              # Aggressive dentry/inode cache reclaim reduces baseline cache bloat
              sysctl -w vm.vfs_cache_pressure=200

              systemctl daemon-reload
              systemctl enable --now balloon-reclaim.timer

              # --- GPU: CDI spec for virtio-gpu DRI devices ---
              # krunkit VMs expose /dev/dri/card0 + renderD128 via virtio-gpu.
              # Docker needs --device or a CDI reference to pass them into
              # containers. This CDI spec lets containers request the GPU with:
              #   docker run --device virtio/gpu=all ...
              # The cell CLI should pass this automatically for krunkit VMs.
              if [ -d /dev/dri ]; then
                mkdir -p /etc/cdi
                printf '%s\n' \
                  '{' \
                  '  "cdiVersion": "0.6.0",' \
                  '  "kind": "virtio/gpu",' \
                  '  "devices": [{' \
                  '    "name": "all",' \
                  '    "containerEdits": {' \
                  '      "deviceNodes": [' \
                  '        { "path": "/dev/dri/card0", "type": "c", "major": 226, "minor": 0, "fileMode": 438 },' \
                  '        { "path": "/dev/dri/renderD128", "type": "c", "major": 226, "minor": 128, "fileMode": 438 }' \
                  '      ]' \
                  '    }' \
                  '  }],' \
                  '  "containerEdits": {}' \
                  '}' \
                  > /etc/cdi/virtio-gpu.json
                systemctl restart docker
              fi
            '';
          }
        ];
      };
    };
  };

  # The home-manager colima module gives the launchd agent a nix-only PATH.
  # Add krunkit (VM backend) and macOS system dirs that colima shells out to
  # (/usr/sbin/system_profiler, /usr/bin/pgrep, etc.).
  launchd.agents = let
    c = config.services.colima;
    modulePath = lib.makeBinPath [
      c.package
      c.perlPackage
      c.dockerPackage
      c.sshPackage
      c.coreutilsPackage
      c.curlPackage
      c.bashPackage
      c.kubectlPackage
      pkgsUnstable.krunkit
      pkgs.darwin.DarwinTools
    ];
  in {
    colima-default.config.EnvironmentVariables.PATH =
      lib.mkForce "${modulePath}:/usr/sbin:/usr/bin:/bin:/sbin";

    # --- Sleepwatcher: stop Colima on sleep, restart on wake ---
    # sleepwatcher is installed via Homebrew (brews list). It monitors macOS
    # power events and runs ~/.sleep / ~/.wakeup scripts. This prevents
    # Colima's VM from consuming CPU while the lid is closed.
    sleepwatcher = {
      enable = true;
      config = {
        Label = "de.bernhard-baehr.sleepwatcher";
        ProgramArguments = [
          "/opt/homebrew/sbin/sleepwatcher"
          "-V"
          "-s" "${config.home.homeDirectory}/.sleep"
          "-w" "${config.home.homeDirectory}/.wakeup"
        ];
        RunAtLoad = true;
        KeepAlive = true;
      };
    };

    raycast = {
      enable = true;
      config = {
        Label = "com.raycast.launch";
        ProgramArguments = [ "${pkgs.raycast}/Applications/Raycast.app/Contents/Library/RaycastLauncher" ];
        RunAtLoad = true;
        KeepAlive = true;
      };
    };

    hidden-bar = {
      enable = true;
      config = {
        Label = "com.dwarvesv.minimalbar.launch";
        ProgramArguments = [ "${pkgs.hidden-bar}/Applications/Hidden Bar.app/Contents/MacOS/Hidden Bar" ];
        RunAtLoad = true;
        KeepAlive = true;
      };
    };

    libvirtd = {
      enable = true;
      config = {
        Label = "org.libvirt.libvirtd";
        ProgramArguments = [
          "${pkgs.libvirt}/bin/libvirtd"
          "--listen"
          "--config" "${config.home.homeDirectory}/.config/libvirt/libvirtd.conf"
        ];
        RunAtLoad = true;
        KeepAlive = true;
      };
    };
  };

  # ~/.sleep — executed by sleepwatcher before macOS goes to sleep
  home.file.".sleep" = {
    executable = true;
    text = ''
      #!/bin/bash
      # Stop Colima VM before sleep to prevent CPU drain and clock drift on wake.
      # The launchd-managed colima service (KeepAlive) would restart it, so we
      # unload the agent first, then stop the VM.
      COLIMA=/opt/homebrew/bin/colima
      if command -v ${config.home.homeDirectory}/.nix-profile/bin/colima &>/dev/null; then
        COLIMA=${config.home.homeDirectory}/.nix-profile/bin/colima
      fi
      launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/org.nix-community.home.colima-default.plist 2>/dev/null || true
      "$COLIMA" stop 2>/dev/null || true
      logger -t sleepwatcher "colima stopped for sleep"
    '';
  };

  # ~/.wakeup — executed by sleepwatcher after macOS wakes up
  home.file.".wakeup" = {
    executable = true;
    text = ''
      #!/bin/bash
      # Restart Colima after wake. Re-bootstrap the launchd agent so it
      # resumes its KeepAlive lifecycle.
      sleep 5  # let networking and disk settle
      launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/org.nix-community.home.colima-default.plist 2>/dev/null || true
      logger -t sleepwatcher "colima restarted after wake"
    '';
  };

  # Hidden Bar preferences (launchd handles autostart, so isAutoStart stays off)
  targets.darwin.defaults."com.dwarvesv.minimalbar" = {
    isAutoStart = false;
    isAutoHide = true;
  };

  home.file.".config/libvirt/libvirtd.conf".text = ''
    listen_tcp = 1
    listen_tls = 0
    listen_addr = "0.0.0.0"
    auth_tcp = "none"
  '';
}
