# Shared helpers. `run` keeps going after a failure so you see every problem in
# one pass; `run_on` skips a tool entirely when the project has no such files.
status=0

# How many tools ran. A command that ran none has checked nothing.
ran=0

run() {
  echo ":: $*"
  ran=$((ran + 1))
  "$@" || status=1
}

# run_some NOTHING command...: `run` for a tool that ends with status NOTHING
# when it found nothing to check, as pytest does in a project without tests.
# That is no failure, and the tool does not count as having run.
run_some() {
  local nothing="$1" code=0
  shift
  echo ":: $*"
  "$@" || code=$?
  if [ "$code" -eq "$nothing" ]; then
    echo ":: skipping $* (it found nothing to check)"
    return
  fi
  ran=$((ran + 1))
  if [ "$code" -ne 0 ]; then
    status=1
  fi
}

# A command is made of parts, one for each language of the project. `part`,
# `part_end` and `checked` keep count, so that a command which ran nothing for
# a language says so: nothing passes unseen.
part_names=()
part_from=0
part_order=()
declare -A part_ran=()

# part_end: what follows belongs to no language.
part_end() {
  local name
  for name in ${part_names[@]+"${part_names[@]}"}; do
    if [ -z "${part_ran[$name]:-}" ]; then
      part_order+=("$name")
      part_ran[$name]=no
    fi
    if [ "$ran" -gt "$part_from" ]; then
      part_ran[$name]=yes
    fi
  done
  part_names=()
}

# part NAME...: what follows is these languages' part, until the next `part`
# or `part_end`.
part() {
  part_end
  part_names=("$@")
  part_from=$ran
}

# checked COMMAND: name what COMMAND ran nothing for.
checked() {
  part_end
  local name
  for name in ${part_order[@]+"${part_order[@]}"}; do
    if [ "${part_ran[$name]}" = no ]; then
      echo ":: checked nothing: $1 for $name"
    fi
  done
  if [ "$ran" -eq 0 ]; then
    echo ":: checked nothing: $1 ran no tool"
  fi
}

collect() {
  find . \( -name .git -o -name .direnv -o -name .venv -o -name node_modules -o -name target -o -name result -o -name build -o -name dist -o -name .build -o -name _build -o -name vendor -o -name .terraform -o -name .stack-work \) -prune -o -type f -name "$1" -print
}

run_on() {
  local pattern="$1"
  shift
  local files=()
  mapfile -t files < <(collect "$pattern")
  if [ "${#files[@]}" -eq 0 ]; then
    echo ":: skipping $1 (no $pattern files)"
    return
  fi
  run "$@" "${files[@]}"
}

for_each() {
  local pattern="$1"
  shift
  local files=()
  mapfile -t files < <(collect "$pattern")
  if [ "${#files[@]}" -eq 0 ]; then
    echo ":: skipping $1 (no $pattern files)"
    return
  fi
  local file
  for file in "${files[@]}"; do
    run "$@" "$file"
  done
}

if_have() {
  local bin="$1"
  shift
  if command -v "$bin" > /dev/null 2>&1; then
    run "$@"
  else
    echo ":: skipping $1 ($bin is not on PATH)"
  fi
}

when() {
  local guard="$1"
  shift
  if [ -e "$guard" ]; then
    run "$@"
  else
    echo ":: skipping $1 (no $guard here)"
  fi
}

when_any() {
  local pattern="$1"
  shift
  if [ -n "$(collect "$pattern" | head -n 1)" ]; then
    run "$@"
  else
    echo ":: skipping $1 (no $pattern files)"
  fi
}

# scripts INTERPRETER: every file with no extension whose first line names the
# interpreter, which is an extended regular expression. Tools that find their
# files by extension never see these.
scripts() {
  local file
  while IFS= read -r file; do
    if head -n 1 -- "$file" 2> /dev/null | grep -qE "^#!.*[/ ]($1)( |\$)"; then
      echo "$file"
    fi
  done < <(find . \( -name .git -o -name .direnv -o -name .venv -o -name node_modules -o -name target -o -name result -o -name build -o -name dist -o -name .build -o -name _build -o -name vendor -o -name .terraform -o -name .stack-work \) -prune -o -type f ! -name '*.*' -print)
}

# on_scripts INTERPRETER command...: run the command on the scripts of an interpreter.
on_scripts() {
  local interpreter="$1"
  shift
  local files=()
  mapfile -t files < <(scripts "$interpreter")
  if [ "${#files[@]}" -eq 0 ]; then
    echo ":: skipping $1 (no $interpreter scripts)"
    return
  fi
  run "$@" "${files[@]}"
}

# with_scripts INTERPRETER command...: run the command with the scripts of an
# interpreter after its own arguments, for a tool that takes a directory and
# finds the rest itself.
with_scripts() {
  local interpreter="$1"
  shift
  local files=()
  mapfile -t files < <(scripts "$interpreter")
  run "$@" "${files[@]}"
}

# shell_scripts: every *.sh and *.bash file, and every file with no extension
# whose first line names sh, bash, dash or ksh.
shell_scripts() {
  collect '*.sh'
  collect '*.bash'
  scripts '(ba|da|k)?sh'
}

# on_shell_scripts command...: run the command on the project's shell scripts.
on_shell_scripts() {
  local files=()
  mapfile -t files < <(shell_scripts)
  if [ "${#files[@]}" -eq 0 ]; then
    echo ":: skipping $1 (no shell scripts)"
    return
  fi
  run "$@" "${files[@]}"
}

# has TEXT FILE...: true when one of the files exists and contains TEXT.
has() {
  local text="$1"
  shift
  grep -qsF -- "$text" "$@"
}

# when_has FILE TEXT command...: run the command when FILE contains TEXT.
when_has() {
  local file="$1" text="$2"
  shift 2
  if has "$text" "$file"; then
    run "$@"
  else
    echo ":: skipping $1 ($file does not mention $text)"
  fi
}

# found PATTERN...: true when the project has a file matching one of the patterns.
found() {
  local pattern
  for pattern in "$@"; do
    if [ -n "$(collect "$pattern" | head -n 1)" ]; then
      return 0
    fi
  done
  return 1
}

# The project's JavaScript package manager, told by its lockfile.
js_pm() {
  if [ -e pnpm-lock.yaml ]; then
    echo pnpm
  elif [ -e yarn.lock ]; then
    echo yarn
  elif [ -e bun.lock ] || [ -e bun.lockb ]; then
    echo bun
  else
    echo npm
  fi
}

# js_exec TOOL args...: run a tool the project installed for itself.
js_exec() {
  case "$(js_pm)" in
    pnpm) pnpm exec "$@" ;;
    yarn) yarn exec "$@" ;;
    bun) bunx "$@" ;;
    *) npx --no-install "$@" ;;
  esac
}

# The ruff rules `quality` leaves out. Ruff's defaults now hold some 400
# rules, and these only ask for one way of writing the same thing: %-formatting
# (UP031), dict() and set() calls (C401, C402, C408), re.I for re.IGNORECASE
# (FURB167), nested ifs and withs (SIM102, SIM103, SIM108, SIM114, SIM117).
# I001, the order of imports, is `style`'s, which sorts them.
# Read by the ruff lines of the python, jupyter and pulumi modules, which not
# every command has.
# shellcheck disable=SC2034
ruff_ignore=UP031,C401,C402,C408,FURB167,SIM102,SIM103,SIM108,SIM114,SIM117,I001

# uses_qt: true when the project's C or C++ includes a Qt header.
uses_qt() {
  local file
  while IFS= read -r file; do
    if grep -qsE '^[[:space:]]*#[[:space:]]*include[[:space:]]*<Q[A-Za-z]' "$file"; then
      return 0
    fi
  done < <(
    collect '*.cpp'
    collect '*.cc'
    collect '*.cxx'
    collect '*.h'
    collect '*.hpp'
  )
  return 1
}

# run_prettier args...: prettier, kept off files that only look like its
# languages by their name: Qt's QML JavaScript, whose `.pragma library` and
# `.import` lines are not JavaScript, and Qt Linguist translations, `*.ts` files
# that are XML. The project's .gitignore and .prettierignore still apply. The
# list is written here and not in a temporary folder: prettier reads a pattern
# with a slash in it from the folder its ignore file is in.
run_prettier() {
  local skip file
  skip=$(mktemp ./.prettierignore-dvt.XXXXXX)
  {
    while IFS= read -r file; do
      if grep -qsE '^[[:space:]]*\.(pragma|import)[[:space:]]' "$file"; then
        echo "/${file#./}"
      fi
    done < <(collect '*.js')
    while IFS= read -r file; do
      if head -c 256 "$file" | grep -qsE '^<\?xml|<!DOCTYPE TS>'; then
        echo "/${file#./}"
      fi
    done < <(collect '*.ts')
  } > "$skip"
  run prettier --ignore-path .gitignore --ignore-path .prettierignore --ignore-path "$skip" "$@"
  rm -f "$skip"
}
