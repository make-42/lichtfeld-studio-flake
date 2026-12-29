{
  description = "LichtFeld Studio - 3D Gaussian Splatting studio (CUDA)";

  nixConfig = {
    extra-substituters = [ "https://cache.nixos-cuda.org" ];
    extra-trusted-public-keys = [
      "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
    ];
  };

  # Pinned to a revision whose dependencies are all in the binary caches.
  # Do not add `inputs.nixpkgs.follows` downstream, or you may lose cache hits.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/c4761e97a7a1219b83355ea42658cecc5f6d9b40";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      # No global `cudaSupport`: it would change the hashes of ffmpeg and friends.
      # Only the CUDA redistributables are taken from cudaPackages.
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      lichtfeld-studio = pkgs.callPackage ./package.nix { };
    in
    {
      packages.${system} = {
        inherit lichtfeld-studio;
        default = lichtfeld-studio;
      };

      apps.${system}.default = {
        type = "app";
        program = "${lichtfeld-studio}/bin/LichtFeld-Studio";
        meta.description = lichtfeld-studio.meta.description;
      };

      devShells.${system}.default = pkgs.mkShell.override { stdenv = pkgs.cudaPackages.backendStdenv; } {
        inputsFrom = [ lichtfeld-studio ];
      };
    };
}
