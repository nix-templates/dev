# Terminal-slides.
{ pkgs, ... }:
{
  description = "Terminal-slides environment: Presenterm, Mermaid, Typst and markdown linting";

  # Never found by itself: slides are Markdown like any other.
  marks = [ ];

  tools = with pkgs; [
    # Slide rendering
    presenterm
    mermaid-cli
    typst
    pandoc

    # Language servers for the slide markdown
    marksman
    harper

    # Linters
    markdownlint-cli2
    vale

    # Formatter
    prettier

  ];

  quality = ''
    run markdownlint-cli2 --config ${../config/defaults.markdownlint-cli2.yaml} '**/*.md'
    when .vale.ini vale .
  '';

  style = ''
    run_prettier --write --log-level warn '**/*.md'
  '';
}
