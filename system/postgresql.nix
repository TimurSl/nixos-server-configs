{ ... }:
{
  services.postgresql = {
    enableTCPIP = true;
    settings.listen_addresses = "*";
    authentication = ''
      local all all peer
      host all all 127.0.0.1/32 md5
      host all all ::1/128 md5

      # Docker bridge networks
      host all all 172.16.0.0/12 md5
    '';
  };
}
