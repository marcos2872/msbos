// msbos — barra superior (uma por monitor).
// Esquerda: workspace atual (1..5, os "espaços" do macOS).
// Centro: título da janela em foco.
// Direita: bandeja do sistema e relógio.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.SystemTray

PanelWindow {
    id: bar

    Theme { id: theme }

    anchors {
        top: true
        left: true
        right: true
    }
    implicitHeight: theme.barHeight
    exclusiveZone: theme.barHeight
    color: theme.bg

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: theme.pad
        anchors.rightMargin: theme.pad
        spacing: theme.gap

        // ─── workspaces ──────────────────────────────────────────────────
        Row {
            spacing: 6

            Repeater {
                model: 5

                delegate: Item {
                    id: dot
                    required property int index
                    readonly property int wsId: index + 1
                    readonly property var ws: Hyprland.workspaces.values.find(w => w.id === wsId)

                    width: 22
                    height: bar.height

                    Rectangle {
                        anchors.centerIn: parent
                        width: dot.ws?.focused ? 9 : 6
                        height: width
                        radius: width / 2
                        color: dot.ws?.focused ? theme.fg : (dot.ws ? theme.fgDim : "transparent")
                        border.width: dot.ws ? 0 : 1
                        border.color: theme.fgDim
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Hyprland.dispatch(`workspace ${dot.wsId}`)
                    }
                }
            }
        }

        // ─── título da janela em foco ────────────────────────────────────
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: Hyprland.activeToplevel?.title ?? ""
            color: theme.fgDim
            font.family: theme.fontFamily
            font.pointSize: 9.5
        }

        // ─── bandeja ─────────────────────────────────────────────────────
        // Clique esquerdo aciona o item; direito abre o menu do app no ponto
        // do clique (display() do StatusNotifierItem).
        Row {
            spacing: 6

            Repeater {
                model: SystemTray.items

                delegate: Item {
                    id: trayItem
                    required property var modelData
                    readonly property var item: modelData

                    width: theme.iconSize
                    height: theme.iconSize

                    Image {
                        anchors.fill: parent
                        source: Quickshell.iconPath(trayItem.item?.icon ?? "", "image-missing")
                        sourceSize.width: theme.iconSize
                        sourceSize.height: theme.iconSize
                        smooth: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (!trayItem.item)
                                return;
                            if (mouse.button === Qt.RightButton && trayItem.item.hasMenu) {
                                trayItem.item.display(null, mouse.x, mouse.y);
                            } else {
                                trayItem.item.activate();
                            }
                        }
                    }
                }
            }
        }

        // ─── relógio ─────────────────────────────────────────────────────
        Text {
            text: Qt.formatDateTime(clock.date, "ddd, dd MMM  HH:mm")
            color: theme.fg
            font.family: theme.fontFamily
            font.pointSize: 9.5
        }
    }
}
