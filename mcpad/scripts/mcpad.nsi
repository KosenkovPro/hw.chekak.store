; MCPad — установщик для Windows.
;
; Собирается скриптом `scripts/build-installer.ps1` (NSIS 3.11). Параметры
; передаются компилятору:
;   -DAPP_VERSION=0.2.0
;   -DBUILD_DIR=D:\...\payload        — что упаковываем
;   -DOUT_FILE=D:\...\MCPad-0.2.0-Setup.exe
;
; Установка per-user: права администратора не нужны, программа встаёт в
; %LOCALAPPDATA%\Programs\MCPad. В «Программах и компонентах» появляется
; запись с деинсталлятором.

Unicode true

!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "LogicLib.nsh"

!ifndef APP_VERSION
  !error "APP_VERSION не задан: передайте -DAPP_VERSION=..."
!endif
!ifndef BUILD_DIR
  !error "BUILD_DIR не задан: передайте -DBUILD_DIR=..."
!endif
!ifndef OUT_FILE
  !error "OUT_FILE не задан: передайте -DOUT_FILE=..."
!endif

!define APP_NAME "MCPad"
!define APP_PUBLISHER "hw.chekak.store"
!define APP_URL "https://github.com/KosenkovPro/hw.chekak.store"
!define APP_REGKEY "Software\${APP_NAME}"
!define APP_UNINSTKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}"

Name "${APP_NAME} ${APP_VERSION}"
OutFile "${OUT_FILE}"
InstallDir "$LOCALAPPDATA\Programs\${APP_NAME}"
InstallDirRegKey HKCU "${APP_REGKEY}" "InstallDir"
RequestExecutionLevel user
ShowInstDetails show
ShowUninstDetails show
SetCompressor /SOLID lzma

VIProductVersion "${APP_VERSION}.0"
VIAddVersionKey "ProductName" "${APP_NAME}"
VIAddVersionKey "FileDescription" "MCPad — монитор процессов и железа"
VIAddVersionKey "FileVersion" "${APP_VERSION}"
VIAddVersionKey "ProductVersion" "${APP_VERSION}"
VIAddVersionKey "CompanyName" "${APP_PUBLISHER}"
VIAddVersionKey "LegalCopyright" "MIT OR Apache-2.0"
VIAddVersionKey "URLInfoAbout" "${APP_URL}"

!define MUI_ABORTWARNING
!define MUI_FINHPAGE_RUN "$INSTDIR\mcpad-gui.exe"
!define MUI_FINHPAGE_RUN_TEXT "Запустить MCPad"
!define MUI_FINHPAGE_RUN_NOTCHECKED

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "Russian"
!insertmacro MUI_LANGUAGE "English"

LangString NAME_CORE ${LANG_RUSSIAN} "MCPad (монитор процессов)"
LangString NAME_CORE ${LANG_ENGLISH} "MCPad (process monitor)"
LangString NAME_DESKTOP ${LANG_RUSSIAN} "Ярлык на рабочем столе"
LangString NAME_DESKTOP ${LANG_ENGLISH} "Desktop shortcut"
LangString NAME_UNINSTALL ${LANG_RUSSIAN} "Удалить MCPad"
LangString NAME_UNINSTALL ${LANG_ENGLISH} "Uninstall MCPad"

Section "$(NAME_CORE)" SecCore
  SetOutPath "$INSTDIR"
  File "${BUILD_DIR}\mcpad.exe"
  File "${BUILD_DIR}\mcpad-gui.exe"
  File "${BUILD_DIR}\LICENSE"
  SetOutPath "$INSTDIR\themes"
  File "${BUILD_DIR}\themes\*.json"
  SetOutPath "$INSTDIR"

  WriteRegStr HKCU "${APP_REGKEY}" "InstallDir" "$INSTDIR"

  WriteRegStr HKCU "${APP_UNINSTKEY}" "DisplayName" "${APP_NAME}"
  WriteRegStr HKCU "${APP_UNINSTKEY}" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKCU "${APP_UNINSTKEY}" "Publisher" "${APP_PUBLISHER}"
  WriteRegStr HKCU "${APP_UNINSTKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${APP_UNINSTKEY}" "DisplayIcon" "$INSTDIR\mcpad-gui.exe"
  WriteRegStr HKCU "${APP_UNINSTKEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKCU "${APP_UNINSTKEY}" "QuietUninstallString" '"$INSTDIR\uninstall.exe" /S'
  WriteRegStr HKCU "${APP_UNINSTKEY}" "URLInfoAbout" "${APP_URL}"
  WriteRegDWORD HKCU "${APP_UNINSTKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${APP_UNINSTKEY}" "NoRepair" 1

  WriteUninstaller "$INSTDIR\uninstall.exe"

  CreateDirectory "$SMPROGRAMS\${APP_NAME}"
  CreateShortCut "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk" "$INSTDIR\mcpad-gui.exe"
  CreateShortCut "$SMPROGRAMS\${APP_NAME}\$(NAME_UNINSTALL).lnk" "$INSTDIR\uninstall.exe"
SectionEnd

Section "$(NAME_DESKTOP)" SecDesktop
  CreateShortCut "$DESKTOP\${APP_NAME}.lnk" "$INSTDIR\mcpad-gui.exe"
SectionEnd

Section "Uninstall"
  Delete "$INSTDIR\mcpad.exe"
  Delete "$INSTDIR\mcpad-gui.exe"
  Delete "$INSTDIR\LICENSE"
  Delete "$INSTDIR\uninstall.exe"
  Delete "$INSTDIR\themes\*.json"
  RMDir "$INSTDIR\themes"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk"
  Delete "$SMPROGRAMS\${APP_NAME}\$(NAME_UNINSTALL).lnk"
  RMDir "$SMPROGRAMS\${APP_NAME}"
  Delete "$DESKTOP\${APP_NAME}.lnk"
  DeleteRegKey HKCU "${APP_UNINSTKEY}"
  DeleteRegKey HKCU "${APP_REGKEY}"
SectionEnd
