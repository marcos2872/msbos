// msbos — tokens de design do shell, seguindo a linguagem visual do macOS.
// Fonte: Inter (a mais próxima do SF Pro entre as livres).
// Vidro: as superfícies usam alfa baixo porque o Hyprland aplica blur atrás das
// camadas do quickshell (hl.layer_rule no hyprland.lua).
import QtQuick

QtObject {
    // ─── tipografia ────────────────────────────────────────────────────────
    readonly property string font: "Inter"
    readonly property int fsBar: 13
    readonly property int fsMenu: 13
    readonly property int fsSmall: 11
    readonly property int fsBody: 12
    readonly property int fsTitle: 22

    // ─── superfícies ───────────────────────────────────────────────────────
    readonly property color barBg: Qt.rgba(0.11, 0.11, 0.12, 0.52)
    readonly property color menuBg: Qt.rgba(0.16, 0.16, 0.17, 0.80)
    readonly property color cardBg: Qt.rgba(0.14, 0.14, 0.15, 0.84)
    readonly property color dockBg: Qt.rgba(0.17, 0.17, 0.18, 0.55)
    readonly property color bgSolid: "#0B0B0D"

    // ─── conteúdo ──────────────────────────────────────────────────────────
    readonly property color fg: "#F5F5F7"
    readonly property color fgDim: Qt.rgba(0.96, 0.96, 0.97, 0.60)
    readonly property color accent: "#0A84FF"
    readonly property color danger: "#FF453A"
    readonly property color separator: Qt.rgba(1, 1, 1, 0.10)
    readonly property color hover: Qt.rgba(1, 1, 1, 0.08)

    // ─── medidas ───────────────────────────────────────────────────────────
    readonly property int barHeight: 24
    readonly property int menuItemHeight: 22
    readonly property int radiusMenu: 8
    readonly property int radiusCard: 12
    readonly property int pad: 10
    readonly property int gap: 8
    readonly property int iconSize: 16

    // ─── dock ──────────────────────────────────────────────────────────────
    readonly property int dockIcon: 40
    readonly property int dockPad: 6
    readonly property int dockHeight: dockIcon + dockPad * 2
    readonly property real dockMagnify: 1.45
    readonly property int dockRadius: 18
}
