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
            # Uncomment if cross-compiling to another arch
            # crossSystem = { config = "aarch64-unknown-linux-gnu"; };
          };

          rust = pkgs.rust-bin.stable.latest.default;

          patchInfo = pkgs.writeShellScript "patch-info" ''
            set -e
            version=$(grep '^version' Cargo.toml | head -n1 | cut -d '"' -f2)
            info_file="gametank_libretro.info"
            sed -i "s/^version =.*/version = \"$version\"/" "$info_file"
          '';

          targetTriple = {
            "x86_64-linux" = "x86_64-unknown-linux-gnu";
            "aarch64-linux" = "aarch64-unknown-linux-gnu";
            "x86_64-windows" = "x86_64-pc-windows-gnu";
            "aarch64-darwin" = "aarch64-apple-darwin";
          }.${system};

        in {
          devShells.default = pkgs.mkShell {
            buildInputs = [
              rust
              pkgs.pkg-config
              pkgs.clang
              pkgs.llvm
            ];
            shellHook = ''
              echo "Nix dev shell ready. Build with:"
              echo "  cargo build --release --target ${targetTriple}"
            '';
          };

          packages.default = pkgs.rustPlatform.buildRustPackage {
            pname = "gametank-libretro";
            version = "0.1.0";
            src = ./.;

            cargoLock = {
              lockFile = ./Cargo.lock;
            };

            # Nix will verify vendor hash for purity. set it to a dummy value first.
            cargoVendorDir = "vendor";
            cargoHash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";

            LIBCLANG_PATH = "${pkgs.libclang.lib}/lib";

            buildPhase = ''
              ${patchInfo}
              cargo build --offline --release --target ${targetTriple}
            '';

            installPhase = ''
              mkdir -p $out/libretro
              cp target/${targetTriple}/release/libgametank_libretro.* $out/libretro/
              cp -r gametank_libretro.info $out/
            '';

            doCheck = false;
            dontStrip = true;
          };
        });
}
