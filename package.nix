{
  lib,
  stdenv,
  cudaPackages,
  fetchFromGitHub,
  fetchzip,
  writeText,
  makeDesktopItem,

  cmake,
  ninja,
  pkg-config,
  perl,
  git,
  makeWrapper,
  wrapGAppsHook3,
  copyDesktopItems,
  autoAddDriverRunpath,
  shader-slang,
  glslang,

  apriltag,
  assimp,
  cppzmq,
  curl,
  eigen,
  ffmpeg_8,
  fmt,
  freetype,
  glm,
  gtk3,
  libarchive,
  libdeflate,
  libjpeg,
  libplacebo,
  libpng,
  libtiff,
  libwebp,
  lunasvg,
  plutovg,
  nlohmann_json,
  onetbb,
  openexr,
  openssl,
  openxr-loader,
  python312,
  sdl3,
  spdlog,
  stb,
  uv,
  vulkan-volk,
  vulkan-headers,
  vulkan-loader,
  vulkan-memory-allocator,
  wayland,
  wayland-scanner,
  libx11,
  xxhash,
  zeromq,
  zlib,
  zstd,

  # nvcc target (compute capability without the dot): 86 = RTX 30xx, 89 = RTX 40xx,
  # 75 = RTX 20xx, 120 = RTX 50xx.
  cudaArch ? "86",
}:

let
  version = "0.5.5";

  src = fetchFromGitHub {
    owner = "MrNeRF";
    repo = "LichtFeld-Studio";
    tag = "v${version}";
    fetchSubmodules = true;
    hash = "sha256-QNqkTB4OyNvtHnnJkPdFWiFCN4dGhSWFBUcLkMtmdb4=";
  };

  # nixpkgs' cudaStdenv: the host compiler nvcc supports.
  cudaStdenv = cudaPackages.backendStdenv;

  # Not in nixpkgs.
  args = stdenv.mkDerivation {
    pname = "args";
    version = "6.4.8";
    src = fetchFromGitHub {
      owner = "Taywee";
      repo = "args";
      tag = "6.4.8";
      hash = "sha256-FUM2QXKveESKTL4svgCw/SpwHypsF7DCW+RMoTBnh3c=";
    };
    nativeBuildInputs = [ cmake ];
    cmakeFlags = [
      (lib.cmakeBool "ARGS_BUILD_EXAMPLE" false)
      (lib.cmakeBool "ARGS_BUILD_UNITTESTS" false)
      # Its .pc file cannot cope with absolute install dirs.
      (lib.cmakeFeature "CMAKE_INSTALL_INCLUDEDIR" "include")
      (lib.cmakeFeature "CMAKE_INSTALL_LIBDIR" "lib")
    ];
  };

  # Not in nixpkgs. Carries LichtFeld's behaviour patches from its vcpkg overlay
  # (the other two overlay patches only concern vcpkg's dependency layout).
  rmlui = stdenv.mkDerivation {
    pname = "rmlui";
    version = "6.3";
    src = fetchFromGitHub {
      owner = "mikke89";
      repo = "RmlUi";
      tag = "6.3";
      hash = "sha256-ZoK6H3ldrgHjCoMgDg+6XAD+ZaCwLuUgPq0fK+GdlCs=";
    };
    patches = map (p: "${src}/.github/overlays/rmlui/${p}.patch") [
      "context-mouse-button-cancel"
      "observer-ptr-header-only"
      "scroll-layout-compatibility"
    ];
    nativeBuildInputs = [
      cmake
      ninja
    ];
    propagatedBuildInputs = [
      freetype
      lunasvg
      plutovg
    ];
    cmakeFlags = [
      (lib.cmakeBool "BUILD_SHARED_LIBS" false)
      (lib.cmakeBool "CMAKE_POSITION_INDEPENDENT_CODE" true)
      (lib.cmakeBool "RMLUI_SVG_PLUGIN" true)
      (lib.cmakeFeature "RMLUI_FONT_ENGINE" "freetype")
      (lib.cmakeBool "RMLUI_COMPILER_OPTIONS" false)
      (lib.cmakeBool "RMLUI_INSTALL_RUNTIME_DEPENDENCIES" false)
    ];
  };

  # Header/source-only, at upstream's pinned version. (python312Packages is no
  # longer fully supported in nixpkgs.)
  nanobind = fetchFromGitHub {
    owner = "wjakob";
    repo = "nanobind";
    tag = "v2.12.0";
    fetchSubmodules = true;
    hash = "sha256-s9TshE3V50BtrnVv56j4BxZOloNsOVgi0PUT6xyF7yY=";
  };

  # Same redist archive upstream would download at configure time.
  nvjpeg2k = fetchzip {
    url = "https://developer.download.nvidia.com/compute/nvjpeg2000/redist/libnvjpeg_2k/linux-x86_64/libnvjpeg_2k-linux-x86_64-0.9.0.43-archive.tar.xz";
    hash = "sha256-M/6tmQvHa5ga/bOQM8ZOGbRwBAysVlbyZ91r0pWbhsA=";
  };

  nfd = fetchFromGitHub {
    owner = "btzy";
    repo = "nativefiledialog-extended";
    tag = "v1.3.0";
    hash = "sha256-JrwJP7zt/4oW4OQHCEM23k+zm6j1AVglGJowwkWc29k=";
  };

  # vcpkg is replaced by nixpkgs; upstream insists on *some* toolchain file.
  noVcpkg = writeText "no-vcpkg.cmake" "";
in
cudaStdenv.mkDerivation (finalAttrs: {
  pname = "lichtfeld-studio";
  inherit version src;

  # Not under $out directly: the bundled layout (uv next to the binary,
  # extensions/, python/) would otherwise collide in user profiles.
  prefix = "${placeholder "out"}/opt/lichtfeld-studio";

  postPatch = ''
    # Release tarballs lack stb_truetype.h (vcpkg's assimp normally provides it).
    ln -s ${stb}/include/stb/stb_truetype.h external/stb_truetype.h

    # No nvidia-smi in the sandbox, so set the GPU architecture explicitly.
    substituteInPlace CMakeLists.txt \
      --replace-fail 'set(LichtFeld-Studio_CUDA_ARCH "86")' \
                     'set(LichtFeld-Studio_CUDA_ARCH "${cudaArch}")'

    # Do not force glslang out of a vcpkg tree.
    sed -i '/^set(glslang_DIR /,+1d' src/visualizer/CMakeLists.txt

    # The install-time license notice generator only understands vcpkg trees.
    sed -i '/^install(CODE "$/,/^" COMPONENT runtime)$/d' CMakeLists.txt

    # Use nixpkgs' uv instead of downloading one.
    sed -i -E 's/^(fetch_uv|copy_uv_to_build|install_uv)\(\)$//' src/python/CMakeLists.txt
  '';

  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
    perl
    git
    makeWrapper
    wrapGAppsHook3
    copyDesktopItems
    autoAddDriverRunpath
    cudaPackages.cuda_nvcc
    shader-slang
    glslang
    wayland-scanner
    python312
  ];

  buildInputs = [
    cudaPackages.cuda_cudart
    (lib.getOutput "static" cudaPackages.cuda_cudart)
    cudaPackages.libcurand
    cudaPackages.cuda_profiler_api
    cudaPackages.nvtx
    cudaPackages.cuda_nvml_dev # nvml.h; the library itself comes from the driver
    cudaPackages.libnvjpeg
    (lib.getOutput "static" cudaPackages.libnvjpeg)
    cudaPackages.cuda_culibos # needed by static nvjpeg

    apriltag
    args
    assimp
    cppzmq
    curl
    eigen
    ffmpeg_8
    fmt
    freetype
    glm
    glslang
    gtk3
    libarchive
    libdeflate
    libjpeg
    libplacebo
    libpng
    libtiff
    libwebp
    lunasvg
    nlohmann_json
    onetbb
    openexr
    openssl
    openxr-loader
    python312
    rmlui
    sdl3
    shader-slang
    spdlog
    vulkan-volk
    vulkan-headers
    vulkan-loader
    vulkan-memory-allocator
    wayland
    libx11
    xxhash
    zeromq
    zlib
    zstd
  ];

  env = {
    # Read by GenerateGitVersion.cmake, since there is no .git directory.
    GITHUB_REF_TYPE = "tag";
    GITHUB_REF_NAME = "v${version}";
  };

  cmakeBuildType = "Release";

  cmakeFlags = [
    # Upstream joins these onto the prefix, so they must be relative.
    (lib.cmakeFeature "CMAKE_INSTALL_BINDIR" "bin")
    (lib.cmakeFeature "CMAKE_INSTALL_LIBDIR" "lib")
    (lib.cmakeFeature "CMAKE_INSTALL_INCLUDEDIR" "include")
    (lib.cmakeFeature "CMAKE_INSTALL_DATADIR" "share")
    (lib.cmakeFeature "CMAKE_TOOLCHAIN_FILE" "${noVcpkg}")
    (lib.cmakeBool "BUILD_TESTS" false)
    (lib.cmakeBool "BUILD_PYTHON_STUBS" false)
    (lib.cmakeBool "ENABLE_COMPILER_CACHE" false)
    (lib.cmakeBool "LFS_ENFORCE_LINUX_GUI_BACKENDS" false)
    (lib.cmakeBool "LFS_DEV_IMPORT_SOURCE_RESOURCES" false)
    (lib.cmakeBool "LFS_DEV_IMPORT_SOURCE_PYTHON" false)
    (lib.cmakeFeature "nanobind_DIR" "${nanobind}/cmake")
    (lib.cmakeBool "FETCHCONTENT_FULLY_DISCONNECTED" true)
    (lib.cmakeFeature "FETCHCONTENT_SOURCE_DIR_NATIVEFILEDIALOG_EXTENDED" "${nfd}")
    (lib.cmakeFeature "FETCHCONTENT_SOURCE_DIR_NVJPEG2K_HEADERS" "${nvjpeg2k}")
  ];

  preConfigure = ''
    export HOME=$TMPDIR
  '';

  # nvcc is very memory hungry.
  preBuild = ''
    if [ "$NIX_BUILD_CORES" -gt 16 ]; then export NIX_BUILD_CORES=16; fi
  '';

  dontWrapGApps = true;

  postInstall = ''
    # Built but not installed by upstream's CMake.
    find . -name 'liblfs_rmlui.so*' -exec cp -P -t $prefix/lib {} +
    find . \( -name 'libOpenMesh*.so*' \) -exec cp -P -t $prefix/lib {} +

    ln -s ${lib.getExe uv} $prefix/bin/uv
    # Upstream only looks for this inside its own FetchContent directory.
    cp -P -t $prefix/lib \
      ${nvjpeg2k}/lib/${lib.versions.major cudaPackages.cuda_cudart.version}/libnvjpeg2k.so*
    install -Dm644 $src/THIRD_PARTY_LICENSES.md -t $prefix

    install -Dm644 $src/src/visualizer/gui/assets/icon/icon.svg \
      $out/share/icons/hicolor/scalable/apps/lichtfeld-studio.svg
  '';

  # Drop build-directory RPATH entries, make sibling libraries resolvable.
  preFixup = ''
    find $prefix -type f \( -name '*.so*' -o -executable \) | while read -r f; do
      old=$(patchelf --print-rpath "$f" 2>/dev/null) || continue
      new=$(echo "$old" | tr ':' '\n' | grep -v -e "^$NIX_BUILD_TOP" -e '^$' | paste -sd:)
      patchelf --set-rpath "$prefix/lib''${new:+:$new}" "$f"
    done
  '';

  postFixup = ''
    makeWrapper $prefix/bin/LichtFeld-Studio $out/bin/LichtFeld-Studio \
      "''${gappsWrapperArgs[@]}" \
      --prefix LD_LIBRARY_PATH : ${
        lib.makeLibraryPath [
          vulkan-loader
          stdenv.cc.cc
          zlib
        ]
      }
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "lichtfeld-studio";
      desktopName = "LichtFeld Studio";
      comment = "3D Gaussian Splatting studio";
      exec = "LichtFeld-Studio %F";
      icon = "lichtfeld-studio";
      categories = [ "Graphics" "3DGraphics" ];
    })
  ];

  passthru = { inherit rmlui args; };

  meta = {
    description = "3D Gaussian Splatting studio for training, viewing and editing";
    homepage = "https://github.com/MrNeRF/LichtFeld-Studio";
    license = lib.licenses.gpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "LichtFeld-Studio";
  };
})
