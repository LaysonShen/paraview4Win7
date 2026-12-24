Unicode true

!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"
!include "x64.nsh"
!include "WinVer.nsh"

!ifndef VERSION
  !error "VERSION must be defined"
!endif
!ifndef OUTFILE
  !error "OUTFILE must be defined"
!endif
!ifndef STAGE_DIR
  !error "STAGE_DIR must be defined"
!endif
!ifndef FILE_VERSION
  !define FILE_VERSION "0.0.0.0"
!endif
!ifndef HAS_PYTHON
  !define HAS_PYTHON "0"
!endif

!define PRODUCT_NAME "ParaView"
!define PRODUCT_PUBLISHER "Kitware, Inc. and ParaView contributors"
!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\ParaViewWin7"
!define APP_EXE "$INSTDIR\bin\paraview.exe"

Name "${PRODUCT_NAME} ${VERSION}"
OutFile "${OUTFILE}"
InstallDir "$LOCALAPPDATA\Programs\ParaView"
InstallDirRegKey HKCU "Software\ParaView\Win7" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma
SetCompressorDictSize 64
ShowInstDetails show
ShowUninstDetails show
BrandingText "${PRODUCT_NAME} ${VERSION} - Windows 7 x64"

VIProductVersion "${FILE_VERSION}"
VIAddVersionKey /LANG=1033 "ProductName" "${PRODUCT_NAME}"
VIAddVersionKey /LANG=1033 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "FileDescription" "${PRODUCT_NAME} Windows 7 x64 Installer"
VIAddVersionKey /LANG=1033 "CompanyName" "${PRODUCT_PUBLISHER}"
VIAddVersionKey /LANG=1033 "LegalCopyright" "BSD 3-Clause"

!define MUI_ABORTWARNING
!define MUI_FINISHPAGE_RUN "${APP_EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "Launch ${PRODUCT_NAME}"
!define MUI_WELCOMEPAGE_TITLE "${PRODUCT_NAME} ${VERSION}"
!define MUI_WELCOMEPAGE_TEXT "This installs the complete Windows 7 x64 build in a per-user folder. Administrator privileges are not required."

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "${STAGE_DIR}\share\licenses\ParaView\Copyright.txt"
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "SimpChinese"

Function .onInit
  SetShellVarContext current
  SetRegView 64

  ${IfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "This package requires 64-bit Windows 7 or later."
    Abort
  ${EndIf}

  ${IfNot} ${AtLeastWin7}
    MessageBox MB_OK|MB_ICONSTOP "This package requires Windows 7 with Service Pack 1 or later."
    Abort
  ${EndIf}

  ReadRegStr $0 HKCU "Software\ParaView\Win7" "InstallDir"
  ${If} $0 != ""
    StrCpy $INSTDIR $0
  ${EndIf}
FunctionEnd

Section "ParaView (required)" SecMain
  SectionIn RO
  SetOutPath "$INSTDIR"

  ; Stop the previous uninstaller from leaving stale files, while preserving
  ; all user settings and plugins stored under %APPDATA%\ParaView.
  ${If} ${FileExists} "$INSTDIR\Uninstall.exe"
    ExecWait '"$INSTDIR\Uninstall.exe" /S _?=$INSTDIR'
    Delete "$INSTDIR\Uninstall.exe"
  ${EndIf}

  File /r "${STAGE_DIR}\*"
  WriteUninstaller "$INSTDIR\Uninstall.exe"

  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  WriteRegStr HKCU "Software\ParaView\Win7" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "Software\ParaView\Win7" "Version" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayName" "${PRODUCT_NAME} ${VERSION} (Windows 7 x64)"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "Publisher" "${PRODUCT_PUBLISHER}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayIcon" "${APP_EXE},0"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNINSTALL_KEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "EstimatedSize" "$0"
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoRepair" 1

  CreateDirectory "$SMPROGRAMS\ParaView"
  CreateShortCut "$SMPROGRAMS\ParaView\ParaView.lnk" "${APP_EXE}"
  CreateShortCut "$SMPROGRAMS\ParaView\ParaView Server.lnk" "$INSTDIR\bin\pvserver.exe"
  CreateShortCut "$SMPROGRAMS\ParaView\ParaView Render Server.lnk" "$INSTDIR\bin\pvrenderserver.exe"
  CreateShortCut "$SMPROGRAMS\ParaView\Uninstall ParaView.lnk" "$INSTDIR\Uninstall.exe"

  !if "${HAS_PYTHON}" == "1"
    CreateShortCut "$SMPROGRAMS\ParaView\ParaView Python.lnk" "$INSTDIR\bin\pvpython.exe"
  !endif
SectionEnd

Section /o "Desktop shortcut" SecDesktop
  CreateShortCut "$DESKTOP\ParaView ${VERSION}.lnk" "${APP_EXE}"
SectionEnd

LangString DESC_SecMain ${LANG_ENGLISH} "ParaView, all bundled modules, Qt, Python, MPI, and runtime DLLs."
LangString DESC_SecMain ${LANG_SIMPCHINESE} "ParaView core, all enabled modules, Qt, Python, MPI, and runtime DLLs."
LangString DESC_SecDesktop ${LANG_ENGLISH} "Create a ParaView shortcut on the current user's desktop."
LangString DESC_SecDesktop ${LANG_SIMPCHINESE} "Create a ParaView shortcut on the current user desktop."

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SecMain} $(DESC_SecMain)
  !insertmacro MUI_DESCRIPTION_TEXT ${SecDesktop} $(DESC_SecDesktop)
!insertmacro MUI_FUNCTION_DESCRIPTION_END

Section "Uninstall"
  SetRegView 64
  Delete "$DESKTOP\ParaView ${VERSION}.lnk"
  RMDir /r "$SMPROGRAMS\ParaView"
  DeleteRegKey HKCU "${UNINSTALL_KEY}"
  DeleteRegKey HKCU "Software\ParaView\Win7"
  RMDir /r "$INSTDIR"
SectionEnd

Function un.onInit
  SetRegView 64
  SetShellVarContext current
FunctionEnd