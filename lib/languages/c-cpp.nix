# C/C++.
{
  pkgs,
  lib,
  ...
}:
let
  tools = with pkgs; [
    # Build systems and test/coverage tooling
    cmake
    ninja
    meson
    bear
    gtest
    lcov
    doxygen

    # clangd, clang-tidy and clang-format all come from clang-tools
    clang-tools

    # Linters and static analysis
    cppcheck
    include-what-you-use
    # Spelling, by hand: no command runs it.
    codespell

    # Security: C-specific SAST plus generic scanning
    flawfinder

    # Package management and debugging
    vcpkg
    vcpkg-tool
    lldb

    # Tests: coverage reports from gcov data
    gcovr
  ];

  # Tools that only exist, or only make sense, on one platform.
  platformTools =
    with pkgs;
    lib.optionals stdenv.hostPlatform.isLinux [
      gdb
    ];
in
{
  description = "C/C++ development environment: clangd, clang-tidy, cppcheck, flawfinder and clang-format";

  tools = tools ++ platformTools;

  semgrep = true;
  trivy = true;

  # The shell needs a C compiler and its wrapper.
  needsCC = true;

  quality = ''
    # cppcheck knows Q_OBJECT, signals and emit only when told the project uses Qt.
    # The suppressed ids only suggest another way to write working code: an STL
    # algorithm for a loop, a const reference for a returned member, a local
    # named like a member function, a static or const member, an initializer list.
    qt_library=""
    if uses_qt; then qt_library=--library=qt; fi
    run cppcheck $qt_library --enable=warning,style,performance,portability --inline-suppr --suppress=missingIncludeSystem --suppress=useStlAlgorithm --suppress=returnByReference --suppress=shadowFunction --suppress=functionStatic --suppress=functionConst --suppress=useInitializationList --error-exitcode=1 -i build -i .direnv .
    when compile_commands.json run-clang-tidy -p .
  '';

  style = ''
    run_on '*.c' clang-format -i
    run_on '*.h' clang-format -i
    run_on '*.cpp' clang-format -i
    run_on '*.hpp' clang-format -i
  '';

  security = ''
    run flawfinder --quiet --error-level=4 .
  '';

  tests = {
    run = [
      ''
        cmake_tests() {
          cmake -S . -B build && cmake --build build && ctest --test-dir build --output-on-failure
        }
        when CMakeLists.txt cmake_tests
      ''
      ''
        meson_tests() {
          if [ ! -d build ]; then
            meson setup build
          fi
          meson test -C build --print-errorlogs
        }
        when meson.build meson_tests
      ''
    ];
  };
}
