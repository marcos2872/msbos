// msbos — menu bar (barra superior), modelado no menu bar do macOS.
// Esquerda: logo do msbos (menu do sistema), nome do app em foco (menu do app)
//           e os menus clássicos (Arquivo, Exibir, Janela, Ajuda).
// Direita: bandeja, notificações, Wi-Fi, bateria, central de controle e relógio.
// O título da janela NÃO fica aqui: no macOS ele vive na barra de título.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Networking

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
    color: theme.barBg

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    readonly property var rede: {
        const lista = Networking.devices?.values ?? [];
        return lista.find(d => d.connected) ?? null;
    }
    readonly property var bateria: UPower.displayDevice?.isLaptopBattery ? UPower.displayDevice : null
    readonly property string classeFoco: Hyprland.activeToplevel?.lastIpcObject?.class ?? ""
    readonly property var appFoco: bar.classeFoco === "" ? null : DesktopEntries.heuristicLookup(bar.classeFoco)

    // ─── menus (um MenuPopup por menu da barra) ─────────────────────────────
    MenuPopup {
        id: menuSistema
        ancoraX: 8
        itens: [
            { rotulo: "Sobre o msbos", cmd: "alacritty -e fastfetch" },
            { separador: true },
            { rotulo: "Configurações do sistema", cmd: "systemsettings" },
            { rotulo: "Diagnóstico (msbos-doctor)", cmd: "alacritty -e msbos-doctor" },
            { separador: true },
            { rotulo: "Bloquear a tela", atalho: "⌃⌘Q", cmd: "hyprlock" },
            { rotulo: "Sair da sessão…", atalho: "⇧⌘Q", cmd: "loginctl terminate-session $XDG_SESSION_ID" },
            { rotulo: "Reiniciar…", cmd: "loginctl reboot" },
            { rotulo: "Desligar…", cmd: "loginctl poweroff" }
        ]
    }

    MenuPopup {
        id: menuApp
        ancoraX: 4 + 20 + 8
        itens: [
            { rotulo: bar.appFoco ? ("Sobre " + bar.appFoco.name) : "Sobre este app", cmd: "" },
            { separador: true },
            { rotulo: "Fechar janela", atalho: "⌘Q", cmd: "hyprctl dispatch killactive" },
            { rotulo: "Flutuar / tiling", atalho: "⌘W", cmd: "hyprctl dispatch togglefloating" },
            { rotulo: "Tela cheia", cmd: "hyprctl dispatch fullscreen 1" },
            { rotulo: "Centralizar", cmd: "hyprctl dispatch centerwindow" }
        ]
    }

    MenuPopup {
        id: menuArquivo
        itens: [
            { rotulo: "Novo terminal", atalho: "⌘↩", cmd: "alacritty" },
            { rotulo: "Novo navegador", cmd: "brave-browser" },
            { separador: true },
            { rotulo: "Arquivos…", atalho: "⌘F", cmd: "dolphin" },
            { rotulo: "Editor de texto", cmd: "kwrite" }
        ]
    }

    MenuPopup {
        id: menuExibir
        itens: [
            { rotulo: "Alternar flutuante", cmd: "hyprctl dispatch togglefloating" },
            { rotulo: "Dividir (split)", cmd: "hyprctl dispatch layoutmsg togglesplit" },
            { separador: true },
            { rotulo: "Recarregar config", atalho: "⇧⌘R", cmd: "hyprctl reload" },
            { rotulo: "Reiniciar o shell", cmd: "pkill -x quickshell; sleep 1; quickshell &" }
        ]
    }

    MenuPopup {
        id: menuJanela
        itens: [
            { rotulo: "Workspace 1", cmd: "hyprctl dispatch workspace 1" },
            { rotulo: "Workspace 2", cmd: "hyprctl dispatch workspace 2" },
            { rotulo: "Workspace 3", cmd: "hyprctl dispatch workspace 3" },
            { rotulo: "Workspace 4", cmd: "hyprctl dispatch workspace 4" },
            { rotulo: "Workspace 5", cmd: "hyprctl dispatch workspace 5" },
            { separador: true },
            { rotulo: "Mover janela para 1", cmd: "hyprctl dispatch movetoworkspace 1" },
            { rotulo: "Mover janela para 2", cmd: "hyprctl dispatch movetoworkspace 2" },
            { rotulo: "Mover janela para 3", cmd: "hyprctl dispatch movetoworkspace 3" }
        ]
    }

    MenuPopup {
        id: menuAjuda
        itens: [
            { rotulo: "Atalhos do msbos", cmd: "alacritty -e sh -c 'grep -A2 ATALHOS ~/.config/hypr/hyprland.lua; read'" },
            { rotulo: "Documentação", cmd: "brave-browser https://marcos2872.github.io/msbos/" },
            { separador: true },
            { rotulo: "Wiki do Hyprland", cmd: "brave-browser https://wiki.hypr.land" }
        ]
    }

    function fecharMenus() {
        menuSistema.aberto = false;
        menuApp.aberto = false;
        menuArquivo.aberto = false;
        menuExibir.aberto = false;
        menuJanela.aberto = false;
        menuAjuda.aberto = false;
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 2

        // ─── logo (menu do sistema) ──────────────────────────────────────
        Item {
            Layout.preferredWidth: 20
            Layout.preferredHeight: bar.height

            Image {
                anchors.centerIn: parent
                width: 15
                height: 15
                source: "file:///usr/share/pixmaps/msbos-logo.png"
                sourceSize.width: 15
                sourceSize.height: 15
                smooth: true
                fillMode: Image.PreserveAspectFit
                opacity: (logoMouse.containsMouse || menuSistema.aberto) ? 1.0 : 0.92
            }

            MouseArea {
                id: logoMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const abrir = !menuSistema.aberto;
                    bar.fecharMenus();
                    menuSistema.aberto = abrir;
                }
            }
        }

        // ─── nome do app em foco (menu do app) ───────────────────────────
        Item {
            Layout.preferredWidth: textoApp.implicitWidth + 12
            Layout.preferredHeight: bar.height

            Text {
                id: textoApp
                anchors.centerIn: parent
                text: bar.appFoco?.name ?? "msbos"
                color: (appMouse.containsMouse || menuApp.aberto) ? theme.fg : Qt.rgba(0.96, 0.96, 0.97, 0.85)
                font.family: theme.font
                font.pixelSize: theme.fsBar
                font.bold: true
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 4
                z: -1
                color: (appMouse.containsMouse || menuApp.aberto) ? theme.hover : "transparent"
            }

            MouseArea {
                id: appMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const abrir = !menuApp.aberto;
                    bar.fecharMenus();
                    menuApp.aberto = abrir;
                }
            }
        }

        // ─── menus clássicos ─────────────────────────────────────────────
        Repeater {
            model: [
                { "rotulo": "Arquivo", "menu": "arquivo" },
                { "rotulo": "Exibir", "menu": "exibir" },
                { "rotulo": "Janela", "menu": "janela" },
                { "rotulo": "Ajuda", "menu": "ajuda" }
            ]

            delegate: Item {
                id: itemMenu
                required property int index
                required property var modelData

                Layout.preferredWidth: textoMenu.implicitWidth + 14
                Layout.preferredHeight: bar.height

                readonly property var alvo: {
                    switch (itemMenu.modelData.menu) {
                        case "arquivo": return menuArquivo;
                        case "exibir": return menuExibir;
                        case "janela": return menuJanela;
                        default: return menuAjuda;
                    }
                }

                Text {
                    id: textoMenu
                    anchors.centerIn: parent
                    text: itemMenu.modelData.rotulo
                    color: (menuMouse.containsMouse || itemMenu.alvo.aberto) ? theme.fg : Qt.rgba(0.96, 0.96, 0.97, 0.85)
                    font.family: theme.font
                    font.pixelSize: theme.fsBar
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: 4
                    z: -1
                    color: (menuMouse.containsMouse || itemMenu.alvo.aberto) ? theme.hover : "transparent"
                }

                MouseArea {
                    id: menuMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const abrir = !itemMenu.alvo.aberto;
                        bar.fecharMenus();
                        if (abrir) {
                            // o menu abre alinhado ao próprio botão
                            itemMenu.alvo.ancoraX = itemMenu.mapToItem(null, 0, 0).x;
                            itemMenu.alvo.aberto = true;
                        }
                    }
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: bar.height
        }

        // ─── bandeja ─────────────────────────────────────────────────────
        Row {
            spacing: 2
            Layout.alignment: Qt.AlignVCenter

            Repeater {
                model: SystemTray.items

                delegate: Item {
                    id: trayItem
                    required property var modelData
                    readonly property var item: modelData

                    width: theme.iconSize + 6
                    height: bar.height

                    Image {
                        anchors.centerIn: parent
                        width: theme.iconSize - 2
                        height: width
                        source: Quickshell.iconPath(trayItem.item?.icon ?? "", "image-missing")
                        sourceSize.width: theme.iconSize - 2
                        sourceSize.height: theme.iconSize - 2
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

        // ─── notificações (sino + central) ──────────────────────────────
        Notifications {
            id: notificacoes
            Layout.preferredWidth: theme.iconSize + 6
            Layout.preferredHeight: bar.height
        }

        // ─── Wi-Fi ──────────────────────────────────────────────────────
        Item {
            Layout.preferredWidth: theme.iconSize + 6
            Layout.preferredHeight: bar.height

            Image {
                anchors.centerIn: parent
                width: theme.iconSize - 2
                height: width
                source: Quickshell.iconPath(bar.rede ? "network-wireless-signal-excellent-symbolic" : "network-wireless-offline-symbolic", "image-missing")
                sourceSize.width: theme.iconSize - 2
                sourceSize.height: theme.iconSize - 2
                opacity: bar.rede ? 1.0 : 0.5
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Quickshell.execDetached(["nm-connection-editor"])
            }
        }

        // ─── bateria ────────────────────────────────────────────────────
        Row {
            visible: bar.bateria !== null
            spacing: 4
            Layout.alignment: Qt.AlignVCenter

            Image {
                width: theme.iconSize
                height: width
                anchors.verticalCenter: parent.verticalCenter
                source: Quickshell.iconPath(bar.bateria?.iconName ?? "battery-good-symbolic", "image-missing")
                sourceSize.width: theme.iconSize
                sourceSize.height: theme.iconSize
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: bar.bateria ? Math.round(bar.bateria.percentage * 100) + "%" : ""
                color: UPower.onBattery ? theme.fg : theme.fgDim
                font.family: theme.font
                font.pixelSize: theme.fsBar
            }
        }

        // ─── central de controle ────────────────────────────────────────
        ControlCenter {
            id: central
            Layout.preferredWidth: theme.iconSize + 6
            Layout.preferredHeight: bar.height
        }

        // ─── relógio ────────────────────────────────────────────────────
        Item {
            Layout.preferredWidth: textoRelogio.implicitWidth + 10
            Layout.preferredHeight: bar.height

            Text {
                id: textoRelogio
                anchors.centerIn: parent
                text: Qt.formatDateTime(clock.date, "ddd d MMM  HH:mm")
                color: theme.fg
                font.family: theme.font
                font.pixelSize: theme.fsBar
            }
        }
    }
}
