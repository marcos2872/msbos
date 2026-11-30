// msbos — notificações no estilo da Central de Notificações do macOS:
// sino na barra (com contador) e painel à direita, com cartões de vidro.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications

Item {
    id: root

    Theme { id: theme }

    property bool open: false

    IpcHandler {
        target: "notifications"
        function toggle() {
            root.open = !root.open;
        }
        function close() {
            root.open = false;
        }
    }

    NotificationServer {
        id: servidor

        keepOnReload: true
        bodySupported: true
        actionsSupported: true
        imageSupported: true

        onNotification: notification => {
            notification.tracked = true;
        }
    }

    readonly property var lista: servidor.trackedNotifications?.values ?? []
    readonly property int contagem: lista.length

    // ─── sino na barra ─────────────────────────────────────────────────────
    Item {
        anchors.fill: parent

        Image {
            anchors.centerIn: parent
            width: theme.iconSize - 2
            height: width
            source: Quickshell.iconPath(root.contagem > 0 ? "notification-active-symbolic" : "notification-symbolic", "image-missing")
            sourceSize.width: theme.iconSize - 2
            sourceSize.height: theme.iconSize - 2
            opacity: (mouse.containsMouse || root.open) ? 1.0 : 0.9
        }

        Rectangle {
            visible: root.contagem > 0
            anchors.right: parent.right
            anchors.rightMargin: 2
            anchors.top: parent.top
            anchors.topMargin: 2
            width: 12
            height: 12
            radius: 6
            color: theme.accent

            Text {
                anchors.centerIn: parent
                text: root.contagem > 9 ? "9+" : root.contagem
                color: "#FFFFFF"
                font.pixelSize: 8
                font.bold: true
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.open = !root.open
        }
    }

    // ─── painel (Central de Notificações) ──────────────────────────────────
    PanelWindow {
        id: painel

        anchors {
            top: true
            right: true
        }
        margins {
            top: theme.barHeight + 6
            right: theme.gap
        }
        implicitWidth: 344
        implicitHeight: Math.min(coluna.height + theme.pad * 2, 460)
        exclusiveZone: 0
        color: "transparent"
        visible: root.open
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Rectangle {
            anchors.fill: parent
            radius: theme.radiusCard
            color: theme.cardBg
            border.width: 1
            border.color: theme.separator

            Column {
                id: coluna

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: theme.pad
                }
                spacing: theme.gap

                RowLayout {
                    width: parent.width

                    Text {
                        Layout.fillWidth: true
                        text: "Notificações"
                        color: theme.fg
                        font.family: theme.font
                        font.pixelSize: theme.fsBody + 2
                        font.bold: true
                    }

                    Text {
                        visible: root.lista.length > 0
                        text: "Limpar"
                        color: theme.accent
                        font.family: theme.font
                        font.pixelSize: theme.fsSmall

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                for (const n of root.lista)
                                    n.dismiss();
                            }
                        }
                    }
                }

                Text {
                    visible: root.lista.length === 0
                    width: parent.width
                    text: "Sem notificações"
                    color: theme.fgDim
                    font.family: theme.font
                    font.pixelSize: theme.fsBody
                }

                Repeater {
                    model: root.lista

                    delegate: Rectangle {
                        id: cartao

                        required property var modelData

                        width: coluna.width
                        height: texto.height + 16
                        radius: 10
                        color: theme.menuBg

                        Column {
                            id: texto

                            anchors {
                                left: parent.left
                                right: parent.right
                                top: parent.top
                                margins: 8
                            }
                            spacing: 2

                            Text {
                                width: parent.width
                                text: cartao.modelData.appName
                                color: theme.fgDim
                                font.family: theme.font
                                font.pixelSize: theme.fsSmall
                            }

                            Text {
                                width: parent.width
                                text: cartao.modelData.summary
                                color: theme.fg
                                font.family: theme.font
                                font.pixelSize: theme.fsBody
                                font.bold: true
                                wrapMode: Text.Wrap
                            }

                            Text {
                                width: parent.width
                                visible: cartao.modelData.body !== ""
                                text: cartao.modelData.body
                                color: theme.fgDim
                                font.family: theme.font
                                font.pixelSize: theme.fsSmall
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cartao.modelData.dismiss()
                        }
                    }
                }
            }
        }
    }
}
