{
  fetchurl,
  makeWrapper,
  nodejs_26,
  symlinkJoin,
}:

# Node and npm at their latest stable majors, for every machine that has Node.
# nixpkgs' Node 26 bundles npm 11, and nixpkgs does not package npm 12, so this
# swaps in npm from its registry tarball, which bundles its own dependencies.
# Move `npmVersion` when a release has passed the seven-day cooldown
# (docs/adr/0003-seven-day-cooldown.md).
let
  nodejs = nodejs_26;
  npmVersion = "12.2.3";
  npm = fetchurl {
    url = "https://registry.npmjs.org/npm/-/npm-${npmVersion}.tgz";
    hash = "sha256-+gcR3VE/oThrutOWKiksuBNGHLV97fB9brfv523/6Jc=";
  };
in
symlinkJoin {
  name = "nodejs-${nodejs.version}-npm-${npmVersion}";
  paths = [ nodejs ];
  nativeBuildInputs = [ makeWrapper ];
  postBuild = ''
    rm -r $out/lib/node_modules/npm $out/bin/npm $out/bin/npx
    mkdir -p $out/lib/node_modules/npm
    tar -xzf ${npm} -C $out/lib/node_modules/npm --strip-components=1
    for tool in npm npx; do
      makeWrapper ${nodejs}/bin/node $out/bin/$tool \
        --add-flags $out/lib/node_modules/npm/bin/$tool-cli.js
    done
  '';
  passthru = { inherit (nodejs) version; };
  inherit (nodejs) meta;
}
