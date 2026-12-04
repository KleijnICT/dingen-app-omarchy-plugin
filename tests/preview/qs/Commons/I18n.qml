pragma Singleton
import QtQuick

QtObject {
  property string language: "en"
  property string formatLocale: "en-GB"
  function formatNumber(value) { return String(value) }
}
