--!nonstrict
-- Botão do control center: abre o app de Configurações do sistema (janela
-- própria, GTK/libadwaita) — o plugin não desenha mais a tela.
shortcut.setLabel("Configurações", "Sistema")
shortcut.setIcon("settings")
shortcut.setEnabled(true)

function onClick()
  noctalia.runAsync({ "msbos-configuracoes" })
end
