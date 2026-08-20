{
  config,
  lib,
  pkgs,
  ...
}: {
  # The application, user, state directories, systemd unit, and runtime
  # hardening come from the standalone dsh-flakes NixOS module. Harness is
  # deliberately bound to the WireGuard address: it has no public-domain edge.
  services.deepseek-harness = {
    enable = true;
    host = "10.77.0.1";
    trustedHosts = ["10.77.0.1:3080"];
  };

  # pnpm resolves git-hosted plugin dependencies by spawning the external
  # git executable. The standalone module's minimal service PATH contains
  # Node/dsh utilities but not git, which surfaces as spawn git ENOENT.
  # Keep plugin installation in the service profile and extend, rather than
  # replace, the module-provided PATH.
  systemd.services.deepseek-harness.path = [pkgs.git];
}
