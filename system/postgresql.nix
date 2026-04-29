{lib, ... }:
{
  services.postgresql = {
    enableTCPIP = true;
    settings.listen_addresses = lib.mkForce "127.0.0.1";
    authentication = ''
      local all all peer
      host all all 127.0.0.1/32 md5
      host all all ::1/128 md5

      host all all 100.64.0.0/10 reject

      # Docker bridge networks
      host all all 172.16.0.0/12 md5
    '';
  };
}
