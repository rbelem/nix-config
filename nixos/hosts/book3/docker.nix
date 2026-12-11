# Docker — off. This machine runs no containers and installs no
# `docker` CLI (no caller in this repo, in ~/.local/share/opencode scripts,
# or in the user's shell config).
#
# nixarchy turns rootless Docker *on* by default: its NixOS module sets
# virtualisation.docker.rootless.enable = lib.mkDefault
# (!config.virtualisation.docker.enable), and docker.enable is the nixpkgs
# default (false) — so rootless Docker would otherwise be enabled (and the
# docker CLI installed) with no daemon we intend to use. A plain
# (non-mkDefault) assignment here overrides nixarchy's mkDefault.
{
  virtualisation.docker.rootless.enable = false;

  # nixarchy also declares systemd.user.services.docker.unitConfig.ConditionUser
  # under lib.mkIf rootless.enable. With rootless.enable now false that
  # mkIf-ed definition still leaves the `docker` user unit instantiated —
  # an empty service with no ExecStart=, which switch-to-configuration refuses
  # to start ("bad unit file setting"). Disable the stray unit explicitly.
  systemd.user.services.docker.enable = false;
}
