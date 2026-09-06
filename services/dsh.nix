# Deployment-specific configuration for the standalone awesome-nixos-dsh module.
#
# Service lifecycle, loopback listener, hardening, and declarative profile
# materialization are owned by the imported flake module. This host selects
# the full, pinned legacy plugin catalogue and keeps its private WireGuard edge.
{
  awesome-nixos-dsh,
  pkgs,
  ...
}: {
  services.deepseek-harness = {
    enable = true;
    plugins = awesome-nixos-dsh.legacyPlugins.${pkgs.stdenv.hostPlatform.system}.all;

    wireguardProxy = {
      enable = true;
      interface = "wg0";
      listenAddress = "10.77.0.1";
      port = 3080;
      authority = "10.77.0.1:3080";
      allowedSourceCidrs = ["10.77.0.0/24"];
    };
  };

  # pnpm resolves git-hosted plugin dependencies by spawning the external
  # git executable. Extend, rather than replace, the module-provided PATH.
  systemd.services.deepseek-harness.path = [pkgs.git pkgs.gh];
}
