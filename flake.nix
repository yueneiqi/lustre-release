{
  description = "Lustre filesystem development environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        
        # Lustre requires specific kernel headers and development tools
        buildInputs = with pkgs; [
          # Build system
          autoconf
          automake
          libtool
          pkg-config
          gnumake
          
          # Kernel development
          linuxHeaders
          kmod
          
          # Development tools
          gcc
          gdb
          flex
          bison
          
          # Libraries and dependencies
          e2fsprogs
          libuuid
          zlib
          openssl
          libyaml
          libnl
          util-linux
          readline
          libaio
          
          # Python for LUTF testing framework
          python3
          python3Packages.pip
          python3Packages.virtualenv
          
          # Additional utilities
          git
          which
          findutils
          gnused
          gawk
          
          # For RPM building if needed
          rpm
        ];
        
      in
      {
        devShells.default = pkgs.mkShell {
          inherit buildInputs;
          
          shellHook = ''
            echo "Lustre development environment"
            echo "Available commands:"
            echo "  bash autogen.sh    - Generate configure script"
            echo "  ./configure        - Configure build"
            echo "  make              - Build Lustre"
            echo "  make help         - Show all targets"
            echo ""
            echo "For testing:"
            echo "  ./lustre/tests/llmount.sh     - Setup test filesystem"
            echo "  ./lustre/tests/auster -v sanity --only 1  - Run single test"
            echo "  ./lustre/tests/llmountcleanup.sh  - Cleanup test"
            echo ""
            echo "Note: Kernel module building may require additional configuration"
            echo "depending on your system's kernel version and headers."
            
            # Set up some useful environment variables
            export MAKEFLAGS="-j$(nproc)"
            export PKG_CONFIG_PATH="${pkgs.e2fsprogs.dev}/lib/pkgconfig:$PKG_CONFIG_PATH"
          '';
          
          # Environment variables that might be needed
          CFLAGS = "-I${pkgs.linuxHeaders}/include";
          LDFLAGS = "-L${pkgs.e2fsprogs}/lib -L${pkgs.libuuid}/lib";
        };
        
        # Package build for userspace tools only
        packages.default = pkgs.stdenv.mkDerivation {
          pname = "lustre-userspace";
          version = "2.16.57";
          
          src = ./.;
          
          nativeBuildInputs = buildInputs;
          
          prePatch = ''
            # Ensure headers are available during build
            mkdir -p include/linux/lnet include/linux/lustre
            cp lnet/include/uapi/linux/lnet/lnet-types.h include/linux/lnet/
            cp lustre/include/uapi/linux/lustre/lustre_ver.h include/linux/lustre/
          '';
          
          configurePhase = ''
            bash autogen.sh
            ./configure \
              --prefix=$out \
              --disable-modules \
              --disable-server \
              --enable-client \
              --disable-tests \
              CPPFLAGS="-I$PWD/include -I$PWD/lnet/include/uapi -I$PWD/lustre/include/uapi"
          '';
          
          buildPhase = ''
            # Build userspace libraries and utilities only
            make -j$NIX_BUILD_CORES -C libcfs/libcfs/util
            make -j$NIX_BUILD_CORES -C lnet/utils
            make -j$NIX_BUILD_CORES -C lustre/utils
          '';
          
          installPhase = ''
            mkdir -p $out/{bin,lib,include}
            # Install key utilities
            make -C lustre/utils install
            make -C lnet/utils install
            make -C libcfs install-includeHEADERS || true
          '';
          
          meta = with pkgs.lib; {
            description = "Lustre distributed parallel filesystem userspace tools";
            homepage = "http://www.lustre.org/";
            license = licenses.gpl2;
            platforms = platforms.linux;
            maintainers = [ ];
          };
        };
      });
}