// msbos — dock, no estilo do Dock do macOS: flutuante, centralizado na base,
// translúcido, com ampliação no hover, indicador de app aberto e lixeira.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: dock

    Theme { id: theme }

    // apps fixos por id de .desktop (determinístico; o que não estiver
    // instalado simplesmente não aparece). Os ids são os do Fedora/KDE.
    readonly property var fixos: [
        "org.kde.dolphin",
        "org.kde.kwrite",
        "org.kde.gwenview",
        "org.kde.okular",
        "systemsettings",
        "Alacritty",
        "dev.zed.Zed",
        "brave-browser"
    ]
    // janelas abertas no Hyprland, para o indicador de "app rodando"
    readonly property var abertas: Hyprland.toplevels?.values ?? []

    // A lista de .desktop é um ObjectModel reativo: ler `.values` numa
    // propriedade faz o binding reavaliar quando o cache termina de carregar.
    // `DesktopEntries.byId()` sozinho NÃO é reativo — usado direto no delegate
    // ele resolve antes do cache existir e o ícone nunca aparece.
    readonly property var apps: DesktopEntries.applications.values

    // id exato (Fedora/KDE) e, se não achar, o nome do app (terceiros)
    function entrada(id) {
        const alvo = String(id).toLowerCase();
        const lista = dock.apps;
        return lista.find(e => String(e.id).toLowerCase() === alvo)
            ?? lista.find(e => String(e.id).toLowerCase() === alvo + ".desktop")
            ?? lista.find(e => String(e.name).toLowerCase() === alvo)
            ?? null;
    }

    anchors {
        bottom: true
    }
    margins {
        bottom: 6
    }
    implicitWidth: barra.width
    implicitHeight: barra.height
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell"

    function rodando(entrada) {
        if (!entrada)
            return false;
        const alvos = [entrada.id, entrada.startupClass, entrada.name]
            .filter(v => v !== undefined && v !== null && v !== "")
            .map(v => String(v).toLowerCase().replace(/\.desktop$/, ""));
        return dock.abertas.some(t => {
            const c = String(t.lastIpcObject?.class ?? "").toLowerCase();
            const titulo = String(t.title ?? "").toLowerCase();
            if (c === "")
                return false;
            return alvos.some(a => a === c || a.endsWith("." + c) || c.includes(a) || titulo.includes(a));
        });
    }

    Rectangle {
        id: barra

        width: linha.width + theme.dockPad * 2
        height: theme.dockHeight
        radius: theme.dockRadius
        color: theme.dockBg
        border.width: 1
        border.color: theme.separator

        RowLayout {
            id: linha

            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: dock.fixos

                delegate: Item {
                    id: slot

                    required property string modelData
                    readonly property var entrada: dock.entrada(slot.modelData)

                    visible: entrada !== null
                    Layout.preferredWidth: theme.dockIcon + 8
                    Layout.preferredHeight: theme.dockHeight

                    // ampliação: o ícone sob o cursor cresce; os vizinhos, menos
                    readonly property real escala: {
                        if (!hover.hovered)
                            return 1.0;
                        return theme.dockMagnify;
                    }

                    Image {
                        id: icone

                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -2
                        width: theme.dockIcon * slot.escala
                        height: width
                        source: slot.entrada ? Quickshell.iconPath(slot.entrada.icon, "image-missing") : ""
                        sourceSize.width: Math.round(theme.dockIcon * theme.dockMagnify)
                        sourceSize.height: Math.round(theme.dockIcon * theme.dockMagnify)
                        smooth: true
                        fillMode: Image.PreserveAspectFit

                        Behavior on width {
                            NumberAnimation {
                                duration: 110
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    // bolinha de app aberto
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        width: 4
                        height: 4
                        radius: 2
                        color: theme.fg
                        opacity: dock.rodando(slot.entrada) ? 0.9 : 0.0
                    }

                    HoverHandler {
                        id: hover
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (slot.entrada)
                                slot.entrada.execute();
                        }
                    }
                }
            }

            // separador + lixeira (como no Dock)
            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: theme.dockIcon - 8
                Layout.alignment: Qt.AlignVCenter
                color: theme.separator
            }

            Item {
                id: lixeira

                Layout.preferredWidth: theme.dockIcon + 8
                Layout.preferredHeight: theme.dockHeight

                Image {
                    anchors.centerIn: parent
                    width: theme.dockIcon * (hoverLixo.hovered ? theme.dockMagnify : 1.0)
                    height: width
                    source: Quickshell.iconPath("user-trash-symbolic", "image-missing")
                    sourceSize.width: Math.round(theme.dockIcon * theme.dockMagnify)
                    sourceSize.height: Math.round(theme.dockIcon * theme.dockMagnify)
                    smooth: true

                    Behavior on width {
                        NumberAnimation {
                            duration: 110
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                HoverHandler {
                    id: hoverLixo
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["dolphin", "trash:/"])
                }
            }
        }
    }
}
