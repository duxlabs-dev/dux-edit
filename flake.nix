{
  description = "Dux Edit";

  nixConfig = {
    extra-substituters = [ "https://nix-cache.duxlabs.dev" ];
    extra-trusted-public-keys = [ "dux-1:lrBykuzHKu9F6WsCbK83C9/uOrfqUY1kflRZtrUcMF0=" ];
  };

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    dank-qml-common = {
      url = "github:duxlabs-dev/dux-qml-common";
      flake = false;
    };
    dux-qt-runtime = {
      url = "github:duxlabs-dev/dux-qt-runtime";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      dank-qml-common,
      dux-qt-runtime,
      ...
    }:
    let
      goModVersion =
        let
          content = builtins.readFile ./core/go.mod;
          lines = builtins.filter builtins.isString (builtins.split "\n" content);
          goLines = builtins.filter (l: builtins.match "go [0-9]+\\..*" l != null) lines;
          matched =
            if goLines != [ ] then builtins.match "go ([0-9]+)\\.([0-9]+).*" (builtins.head goLines) else null;
        in
        if matched != null then
          {
            major = builtins.elemAt matched 0;
            minor = builtins.elemAt matched 1;
          }
        else
          {
            major = "1";
            minor = "26";
          };
      goForPkgs = pkgs: pkgs.${"go_${goModVersion.major}_${goModVersion.minor}"};

      forEachSystem =
        fn:
        nixpkgs.lib.genAttrs [ "aarch64-linux" "x86_64-linux" ] (
          system: fn system nixpkgs.legacyPackages.${system}
        );

      duxQtRuntimeFor = pkgs: (dux-qt-runtime.overlays.default pkgs pkgs).dux-qt-runtime;

      mkQmlImportPath =
        pkgs: qmlPkgs:
        pkgs.lib.concatStringsSep ":" (map (o: "${o}/${pkgs.qt6.qtbase.qtQmlPrefix}") qmlPkgs);

      mkQtPluginPath =
        pkgs: qtPkgs:
        pkgs.lib.concatStringsSep ":" (map (o: "${o}/${pkgs.qt6.qtbase.qtPluginPrefix}") qtPkgs);

      mkModuleWithDeditPkgs =
        modulePath:
        args@{ pkgs, ... }:
        {
          imports = [
            (import modulePath (args // { deditPkgs = buildDeditPkgs pkgs; }))
          ];
        };

      mkDedit =
        pkgs:
        pkgs.lib.makeOverridable (
          {
            withSpellcheck ? true,
            duxQtRuntime ? duxQtRuntimeFor pkgs,
          }:
          let
            version = "2.2.0";
            runtimeTools = pkgs.lib.optional withSpellcheck pkgs.hunspell;
            qtPackages = with pkgs.kdePackages; [
              qtdeclarative
              qtsvg
            ];
          in
          (pkgs.buildGoModule.override { go = goForPkgs pkgs; }) {
            inherit version;
            pname = "dux-edit";
            src = ./.;
            modRoot = "core";
            vendorHash = "sha256-aDvo2rqZRPPeX80B5SUK6G7jCR1XibWV87Z7XrhzxCA=";

            subPackages = [ "cmd/dedit" ];

            tags = [
              "withshell"
              "withqtruntime"
            ];

            # Mirror `make -C core sync-shell`. The flake src excludes submodule
            # content, so the DCommon symlink is replaced with the pinned input.
            postPatch = ''
              rm -rf core/internal/shellembed/dist
              cp -r quickshell core/internal/shellembed/dist
              rm -f core/internal/shellembed/dist/DCommon
              cp -r ${dank-qml-common}/DCommon core/internal/shellembed/dist/DCommon
              chmod -R u+w core/internal/shellembed/dist/DCommon
              rm -rf core/internal/shellembed/dist/tests
              rm -f core/internal/shellembed/dist/.qmlls.ini \
                core/internal/shellembed/dist/translations/extract_translations.py
              (cd core/internal/shellembed/dist && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -c1-16 > .dankrev)
            '';

            # embed the runtime library the same way make qtruntime does; buildGoModule copies preBuild
            # into the vendor derivation, which would make the vendorHash build depend on dux-qt-runtime
            preConfigure = ''
              install -Dm644 ${duxQtRuntime}/lib/libdux-qt-runtime.so.0 core/internal/qtruntimeembed/lib/libdux-qt-runtime.so.0
              sha256sum core/internal/qtruntimeembed/lib/libdux-qt-runtime.so.0 | cut -c1-16 > core/internal/qtruntimeembed/lib/.dankrev
            '';

            ldflags = [
              "-s"
              "-w"
              "-X main.Version=${version}"
              "-X main.Commit=${self.shortRev or self.dirtyShortRev or "dirty"}"
            ];

            nativeBuildInputs = with pkgs; [
              installShellFiles
              makeWrapper
            ];

            postInstall = ''
              install -Dm644 ${./assets/dev.duxlabs.edit.desktop} \
                $out/share/applications/dev.duxlabs.edit.desktop
              install -Dm644 ${./assets/dev.duxlabs.edit.svg} \
                $out/share/icons/hicolor/scalable/apps/dev.duxlabs.edit.svg
              install -Dm644 ${./assets/dev.duxlabs.edit.metainfo.xml} \
                $out/share/metainfo/dev.duxlabs.edit.metainfo.xml

              install -Dm644 ${./assets/dev.duxlabs.edit.policy} \
                $out/share/polkit-1/actions/dev.duxlabs.edit.policy
              substituteInPlace $out/share/polkit-1/actions/dev.duxlabs.edit.policy \
                --replace-fail /usr/bin/dedit $out/bin/.dedit-wrapped

              installShellCompletion --cmd dedit \
                --bash <($out/bin/dedit completion bash) \
                --fish <($out/bin/dedit completion fish) \
                --zsh <($out/bin/dedit completion zsh)

              wrapProgram $out/bin/dedit \
                --prefix PATH : ${pkgs.lib.makeBinPath runtimeTools} \
                --prefix NIXPKGS_QT6_QML_IMPORT_PATH : "${mkQmlImportPath pkgs qtPackages}" \
                --prefix QT_PLUGIN_PATH : "${mkQtPluginPath pkgs qtPackages}"
            '';

            meta = {
              description = "Text and document editor for the dux desktop";
              homepage = "https://github.com/duxlabs-dev/dux-edit";
              license = pkgs.lib.licenses.mit;
              mainProgram = "dedit";
              platforms = pkgs.lib.platforms.linux;
            };
          }
        ) { };

      buildDeditPkgs = pkgs: {
        dux-edit = mkDedit pkgs;
        dux-qt-runtime = duxQtRuntimeFor pkgs;
      };
    in
    {
      packages = forEachSystem (
        system: pkgs: {
          dux-edit = mkDedit pkgs;
          default = self.packages.${system}.dux-edit;
        }
      );

      lib = { inherit mkDedit buildDeditPkgs; };

      homeModules.dux-edit = mkModuleWithDeditPkgs ./distro/nix/home.nix;

      homeModules.default = self.homeModules.dux-edit;

      nixosModules.dux-edit = mkModuleWithDeditPkgs ./distro/nix/nixos.nix;

      nixosModules.default = self.nixosModules.dux-edit;

      devShells = forEachSystem (
        system: pkgs: {
          default = pkgs.mkShell {
            GOTOOLCHAIN = "auto";

            buildInputs = with pkgs; [
              (goForPkgs pkgs)
              gopls
              delve
              go-tools
              gnumake

              quickshell
              nodejs
              hunspell

              prek
              uv
              python3

              nixd
              nil
            ];

            shellHook = ''
              touch quickshell/.qmlls.ini 2>/dev/null
              if [ ! -f .git/hooks/pre-commit ]; then prek install; fi
            '';
          };
        }
      );

      nixosTests = nixpkgs.lib.genAttrs [ "aarch64-linux" "x86_64-linux" ] (
        system:
        import ./distro/nix/tests {
          inherit self;
          pkgs = nixpkgs.legacyPackages.${system};
        }
      );
    };
}
