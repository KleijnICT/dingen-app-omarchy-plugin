import QtQuick

Item {
  property QtObject bar: null
  property string text: ""
  property string labelText: ""
  property bool active: false
  property string tooltipText: ""
  signal pressed(var button)
  implicitWidth: 40
  implicitHeight: 26
}
