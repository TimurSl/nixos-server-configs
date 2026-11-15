{...}: {
  imports = [
    ./hardware.nix
    ./boot.nix
    ./network.nix
    ./wireguard.nix
    ./time-locale.nix
    ./users.nix
    ./packages.nix
    ./nix.nix
    ./ssh.nix
    ./state.nix
    ./aliases.nix
    ./ftp.nix
    ./services-enabled.nix
    ./firewall.nix
    ./postgresql.nix
    ./acme.nix
    ./nixld.nix
    ./patchouli.nix
    ./shell.nix
    #    ./marisa.nix
    #    ./lore.nix
  ];
}
