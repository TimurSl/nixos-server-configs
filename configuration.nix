{...}: {
  imports = [
    ./system
    ./services
    ./services/autogen # приложения из nix-autodeploy
    ./secrets
  ];

  services.memeGallery = {
    enable = true;
  };
}
