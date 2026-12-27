{
  lib,
  mkHerdrPlugin,
  rustPlatform,
  fetchFromGitHub,
  nix-update-script,
  bashNonInteractive,
  bat,
  delta,
  gitMinimal,
  glow,
}:
mkHerdrPlugin (finalAttrs: {
  pname = "herdr-file-viewer";
  version = "2.0.0";
  pluginId = "herdr-file-viewer";

  src = fetchFromGitHub {
    owner = "smarzban";
    repo = "file-viewer";
    tag = "v${finalAttrs.version}";
    hash = "sha256-gXOwoHHVVJZ0MfiznerKeYLGEdtpvxcmjXoeGXmQhlg=";
  };

  binary = rustPlatform.buildRustPackage {
    inherit (finalAttrs) pname version src;
    cargoHash = "sha256-n9/erZrgxcSW1bN2M/Cl5yLlCYF8tS5Z1ZeiwdVmHds=";
    # the integration tests drive a pty and expect a herdr server
    cargoTestFlags = [ "--lib" ];
    # run /bin/kill, which the build sandbox denies, and rely on tight deadlines
    checkFlags = [ "--skip=proc::tests" ];
    nativeCheckInputs = [ gitMinimal ];
    meta.mainProgram = "file-viewer";
  };
  binaryPath = "target/release/file-viewer";
  interpreters = [ bashNonInteractive ];
  pluginFiles = [
    "scripts/open-file-viewer.sh"
    "scripts/open-file-viewer-at.sh"
    "scripts/open-file-viewer-tab.sh"
  ];

  # the content pane renders through these when they are on PATH
  runtimeInputs = [
    bat
    delta
    gitMinimal
    glow
  ];
  # the version is pinned in-tree, so the viewer's own release check is noise
  extraWrapperArgs = [
    "--set"
    "FILE_VIEWER_NO_UPDATE_CHECK"
    "1"
  ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Git-aware, read-only file viewer for herdr";
    homepage = "https://github.com/smarzban/file-viewer";
    changelog = "https://github.com/smarzban/file-viewer/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ mirkolenz ];
  };
})
