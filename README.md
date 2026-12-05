# dev

[![check](https://github.com/nix-templates/dev/actions/workflows/check.yml/badge.svg)](https://github.com/nix-templates/dev/actions/workflows/check.yml)

Project-aware development environments and checks, built with Nix.

`dvt` discovers the languages, supported frameworks and configured tools in an
existing repository, then generates a `flake.nix` for them. It keeps project
checks attached to their existing dependencies and configuration. Additional
framework tools live in separate, pinned Nix environments.

Every environment exposes the same five commands in the terminal and CI:

| Command | What it runs |
| :--- | :--- |
| `quality` | Configured static analysis, type checks and framework diagnostics. |
| `style` | Configured formatters. `style --check` checks a source copy and reports changes. |
| `security` | Configured security tools, or language defaults for secrets, dependencies and SAST. |
| `architecture` | Existing dependency and boundary checks, plus optional built-in architecture rules. |
| `tests` | Project test runners. Additional modes depend on the selected language/profile. |

## Start with your project

Run these from the repository root:

```shell
nix run github:nix-templates/dev#dvt -- inspect
nix run github:nix-templates/dev#dvt -- init
nix develop
quality
architecture
tests
```

`inspect` reports each component's languages, framework release lines and tool
configuration without running application code. Bare `init` uses that discovery
to create `flake.nix` and `.envrc`. Components in a repository with several
projects keep their own working directories and run in separate environments;
the root commands collect their results.

Existing category scripts and recognized tool configurations take precedence
over defaults for that category. For example, architecture checks can use
import-linter, dependency-cruiser, Deptrac, Packwerk or configured JVM build
plugins with their existing rules. **`architecture.toml` is optional.**

Initialization does not install application dependencies or rewrite manifests,
lockfiles or tool configuration. Missing project tools fail with an explanation.
Use your existing dependency manager to prepare the project environment.
Initialization refuses to overwrite `flake.nix` or `.envrc`; `init --dry-run`
prints the proposed files as JSON for review or integration into an existing
flake. `--exclude <path>` omits a directory from discovery.

## Choose a framework or language

For a new project, or an explicit selection:

```shell
nix run github:nix-templates/dev#dvt -- init rails --framework-version 7.2
nix run github:nix-templates/dev#dvt -- init sveltekit --framework-version 2
nix run github:nix-templates/dev#dvt -- init rust
nix run github:nix-templates/dev#dvt -- list
```

The registry currently has **81 framework profiles, 120 release-line
selections across 24 language modules, and defaults for all 69 language
modules**. This is broad coverage, not every framework or configuration.
`dvt describe <framework-or-language>` shows compatibility notes and primary
sources. The [framework guide](docs/frameworks.md) distinguishes real application
fixtures, tool fixtures, adapter tests and researched candidates.

A framework selection records its release line. Commands check that selection
against installed or locked metadata and reject mismatches. Tool bundles keep
their parsers and plugins together; checks that need application imports or
framework plugins use the project's existing environment. Commit `flake.lock`
to pin Nix inputs. Older runtimes and independently pinned tool package sets can
be selected explicitly in the generated flake.

## Language templates

```shell
nix flake init -t github:nix-templates/dev#rust
direnv allow        # or: nix develop
```

Pick any name from the [tables below](#templates).

You get a short `flake.nix` that names your language. The tool list itself
stays here, in [`lib/languages/`](./lib/languages/). That is on purpose:
`nix flake update dev` hands you every tool that gets added later, and you
never copy a new version of a template by hand.

A project in several languages lists several names:

```nix
languages = [ "rust" "python" "nix" ];
```

This explicit `mkProject` setup combines language toolsets in one shell.
Use discovered `mkWorkspace` components when projects need separate environments.

Don't like what a language brings? Copy its file from `lib/languages/` next to
your flake, edit it, and list the path instead of the name:
`languages = [ ./rust.nix ]`.

## Defaults and existing configuration

Language defaults make many checks conditional on a configuration file. No `deny.toml`,
no cargo-deny. No `.go-arch-lint.yml`, no go-arch-lint. A new project starts
quiet and gets stricter as you add config.

Default categories also include shared repository checks: `editorconfig-checker`
and `gitleaks`. A discovered configured category replaces that category’s
defaults, including its shared checks; review `dvt inspect` to see which tools
will own it.

`style` is the formatters and `quality` is the linters, so a finding shows up
once, in the command named after it. `style --check` runs every formatter on a
copy and fails when a file would change; `quality` does not run them again.

Some rules stay out of `quality` because they report taste, not mistakes:

- No spell checker. `typos` and `codespell` are in the shell for when you want
  them, but a project in two languages or full of names mostly gets told its
  right words are wrong.
- `editorconfig-checker` checks encoding, line endings, the final newline and
  trailing spaces. Indentation and line length belong to the formatters.
- ruff runs its defaults minus the rules that only pick one way of writing the
  same thing (`%` formatting, `dict()` calls, `re.I`, nested `if` and `with`).
  The list is `ruff_ignore` in [`lib/helpers.sh`](./lib/helpers.sh).
- markdownlint starts from [`lib/config/defaults.markdownlint-cli2.yaml`](./lib/config/defaults.markdownlint-cli2.yaml):
  no line length, table style, inline HTML, bare URLs, bold headings or
  first-line heading. Your own `.markdownlint-cli2.yaml` still overrides it.
- perlcritic runs at severity 4.
- qmllint gets Qt's own modules. The warnings that need your project's own
  modules and C++ types stay off until a `.qmllint.ini` (which
  `qt_add_qml_module` writes) says otherwise.

A command says what it left out. Every tool it skips gets a line,
`:: skipping cargo-deny (no deny.toml here)`. And when nothing at all ran for
one of your languages, you get `:: checked nothing: tests for python`.

## Architecture rules

`architecture` runs configured architecture tools with their own rules and
project dependencies. It does not require a common configuration format. If no
architecture check is configured, it exits with status 2 rather than reporting
success.

You can also opt into the built-in source analysis by adding `architecture.toml`.
That engine checks layer boundaries and purity alongside configured tools:

```toml
version = 1

[[layer]]
name = "core"
paths = ["src/core"]
pure = true

[[layer]]
name = "adapters"
paths = ["src/adapters"]
may_use = ["core"]

[[layer]]
name = "app"
paths = ["src"]
may_use = ["core", "adapters"]
```

Two rules, and that is all of it:

- **Layers.** A file may use its own layer and the layers its layer names.
- **Purity.** A `pure` layer is a functional core. Same input, same output, and
  nothing outside the function changes. So no files, network, clock,
  environment, randomness, threads or shared state in there.

Test files sit outside the layers. They are not checked, and code in a layer
may not use them.

A failure tells you where, why, and what to do about it:

```text
core/plan.py:2: layer: 'core' may not use 'adapters': adapters.disk is adapters/disk.py
    fix: 'core' may use no other layer. Move what both need into a layer 'core' may use,
    or define the interface in 'core' and implement it in 'adapters'.
```

That last line is written for coding agents as much as for people. An agent
that hits it gets told how to fix the design, which beats it papering over
the error.

### Baselines for built-in rules

Existing code won't pass new rules on day one. So:

```shell
architecture --explain   # which file landed in which layer
architecture --accept    # write today's violations to architecture-baseline.json
```

After that, known violations pass and new ones fail. The baseline can only
shrink. Fix a violation and `architecture` fails until `architecture --prune`
takes it off the list.

In CI, run `architecture --since origin/main`. It also fails when someone grew the
baseline, or made the check pass by loosening the rules: dropping `pure`,
widening `may_use`, excluding the file, or moving it to a layer that asks
less. Rules may only get stricter. `--allow-weaker` is for the one change
where loosening them was agreed.

### What the built-in engine reads

55 languages. `architecture --languages` lists them with their file types.

| How a file names what it uses | Languages |
| :--- | :--- |
| A reader of its own | Rust (crate dependencies from every `Cargo.toml`, then `use` paths), Python (the syntax tree, notebooks included), JavaScript and TypeScript, C and C++ |
| A declared package or module | Java, Kotlin, Groovy, Scala, C#, F#, PHP, Haxe, Perl, Elixir, Erlang, Haskell, PureScript, Elm, Clojure, Fortran, Rego, VHDL |
| A path to a file or directory | Go, CUE, Dart, Lua, Nim, Crystal, Zig, V, Odin, Gleam, Lean, Racket, Julia, R, Nix, Dhall, Nickel, shell, PowerShell, Protobuf, GraphQL, Solidity, Terraform, QML, CMake, Typst, LaTeX, Prolog, Verilog, assembly |
| A convention | Swift (a target is a directory under `Sources/`), OCaml (a file is a module, a dune library is a directory), Ruby (`require`, and constants the way Zeitwerk maps them to files) |

What counts as impure differs per language: `java.io` and
`System.currentTimeMillis()` in Java, `os` and goroutines in Go, `IO` in a
type signature in Haskell. The lists are in
[`languages.py`](./lib/layers/layers/languages.py) and
[`effects.py`](./lib/layers/layers/effects.py).

It reads source text, not the compiler's view. That makes it close, not
exact: macros, names built at run time and build-system path mappings are
invisible to it. When it guesses your import roots wrong, set them with
`[sources] roots`. A file it cannot parse fails the check. It never passes
unread. In a git checkout it reads what git tracks or would add, so whatever
`.gitignore` leaves out stays out. A script with no file extension is read as
the language its `#!` line names.

Some languages have a real architecture tool of their own. `architecture`
runs it independently of the built-in rules, when configured: go-arch-lint, `cargo deny check
bans`, deptry and import-linter, dependency-cruiser and knip, the Maven
enforcer, Gradle's `buildHealth`, sbt-explicit-dependencies, `mix xref`,
`rebar3 xref`, deptrac, packwerk, weeder, `dependency_validator`, periphery
and `buf breaking`.

More settings: `strict = true` fails on files in no layer, `exclude` skips
paths, `forbid_external` keeps packages out of a layer, `hint` adds your own
advice to a layer's failures, and `[purity] allow` and `forbid` adjust what
counts as pure. `apart = true` on a layer keeps the entries under its `paths`
apart, which is how you say that apps or plugins do not use each other.

## In your own flake

Use `mkProject` for an explicit environment, or `mkWorkspace` for isolated
components with shared dispatch commands. An explicit project looks like this:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    dev.url = "github:nix-templates/dev";
    dev.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    { self, nixpkgs, dev }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      project = dev.lib.mkProject {
        inherit pkgs;
        languages = [ "rust" "python" ];
        src = self;
      };
    in
    {
      devShells.x86_64-linux.default = project.devShell;
      checks.x86_64-linux = project.checks;
    };
}
```

The tools are built from the `pkgs` you pass in, so they match what your
project builds with.

| Argument | What it is |
| :--- | :--- |
| `pkgs` | Your package set. The only required one. |
| `languages` | Names, paths to your own language files, or both. |
| `src` | Your source tree, `self` in a flake. Enables the built-in rules check when `architecture.toml` exists. |
| `frameworks` | Named release-line selections or custom profiles. |
| `configured` | Category commands using existing project tools and configuration. |
| `toolPkgs` | A separately pinned package set for additional tooling. |
| `rustToolchain` | Your pinned Rust toolchain. Clippy changes its lints every release, so pin it. |
| `python` | Another Python interpreter. |
| `extraTools` | More packages for the shell. |
| `options.pythonVenv` | `true` makes and activates a `.venv` when you enter the shell. |

It returns `devShell`, the pieces for a shell of your own (`packages`,
`tools`, `env`), the five `commands` as packages for CI, and `checks`.
The [`project`](./project/) template is this, for every system, with a
starting `architecture.toml`.

## In CI

One command runs any of the five on a checkout:

```shell
nix run github:nix-templates/dev#ci -- quality
```

A project with a flake of its own, where `quality` is in the default dev shell,
runs it there. Your `flake.lock` decides the tools, same as on your machine.
A project without one gets a dev shell made on the spot: `ci` reads the files
git tracks, works out the languages and asks `mkProject` for them.
`ci --languages` shows what it found.

CI runs `style --check` to check formatting on a source copy. Architecture
checks use the command in your environment, including existing project tools;
`architecture.toml` is only needed for the optional built-in engine. A command
with no configured architecture check exits 2. Run `dvt init` before adopting
the generated environment in CI so discovery choices are reviewed and pinned.

It exits 0 when the check passed, 1 when it found something and 2 when it
could not run. Arguments go to the command:
`ci architecture --since origin/main`.

A GitLab job, five times over:

```yaml
check:
  image: nixos/nix
  variables:
    NIX_CONFIG: experimental-features = nix-command flakes
  parallel:
    matrix:
      - COMMAND: [style, security, quality, architecture, tests]
  script:
    - nix run github:nix-templates/dev#ci -- $COMMAND
```

A GitHub Actions step:

```yaml
- uses: DeterminateSystems/nix-installer-action@main
- run: nix run github:nix-templates/dev#ci -- quality
```

### Pin it

The line above takes whatever `main` is today. A revision of this repository
is one set of tools, because its `flake.lock` names the nixpkgs they come
from. So in CI, name the revision:

```shell
nix run github:nix-templates/dev/<revision>#ci -- quality
```

A project with its own flake does not care: its tools come from its own lock.

Want the tools from another nixpkgs? Add
`--override-input nixpkgs github:NixOS/nixpkgs/<revision>`, with a revision of
`nixos-unstable`. The tool lists here follow it, and a release branch can lack
a tool, in which case no dev shell can be made and `ci` exits 2.

The first line of a run says what it used:

```text
ci: quality in a dev shell made for nix, shell by nix-templates/dev 4c1d329e9187 with nixpkgs d5cc68339997
```

Asking Nix for a dev shell takes seconds, so `ci` asks once and keeps the
shell's script in `~/.cache/nix-templates-dev`. The other four commands of a
pipeline then start in a fraction of a second, as long as the jobs share that
directory. `XDG_CACHE_HOME` moves it. The kept script is run as it is, so
share the directory only between jobs that may run each other's code.

### Green means checked

A run that passed without checking anything says so:

```text
ci: checked nothing (language): tests ran nothing for python
```

| Case | What happened |
| :--- | :--- |
| `no-languages` | None of the languages here was found, so only `editorconfig-checker` and `gitleaks` ran. |
| `no-tool` | The command ran no tool at all. |
| `language` | A language has tools for this command and none of them ran. Python without tests, say. |
| `no-layer-files` | `architecture` read files and `architecture.toml` puts none of them in a layer. |
| `no-comparison` | The revision you gave `--since` has no `architecture.toml`. |
| `own-command` | The command is the project's own program, not one from here. |

`ci --strict tests` fails on any of them. `ci --strict=language,no-tool tests`
fails on the ones you name.

## For coding agents

There is an MCP server. It lets an agent look up what the library has and
write the flake for the project it is working on.

```json
{
  "mcpServers": {
    "nix-dev": {
      "command": "nix",
      "args": ["run", "github:nix-templates/dev#mcp"]
    }
  }
}
```

| Tool | What it does |
| :--- | :--- |
| `list_languages` | Every language, with its test modes, whether `architecture` reads it, and whether it has an architecture tool of its own. |
| `describe_language` | Every tool in one language's shell, and exactly what each command runs. |
| `generate_flake` | The `flake.nix` and `.envrc` for the languages you name. |
| `architecture_rules` | An `architecture.toml` from a list of layers, checked by the real parser. |

It writes nothing to disk. It hands back file contents and the agent decides.

## Templates

A tick under `architecture` means it reads that template's sources, so your
`architecture.toml` applies to them. `+ tool` means the language also has an
architecture tool of its own, which runs after the rules. `tests` lists the
extra modes next to plain `tests`.

### Systems and application languages

| Template | In the shell | `architecture` | `tests` |
| :--- | :--- | :--- | :--- |
| [`c-cpp`](./c-cpp/) | `cmake`, `ninja`, `meson`, `bear`, `gtest`, `lcov`, `doxygen`, ... | ✓ | ✓ |
| [`crystal`](./crystal/) | `crystal`, `shards`, `crystalline`, `ameba` | ✓ | ✓ |
| [`csharp`](./csharp/) | `dotnet-sdk`, `msbuild`, `mono`, `omnisharp-roslyn`, `csharpier`, `netcoredbg` | ✓ | ✓ coverage, mutation |
| [`dart`](./dart/) | `dart`, `flutter` | ✓ + tool | ✓ coverage |
| [`fortran`](./fortran/) | `gfortran`, `fpm`, `fortls`, `fprettify` | ✓ | ✓ |
| [`fsharp`](./fsharp/) | `dotnet-sdk`, `msbuild`, `fsautocomplete`, `fantomas` | ✓ | ✓ coverage, mutation |
| [`go`](./go/) | `go`, `gotools`, `gotestsum`, `delve`, `gopls`, `golangci-lint`, `go-tools`, ... | ✓ + tool | ✓ coverage, bench |
| [`haxe`](./haxe/) | `haxe`, `neko` | ✓ |  |
| [`java`](./java/) | `openjdk`, `maven`, `gradle`, `jdt-language-server`, `checkstyle`, `pmd`, `google-java-format`, ... | ✓ + tool | ✓ coverage, mutation |
| [`julia`](./julia/) | `julia`, `pandoc-cli` | ✓ | ✓ coverage |
| [`kotlin`](./kotlin/) | `kotlin`, `gradle`, `openjdk`, `kotlin-language-server`, `ktlint`, `detekt`, `ktfmt`, ... | ✓ + tool | ✓ coverage, mutation |
| [`nim`](./nim/) | `x86_64-unknown-linux-gnu-nim`, `nimble`, `nimlangserver`, `nph` | ✓ | ✓ |
| [`odin`](./odin/) | `odin`, `ols` | ✓ | ✓ |
| [`perl`](./perl/) | `perl`, `perlnavigator`, `PLS`, `Perl-Critic`, `Perl-Tidy` | ✓ | ✓ |
| [`php`](./php/) | `php-with-extensions`, `composer`, `phpactor`, `phpstan`, `psalm`, `php-codesniffer`, `php-cs-fixer`, ... | ✓ + tool | ✓ mutation |
| [`python`](./python/) | `python3`, `uv`, `basedpyright`, `ruff`, `mypy`, `vulture`, `bandit`, ... | ✓ + tool | ✓ coverage, mutation |
| [`racket`](./racket/) | `racket` | ✓ | ✓ |
| [`ruby`](./ruby/) | `ruby`, `ruby-lsp`, `solargraph`, `rubocop`, `bundler-audit` | ✓ + tool | ✓ |
| [`rust`](./rust/) | `cargo`, `rustc`, `clippy`, `rustfmt`, `cargo-edit`, `cargo-watch`, `cargo-nextest`, ... | ✓ + tool | ✓ coverage, mutation, bench |
| [`scala`](./scala/) | `scala`, `sbt`, `scala-cli`, `mill`, `coursier`, `openjdk`, `metals`, ... | ✓ + tool | ✓ coverage, mutation |
| [`swift`](./swift/) | `swift`, `sourcekit-lsp`, `swiftlint`, `swiftformat` | ✓ + tool | ✓ coverage |
| [`vlang`](./vlang/) | `vlang` | ✓ | ✓ |
| [`zig`](./zig/) | `zig`, `zls`, `lldb` | ✓ | ✓ |
| `qml` (library only) | `qtdeclarative` | ✓ |  |

### Functional languages

| Template | In the shell | `architecture` | `tests` |
| :--- | :--- | :--- | :--- |
| [`clojure`](./clojure/) | `clojure`, `leiningen`, `boot`, `babashka`, `clojure-lsp`, `clj-kondo`, `cljfmt`, ... | ✓ | ✓ coverage |
| [`elixir`](./elixir/) | `elixir`, `git`, `elixir-ls`, `nodejs`, `inotify-tools`, `libnotify`, `gigalixir` | ✓ + tool | ✓ coverage |
| [`elm`](./elm/) | `elm`, `elm-json`, `elm2nix`, `elm-language-server`, `elm-review`, `elm-test`, `elm-format`, ... | ✓ | ✓ |
| [`erlang`](./erlang/) | `erlang`, `rebar3`, `erlang-language-platform`, `erlfmt` | ✓ + tool | ✓ coverage |
| [`gleam`](./gleam/) | `gleam`, `erlang`, `rebar3`, `nodejs` | ✓ | ✓ |
| [`haskell`](./haskell/) | `ghc`, `cabal-install`, `stack`, `hoogle`, `haskell-language-server`, `hlint`, `ormolu`, ... | ✓ + tool | ✓ coverage, bench |
| [`lean4`](./lean4/) | `lean4` | ✓ | ✓ |
| [`ocaml`](./ocaml/) | `ocaml`, `opam`, `dune`, `utop`, `odoc`, `ocaml-lsp-server`, `ocamlformat` | ✓ | ✓ coverage |
| [`purescript`](./purescript/) | `purescript`, `spago-legacy`, `nodejs`, `esbuild` | ✓ | ✓ |

### JavaScript and the web

| Template | In the shell | `architecture` | `tests` |
| :--- | :--- | :--- | :--- |
| [`bun`](./bun/) | `bun`, `nodejs`, `typescript`, `typescript-language-server`, `vscode-langservers-extracted`, `biome`, `oxlint`, ... | ✓ + tool | ✓ coverage, mutation, browser |
| [`deno`](./deno/) | `deno` | ✓ | ✓ coverage, bench |
| [`graphql`](./graphql/) | `nodejs`, `pnpm`, `typescript`, `graphql-language-service-cli`, `typescript-language-server`, `eslint`, `biome`, ... | ✓ + tool | ✓ coverage, mutation, browser |
| [`node`](./node/) | `nodejs`, `pnpm`, `yarn`, `typescript`, `typescript-language-server`, `vscode-langservers-extracted`, `eslint`, ... | ✓ + tool | ✓ coverage, mutation, browser |
| [`typescript`](./typescript/) | `nodejs`, `pnpm`, `typescript`, `typescript-language-server`, `vscode-langservers-extracted`, `biome`, `eslint`, ... | ✓ + tool | ✓ coverage, mutation, browser |
| [`web`](./web/) | `nodejs`, `pnpm`, `typescript`, `typescript-language-server`, `vscode-langservers-extracted`, `tailwindcss-language-server`, `emmet-language-server`, ... | ✓ + tool | ✓ coverage, mutation, browser |

### Scripting and glue

| Template | In the shell | `architecture` | `tests` |
| :--- | :--- | :--- | :--- |
| [`assembly`](./assembly/) | `nasm`, `yasm`, `binutils`, `asm-lsp`, `radare2`, `lldb`, `gdb` | ✓ |  |
| [`groovy`](./groovy/) | `groovy`, `gradle`, `openjdk`, `groovy-language-server`, `npm-groovy-lint` | ✓ + tool | ✓ coverage |
| [`lua`](./lua/) | `lua`, `luajit`, `lua-language-server`, `selene`, `luacheck`, `stylua`, `busted` | ✓ | ✓ |
| [`powershell`](./powershell/) | `powershell`, `powershell-editor-services` | ✓ | ✓ |
| [`shell`](./shell/) | `bash-interactive`, `bats`, `bash-language-server`, `ShellCheck`, `shfmt`, `shellspec` | ✓ | ✓ |
| [`swi-prolog`](./swi-prolog/) | `swi-prolog` | ✓ |  |

### Configuration and policy languages

| Template | In the shell | `architecture` | `tests` |
| :--- | :--- | :--- | :--- |
| [`cue`](./cue/) | `cue`, `cuelsp` | ✓ | ✓ |
| [`dhall`](./dhall/) | `dhall`, `dhall-json`, `dhall-bash`, `dhall-docs`, `dhall-nix`, `dhall-lsp-server` | ✓ |  |
| [`nickel`](./nickel/) | `nickel`, `nls` | ✓ |  |
| [`nix`](./nix/) | `nixd`, `statix`, `deadnix`, `nixfmt`, `vulnix`, `nix-tree`, `nix-diff`, ... | ✓ | ✓ |
| [`opa`](./opa/) | `open-policy-agent`, `conftest`, `regal` | ✓ | ✓ |
| [`protobuf`](./protobuf/) | `protobuf`, `buf`, `grpcurl`, `protolint` | ✓ + tool |  |

### Infrastructure and operations

| Template | In the shell | `architecture` | `tests` |
| :--- | :--- | :--- | :--- |
| [`ansible`](./ansible/) | `ansible-core`, `sshpass`, `ansible-language-server`, `yaml-language-server`, `ansible-lint`, `yamllint`, `yamlfmt`, ... |  | ✓ |
| [`docker`](./docker/) | `docker-compose`, `docker-buildx`, `podman`, `buildah`, `skopeo`, `dive`, `dockerfile-language-server`, ... |  |  |
| [`github-actions`](./github-actions/) | `act`, `gh`, `yaml-language-server`, `actionlint`, `yamllint`, `yamlfmt`, `zizmor`, ... |  |  |
| [`hashi`](./hashi/) | `terraform`, `vault`, `nomad`, `consul`, `packer`, `terragrunt`, `nomad-autoscaler`, ... | ✓ | ✓ |
| [`kubernetes`](./kubernetes/) | `kubectl`, `kubernetes-helm`, `kustomize`, `kubectx`, `k9s`, `stern`, `yaml-language-server`, ... |  | ✓ |
| [`pulumi`](./pulumi/) | `pulumi`, `python3`, `go`, `nodejs`, `openjdk`, `maven`, `gopls`, ... | ✓ |  |
| [`terraform`](./terraform/) | `opentofu`, `terragrunt`, `terraform-ls`, `tflint`, `terraform-docs`, `tfsec`, `checkov`, ... | ✓ | ✓ |

### Data, hardware and documents

| Template | In the shell | `architecture` | `tests` |
| :--- | :--- | :--- | :--- |
| [`hdl`](./hdl/) | `verilator`, `iverilog`, `ghdl-mcode`, `gtkwave`, `verible`, `svls`, `sby`, ... | ✓ | ✓ |
| [`jupyter`](./jupyter/) | `python3`, `poetry`, `uv`, `basedpyright`, `ruff`, `mypy`, `nbstripout`, ... | ✓ | ✓ |
| [`latex`](./latex/) | `texlive-combined-full`, `tectonic`, `texlab`, `vale`, `pandoc-cli` | ✓ |  |
| [`markdown`](./markdown/) | `marksman`, `harper`, `markdownlint-cli2`, `vale`, `lychee`, `mdformat`, `prettier`, ... |  |  |
| [`platformio`](./platformio/) | `platformio`, `cmake`, `ninja`, `bear`, `clang-tools`, `cppcheck`, `codespell`, ... | ✓ | ✓ |
| [`presenterm`](./presenterm/) | `presenterm`, `mermaid-cli`, `typst`, `pandoc-cli`, `marksman`, `harper`, `markdownlint-cli2`, ... |  |  |
| [`r`](./r/) | `R`, `pandoc-cli`, `texlive-combined-full` | ✓ | ✓ coverage |
| [`solidity`](./solidity/) | `solc`, `solc-select`, `foundry`, `nodejs`, `pnpm`, `slither-analyzer` | ✓ | ✓ coverage, bench |
| [`sql`](./sql/) | `postgresql`, `sqlite`, `pgcli`, `usql`, `sqls`, `sqlfluff`, `sqruff`, ... |  |  |
| [`typst`](./typst/) | `typst`, `tinymist`, `typstyle`, `vale`, `pandoc-cli` | ✓ |  |

### Starting point

| Template | In the shell | `architecture` | `tests` |
| :--- | :--- | :--- | :--- |
| [`empty`](./empty/) | `treefmt`, `dprint`, `taplo`, `yamlfmt`, `yamllint`, `markdownlint-cli2`, `actionlint` |  |  |
| [`project`](./project/) | For several languages at once: you list them in `flake.nix`. Comes with an `architecture.toml`. |  |  |

## Editors

The static language templates include `.envrc`, `.vscode/` and `.nvim.lua`.
`dvt init` generates only the flake and `.envrc`; existing editor configuration
stays in place and can call the same five commands.

**VS Code.** Install the [direnv extension][direnv-ext]. It loads the shell into
the editor so extensions find the binaries, and the five commands show up as
tasks.

```shell
code --install-extension mkhl.direnv
```

**Neovim.** `.nvim.lua` is project-local config, which Neovim reads when
`exrc` is on:

```lua
vim.o.exrc = true
```

Answer `:trust` the first time. You get LSP through the built-in
`vim.lsp.config` (Neovim 0.11+, no plugins), format on save, and
`:DevQuality`, `:DevStyle`, `:DevSecurity`, `:DevArchitecture` and `:DevTests`.

**Anything else.** Start it from a directory where direnv is active and it
inherits the whole toolchain through `PATH`.

## Notes on individual templates

These notes describe optional upstream integrations. `dvt init` never performs
these installations. Keep framework plugins in the existing project environment
and package standalone additions separately when dependency isolation is needed.

- **`elixir`**: `mix credo` and `mix deps.audit` are Hex dependencies; add :credo and :mix_audit to mix.exs.
- **`haxe`**: The Haxe language server ships with the vshaxe VS Code extension rather than as a standalone nixpkgs package.
- **`julia`**: LanguageServer.jl and JuliaFormatter.jl are Julia packages rather than nixpkgs ones: `julia -e 'using Pkg; Pkg.add(["LanguageServer", "JuliaFormatter"])'`.
- **`purescript`**: purescript-language-server and purs-tidy are not packaged in nixpkgs; `npm i -D purescript-language-server purs-tidy` and the .envrc puts them on PATH.
- **`racket`**: racket-langserver is distributed through raco: `raco pkg install racket-langserver`.
- **`ruby`**: Brakeman, the usual Rails SAST tool, is marked unfree in nixpkgs; add it with `config.allowUnfree = true` if you need it.
- **`solidity`**: No Solidity language server is packaged in nixpkgs; `npm i -D @nomicfoundation/solidity-language-server solhint` and the .envrc picks them up.
- **`swi-prolog`**: The LSP entry expects `pack_install(lsp_server)` inside SWI-Prolog; it is skipped automatically when the pack is missing.
- **`terraform`**: Terraform itself is BUSL-licensed and therefore unfree in nixpkgs; this template uses OpenTofu. See the `hashi` template if you need the HashiCorp binaries.
- **`vlang`**: v-analyzer, the V language server, is not packaged in nixpkgs; install it with `v install`.
- **Aliases**: `c` and `cpp` for `c-cpp`; `gha` for `github-actions`; `k8s` for `kubernetes`; `docs` and `md` for `markdown`; `js` for `node`; `sh` for `shell`; `tf` for `terraform`; `ts` for `typescript`

## Working on this repository

```shell
nix develop           # or direnv allow
check                 # evaluate every template, on every system
build                 # build every template's shell
format                # nixfmt every .nix file
nix flake check       # the tests of architecture, ci and the MCP server, shellcheck on every command
nix flake update      # a newer nixpkgs for ci, architecture and the MCP server
```

`flake.lock` names the nixpkgs that `ci`, `architecture` and the MCP server run
with. A project with a flake of its own follows its own nixpkgs and never
sees it, and the templates stay without a lock file. On the first of each
month a workflow opens a pull request with a newer lock.

The `systems` workflow tries templates on real machines: x86_64 and aarch64
Linux, macOS, and Windows under WSL. It makes a project from the template,
enters its dev shell and runs the five commands. A pull request gets a
handful of templates, and every Monday all of them run. The run's summary
has a row for each.

| Path | What it is |
| :--- | :--- |
| `lib/languages/` | One file per language: its tools and its part of each command. |
| `lib/default.nix` | `mkProject`, which composes defaults, profiles and configured checks. |
| `lib/workspace.nix` | Separate component environments and root dispatch commands. |
| `lib/dvt/` | Initialization and read-only project discovery. |
| `lib/frameworks/` | Release-line profiles, isolated tool bundles, research and validation. |
| `lib/helpers.sh` | The shell helpers the commands share (`run`, `when`, `run_on`, ...). |
| `lib/layers/` | `architecture`, in Python with no dependencies, and its tests. |
| `lib/ci/` | `ci`, same. |
| `mcp/` | The MCP server, same. |
| `<name>/` | A template: a flake that names its language, plus editor files. |

To add a language, add `lib/languages/<name>.nix` and a template folder for
it. `check` and `build` test templates against your checkout, not against
what is published.

`ci` has to find the language in a checkout. It does when `architecture` reads the
language's files. If it has no reader, or shares its files with another
language, name the files that give it away in `marks`, and the languages it
replaces in `insteadOf`. [`deno.nix`](./lib/languages/deno.nix) shows both.
Then add a sample to `lib/ci/tests/samples.py`. The `systems` workflow uses the
same sample to give the language's tools something to run on.

[direnv-ext]: https://marketplace.visualstudio.com/items?itemName=mkhl.direnv
