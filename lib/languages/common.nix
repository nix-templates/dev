# What every project gets, whatever its languages: editorconfig and secret
# scanning, and the formatter for the flake itself. semgrep and trivy join when
# one of the project's languages asks for them.
#
# typos is in the shell for spelling by hand, and no command runs it: in a
# project written in more than one language, or full of names, a spelling check
# mostly reports words that are right.
{ pkgs, ... }:
{
  tools = with pkgs; [
    gitleaks
    typos
    editorconfig-checker
    nixfmt
  ];

  quality = ''
    # What no formatter looks after: the file's encoding, line endings, a final
    # newline and trailing spaces. Indentation and line length are each
    # language formatter's, and `style` applies them; this check cannot tell a
    # line aligned with an opening bracket from one indented wrong.
    run editorconfig-checker -format gcc -no-color -disable-indent-size -disable-indentation -disable-max-line-length -exclude '(^|/)(\.direnv|\.venv|\.git|node_modules|vendor|result|dist|build|target)/'
  '';

  security = ''
    # --verbose names each finding's file, line and rule; the secret stays redacted.
    run gitleaks dir . --no-banner --redact --verbose
  '';
}
