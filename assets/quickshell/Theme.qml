// msbos — paleta e medidas do shell (quickshell).
// Um QtObject sem visual: cada componente cria o seu (`Theme { id: theme }`)
// e lê as cores daqui. Fundo escuro = o mesmo tom do Plymouth e do terminal.
import QtQuick

QtObject {
    // fundo/vidro
    readonly property color bg: Qt.rgba(0.043, 0.043, 0.051, 0.72)      // #0B0B0D
    readonly property color bgSolid: "#0B0B0D"
    readonly property color bgCard: Qt.rgba(0.086, 0.086, 0.098, 0.96)
    readonly property color border: Qt.rgba(1, 1, 1, 0.12)

    // texto
    readonly property color fg: "#F0F0F5"
    readonly property color fgDim: Qt.rgba(0.94, 0.94, 0.96, 0.55)
    readonly property color accent: "#8EC7FF"

    // medidas (o espaçamento padrão do msbos: 4/8/12)
    readonly property int barHeight: 32
    readonly property int radius: 10
    readonly property int gap: 8
    readonly property int pad: 12
    readonly property int iconSize: 18
    readonly property string fontFamily: "Noto Sans"
}
