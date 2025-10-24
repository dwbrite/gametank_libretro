{
  description = "GameTank Libretro core cross-compiled via Nix-native toolchains";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    rust-overlay.url = "github:oxalica/rust-overlay";
  };

  outputs = { self, nixpkgs, flake-utils, rust-overlay }:
    flake-utils.lib.eachSystem [ "x86_64-linux" "aarch64-linux" "x86_64-windows" "aarch64-darwin" ]
      (system:
        let
          pkgs = import nixpkgs {
            inherit system;
            overlays = [ rust-overlay.overlays.default ];
          };

          rust = pkgs.rust-bin.stable.latest.default;

          patchInfo = pkgs.writeShellScript "patch-info" ''
            set -e
            version=$(grep '^version' Cargo.toml | head -n1 | cut -d '"' -f2)
            info_file="gametank_libretro.info"
            sed -i "s/^version =.*/version = \"$version\"/" "$info_file"
          '';

          mkCore = { target, name ? target }: pkgs.rustPlatform.buildRustPackage {
            pname = "gametank-libretro-${name}";
            version = "0.1.0";
            src = ./.;

            cargoLock = { lockFile = ./Cargo.lock; };
            cargoVendorDir = "vendor";
            cargoHash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";

            nativeBuildInputs = [
              rust pkgs.pkg-config pkgs.clang pkgs.llvm pkgs.libclang pkgs.git
            ];

            LIBCLANG_PATH = "${pkgs.libclang.lib}/lib";

            buildPhase = ''
              ${patchInfo}
              cargo build --offline --release --target ${target}
            '';

            installPhase = ''
              mkdir -p $out/libretro
              cp target/${target}/release/libgametank_libretro.* $out/libretro/
              cp gametank_libretro.info $out/
            '';

            doCheck = false;
            dontStrip = true;
          };

        in {
          devShells.default = pkgs.mkShell {
            buildInputs = [ rust pkgs.pkg-config pkgs.clang pkgs.llvm ];
            shellHook = ''
              echo "Nix dev shell ready. Build with:"
              echo "  cargo build --release --target x86_64-unknown-linux-gnu"
            '';
          };

          packages = {
            default = mkCore { target = "x86_64-unknown-linux-gnu"; name = "host"; };
            aarch64 = mkCore { target = "aarch64-unknown-linux-gnu"; };
            armv7   = mkCore { target = "armv7-unknown-linux-gnueabihf"; };
          };
        });
}
