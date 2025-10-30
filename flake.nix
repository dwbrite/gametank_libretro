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

          rust = pkgs.rust-bin.stable.latest.default.override {
            targets = [
              "x86_64-unknown-linux-gnu"
              "aarch64-unknown-linux-gnu"
              "armv7-unknown-linux-gnueabihf"
            ];
          };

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

            # Detect cross compiler set if present
            BINDGEN_EXTRA_CLANG_ARGS = let
              # pick a cross env if available
              cross = if pkgs ? pkgsCross && pkgs.pkgsCross ? aarch64-multiplatform
                then pkgs.pkgsCross.aarch64-multiplatform
                else pkgs;

              # safely get a sysroot, trying the common attrs
              sysroot =
                if cross.stdenv.cc ? sysroot then cross.stdenv.cc.sysroot
                else if cross.stdenv.cc.bintools ? sysroot then cross.stdenv.cc.bintools.sysroot
                else "/";

            in [
              "--sysroot=${sysroot}"
              "-I${sysroot}/usr/include"
            ];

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
          packages = {
            default = mkCore { target = "x86_64-unknown-linux-gnu"; name = "host"; };
            aarch64 = mkCore { target = "aarch64-unknown-linux-gnu"; };
            armv7   = mkCore { target = "armv7-unknown-linux-gnueabihf"; };
          };
        });
}
