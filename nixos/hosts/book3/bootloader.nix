{ config, pkgs, ... }: {
  boot = {
    loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
      timeout = 1;
    };

    extraModulePackages = with config.boot.kernelPackages; [
      v4l2loopback
    ];
    kernelModules = [
      "v4l2loopback"
      "snd-aloop"
      "xe"
    ];

    extraModprobeConfig = ''
      options v4l2loopback video_nr=42 exclusive_caps=1 max_width=4096 max_height=4096 card_label="Virtual Webcam"
      options iwlwifi power_save=1
    '';

    kernelPackages = pkgs.linuxPackages_latest;
    # Hibernate resume: the swap lives in /swap/swapfile on the btrfs root,
    # so the kernel needs both resume= (boot.resumeDevice) and resume_offset
    # (physical extent start, from `btrfs inspect-internal map-swapfile`).
    # Without these the kernel can never find a hibernation image and every
    # power-on after hibernate is a cold boot that silently drops the session.
    resumeDevice = "/dev/disk/by-uuid/93ef5a4d-6ffb-49b0-8dc3-307105961945";

    kernelParams = [
      "quiet"
      "splash"
      "rd.systemd.show_status=false"
      "rd.udev.log_level=3"
      "udev.log_priority=3"
      "boot.shell_on_fail"
      # Backlight control for Samsung Galaxy Book
      "acpi_backlight=native"
      # Intel GPU power saving
      "i915.enable_fbc=1"
      "i915.enable_psr=1"
      "i915.enable_dc=2"
      # SOF audio DSP power saving
      "snd-sof-pci.power_save=1"
      # Suspend mode: s2idle (freeze) for Samsung Galaxy Book
      # Try "mem_sleep_default=deep" if S3 is supported
      "mem_sleep_default=s2idle"
      # Hibernate resume offset for /swap/swapfile (btrfs); see resumeDevice above
      "resume_offset=6224296"
    ];
    kernel.sysctl = {
      "vm.swappiness" = 1;
      # Kernel hardening
      "kernel.kptr_restrict" = 2;
      "kernel.dmesg_restrict" = 1;
      "net.ipv4.conf.all.rp_filter" = 1;
      "net.ipv4.tcp_syncookies" = 1;
    };

    consoleLogLevel = 0;
    plymouth.enable = true;
    # The splash theme nixarchy ships (theme directory still called
    # "omarchy"; its module default-deferres theme and themePackages onto its
    # own package). Revert to the NixOS default with
    # `plymouth.theme = "bgrt"`: the initrd copies only the named theme, so
    # the packaged one then costs no boot time.
    plymouth.theme = "omarchy";
    # Scripted initrd no longer exists; systemd initrd (and its plymouth
    # unlock screen) is now the only mode in NixOS 26.11
  };

  #zramSwap.enable = true;

  # Dynamic power profiles (integrates with KDE Power Management)
  services.power-profiles-daemon.enable = true;
}
