// msbos — entrada do shell (quickshell).
// Carrega a barra superior, o launcher (Spotlight) e o dock flutuante.
// Hot-reload: salvar qualquer .qml desta pasta reinicia o shell sozinho.
import QtQuick
import Quickshell

ShellRoot {
    Bar {}
    Launcher {}
    Dock {}
}
