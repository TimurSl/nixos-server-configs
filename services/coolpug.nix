{ ... }:
{
  services.postgresql = {
    ensureDatabases = [ "coolpug" ];
    ensureUsers = [
      {
        name = "coolpug";
        ensureDBOwnership = true;
      }
    ];
  };
}
