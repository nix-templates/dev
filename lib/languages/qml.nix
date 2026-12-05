# QML (Qt Quick).
{ pkgs, ... }:
let
  # Qt's own QML modules (QtQuick, QtQuick.Controls, QtQml, ...).
  qtModules = "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml";
in
{
  description = "QML development environment: qmllint, qmlformat and the qmlls language server";

  # qmllint, qmlformat and qmlls.
  tools = [ pkgs.qt6.qtdeclarative ];

  # qmllint is given Qt's own modules. A project's own modules and C++ types
  # come from its build: qt_add_qml_module writes their type information and a
  # .qmllint.ini. Without that, the warnings that need those types report
  # every use of them as unknown, so they are off unless the project has a
  # .qmllint.ini of its own. What stays: syntax, duplicate ids, shadowed
  # members, required properties, type mismatches, confusing expressions.
  # --max-warnings 0, because qmllint ends with 0 after warnings unless told;
  # one file at a time, so that a qmllint crash names its file and hides no
  # other.
  quality = ''
    if found .qmllint.ini; then
      for_each '*.qml' qmllint --max-warnings 0 -I ${qtModules}
    else
      for_each '*.qml' qmllint --max-warnings 0 -I ${qtModules} --import disable --unresolved-type disable --unqualified disable --missing-property disable --missing-type disable --unresolved-alias disable
    fi
  '';

  style = ''
    run_on '*.qml' qmlformat --inplace
  '';
}
