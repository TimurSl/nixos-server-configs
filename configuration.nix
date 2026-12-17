{...}: {
  imports = [
    ./system
    ./services
    ./secrets
  ];

  services.memeGallery = {
    enable = true;
  };
}
