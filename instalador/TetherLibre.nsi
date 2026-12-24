; Instalador de TetherLibre. Solo lleva los archivos del programa: nada de datos, registros, capturas ni claves.
Unicode true
ManifestDPIAware true
SetCompressor /SOLID lzma
RequestExecutionLevel admin

!define NOMBRE "TetherLibre"
!ifndef VERSION
  !define VERSION "2026.12.24.1"
!endif
!ifndef ORIGEN
  !define ORIGEN "/home/claude/kit/TetherLibre"
!endif
!define CLAVE_DESINSTALAR "Software\Microsoft\Windows\CurrentVersion\Uninstall\TetherLibre"

Name "${NOMBRE}"
OutFile "TetherLibre-Instalador-${VERSION}.exe"
InstallDir "$PROGRAMFILES64\TetherLibre"
InstallDirRegKey HKLM "${CLAVE_DESINSTALAR}" "InstallLocation"
BrandingText "TetherLibre ${VERSION}"
VIProductVersion "${VERSION}"
VIAddVersionKey /LANG=1034 "ProductName" "TetherLibre"
VIAddVersionKey /LANG=1034 "FileDescription" "Instalador de TetherLibre"
VIAddVersionKey /LANG=1034 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1034 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=1034 "LegalCopyright" "Software libre"

!include "MUI2.nsh"
!include "x64.nsh"
!define MUI_ICON "${ORIGEN}/../../app/TetherLibre.ico"
!define MUI_UNICON "${ORIGEN}/../../app/TetherLibre.ico"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "Instalar TetherLibre"
!define MUI_WELCOMEPAGE_TEXT "TetherLibre monitorea la red de este equipo por aplicación, analiza el tráfico, mide el ping de juegos y comparte los datos de un celular Android por USB.$\r$\n$\r$\nNecesita Windows 10 o 11 de 64 bits y el componente Microsoft Edge WebView2, que ya viene con Windows 11.$\r$\n$\r$\nPulsa Siguiente para continuar."
!define MUI_FINISHPAGE_RUN "$INSTDIR\TetherLibre.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Abrir TetherLibre"
!define MUI_FINISHPAGE_SHOWREADME "$INSTDIR\LEEME.txt"
!define MUI_FINISHPAGE_SHOWREADME_TEXT "Ver el LEEME"
!define MUI_FINISHPAGE_SHOWREADME_NOTCHECKED

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Spanish"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "TetherLibre necesita Windows de 64 bits."
    Abort
  ${EndIf}
  SetRegView 64
  SetShellVarContext all
FunctionEnd

Section "TetherLibre" SecPrograma
  SectionIn RO
  ; Si TetherLibre está abierto, se cierra antes de copiar; su motor se apaga solo a los 20 s de no ver la ventana.
  nsExec::Exec 'taskkill /F /IM TetherLibre.exe'
  Pop $0
  ${If} $0 == 0
    DetailPrint "Cerrando TetherLibre…"
    Sleep 25000
  ${EndIf}
  SetOutPath "$INSTDIR"
  File "${ORIGEN}/TetherLibre.exe"
  File "${ORIGEN}/Microsoft.Web.WebView2.Core.dll"
  File "${ORIGEN}/Microsoft.Web.WebView2.WinForms.dll"
  File "${ORIGEN}/WebView2Loader.dll"
  File "${ORIGEN}/LEEME.txt"
  SetOutPath "$INSTDIR\runtimes"
  File /r "${ORIGEN}/runtimes/*"
  SetOutPath "$INSTDIR\bin"
  File /r "${ORIGEN}/bin/*"
  SetOutPath "$INSTDIR\scripts"
  File /r "${ORIGEN}/scripts/*"
  SetOutPath "$INSTDIR\ui"
  File /r "${ORIGEN}/ui/*"
  SetOutPath "$INSTDIR"
  File "${ORIGEN}/manifiesto.json"
  SetOutPath "$INSTDIR\licencias"
  File /r "${ORIGEN}/licencias/*"
  SetOutPath "$INSTDIR"

  CreateDirectory "$SMPROGRAMS\TetherLibre"
  CreateShortcut "$SMPROGRAMS\TetherLibre\TetherLibre.lnk" "$INSTDIR\TetherLibre.exe"
  CreateShortcut "$SMPROGRAMS\TetherLibre\Desinstalar TetherLibre.lnk" "$INSTDIR\Desinstalar.exe"

  WriteUninstaller "$INSTDIR\Desinstalar.exe"
  WriteRegStr HKLM "${CLAVE_DESINSTALAR}" "DisplayName" "TetherLibre"
  WriteRegStr HKLM "${CLAVE_DESINSTALAR}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKLM "${CLAVE_DESINSTALAR}" "Publisher" "TetherLibre"
  WriteRegStr HKLM "${CLAVE_DESINSTALAR}" "DisplayIcon" "$INSTDIR\TetherLibre.exe"
  WriteRegStr HKLM "${CLAVE_DESINSTALAR}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKLM "${CLAVE_DESINSTALAR}" "UninstallString" '"$INSTDIR\Desinstalar.exe"'
  WriteRegDWORD HKLM "${CLAVE_DESINSTALAR}" "NoModify" 1
  WriteRegDWORD HKLM "${CLAVE_DESINSTALAR}" "NoRepair" 1
SectionEnd

Section "Acceso directo en el escritorio" SecEscritorio
  CreateShortcut "$DESKTOP\TetherLibre.lnk" "$INSTDIR\TetherLibre.exe"
SectionEnd

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SecPrograma} "El programa, sus componentes y el LEEME."
  !insertmacro MUI_DESCRIPTION_TEXT ${SecEscritorio} "Pone el ícono de TetherLibre en el escritorio."
!insertmacro MUI_FUNCTION_DESCRIPTION_END

Function un.onInit
  SetRegView 64
  SetShellVarContext all
FunctionEnd

Section "Uninstall"
  nsExec::Exec 'taskkill /F /IM TetherLibre.exe'
  Pop $0
  ${If} $0 == 0
    DetailPrint "Cerrando TetherLibre…"
    Sleep 25000
  ${EndIf}
  ; Todas las reglas del cortafuegos que creó TetherLibre (bloqueos de programas, IP y puertos, y torrents) se quitan: sin el
  ; panel no habría dónde verlas ni quitarlas.
  nsExec::Exec `powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Remove-NetFirewallRule -Group 'TetherLibre','TetherLibre torrents' -ErrorAction SilentlyContinue"`
  Pop $0
  ; Si se configuró para abrir con Windows, se quita.
  nsExec::Exec 'schtasks /Delete /TN "TetherLibre" /F'
  nsExec::Exec 'schtasks /Delete /TN "TetherLibre Motor" /F'
  Delete "$APPDATA\TetherLibre\lanzador.ps1"
  ; El anclaje USB que TetherLibre desactivó en Windows vuelve a quedar activo.
  nsExec::Exec `powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Get-Content -LiteralPath '$INSTDIR\datos-programa\datos\anclaje-desactivado.txt' -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $$_ } | ForEach-Object { $$p = $$_ -split [char]9; $$a = @(Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue | Where-Object { $$_.Name -eq $$p[0] }); if ($$a.Count) { $$a | Enable-NetAdapter -Confirm:$$false -ErrorAction SilentlyContinue } elseif ($$p.Count -gt 1 -and $$p[1]) { $$pu = Join-Path $$env:windir 'Sysnative\pnputil.exe'; if (-not (Test-Path $$pu)) { $$pu = 'pnputil.exe' }; & $$pu /enable-device $$p[1] | Out-Null } }"`
  Pop $0
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "TetherLibre"
  Delete "$DESKTOP\TetherLibre.lnk"
  RMDir /r "$SMPROGRAMS\TetherLibre"
  RMDir /r "$INSTDIR\runtimes"
  RMDir /r "$INSTDIR\bin"
  RMDir /r "$INSTDIR\scripts"
  RMDir /r "$INSTDIR\ui"
  RMDir /r "$INSTDIR\licencias"
  Delete "$INSTDIR\TetherLibre.exe"
  Delete "$INSTDIR\TetherLibre.anterior.exe"
  Delete "$INSTDIR\Microsoft.Web.WebView2.Core.dll"
  Delete "$INSTDIR\Microsoft.Web.WebView2.WinForms.dll"
  Delete "$INSTDIR\WebView2Loader.dll"
  Delete "$INSTDIR\LEEME.txt"
  Delete "$INSTDIR\manifiesto.json"
  Delete "$INSTDIR\Desinstalar.exe"
  ; Las capturas, el diagnóstico y los datos de consumo son del usuario: solo se borran si lo pide.
  MessageBox MB_YESNO|MB_DEFBUTTON2 "¿Borrar también los datos de TetherLibre (consumo, ajustes, capturas y diagnóstico)?" IDNO conservar
    RMDir /r "$INSTDIR\capturas"
    RMDir /r "$INSTDIR\diagnostico"
    RMDir /r "$INSTDIR\actualizacion"
    RMDir /r "$APPDATA\TetherLibre"
    ; El registro y la sesión de la ventana están en el perfil de quien desinstala.
    SetShellVarContext current
    RMDir /r "$LOCALAPPDATA\TetherLibre"
    SetShellVarContext all
  conservar:
  RMDir "$INSTDIR"
  DeleteRegKey HKLM "${CLAVE_DESINSTALAR}"
SectionEnd
