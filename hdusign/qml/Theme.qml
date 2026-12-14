pragma Singleton
import QtQuick

QtObject {
    readonly property bool dark: appController.state.dark
    readonly property color canvas: dark ? "#1c1c1e" : "#ffffff"
    readonly property color sidebar: dark ? "#232427" : "#f7f7f5"
    readonly property color text: dark ? "#f5f5f7" : "#1d1d1f"
    readonly property color muted: dark ? "#b9b9bf" : "#66686d"
    readonly property color subtle: dark ? "#a1a1aa" : "#77777b"
    readonly property color border: dark ? "#39393d" : "#e9e9ec"
    readonly property color hover: dark ? "#333337" : "#ececef"
    readonly property color selected: dark ? "#3c3c42" : "#e9e9e6"
    readonly property color inset: dark ? "#2e2e32" : "#f5f5f7"
    readonly property color surface: dark ? "#2c2c2e" : "#ffffff"
    readonly property color reserved: dark ? "#b310151d" : "#b3d8e1ea"
    readonly property color reservedSelected: dark ? "#d914202d" : "#d9c8d8e7"
    readonly property color red: dark ? "#ff7771" : "#d22c28"
    readonly property color redFill: dark ? "#41282a" : "#fff1f0"
    readonly property color redBorder: dark ? "#583436" : "#ffe5e3"
    readonly property color green: dark ? "#32d774" : "#22964c"
    readonly property color greenFill: dark ? "#223c2c" : "#e7f8ee"
    readonly property color amber: dark ? "#d4b972" : "#8f6b00"
    readonly property color amberFill: dark ? "#353021" : "#fbf3db"
    readonly property color accentInk: dark ? "#ececee" : "#333438"
    readonly property color accent: dark ? "#f2f2f4" : "#242426"
    readonly property color accentHover: dark ? "#dbdbde" : "#414146"
    readonly property color accentFill: dark ? "#213e5d" : "#e6f2ff"
    readonly property color outline: dark ? "#49494e" : "#dcdce0"
    readonly property color panel: dark ? "#28282b" : "#f7f7f8"
    readonly property string body: bodyFont
    readonly property string heading: headingFont
    readonly property string mono: monoFont
}
