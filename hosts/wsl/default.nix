{
  inputs,
  pkgs-unstable,
  ...
}:
let
  home-manager = inputs.home-manager;
in
home-manager.lib.homeManagerConfiguration {
  pkgs = pkgs-unstable;
  extraSpecialArgs = {
    inherit pkgs-unstable;
  };
  modules = [
    ../../modules/home-manager # default home-manager config
    ./home # host-specific home-manager config
  ];
}
