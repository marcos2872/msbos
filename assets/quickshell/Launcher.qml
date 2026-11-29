// msbos — launcher (o "Spotlight" do macOS).
// Abre com Super+Space; digitar filtra os .desktop, Enter abre o primeiro,
// Esc (ou clique fora) fecha. O IPC é o que o hyprland.conf chama:
//   quickshell ipc call launcher toggle
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: root

    Theme { id: theme }

    property bool open: false
    property string query: ""
    property int selected: 0

    // A lista é recalculada a cada abertura/tecla: são poucas centenas de
    // .desktop e o custo é menor que manter um modelo sincronizado.
    readonly property var matches: {
        const all = DesktopEntries.applications.values.filter(e => !e.noDisplay);
        const q = root.query.trim().toLowerCase();
        const found = q === "" ? all : all.filter(e => e.name.toLowerCase().includes(q));
        return found.slice(0, 8);
    }

    function toggle() {
        root.open = !root.open;
    }
    function close() {
        root.open = false;
        root.query = "";
    }
    function launch(entry) {
        if (!entry)
            return;
        entry.execute();
        root.close();
    }

    IpcHandler {
        target: "launcher"
        function toggle() {
            root.toggle();
        }
        function close() {
            root.close();
        }
    }

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    color: "transparent"
    exclusiveZone: 0
    visible: root.open
    WlrLayershell.layer: WlrLayer.Overlay
    // precisa do teclado: é um campo de busca, não um OSD
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    onQueryChanged: root.selected = 0

    // fundo: clique fora fecha
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35)

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        Rectangle {
            id: card

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 140
            width: 560
            height: input.height + list.height + theme.pad * 2

            radius: 14
            color: theme.bgCard
            border.width: 1
            border.color: theme.border

            // o clique no cartão não deve fechar o launcher
            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: theme.pad
                spacing: theme.gap

                Rectangle {
                    id: input

                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: 8
                    color: Qt.rgba(1, 1, 1, 0.06)

                    TextInput {
                        id: field

                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: theme.fg
                        font.family: theme.fontFamily
                        font.pointSize: 11
                        selectionColor: theme.accent
                        clip: true

                        // o campo é dono do texto: o launcher só lê
                        onTextChanged: root.query = text
                        onAccepted: root.launch(root.matches[root.selected] ?? null)

                        Keys.onEscapePressed: root.close()
                        Keys.onDownPressed: root.selected = Math.min(root.selected + 1, root.matches.length - 1)
                        Keys.onUpPressed: root.selected = Math.max(root.selected - 1, 0)

                        focus: true
                        Component.onCompleted: forceActiveFocus()
                    }

                    Connections {
                        target: root
                        function onOpenChanged() {
                            if (root.open) {
                                field.text = "";
                                field.forceActiveFocus();
                            }
                        }
                    }

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        verticalAlignment: Text.AlignVCenter
                        visible: field.text === ""
                        text: "Buscar aplicativos…"
                        color: theme.fgDim
                        font: field.font
                    }
                }

                Column {
                    id: list

                    Layout.fillWidth: true
                    spacing: 2

                    Repeater {
                        model: root.matches

                        delegate: Rectangle {
                            id: row

                            required property var modelData
                            required property int index

                            width: list.width
                            height: 34
                            radius: 8
                            color: index === root.selected ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

                            Image {
                                id: icon

                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18
                                height: 18
                                source: Quickshell.iconPath(row.modelData.icon, "image-missing")
                                sourceSize.width: 18
                                sourceSize.height: 18
                            }

                            Text {
                                anchors.left: icon.right
                                anchors.leftMargin: 10
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.name
                                elide: Text.ElideRight
                                color: theme.fg
                                font.family: theme.fontFamily
                                font.pointSize: 10
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: root.selected = row.index
                                onClicked: root.launch(row.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
