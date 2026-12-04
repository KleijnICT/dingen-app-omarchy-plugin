import QtQuick
import "." as Commons

// Reads the plugin's i18n/<language>.json like Omarchy's Translations does
// (one level of English fallback, "one"/"other" plurals).
QtObject {
  id: root
  property var directory: ""
  readonly property var english: load("en")
  readonly property var strings: Commons.I18n.language === "en" ? english : load(Commons.I18n.language)

  function load(lang) {
    var xhr = new XMLHttpRequest()
    xhr.open("GET", String(directory).replace(/\/+$/, "") + "/" + lang + ".json", false)
    xhr.send()
    try { return JSON.parse(xhr.responseText) } catch (e) { return ({}) }
  }
  function pick(value, count) {
    if (value && typeof value === "object") return count === 1 && value.one ? value.one : value.other
    return value
  }
  function t(key, fallback) {
    var v = pick(strings[key], 2) || pick(english[key], 2)
    return typeof v === "string" && v.length > 0 ? v : (fallback !== undefined ? fallback : key)
  }
  function tn(key, count, fallback) {
    var v = pick(strings[key], count) || pick(english[key], count)
    return typeof v === "string" && v.length > 0 ? v : (fallback !== undefined ? fallback : key)
  }
}
