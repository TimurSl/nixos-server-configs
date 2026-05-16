# modules/flake-cd.nix
{ config, options, pkgs, lib, ... }:

let
  cfg = config.services.flake-cd;

  deploymentOptions = {
    flakePath = lib.mkOption {
      type = lib.types.addCheck lib.types.str (s: lib.hasPrefix "/" s);
      example = "/etc/nixos";
      description = "Absolute path to the mutable flake git repository.";
    };

    flakeRef = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/etc/nixos#my-host";
      description = "Flake ref used for nixos-rebuild. Defaults to flakePath.";
    };

    inputs = lib.mkOption {
      type = lib.types.listOf lib.types.nonEmptyStr;
      default = [ ];
      apply = lib.unique;
      example = [ "nixpkgs" "home-manager" ];
      description = "Flake inputs to update. Must not be empty.";
    };

    dates = lib.mkOption {
      type = lib.types.oneOf [
        lib.types.str
        (lib.types.listOf lib.types.str)
      ];
      default = "hourly";
      example = [ "hourly" "daily" ];
      description = "systemd OnCalendar expression for this instance's fallback timer.";
    };

    user = lib.mkOption {
      type = lib.types.str;
      example = "deploy";
      description = "Repository owner user. Git and lockfile update phase runs as this user.";
    };

    gitUserName = lib.mkOption {
      type = lib.types.str;
      default = "flake-cd";
      description = "Git commit author and committer name.";
    };

    gitUserEmail = lib.mkOption {
      type = lib.types.str;
      default = "flake-cd@localhost";
      description = "Git commit author and committer email.";
    };

    randomizedDelaySec = lib.mkOption {
      type = lib.types.oneOf [ lib.types.int lib.types.str ];
      default = "0";
      example = "10m";
      description = "systemd timer RandomizedDelaySec.";
    };

    persistent = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether missed timer runs should be executed after boot.";
    };

    push = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Push the created commit after successful nixos-rebuild switch.";
    };

    remote = lib.mkOption {
      type = lib.types.str;
      default = "origin";
      description = "Git remote used when push is enabled.";
    };

    branch = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "main";
      description = "Remote branch used when push is enabled. If null, pushes HEAD to the default upstream target.";
    };

    nixConfig = lib.mkOption {
      type = lib.types.lines;
      default = ''
        accept-flake-config = false
      '';
      description = "NIX_CONFIG used by the update and rebuild phases.";
    };
  };

in
{
  options.services.flake-cd = {
    enable = lib.mkEnableOption "flake CD";

    instances = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = deploymentOptions;
      });
      default = { };
      example = {
        main-system = {
          flakePath = "/etc/nixos";
          flakeRef = "/etc/nixos#main";
          user = "deploy";
          inputs = [ "nixpkgs" "home-manager" ];
          dates = "hourly";
          push = true;
          branch = "main";
        };

        homelab = {
          flakePath = "/srv/homelab";
          flakeRef = "/srv/homelab#server";
          user = "deploy";
          inputs = [ "nixpkgs" "sops-nix" ];
          dates = "daily";
        };
      };
      description = ''
        Independent flake-cd deployment instances. If this is empty, the legacy
        top-level deployment options are used to create a single instance named
        default.
      '';
    };

    webhook = {
      enable = lib.mkEnableOption "webhook-triggered flake CD";

      host = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1";
        example = "127.0.0.1";
        description = ''
          Address the local webhook server listens on. The default localhost
          binding is recommended; expose it through nginx, Caddy, or another
          TLS-terminating reverse proxy instead of binding directly to a public
          interface.
        '';
      };

      port = lib.mkOption {
        type = lib.types.port;
        default = 8787;
        example = 8787;
        description = "TCP port the local webhook server listens on.";
      };

      path = lib.mkOption {
        type = lib.types.addCheck lib.types.str (s: lib.hasPrefix "/" s && s != "/");
        default = "/flake-cd";
        example = "/flake-cd";
        description = "Exact HTTP path accepted by the webhook server.";
      };

      verboseLogging = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Log successful webhook deployment triggers. Failures are always logged.
          The webhook listener is implemented as an embedded Python HTTP server,
          so enabling webhook support pulls Python into the runtime closure.
        '';
      };

      projects = lib.mkOption {
        type = lib.types.attrsOf (lib.types.submodule ({ name, ... }: {
          options = {
            tokenFile = lib.mkOption {
              type = lib.types.addCheck lib.types.str (s: lib.hasPrefix "/" s);
              example = "/run/secrets/flake-cd-${name}.token";
              description = ''
                Absolute path to the bearer token for this webhook project.
                Store token files outside /home, /root, and /run/user because
                the webhook service uses ProtectHome=true.
              '';
            };

            instance = lib.mkOption {
              type = lib.types.nonEmptyStr;
              example = name;
              description = "Name of the predefined flake-cd instance this project token may trigger.";
            };
          };
        }));
        default = { };
        example = {
          main-system = {
            tokenFile = "/run/secrets/flake-cd-main.token";
            instance = "main-system";
          };
          homelab = {
            tokenFile = "/run/secrets/flake-cd-homelab.token";
            instance = "homelab";
          };
        };
        description = ''
          Static project token to flake-cd instance mappings. Instances define
          flakePath, flakeRef, inputs, rebuild behavior, and push behavior.
          Webhook projects only define tokenFile and the instance mapping.
          Request payloads are discarded and are never used to choose services,
          flake paths, inputs, refs, commands, branches, or arguments.
        '';
      };
    };
  } // deploymentOptions;

  config = lib.mkIf cfg.enable (
    let
      runtimePath = with pkgs; [
        bash
        coreutils
        gawk
        git
        gnugrep
        gnused
        jq
        nix
        nixos-rebuild
        openssh
        util-linux
      ];

      runtimePathString = lib.makeBinPath runtimePath;

      instanceNameIsSafe = name:
        lib.match "[A-Za-z0-9_-]+" name != null;

      serviceUnitNameIsSafe = unit:
        lib.match "flake-cd(-[A-Za-z0-9_-]+)?[.]service" unit != null;

      datesToList = dates:
        if builtins.isList dates
        then dates
        else [ dates ];

      legacyDeploymentOptionNames = lib.attrNames deploymentOptions;

      normalizeLegacyOptionValue = optionName: value:
        if optionName == "randomizedDelaySec"
        then toString value
        else value;

      legacyDeploymentOptionUsesNonDefault = optionName:
        if optionName == "flakePath" || optionName == "user"
        then options.services.flake-cd.${optionName}.definitionsWithLocations != [ ]
        else
          normalizeLegacyOptionValue optionName cfg.${optionName}
          != normalizeLegacyOptionValue optionName options.services.flake-cd.${optionName}.default;

      legacyDeploymentOptionsConfigured =
        lib.filter
          legacyDeploymentOptionUsesNonDefault
          legacyDeploymentOptionNames;

      legacyDefaultInstance = {
        inherit (cfg)
          flakePath
          flakeRef
          inputs
          dates
          user
          gitUserName
          gitUserEmail
          randomizedDelaySec
          persistent
          push
          remote
          branch
          nixConfig;
      };

      instances =
        if cfg.instances == { }
        then { default = legacyDefaultInstance; }
        else cfg.instances;

      instanceNames = lib.attrNames instances;

      serviceBaseForInstance = name:
        if name == "default"
        then "flake-cd"
        else "flake-cd-${name}";

      serviceUnitForInstance = name:
        "${serviceBaseForInstance name}.service";

      generatedServiceUnits = map serviceUnitForInstance instanceNames;

      webhookProjects = lib.mapAttrs
        (_projectName: projectCfg:
          projectCfg // {
            service = serviceUnitForInstance projectCfg.instance;
          })
        cfg.webhook.projects;

      webhookConfig = pkgs.writeText "flake-cd-webhook-config.json" (builtins.toJSON {
        host = cfg.webhook.host;
        port = cfg.webhook.port;
        path = cfg.webhook.path;
        verboseLogging = cfg.webhook.verboseLogging;
        systemctl = "${pkgs.systemd}/bin/systemctl";
        projects = webhookProjects;
      });

      # Future improvements that would fit this architecture without changing
      # its safety model: provider-specific HMAC validation for GitHub/Gitea,
      # a Unix socket listener, polkit instead of root service startup, and
      # structured JSON logs. The current implementation deliberately keeps the
      # webhook's authority to static token -> instance -> service mappings.
      webhookServer = pkgs.writeTextFile {
        name = "flake-cd-webhook-server";
        executable = true;
        text = ''
          #!${pkgs.python3}/bin/python3
          import hmac
          import json
          import subprocess
          import sys
          import time
          from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


          def startup_log(message):
              print("[flake-cd-webhook] " + message, flush=True)


          if len(sys.argv) != 2:
              startup_log("expected exactly one config file argument")
              raise SystemExit(2)

          try:
              with open(sys.argv[1], "r", encoding="utf-8") as config_file:
                  CONFIG = json.load(config_file)
          except (OSError, json.JSONDecodeError) as exc:
              startup_log("failed to load config " + sys.argv[1] + ": " + str(exc))
              raise SystemExit(1)

          TOKEN_READ_WARNED_AT = {}
          TOKEN_WARNING_INTERVAL_SECONDS = 300


          def log(message):
              print("[flake-cd-webhook] " + message, flush=True)


          def log_token_problem(project, token_file, message):
              key = (project, token_file)
              now = time.monotonic()
              last = TOKEN_READ_WARNED_AT.get(key)

              if last is None or now - last >= TOKEN_WARNING_INTERVAL_SECONDS:
                  log(message)
                  TOKEN_READ_WARNED_AT[key] = now


          def clear_token_problem(project, token_file):
              TOKEN_READ_WARNED_AT.pop((project, token_file), None)


          def read_project_tokens():
              loaded = []

              for project, settings in CONFIG["projects"].items():
                  token_file = settings["tokenFile"]

                  try:
                      with open(token_file, "r", encoding="utf-8") as handle:
                          token = handle.read().strip()
                  except OSError as exc:
                      log_token_problem(
                          project,
                          token_file,
                          "failed to read token for project "
                          + project
                          + " from "
                          + token_file
                          + ": "
                          + str(exc),
                      )
                      continue

                  if not token:
                      log_token_problem(
                          project,
                          token_file,
                          "empty token for project " + project + " from " + token_file,
                      )
                      continue

                  clear_token_problem(project, token_file)

                  loaded.append({
                      "project": project,
                      "instance": settings["instance"],
                      "service": settings["service"],
                      "token": token,
                  })

              return loaded


          def discard_payload(headers, rfile):
              length = headers.get("Content-Length")

              if length is None:
                  return

              try:
                  remaining = int(length)
              except ValueError:
                  return

              while remaining > 0:
                  chunk = rfile.read(min(remaining, 65536))
                  if not chunk:
                      break
                  remaining -= len(chunk)


          class Handler(BaseHTTPRequestHandler):
              server_version = "flake-cd-webhook"

              def log_request(self, code="-", size="-"):
                  try:
                      status = int(code)
                  except (TypeError, ValueError):
                      status = 0

                  if CONFIG.get("verboseLogging", True) or status >= 400:
                      log('%s - "%s" %s' % (self.client_address[0], self.requestline, code))

              def log_message(self, format, *args):
                  log("%s - %s" % (self.client_address[0], format % args))

              def send_empty(self, status):
                  self.send_response(status)
                  if status == 405:
                      self.send_header("Allow", "POST")
                  self.end_headers()

              def do_POST(self):
                  if self.path != CONFIG["path"]:
                      discard_payload(self.headers, self.rfile)
                      self.send_empty(404)
                      return

                  discard_payload(self.headers, self.rfile)

                  auth = self.headers.get("Authorization", "")
                  prefix = "Bearer "

                  if not auth.startswith(prefix):
                      self.send_empty(401)
                      return

                  supplied_token = auth[len(prefix):].strip()
                  matches = []

                  for item in read_project_tokens():
                      if hmac.compare_digest(supplied_token, item["token"]):
                          matches.append(item)

                  if not matches:
                      self.send_empty(401)
                      return

                  if len(matches) != 1:
                      log("duplicate token matched multiple projects; refusing request")
                      self.send_empty(403)
                      return

                  match = matches[0]

                  # Service names come only from the Nix-generated config.
                  # HTTP headers and payloads never select commands, services,
                  # flake paths, inputs, branches, or arguments. Keep shell=False
                  # and pass a fixed argv list to systemctl.
                  service = match["service"]
                  result = subprocess.run(
                      [CONFIG["systemctl"], "start", service],
                      check=False,
                      capture_output=True,
                      text=True,
                  )

                  if result.returncode != 0:
                      message = (
                          "systemctl failed for project "
                          + match["project"]
                          + " instance "
                          + match["instance"]
                          + " service "
                          + service
                          + " returncode "
                          + str(result.returncode)
                      )

                      stderr = result.stderr.strip() if result.stderr else ""
                      if stderr:
                          message = message + " stderr: " + stderr

                      log(message)
                      self.send_empty(500)
                      return

                  if CONFIG.get("verboseLogging", True):
                      log(
                          "accepted deployment for project "
                          + match["project"]
                          + " instance "
                          + match["instance"]
                          + " service "
                          + service
                      )
                  self.send_empty(202)

              def do_GET(self):
                  self.send_empty(405)

              def do_HEAD(self):
                  self.send_empty(405)

              def do_PUT(self):
                  self.send_empty(405)

              def do_PATCH(self):
                  self.send_empty(405)

              def do_DELETE(self):
                  self.send_empty(405)

              def do_OPTIONS(self):
                  self.send_empty(405)


          def main():
              address = (CONFIG["host"], int(CONFIG["port"]))
              log("listening on " + CONFIG["host"] + ":" + str(CONFIG["port"]) + CONFIG["path"])

              # This listener is intended to bind to localhost and sit behind a
              # TLS-terminating reverse proxy. Direct Internet exposure is
              # discouraged even though tokens are required.
              try:
                  server = ThreadingHTTPServer(address, Handler)
              except OSError as exc:
                  log(
                      "failed to listen on "
                      + CONFIG["host"]
                      + ":"
                      + str(CONFIG["port"])
                      + ": "
                      + str(exc)
                  )
                  raise

              with server:
                  server.serve_forever()


          if __name__ == "__main__":
              main()
        '';
      };

      mkFlakeCdInstance = name: instanceCfg:
        let
          serviceBase = serviceBaseForInstance name;
          runtimeDirectory = serviceBase;
          stateFile = "/run/${runtimeDirectory}/state";
          flakeRef =
            if instanceCfg.flakeRef == null
            then instanceCfg.flakePath
            else instanceCfg.flakeRef;
          inputsArray =
            lib.concatMapStringsSep " " (input: lib.escapeShellArg input) instanceCfg.inputs;

          userPhase = pkgs.writeShellScript "flake-cd-${name}-user-phase" ''
            set -euo pipefail

            export PATH=${lib.escapeShellArg runtimePathString}:$PATH
            export NIX_CONFIG=${lib.escapeShellArg instanceCfg.nixConfig}

            export GIT_AUTHOR_NAME=${lib.escapeShellArg instanceCfg.gitUserName}
            export GIT_AUTHOR_EMAIL=${lib.escapeShellArg instanceCfg.gitUserEmail}
            export GIT_COMMITTER_NAME=${lib.escapeShellArg instanceCfg.gitUserName}
            export GIT_COMMITTER_EMAIL=${lib.escapeShellArg instanceCfg.gitUserEmail}

            FLAKE_PATH=${lib.escapeShellArg instanceCfg.flakePath}
            STATE_FILE=${lib.escapeShellArg stateFile}

            COMMITTED=0
            UPDATED_INPUTS=()

            log() {
              echo "[${serviceBase}] $*"
            }

            write_state() {
              local changed="''${1:-0}"
              local head="''${2:-}"
              local updated="''${3:-}"

              {
                printf '%s\n' "$changed"
                printf '%s\n' "$head"
                printf '%s\n' "$updated"
              } > "$STATE_FILE"
            }

            cleanup_on_error() {
              local rc=$?

              if [ "$rc" -ne 0 ] && [ "''${COMMITTED:-0}" = "0" ]; then
                log "Run failed before commit; restoring flake.lock if needed."
                git restore --staged --worktree -- flake.lock >/dev/null 2>&1 || true
                write_state 0 "" "" || true
              fi

              exit "$rc"
            }

            trap cleanup_on_error EXIT

            write_state 0 "" ""

            cd "$FLAKE_PATH"

            if ! command -v git >/dev/null 2>&1; then
              log "ERROR: git binary is not available for deploy user."
              exit 1
            fi

            if ! git --version >/dev/null 2>&1; then
              log "ERROR: git binary exists but failed for deploy user."
              exit 1
            fi

            if ! git rev-parse --git-dir >/dev/null 2>&1; then
              log "ERROR: deploy user cannot access $FLAKE_PATH as a git repository."
              exit 1
            fi

            OTHER_DIRTY="$(
              git status --porcelain=v1 --untracked-files=all |
                awk '
                  {
                    path = substr($0, 4)

                    if (index(path, " -> ") > 0) {
                      split(path, parts, " -> ")
                      path = parts[length(parts)]
                    }

                    gsub(/^"|"$/, "", path)

                    if (path != "flake.lock") {
                      print $0
                    }
                  }
                '
            )"

            if [ -n "$OTHER_DIRTY" ]; then
              log "Uncommitted changes found outside flake.lock, skipping execution:"
              echo "$OTHER_DIRTY" | while IFS= read -r line; do
                log "  $line"
              done
              log "Commit or discard them for flake-cd to continue."
              exit 0
            fi

            if ! git diff --quiet -- flake.lock || ! git diff --cached --quiet -- flake.lock; then
              log "flake.lock is dirty from a previous run; restoring it."
              git restore --staged --worktree -- flake.lock
            fi

            INITIAL_HEAD="$(git rev-parse HEAD)"

            get_hash() {
              local input="$1"

              nix flake metadata "$FLAKE_PATH" --json --no-write-lock-file |
                jq -r --arg name "$input" '
                  .locks.nodes
                  | to_entries[]
                  | select(.key == $name or (.key | startswith($name + "_")))
                  | .value.locked as $locked
                  | [
                      $locked.narHash,
                      $locked.rev,
                      ($locked.lastModified | tostring)
                    ]
                  | map(select(. != null and . != "null"))
                  | join(":")
                ' |
                head -n1
            }

            update_input() {
              local input="$1"

              log "Checking $input..."

              OLD="$(get_hash "$input" || true)"

              if [ -z "$OLD" ]; then
                log "WARNING: input '$input' was not found in flake.lock, skipping."
                return 0
              fi

              if ! nix flake update "$input" --flake "$FLAKE_PATH"; then
                log "ERROR: failed to update input '$input'."
                exit 1
              fi

              NEW="$(get_hash "$input" || true)"

              if [ -z "$NEW" ]; then
                log "ERROR: input '$input' disappeared from flake.lock after update."
                exit 1
              fi

              if [ "$OLD" != "$NEW" ]; then
                log "$input changed: $OLD -> $NEW"
                UPDATED_INPUTS+=("$input")
              else
                log "$input: no changes"
              fi
            }

            INPUTS=( ${inputsArray} )

            for input in "''${INPUTS[@]}"; do
              update_input "$input"
            done

            if [ "''${#UPDATED_INPUTS[@]}" -eq 0 ]; then
              if ! git diff --quiet -- flake.lock || ! git diff --cached --quiet -- flake.lock; then
                log "flake.lock differs, but selected input hashes did not change; restoring lockfile."
                git restore --staged --worktree -- flake.lock
              fi

              log "Nothing changed."
              exit 0
            fi

            if git diff --quiet -- flake.lock && git diff --cached --quiet -- flake.lock; then
              log "ERROR: inputs changed according to metadata, but flake.lock has no diff."
              exit 1
            fi

            UPDATED_INPUTS_TEXT="''${UPDATED_INPUTS[*]}"
            COMMIT_MESSAGE="flake-cd: update $UPDATED_INPUTS_TEXT"

            log "Committing flake.lock: $COMMIT_MESSAGE"

            git add -- flake.lock
            git \
              -c user.name="$GIT_COMMITTER_NAME" \
              -c user.email="$GIT_COMMITTER_EMAIL" \
              commit -m "$COMMIT_MESSAGE"

            COMMITTED=1
            write_state 1 "$INITIAL_HEAD" "$UPDATED_INPUTS_TEXT"

            log "Lockfile update committed."
          '';
        in
        {
          services.${serviceBase} = {
            description = "CD for flake inputs (${name}): ${lib.concatStringsSep ", " instanceCfg.inputs}";
            after = [ "network-online.target" ];
            wants = [ "network-online.target" ];

            path = runtimePath;

            serviceConfig = {
              Type = "oneshot";
              RuntimeDirectory = runtimeDirectory;
              RuntimeDirectoryMode = "0700";
              TimeoutStartSec = "1h";
              # Timer and webhook triggers must not retry deployment work by
              # themselves; a failed rebuild should stay failed until the next
              # explicit timer or webhook event.
              Restart = "no";
              WorkingDirectory = instanceCfg.flakePath;
            };

            script = ''
              set -euo pipefail

              export PATH=${lib.escapeShellArg runtimePathString}:$PATH
              export NIX_CONFIG=${lib.escapeShellArg instanceCfg.nixConfig}

              DEPLOY_USER=${lib.escapeShellArg instanceCfg.user}
              FLAKE_PATH=${lib.escapeShellArg instanceCfg.flakePath}
              FLAKE_REF=${lib.escapeShellArg flakeRef}
              STATE_FILE=${lib.escapeShellArg stateFile}
              LOCK_FILE=/run/${runtimeDirectory}/lock
              REMOTE=${lib.escapeShellArg instanceCfg.remote}
              BRANCH=${lib.escapeShellArg (if instanceCfg.branch == null then "" else instanceCfg.branch)}

              log() {
                echo "[${serviceBase}] $*"
              }

              # The root service process owns orchestration: it holds the lock,
              # runs nixos-rebuild, and optionally pushes after success. Git
              # repository mutation runs as DEPLOY_USER in userPhase.
              exec 9>"$LOCK_FILE"

              if ! ${pkgs.util-linux}/bin/flock -n 9; then
                log "Another run is already active, exiting."
                exit 0
              fi

              # Keep the lock file root-owned. DEPLOY_USER must not be able to
              # alter locking state; the root service process owns the lock
              # lifecycle for the whole service run. Stale lock files are safe:
              # flock state is attached to this file descriptor, not file
              # existence, so the lock file is intentionally not deleted.
              chmod 600 "$LOCK_FILE"
              chown "$DEPLOY_USER" /run/${runtimeDirectory}
              chmod 700 /run/${runtimeDirectory}

              if [ ! -e "$FLAKE_PATH" ]; then
                log "ERROR: flakePath does not exist: $FLAKE_PATH"
                exit 1
              fi

              if [ ! -d "$FLAKE_PATH" ]; then
                log "ERROR: flakePath is not a directory: $FLAKE_PATH"
                exit 1
              fi

              if ! command -v git >/dev/null 2>&1; then
                log "ERROR: git binary is not available in the service PATH."
                exit 1
              fi

              if ! git --version >/dev/null 2>&1; then
                log "ERROR: git binary exists but failed to execute."
                exit 1
              fi

              if ! runuser -u "$DEPLOY_USER" -- git -C "$FLAKE_PATH" rev-parse --git-dir >/dev/null 2>&1; then
                log "ERROR: deploy user '$DEPLOY_USER' cannot access git repository at $FLAKE_PATH."
                exit 1
              fi

              # Clear only the per-run state file. Do not delete LOCK_FILE:
              # doing so is unnecessary for flock and can make lock ownership
              # harder to reason about while a run is active.
              rm -f "$STATE_FILE"

              log "Starting lockfile update phase as $DEPLOY_USER."

              runuser -u "$DEPLOY_USER" -- ${userPhase}

              if [ ! -f "$STATE_FILE" ]; then
                log "ERROR: state file was not created by update phase."
                exit 1
              fi

              {
                IFS= read -r CHANGED
                IFS= read -r INITIAL_HEAD
                IFS= read -r UPDATED_INPUTS
              } < "$STATE_FILE"

              if [ "$CHANGED" != "1" ]; then
                log "No rebuild required."
                exit 0
              fi

              log "Starting nixos-rebuild switch for $FLAKE_REF."
              if nixos-rebuild switch --flake "$FLAKE_REF"; then
                log "nixos-rebuild switch succeeded."
              else
                # This restores the flake repository to the previous commit.
                # It does not manually undo runtime side effects; flake-cd
                # relies on nixos-rebuild's normal activation/rollback
                # semantics for system state.
                log "ERROR: nixos-rebuild failed. Rolling back git commit to $INITIAL_HEAD."
                runuser -u "$DEPLOY_USER" -- git -C "$FLAKE_PATH" reset --hard "$INITIAL_HEAD"
                exit 1
              fi

              if [ "${lib.boolToString instanceCfg.push}" = "true" ]; then
                log "Pushing commit to $REMOTE."

                if [ -n "$BRANCH" ]; then
                  runuser -u "$DEPLOY_USER" -- git -C "$FLAKE_PATH" push "$REMOTE" "HEAD:$BRANCH"
                else
                  runuser -u "$DEPLOY_USER" -- git -C "$FLAKE_PATH" push "$REMOTE" HEAD
                fi
              fi

              log "Done. Updated inputs:$UPDATED_INPUTS"
            '';
          };

          timers.${serviceBase} = {
            wantedBy = [ "timers.target" ];

            timerConfig = {
              OnCalendar = instanceCfg.dates;
              Persistent = instanceCfg.persistent;
              RandomizedDelaySec = instanceCfg.randomizedDelaySec;
              Unit = "${serviceBase}.service";
            };
          };
        };

      generatedInstances = lib.mapAttrsToList mkFlakeCdInstance instances;
    in
    {
      assertions =
        [
          {
            assertion = lib.all instanceNameIsSafe instanceNames;
            message = "services.flake-cd.instances names must contain only letters, numbers, '_', and '-'.";
          }
          {
            assertion = lib.all serviceUnitNameIsSafe generatedServiceUnits;
            message = "Generated flake-cd service names must match flake-cd.service or flake-cd-<safe-instance>.service.";
          }
          {
            assertion =
              cfg.instances == { }
              || legacyDeploymentOptionsConfigured == [ ];
            message = ''
              services.flake-cd.instances mode cannot be mixed with legacy
              top-level deployment options. Move these options into an instance:
              ${lib.concatStringsSep ", " legacyDeploymentOptionsConfigured}
            '';
          }
          {
            assertion = lib.all (name: instances.${name}.inputs != [ ]) instanceNames;
            message = "Every services.flake-cd instance must set a non-empty inputs list.";
          }
          {
            assertion = !cfg.webhook.enable || cfg.webhook.projects != { };
            message = "services.flake-cd.webhook.projects must not be empty when webhook support is enabled.";
          }
          {
            assertion =
              !cfg.webhook.enable
              || (lib.hasPrefix "/" cfg.webhook.path && cfg.webhook.path != "/");
            message = "services.flake-cd.webhook.path must start with '/' and must not be '/'.";
          }
          {
            assertion =
              !cfg.webhook.enable
              || lib.all
                (projectName: lib.hasPrefix "/" cfg.webhook.projects.${projectName}.tokenFile)
                (lib.attrNames cfg.webhook.projects);
            message = "Every services.flake-cd.webhook.projects.<name>.tokenFile must be an absolute path.";
          }
          {
            assertion =
              !cfg.webhook.enable
              || lib.all
                (projectName:
                  let
                    tokenFile = cfg.webhook.projects.${projectName}.tokenFile;
                  in
                  !(lib.hasPrefix "/home/" tokenFile)
                  && !(lib.hasPrefix "/root/" tokenFile)
                  && !(lib.hasPrefix "/run/user/" tokenFile))
                (lib.attrNames cfg.webhook.projects);
            message = "Webhook token files must not live under /home, /root, or /run/user because flake-cd-webhook.service has ProtectHome=true.";
          }
          {
            assertion =
              !cfg.webhook.enable
              || lib.all
                (projectName: builtins.hasAttr cfg.webhook.projects.${projectName}.instance instances)
                (lib.attrNames cfg.webhook.projects);
            message = "Every services.flake-cd.webhook.projects.<name>.instance must reference an existing services.flake-cd instance.";
          }
        ];

      warnings =
        lib.concatLists (
          lib.mapAttrsToList
            (name: instanceCfg:
              lib.optional (lib.any (date: date == "*:*:00") (datesToList instanceCfg.dates))
                "services.flake-cd instance '${name}' uses dates = \"*:*:00\", which runs every minute and is usually too aggressive for flake input updates.")
            instances
        );

      systemd.services =
        lib.mkMerge (
          (map (instance: instance.services) generatedInstances)
          ++ [
            {
              flake-cd-webhook = lib.mkIf cfg.webhook.enable {
                description = "Webhook trigger for flake-cd deployments";
                after = [ "network.target" ];
                wantedBy = [ "multi-user.target" ];

                environment = {
                  PYTHONDONTWRITEBYTECODE = "1";
                };

                serviceConfig = {
                  Type = "simple";
                  ExecStart = "${webhookServer} ${webhookConfig}";
                  # The webhook is a small listener, so it should recover from
                  # process crashes. Deployment services are oneshot jobs and
                  # intentionally do not restart automatically.
                  Restart = "on-failure";
                  RestartSec = "5s";

                  # Root is required only to ask systemd to start the
                  # statically generated flake-cd*.service units. The HTTP
                  # request never supplies commands, service names, flake paths,
                  # branches, inputs, or arguments.
                  User = "root";
                  Group = "root";
                  NoNewPrivileges = true;
                  PrivateTmp = true;
                  ProtectSystem = "strict";
                  ProtectHome = true;
                  ProtectKernelTunables = true;
                  ProtectKernelModules = true;
                  ProtectControlGroups = true;
                  RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
                  CapabilityBoundingSet = [ ];
                  LockPersonality = true;
                  MemoryDenyWriteExecute = true;
                  RestrictRealtime = true;
                  SystemCallArchitectures = "native";
                };
              };
            }
          ]
        );

      systemd.timers =
        lib.mkMerge (map (instance: instance.timers) generatedInstances);
    }
  );
}
