; Antes de instalar: si Treehouse quedó trabada (corre sin ventana), el cierre del instalador
; a veces no la puede cerrar (pasó en una Windows 11). Se cierra a la fuerza solo treehouse.exe:
; el juego y el motor siguen.
!macro NSIS_HOOK_PREINSTALL
  nsExec::Exec 'taskkill /F /IM treehouse.exe'
  Pop $0
  Sleep 800
!macroend
