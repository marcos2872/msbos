// msbos — central de controle da barra (o equivalente ao Control Center):
// Wi-Fi, Bluetooth, volume, brilho, energia e sessão, em cartões de vidro.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower

Item {
    id: root

    Theme { id: theme }

    property bool open: false

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    // abre/fecha por IPC (útil para atalho e para teste): quickshell ipc call controlcenter toggle
    IpcHandler {
        target: "controlcenter"
        function toggle() {
            root.open = !root.open;
        }
        function close() {
            root.open = false;
        }
    }

    readonly property var audio: Pipewire.defaultAudioSink?.audio ?? null
    readonly property var wifi: Networking.wifiEnabled
    readonly property var bt: Bluetooth.defaultAdapter?.enabled ?? false
    readonly property var bateria: UPower.displayDevice

    // ─── botão na barra ────────────────────────────────────────────────────
    Item {
        anchors.fill: parent

        Image {
            anchors.centerIn: parent
            width: theme.iconSize - 1
            height: width
            source: Quickshell.iconPath("preferences-system-symbolic", "image-missing")
            sourceSize.width: theme.iconSize - 1
            sourceSize.height: theme.iconSize - 1
            opacity: (mouse.containsMouse || root.open) ? 1.0 : 0.9
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.open = !root.open
        }
    }

    // ─── painel ────────────────────────────────────────────────────────────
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
        implicitWidth: 324
        implicitHeight: conteudo.height + theme.pad * 2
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
                id: conteudo

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: theme.pad
                }
                spacing: theme.gap

                // ─── Wi-Fi / Bluetooth ──────────────────────────────────
                RowLayout {
                    width: parent.width
                    spacing: theme.gap

                    // Wi-Fi
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 56
                        radius: 10
                        color: root.wifi ? theme.accent : theme.menuBg

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 8

                            Image {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                source: Quickshell.iconPath("network-wireless-symbolic", "image-missing")
                                sourceSize.width: 18
                                sourceSize.height: 18
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    text: "Wi-Fi"
                                    color: root.wifi ? "#FFFFFF" : theme.fg
                                    font.family: theme.font
                                    font.pixelSize: theme.fsBody
                                    font.bold: true
                                }

                                Text {
                                    text: root.wifi ? "ligado" : "desligado"
                                    color: root.wifi ? Qt.rgba(1, 1, 1, 0.8) : theme.fgDim
                                    font.family: theme.font
                                    font.pixelSize: theme.fsSmall
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                        }
                    }

                    // Bluetooth
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 56
                        radius: 10
                        color: root.bt ? theme.accent : theme.menuBg

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 8

                            Image {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                source: Quickshell.iconPath("bluetooth-symbolic", "image-missing")
                                sourceSize.width: 18
                                sourceSize.height: 18
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    text: "Bluetooth"
                                    color: root.bt ? "#FFFFFF" : theme.fg
                                    font.family: theme.font
                                    font.pixelSize: theme.fsBody
                                    font.bold: true
                                }

                                Text {
                                    text: root.bt ? "ligado" : "desligado"
                                    color: root.bt ? Qt.rgba(1, 1, 1, 0.8) : theme.fgDim
                                    font.family: theme.font
                                    font.pixelSize: theme.fsSmall
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: Bluetooth.defaultAdapter !== null
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (Bluetooth.defaultAdapter)
                                    Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled;
                            }
                        }
                    }
                }

                // ─── volume ─────────────────────────────────────────────
                Rectangle {
                    width: parent.width
                    height: 52
                    radius: 10
                    color: theme.menuBg

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                Layout.fillWidth: true
                                text: "Volume"
                                color: theme.fg
                                font.family: theme.font
                                font.pixelSize: theme.fsBody
                                font.bold: true
                            }

                            Text {
                                text: root.audio ? Math.round(root.audio.volume * 100) + "%" : "—"
                                color: theme.fgDim
                                font.family: theme.font
                                font.pixelSize: theme.fsSmall
                            }
                        }

                        // trilha
                        Rectangle {
                            id: trilha

                            Layout.fillWidth: true
                            implicitHeight: 6
                            radius: 3
                            color: Qt.rgba(1, 1, 1, 0.16)

                            Rectangle {
                                width: trilha.width * (root.audio ? root.audio.volume : 0)
                                height: parent.height
                                radius: 3
                                color: theme.fg
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    if (root.audio)
                                        root.audio.volume = Math.max(0, Math.min(1, mouse.x / trilha.width));
                                }
                            }
                        }
                    }
                }

                // ─── energia / bateria ──────────────────────────────────
                Rectangle {
                    width: parent.width
                    height: 44
                    radius: 10
                    color: theme.menuBg

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 8

                        Image {
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            source: Quickshell.iconPath(root.bateria?.iconName ?? "battery-good-symbolic", "image-missing")
                            sourceSize.width: 18
                            sourceSize.height: 18
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Bateria"
                            color: theme.fg
                            font.family: theme.font
                            font.pixelSize: theme.fsBody
                            font.bold: true
                        }

                        Text {
                            text: root.bateria ? Math.round(root.bateria.percentage * 100) + "%" : "—"
                            color: theme.fgDim
                            font.family: theme.font
                            font.pixelSize: theme.fsBody
                        }
                    }
                }

                // ─── sessão ─────────────────────────────────────────────
                RowLayout {
                    width: parent.width
                    spacing: theme.gap

                    Repeater {
                        model: [
                            { "icone": "system-lock-screen-symbolic", "cmd": "hyprlock" },
                            { "icone": "system-log-out-symbolic", "cmd": "loginctl terminate-session $XDG_SESSION_ID" },
                            { "icone": "system-reboot-symbolic", "cmd": "loginctl reboot" },
                            { "icone": "system-shutdown-symbolic", "cmd": "loginctl poweroff" }
                        ]

                        delegate: Rectangle {
                            id: botaoSessao

                            required property var modelData

                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            radius: 10
                            color: hoverSessao.hovered ? theme.hover : theme.menuBg

                            Image {
                                anchors.centerIn: parent
                                width: 18
                                height: 18
                                source: Quickshell.iconPath(botaoSessao.modelData.icone, "image-missing")
                                sourceSize.width: 18
                                sourceSize.height: 18
                            }

                            HoverHandler {
                                id: hoverSessao
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.open = false;
                                    Quickshell.execDetached(["sh", "-c", botaoSessao.modelData.cmd]);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
