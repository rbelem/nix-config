# ClamAV — open-source antivirus engine, CLI only (no GUI frontend).
{
  # clamd: resident scanner holding the full signature database (~1 GiB) in
  # memory, mostly swapped out on this laptop, to serve on-access scans and
  # on-demand scans over a local socket. Neither is used — scans run by hand
  # with `clamscan` — so the daemon should not stay alive. Leaving it off
  # also drops clamav-daemon.service and clamav-daemon.socket.
  services.clamav.daemon.enable = false;

  # freshclam: systemd timer that refreshes virus signatures hourly, so a
  # manual `clamscan` stays useful. The NixOS module also puts
  # `clamscan` / `clamdscan` on PATH for us because the updater is enabled.
  services.clamav.updater.enable = true;
}
