{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.memeGallery;
  publicDirectory = "${cfg.library}/public";
  privateDirectory = "${cfg.library}/private";
  mediaDirectory = cfg.mediaDirectory;

  galleryGenerator = pkgs.writeShellApplication {
    name = "meme-gallery";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.imagemagick
      pkgs.python3
    ];
    text = ''
      set -euo pipefail

      public_directory=${lib.escapeShellArg publicDirectory}
      gallery_directory=${lib.escapeShellArg cfg.galleryDirectory}
      media_directory=${lib.escapeShellArg mediaDirectory}
      page_size=${toString cfg.pageSize}

      install -d -m 0755 "$gallery_directory"
      install -d -m 0750 -o root -g nginx "$media_directory"
      temporary_directory="$(mktemp -d "$gallery_directory.XXXXXX")"
      cleanup() {
        rm -rf -- "$temporary_directory"
      }
      trap cleanup EXIT

      # FTP clients may create files with restrictive modes or the FTP user's
      # primary group. The public tree is deliberately normalized before nginx
      # serves it: the FTP user owns it, nginx is the read-only group.
      if [ -d "$public_directory" ]; then
        chown -R -- memes:nginx "$public_directory"
        find "$public_directory" -type d -exec chmod 0750 {} +
        find "$public_directory" -type f -exec chmod 0750 {} +
      fi

      python3 - "$public_directory" "$gallery_directory" "$media_directory" "$page_size" "$temporary_directory" <<'PY'
      import html
      import os
      import grp
      import subprocess
      import sys
      from pathlib import Path
      from urllib.parse import quote

      public_directory = Path(sys.argv[1])
      gallery_directory = Path(sys.argv[2])
      media_directory = Path(sys.argv[3])
      page_size = int(sys.argv[4])
      temporary_directory = Path(sys.argv[5])
      nginx_gid = grp.getgrnam("nginx").gr_gid

      image_extensions = {
          ".avif", ".bmp", ".gif", ".heic", ".heif", ".jpeg", ".jfif",
          ".jpg", ".jxl", ".png", ".svg", ".tif", ".tiff", ".webp"
      }

      files = []
      if public_directory.exists():
          for path in public_directory.rglob("*"):
              if not path.is_file() or path.is_symlink():
                  continue
              relative_path = path.relative_to(public_directory)
              if any(part.startswith(".") for part in relative_path.parts):
                  continue
              if path.suffix.lower() in image_extensions:
                  files.append(relative_path)

      files.sort(
          key=lambda path: (
              -(public_directory / path).stat().st_mtime_ns,
              str(path).casefold(),
          )
      )

      # Keep originals in /srv/memes/public, but create browser-compatible
      # JPEGs in the cache. This handles HEIF files with a .png suffix without
      # modifying the user's library.
      web_files = []
      expected_media = set()
      for relative_path in files:
          source = public_directory / relative_path
          media_relative = Path(relative_path.as_posix() + ".jpg")
          destination = media_directory / media_relative
          destination.parent.mkdir(parents=True, exist_ok=True)
          temporary_output = destination.with_name(destination.name + ".tmp")
          try:
              if (
                  not destination.exists()
                  or destination.stat().st_mtime_ns < source.stat().st_mtime_ns
              ):
                  subprocess.run(
                      [
                          "magick",
                          str(source),
                          "-auto-orient",
                          "-strip",
                          "-quality",
                          "92",
                          str(temporary_output),
                      ],
                      check=True,
                      stdout=subprocess.DEVNULL,
                      stderr=subprocess.PIPE,
                      text=True,
                  )
                  os.replace(temporary_output, destination)
              os.chown(destination, -1, nginx_gid)
              os.chmod(destination, 0o750)
          except (OSError, subprocess.CalledProcessError) as error:
              if temporary_output.exists():
                  temporary_output.unlink()
              print(f"could not convert {source}: {error}", file=sys.stderr)
              continue
          web_files.append(relative_path)
          expected_media.add(media_relative)

      for cached_file in media_directory.rglob("*.jpg"):
          if cached_file.is_file() and cached_file.relative_to(media_directory) not in expected_media:
              cached_file.unlink()
      for cached_directory in sorted(
          (path for path in media_directory.rglob("*") if path.is_dir()),
          reverse=True,
      ):
          if not any(cached_directory.iterdir()):
              cached_directory.rmdir()

      page_count = max(1, (len(web_files) + page_size - 1) // page_size)

      style = """
      :root { color-scheme: dark; font-family: system-ui, sans-serif; }
      body { margin: 0; background: #111; color: #eee; }
      header { position: sticky; top: 0; z-index: 2; padding: 1rem; background: #181818ee; backdrop-filter: blur(8px); }
      h1 { margin: 0 0 .35rem; font-size: 1.4rem; }
      .meta, nav { color: #aaa; font-size: .9rem; }
      nav { display: flex; gap: 1rem; margin-top: .75rem; }
      nav a, .original { color: #8ecbff; }
      .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(180px, 1fr)); gap: .7rem; padding: .7rem; }
      .card { display: block; color: inherit; text-decoration: none; background: #1d1d1d; border-radius: .45rem; overflow: hidden; }
      .card img { display: block; width: 100%; aspect-ratio: 1; object-fit: cover; background: #262626; }
      .card span { display: block; padding: .55rem .65rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: .85rem; }
      dialog { width: min(96vw, 1400px); max-height: 96vh; padding: 0; border: 0; border-radius: .5rem; background: #181818; color: #eee; }
      dialog::backdrop { background: #000c; }
      dialog img { display: block; max-width: 96vw; max-height: 86vh; margin: auto; object-fit: contain; }
      .viewer-tools { display: flex; justify-content: space-between; gap: 1rem; padding: .7rem 1rem; }
      button { border: 0; border-radius: .3rem; padding: .45rem .7rem; cursor: pointer; }
      """

      def image_url(path):
          return "/" + quote(path.as_posix(), safe="/")

      def page_markup(page_number, page_files):
          cards = []
          for relative_path in page_files:
              url = image_url(relative_path)
              label = html.escape(relative_path.as_posix())
              cards.append(
                  f'<a class="card" href="{url}" data-full="{url}" '
                  f'data-label="{html.escape(relative_path.name)}">'
                  f'<img src="{url}" loading="lazy" decoding="async" '
                  f'alt="{label}"><span>{label}</span></a>'
              )

          navigation = []
          if page_number > 1:
              previous = "index.html" if page_number == 2 else f"page-{page_number - 1}.html"
              navigation.append(f'<a href="/{previous}">← newer</a>')
          if page_number < page_count:
              navigation.append(f'<a href="/page-{page_number + 1}.html">older →</a>')
          navigation_markup = " ".join(navigation)

          return f"""<!doctype html>
      <html lang="en"><head><meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <title>Memes</title><style>{style}</style></head><body>
      <header><h1>Memes</h1>
      <div class="meta">{len(web_files)} image(s), page {page_number} of {page_count}</div>
      <nav>{navigation_markup}</nav></header>
      <main class="grid">{"".join(cards)}</main>
      <dialog id="viewer"><div class="viewer-tools"><span id="viewer-label"></span>
      <span><a class="original" id="viewer-original" target="_blank" rel="noreferrer">open original</a>
      <button id="viewer-close" type="button">close</button></span></div>
      <img id="viewer-image" alt=""></dialog>
      <script>
      const viewer = document.querySelector("#viewer");
      const viewerImage = document.querySelector("#viewer-image");
      const viewerLabel = document.querySelector("#viewer-label");
      const viewerOriginal = document.querySelector("#viewer-original");
      document.querySelectorAll(".card").forEach((card) => card.addEventListener("click", (event) => {{
        event.preventDefault();
        viewerImage.src = card.dataset.full;
        viewerImage.alt = card.dataset.label;
        viewerLabel.textContent = card.dataset.label;
        viewerOriginal.href = card.dataset.full;
        viewer.showModal();
      }}));
      document.querySelector("#viewer-close").addEventListener("click", () => viewer.close());
      viewer.addEventListener("click", (event) => {{ if (event.target === viewer) viewer.close(); }});
      </script></body></html>
      """

      for page_number in range(1, page_count + 1):
          start = (page_number - 1) * page_size
          page_files = web_files[start:start + page_size]
          filename = "index.html" if page_number == 1 else f"page-{page_number}.html"
          (temporary_directory / filename).write_text(
              page_markup(page_number, page_files), encoding="utf-8"
          )

      for old_page in gallery_directory.glob("page-*.html"):
          old_page.unlink()
      old_index = gallery_directory / "index.html"
      if old_index.exists():
          old_index.unlink()
      for generated_page in temporary_directory.glob("*.html"):
          os.replace(generated_page, gallery_directory / generated_page.name)
      PY
    '';
  };
in
{
  options.services.memeGallery = {
    enable = lib.mkEnableOption "the FTP-backed meme gallery";

    library = lib.mkOption {
      type = lib.types.path;
      default = "/srv/memes";
      description = "Filesystem root shared with the FTP server.";
    };

    galleryDirectory = lib.mkOption {
      type = lib.types.path;
      default = "/run/memes-gallery";
      description = "Runtime directory containing generated gallery pages.";
    };

    mediaDirectory = lib.mkOption {
      type = lib.types.path;
      default = "/var/cache/memes-gallery";
      description = "Cached browser-compatible copies; originals are not modified.";
    };

    pageSize = lib.mkOption {
      type = lib.types.ints.positive;
      default = 200;
      description = "Number of images shown on one gallery page.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.groups.memes = { };

    systemd.tmpfiles.rules = [
      "d ${cfg.library} 0750 memes nginx -"
      "z ${cfg.library} 0750 memes nginx -"
      "d ${publicDirectory} 0750 memes nginx -"
      "z ${publicDirectory} 0750 memes nginx -"
      "d ${privateDirectory} 2770 memes memes -"
      "z ${privateDirectory} 2770 memes memes -"
      "d ${cfg.galleryDirectory} 0755 root nginx -"
      "d ${mediaDirectory} 0750 root nginx -"
      "z ${mediaDirectory} 0750 root nginx -"
    ];

    # Reuse the existing FTP password used by the server's file account. A
    # separate age secret can be substituted later without changing the FTP
    # or FolderSync layout.
    services.proftpd.ftpUsers.memes = {
      home = "${cfg.library}/";
      group = "memes";
      hashedPasswordFile = config.age.secrets."koishi-pass".path;
    };

    services.proftpd.globalConfig.directories.${cfg.library} = {
      limits."ALL" = {
        allowUser = [ "memes" ];
        denyAll = true;
      };
    };

    systemd.services.meme-gallery = {
      description = "Generate the meme photo grid";
      wantedBy = [ "multi-user.target" ];
      after = [ "local-fs.target" ];
      serviceConfig = {
        Type = "oneshot";
        TimeoutStartSec = "infinity";
        ExecStart = "${galleryGenerator}/bin/meme-gallery";
      };
    };

    # A direct upload into /public causes an immediate rebuild. The timer
    # remains as a fallback for files uploaded into nested directories.
    systemd.paths.meme-gallery = {
      wantedBy = [ "multi-user.target" ];
      pathConfig = {
        Unit = "meme-gallery.service";
        PathChanged = [ publicDirectory ];
      };
    };

    systemd.timers.meme-gallery = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "1min";
        OnUnitActiveSec = "1min";
        Unit = "meme-gallery.service";
      };
    };

    services.nginx.virtualHosts."memes.zenisoft.net.ua" = {
      forceSSL = true;
      enableACME = true;

      # The gallery itself is generated outside the library. The normal
      # prefix serves only /public, so /private is never exposed by nginx.
      locations."= /" = {
        root = cfg.galleryDirectory;
        index = "index.html";
      };
      locations."= /index.html" = {
        root = cfg.galleryDirectory;
        tryFiles = "$uri =404";
      };
      locations."~ ^/page-[0-9]+\\.html$" = {
        root = cfg.galleryDirectory;
        tryFiles = "$uri =404";
      };
      locations."^~ /_memes-media/" = {
        alias = "${mediaDirectory}/";
        extraConfig = ''
          autoindex off;
          add_header Cache-Control "public, max-age=300";
        '';
      };
      locations."~* \\.(avif|bmp|gif|heic|heif|jpeg|jfif|jpg|jxl|png|svg|tif|tiff|webp)$" = {
        extraConfig = ''
          rewrite ^/(.*)$ /_memes-media/$1.jpg last;
        '';
      };
      locations."~ (^|/)\\." = {
        return = "404";
      };
      locations."/" = {
        root = publicDirectory;
        tryFiles = "$uri =404";
        extraConfig = ''
          autoindex off;
          add_header Cache-Control "public, max-age=300";
        '';
      };
    };
  };
}
