# Hex — local-first voice dictation background service.
#
# Upstream's packaging/hex.service, adapted for NixOS home-manager: the
# binary comes from the flake's hex package rather than /usr/bin, and the
# unit is tied to the graphical session so it starts with the desktop and
# gets DISPLAY/WAYLAND_DISPLAY from the session environment.
{ pkgs, ... }:
{
  home-manager.users.rodrigo.systemd.user.services.hex = {
    Unit = {
      Description = "Hex background dictation";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      StartLimitIntervalSec = 60;
      StartLimitBurst = 5;
    };
    Service = {
      Type = "notify";
      NotifyAccess = "main";
      ExecStart = "${pkgs.hex}/bin/hex service";
      EnvironmentFile = "-%h/.local/share/hex/session.env";
      Restart = "on-failure";
      RestartSec = 3;
      TimeoutStopSec = 30;
      UMask = "0077";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
