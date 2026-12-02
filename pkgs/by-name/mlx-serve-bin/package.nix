{
  lib,
  mkGitHubBinary,
}:
# The release bundles MLX with its precompiled Metal kernels, which nixpkgs cannot build.
mkGitHubBinary {
  owner = "ddalcu";
  repo = "mlx-serve";
  file = ./release.json;
  assets.aarch64-darwin = "mlx-serve-bin-macos-arm64.tar.gz";
  versionPrefix = "v";

  # the binary loads its libraries and kernels from the `lib` directory beside it
  installPhase = ''
    runHook preInstall

    mkdir -p $out/libexec $out/bin
    cp -R . $out/libexec/mlx-serve
    ln -s $out/libexec/mlx-serve/mlx-serve $out/bin/mlx-serve

    runHook postInstall
  '';

  # The binary carries a Developer ID signature that stripping would break.
  dontFixup = true;

  # no version check, since even `--version` needs a Metal device, which the build sandbox lacks

  meta = {
    description = "LLM inference server for Apple silicon on MLX and llama.cpp";
    license = with lib.licenses; [
      mit
      asl20
    ];
    maintainers = with lib.maintainers; [ mirkolenz ];
  };
}
