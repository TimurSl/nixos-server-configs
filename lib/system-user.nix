{lib}: {
  mkSystemUser = name: attrs:
    {
      isSystemUser = true;
      group = name;
      home = "/var/lib/${name}";
      createHome = true;
    }
    // attrs;

  mkSystemGroup = name: {};
}
