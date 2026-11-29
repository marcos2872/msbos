// msbos — menu suspenso no estilo do macOS (usado pelos menus da barra).
// Uso: MenuPopup { id: m; itens: [...] ; aberto: false; ancoraX: 120 }
// Cada item: { rotulo, atalho?, cmd?, separador? }
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root

    Theme { id: theme }

    property bool aberto: false
    property int ancoraX: 0
    property var itens: []

    anchors {
        top: true
        left: true
    }
    margins {
        top: theme.barHeight
        left: root.ancoraX
    }
    implicitWidth: 240
    implicitHeight: coluna.height + theme.pad
    exclusiveZone: 0
    color: "transparent"
    visible: root.aberto
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    function executar(cmd) {
        root.aberto = false;
        if (cmd && cmd !== "")
            Quickshell.execDetached(["sh", "-c", cmd]);
    }

    Rectangle {
        anchors.fill: parent
        radius: theme.radiusMenu
        color: theme.menuBg
        border.width: 1
        border.color: theme.separator

        Column {
            id: coluna

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 4
            }
            spacing: 0

            Repeater {
                model: root.itens

                delegate: Item {
                    id: linha

                    required property var modelData

                    width: coluna.width
                    height: modelData.separador ? 9 : theme.menuItemHeight

                    // separador
                    Rectangle {
                        visible: linha.modelData.separador === true
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        height: 1
                        color: theme.separator
                    }

                    // item
                    Rectangle {
                        visible: linha.modelData.separador !== true
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: 5
                        color: hover.hovered ? theme.accent : "transparent"

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            text: linha.modelData.rotulo ?? ""
                            color: hover.hovered ? "#FFFFFF" : theme.fg
                            font.family: theme.font
                            font.pixelSize: theme.fsMenu
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            visible: (linha.modelData.atalho ?? "") !== ""
                            text: linha.modelData.atalho ?? ""
                            color: hover.hovered ? Qt.rgba(1, 1, 1, 0.75) : theme.fgDim
                            font.family: theme.font
                            font.pixelSize: theme.fsSmall
                        }

                        HoverHandler {
                            id: hover
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.executar(linha.modelData.cmd ?? "")
                        }
                    }
                }
            }
        }
    }
}
