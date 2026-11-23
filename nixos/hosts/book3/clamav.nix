# ClamAV — open-source antivirus engine, CLI only (no GUI frontend).
{
  # clamd: resident scanner exposed on a local socket, so `clamdscan` can
  # reuse the loaded signature database instead of reloading it every scan.
  services.clamav.daemon.enable = true;

  # freshclam: systemd timer that refreshes virus signatures hourly and on
  # boot. The NixOS module also puts `clamscan` / `clamdscan` on PATH for us
  # as soon as either ClamAV service is enabled.
  services.clamav.updater.enable = true;
}
