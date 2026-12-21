{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
}:

let
  releases = {
    aarch64-darwin = {
      platform = "aarch64-macos";
      hash = "sha256-Sz28kybJNZVMbn9/EZ1eCRm36chkfnE/QVuHvQNoE8o=";
    };
    x86_64-linux = {
      platform = "x86_64-linux";
      hash = "sha256-yWs5l/apmTsRPT9oDUwHmVg9rOUbxjKYA7NNnsnHGyU=";
    };
  };
  release = releases.${stdenvNoCC.hostPlatform.system};
  inherit (stdenvNoCC.hostPlatform) isLinux;
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "obscura";
  version = "0.2.9";

  src = fetchurl {
    url = "https://github.com/h4ckf0r0day/obscura/releases/download/v${finalAttrs.version}/obscura-${release.platform}.tar.gz";
    inherit (release) hash;
  };

  sourceRoot = ".";
  nativeBuildInputs = lib.optional isLinux autoPatchelfHook;
  buildInputs = lib.optional isLinux stdenv.cc.cc.lib;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 -t "$out/bin" obscura obscura-worker
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    test -x "$out/bin/obscura-worker"
    test "$("$out/bin/obscura" --version)" = "obscura ${finalAttrs.version}"
    runHook postInstallCheck
  '';

  meta = {
    description = "Headless browser and command-line webpage reader";
    homepage = "https://github.com/h4ckf0r0day/obscura";
    license = lib.licenses.asl20;
    mainProgram = "obscura";
    platforms = builtins.attrNames releases;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
