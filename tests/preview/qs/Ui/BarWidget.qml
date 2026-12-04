import QtQuick

Item {
  property QtObject bar: null
  property string moduleName: ""
  property var settings: ({})
  property string fixedEdge: "center"
  readonly property bool vertical: bar ? bar.vertical : false
  implicitWidth: 40
  implicitHeight: 26
}
