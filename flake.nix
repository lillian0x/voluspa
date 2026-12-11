{
  description = "flux manifests repo with pre-commit hooks";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    systems.url = "github:nix-systems/default";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  outputs = {
    nixpkgs,
    systems,
    git-hooks,
    ...
  }: let
    supportSystems = import systems;
    forAllSystems = nixpkgs.lib.genAttrs supportSystems;
    pkgsFor = system: import nixpkgs {inherit system;};
    mkPreCommitCheck = system: let
      pkgs = pkgsFor system;
    in
      git-hooks.lib.${system}.run {
        src = ./.;
        excludes = ["gotk-components\\.yaml$" "gotk-sync\\.yaml$"];
        hooks = {
          alejandra = {
            enable = true;
            settings.verbosity = "quiet";
          };
          check-yaml.enable = true;
          yamlfmt = {
            enable = true;
            settings.lint-only = false;
          };
          kube-linter = {
            enable = true;
            name = "kube-linter";
            entry = "${nixpkgs.lib.getExe' pkgs.kube-linter "kube-linter"} lint .";
            excludes = [
              "clusters/\\w{1,}/flux-system/gotk-components.yaml"
            ];
            language = "unsupported";
            pass_filenames = false;
            files = "\\.ya?ml$";
          };
        };
      };
  in {
    checks = forAllSystems (system: {
      pre-commit-check = mkPreCommitCheck system;
    });
    formatter = forAllSystems (system: let
      pkgs = pkgsFor system;
      check = mkPreCommitCheck system;
      inherit (check.config) configFile package;
    in
      pkgs.writeShellScriptBin "pre-commit-run" ''
        ${pkgs.lib.getExe package} run --all-files --config ${configFile}
      '');
    devShells = forAllSystems (system: let
      pkgs = pkgsFor system;
      check = mkPreCommitCheck system;
    in {
      default = pkgs.mkShell {
        inherit (check) shellHook;
        buildInputs = with pkgs;
          [
            kustomize
            trivy
            fluxcd
            kubectl-cnpg
          ]
          ++ check.enabledPackages;
      };
    });
  };
}
