// msbos — launcher no estilo do Spotlight: campo central, lista compacta,
// vidro escuro. Abre com Super+Space (quickshell ipc call launcher toggle).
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

    readonly property var matches: {
        const all = DesktopEntries.applications.values.filter(e => !e.noDisplay);
        const q = root.query.trim().toLowerCase();
        const found = q === "" ? all : all.filter(e => e.name.toLowerCase().includes(q));
        return found.slice(0, 7);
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
    WlrLayershell.namespace: "quickshell"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    onQueryChanged: root.selected = 0

    // fundo: clique fora fecha
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.30)

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        Rectangle {
            id: card

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: parent.height * 0.22
            width: 620
            height: campo.height + lista.height + 16

            radius: theme.radiusCard
            color: theme.cardBg
            border.width: 1
            border.color: theme.separator

            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 4

                Item {
                    id: campo

                    Layout.fillWidth: true
                    implicitHeight: 38

                    TextInput {
                        id: input

                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: theme.fg
                        font.family: theme.font
                        font.pixelSize: theme.fsTitle
                        selectionColor: theme.accent
                        clip: true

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
                                input.text = "";
                                input.forceActiveFocus();
                            }
                        }
                    }

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        verticalAlignment: Text.AlignVCenter
                        visible: input.text === ""
                        text: "Buscar aplicativos…"
                        color: theme.fgDim
                        font.family: theme.font
                        font.pixelSize: theme.fsTitle
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: theme.separator
                    }
                }

                Column {
                    id: lista

                    Layout.fillWidth: true
                    spacing: 0

                    Repeater {
                        model: root.matches

                        delegate: Rectangle {
                            id: row

                            required property var modelData
                            required property int index

                            width: lista.width
                            height: 34
                            radius: 6
                            color: index === root.selected ? theme.accent : "transparent"

                            Image {
                                id: icone

                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20
                                height: 20
                                source: Quickshell.iconPath(row.modelData.icon, "image-missing")
                                sourceSize.width: 20
                                sourceSize.height: 20
                                smooth: true
                            }

                            Text {
                                anchors.left: icone.right
                                anchors.leftMargin: 10
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.name
                                elide: Text.ElideRight
                                color: index === root.selected ? "#FFFFFF" : theme.fg
                                font.family: theme.font
                                font.pixelSize: theme.fsMenu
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
