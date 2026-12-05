# Nickel.
{ pkgs, ... }:
{
  description = "Nickel development environment with the nls language server";

  tools = with pkgs; [
    # Toolchain: nickel formats and typechecks on its own
    nickel

    # Language server
    nls

  ];

  trivy = true;

  quality = ''
    # `nickel format` is `style`'s; here each file is type-checked.
    for_each '*.ncl' nickel typecheck
  '';

  style = ''
    run_on '*.ncl' nickel format --in-place
  '';
}
