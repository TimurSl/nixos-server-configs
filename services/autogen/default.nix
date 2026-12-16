# Managed by nix-autodeploy: imports every generated app in this directory.
# Add `./services/autogen` to your imports once; `nix-autodeploy deploy` takes care of the rest.
{ lib, ... }:

let
  here = ./.;
  entries = lib.filterAttrs (n: t: t == "regular" && lib.hasSuffix ".nix" n && n != "default.nix") (builtins.readDir here);
in
{
  imports = map (n: here + "/${n}") (builtins.attrNames entries);
  options.autodeploy._autogenIndex = lib.mkOption {
    type = lib.types.bool;
    default = true;
    internal = true;
    description = "Marker that services/autogen is imported (used by nix-autodeploy's checks).";
  };
}
