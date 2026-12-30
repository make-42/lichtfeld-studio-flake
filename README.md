> [!IMPORTANT]
> **This flake has been consolidated into [make-42/kura](https://github.com/make-42/kura)** and is archived: it gets no further updates.
>
> ```sh
> nix run github:make-42/kura#lichtfeld-studio --accept-flake-config
> ```
>
> As a flake input, use `github:make-42/kura` and its `lichtfeld-studio` package.
>
> As a flake input, `nixpkgs` may now follow yours. Do not override `nixpkgs-cuda`.

# lichtfeld-studio-flake

[LichtFeld Studio](https://github.com/MrNeRF/LichtFeld-Studio) for Nix
(`x86_64-linux`, NVIDIA GPU).

```sh
nix run github:make-42/lichtfeld-studio-flake --accept-flake-config
```

As a flake input, **do not** make `nixpkgs` follow yours, or the dependencies
will stop coming from the binary caches:

```nix
inputs.lichtfeld-studio.url = "github:make-42/lichtfeld-studio-flake";
```

## Build

CUDA comes from `cache.nixos-cuda.org` and everything else from
`cache.nixos.org`. LichtFeld Studio, RmlUi and `args` compile locally. That is
memory hungry: with 32 GB of RAM, use `--cores 12` (the package caps at 16).

There is no AMD, Intel or CPU mode: it exits without a supported NVIDIA GPU.

Device code targets compute capability 8.6 (RTX 30 series; newer GPUs compile it
at run time). For another one, override `cudaArch`.

Outside NixOS the NVIDIA driver libraries are not found without a wrapper such as
nixGL.

## Updates

A [GitHub Actions workflow](.github/workflows/update.yml) checks for releases
daily, moves the nixpkgs pin with each release and monthly, and commits only
what builds. GitHub pauses scheduled workflows after 60 days without repository
activity.

The package definition is MIT licensed; LichtFeld Studio itself is GPL-3.0.
