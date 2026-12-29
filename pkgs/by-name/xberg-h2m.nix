{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  aws-lc,
  cacert,
  pkg-config,
  installShellFiles,
  versionCheckHook,
  nix-update-script,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "xberg-h2m";
  version = "4.3.0";

  src = fetchFromGitHub {
    owner = "xberg-io";
    repo = "html-to-markdown";
    tag = "v${finalAttrs.version}";
    hash = "sha256-oEwNqdZPumTP6HJ6l07RZ0+6ixSOXa2Oc5dtleXhoVk=";
  };

  cargoHash = "sha256-evB1WLHb3wOQ/x4WQx10LpUn5uVSxIug7nWMIOmAE3A=";

  # the workspace also holds the bindings for other languages
  buildAndTestSubdir = "crates/html-to-markdown-cli";

  nativeBuildInputs = [
    pkg-config
    installShellFiles
  ];
  buildInputs = [ aws-lc ];

  postInstall = lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    installShellCompletion --cmd h2m \
      --bash <($out/bin/h2m --generate-completion bash) \
      --fish <($out/bin/h2m --generate-completion fish) \
      --zsh <($out/bin/h2m --generate-completion zsh)
  '';

  # the tests expect the default level, which an empty RUST_LOG disables
  logLevel = "warn";
  # the tests fetch from a local server, building the client needs CA certificates
  nativeCheckInputs = [ cacert ];
  __darwinAllowLocalNetworking = true;

  passthru.updateScript = nix-update-script { };

  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckProgramArg = "--version";
  doInstallCheck = true;

  strictDeps = true;
  __structuredAttrs = true;

  meta = {
    description = "Convert HTML to Markdown or Djot with configurable output styles";
    homepage = "https://github.com/xberg-io/html-to-markdown";
    changelog = "https://github.com/xberg-io/html-to-markdown/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ mirkolenz ];
    mainProgram = "h2m";
  };
})
