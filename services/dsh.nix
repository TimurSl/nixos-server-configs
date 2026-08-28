# Deployment-specific configuration for the standalone awesome-nixos-dsh module.
#
# Service lifecycle, loopback listener, hardening, and declarative profile
# materialization are owned by the imported flake module. This host owns only
# its private WireGuard edge; plugins stay empty until reviewed packages are
# added declaratively.
{...}: {
  services.deepseek-harness = {
    enable = true;
    plugins = [];

    wireguardProxy = {
      enable = true;
      interface = "wg0";
      listenAddress = "10.77.0.1";
      port = 3080;
      authority = "10.77.0.1:3080";
      allowedSourceCidrs = ["10.77.0.0/24"];
    };
  };
}
