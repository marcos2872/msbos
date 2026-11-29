// msbos — dock flutuante (o Dock do macOS).
// Fica na borda de baixo, centralizado, sem ocupar espaço (exclusiveZone 0):
// as janelas passam por trás dele. Ícones fixos, com ampliação no hover.
// O comando é o "desktop entry" resolvido por nome — se o app não estiver
// instalado, o ícone simplesmente não aparece.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: dock

    Theme { id: theme }

    readonly property var pinned: ["Dolphin", "Alacritty", "Brave", "Zed", "KWrite"]

    anchors {
        bottom: true
    }
    margins {
        bottom: theme.gap
    }
    implicitWidth: card.width
    implicitHeight: card.height
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top

    Rectangle {
        id: card

        width: row.width + theme.pad * 2
        height: 56
        radius: 16
        color: theme.bg
        border.width: 1
        border.color: theme.border

        RowLayout {
            id: row

            anchors.centerIn: parent
            spacing: 6

            Repeater {
                model: dock.pinned

                delegate: Item {
                    id: slot

                    required property string modelData
                    readonly property var entry: DesktopEntries.heuristicLookup(modelData)

                    visible: entry !== null
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 44
                    Layout.alignment: Qt.AlignVCenter

                    scale: hovered.hovered ? 1.35 : 1.0

                    Behavior on scale {
                        NumberAnimation {
                            duration: 120
                            easing.type: Easing.OutCubic
                        }
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 34
                        height: 34
                        source: slot.entry ? Quickshell.iconPath(slot.entry.icon, "image-missing") : ""
                        sourceSize.width: 34
                        sourceSize.height: 34
                        smooth: true
                    }

                    HoverHandler {
                        id: hovered
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (slot.entry)
                                slot.entry.execute();
                        }
                    }
                }
            }
        }
    }
}
