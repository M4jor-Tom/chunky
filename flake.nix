{
  description = "chunky — split large repo files into committable chunks and rebuild them";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        chunky = pkgs.writeShellApplication {
          name = "chunky";
          runtimeInputs = with pkgs; [ coreutils findutils gnugrep gnused bash ];
          text = ''exec bash ${./chunky.sh} "$@"'';
        };
        mkApp = verb: {
          type = "app";
          program = "${pkgs.writeShellScript "chunky-${verb}" ''
            exec ${chunky}/bin/chunky ${verb} "$@"
          ''}";
        };
      in {
        packages.default = chunky;
        apps = {
          default = mkApp "chunk";
          chunk = mkApp "chunk";
          rebuild = mkApp "rebuild";
          verify = mkApp "verify";
        };
      });
}
