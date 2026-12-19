; ═══════════════════════════════════════════════════════════════════════════
;  INSTALADOR DE «SERIE JB (TRABAJO)» (Inno Setup) — igual de simple que el de las apps JB
; ═══════════════════════════════════════════════════════════════════════════
;  · No pregunta nada: ni carpeta, ni para quién, ni permisos de administrador.
;    Se instala para el usuario en %LOCALAPPDATA%\Programs\Serie JB (Trabajo) y abre la app.
;  · UNA sola app instalada (una sola entrada en «Agregar o quitar programas»), con CINCO
;    accesos directos en el escritorio y en el menú Inicio (carpeta «Serie JB»):
;        Serie JB (Trabajo)              → la pantalla general
;        Registro de Trabajo (Serie JB)  → directo a esa sección («--seccion=trabajo»)
;        Registro de Gastos (Serie JB)   → «--seccion=gastos»
;        Presupuestos (Serie JB)         → «--seccion=presupuestos»
;        Calendario JB (Serie JB)        → «--seccion=calendario» (dic 2026)
;    Cada uno con su ícono (el de su app de siempre con la marca de Serie JB) y su identidad en
;    la barra de tareas (AppUserModelID, la misma que usa windows/runner/main.cpp): si se ancla
;    un acceso a la barra de tareas, la ventana abierta desde él aparece en ese ícono.
;    Al desinstalar se van todos juntos.
;  · Los DATOS no se tocan nunca: viven aparte, en %APPDATA%\Serie JB (Trabajo). Antes de
;    actualizar o desinstalar se le pide a la app abierta que guarde y se cierre («--salir»).
;  · SEGUNDO PLANO: arranca con Windows sin ventana («--escondida»), y queda junto al reloj como
;    Drive, Mega u OBS (valor «Serie JB» en HKCU\...\Run; se puede apagar desde el Administrador
;    de tareas → Aplicaciones de arranque). Al desinstalar se borra ese valor.
;  · EL AppId NO SE CAMBIA NUNCA: es lo que hace que una versión nueva se instale encima.
; La versión la pone la compilación automática (variable APP_VERSION).

#define AppVersion GetEnv("APP_VERSION")
#if AppVersion == ""
  #define AppVersion "1.0.0"
#endif
#define Nombre "Serie JB (Trabajo)"
#define Autor "Javier Boccanera"
#define Exe "SerieJB.exe"

[Setup]
AppId={{1C78F3F8-7E56-4C5E-9EA3-E86648E4EE1F}
AppName={#Nombre}
AppVersion={#AppVersion}
AppVerName={#Nombre} {#AppVersion}
AppPublisher={#Autor}
DefaultDirName={localappdata}\Programs\Serie JB (Trabajo)
DefaultGroupName=Serie JB
PrivilegesRequired=lowest
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
DisableWelcomePage=yes
DisableFinishedPage=yes
OutputDir=..\..\dist
OutputBaseFilename=Serie-JB-Instalador
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#Exe}
; (el nombre que se ve en «Agregar o quitar programas» / Panel de control)
UninstallDisplayName={#Nombre}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=force
RestartApplications=no

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; íconos de los accesos directos de cada sección
Source: "iconos\*.ico"; DestDir: "{app}\iconos"; Flags: ignoreversion

[Dirs]
; la carpeta del respaldo automático de todo (la llena la app sola: lib/serie/respaldo_auto.dart);
; se crea al instalar para que esté a la vista desde el primer día. Al desinstalar NO se borra.
Name: "{userappdata}\{#Nombre}\Respaldo automático"; Flags: uninsneveruninstall

[Icons]
; menú Inicio (carpeta «Serie JB»)
Name: "{autoprograms}\Serie JB\Respaldo automático (Serie JB)"; Filename: "{userappdata}\{#Nombre}\Respaldo automático"; IconFilename: "{sys}\shell32.dll"; IconIndex: 3
Name: "{autoprograms}\Serie JB\{#Nombre}"; Filename: "{app}\{#Exe}"; IconFilename: "{app}\iconos\serie.ico"; AppUserModelID: "Boccanera.SerieJB"
Name: "{autoprograms}\Serie JB\Registro de Trabajo (Serie JB)"; Filename: "{app}\{#Exe}"; Parameters: "--seccion=trabajo"; IconFilename: "{app}\iconos\trabajo.ico"; AppUserModelID: "Boccanera.SerieJB.Trabajo"
Name: "{autoprograms}\Serie JB\Registro de Gastos (Serie JB)"; Filename: "{app}\{#Exe}"; Parameters: "--seccion=gastos"; IconFilename: "{app}\iconos\gastos.ico"; AppUserModelID: "Boccanera.SerieJB.Gastos"
Name: "{autoprograms}\Serie JB\Presupuestos (Serie JB)"; Filename: "{app}\{#Exe}"; Parameters: "--seccion=presupuestos"; IconFilename: "{app}\iconos\presupuestos.ico"; AppUserModelID: "Boccanera.SerieJB.Presupuestos"
Name: "{autoprograms}\Serie JB\Calendario JB (Serie JB)"; Filename: "{app}\{#Exe}"; Parameters: "--seccion=calendario"; IconFilename: "{app}\iconos\calendario.ico"; AppUserModelID: "Boccanera.SerieJB.Calendario"
; escritorio
Name: "{autodesktop}\{#Nombre}"; Filename: "{app}\{#Exe}"; IconFilename: "{app}\iconos\serie.ico"; AppUserModelID: "Boccanera.SerieJB"
Name: "{autodesktop}\Registro de Trabajo (Serie JB)"; Filename: "{app}\{#Exe}"; Parameters: "--seccion=trabajo"; IconFilename: "{app}\iconos\trabajo.ico"; AppUserModelID: "Boccanera.SerieJB.Trabajo"
Name: "{autodesktop}\Registro de Gastos (Serie JB)"; Filename: "{app}\{#Exe}"; Parameters: "--seccion=gastos"; IconFilename: "{app}\iconos\gastos.ico"; AppUserModelID: "Boccanera.SerieJB.Gastos"
Name: "{autodesktop}\Presupuestos (Serie JB)"; Filename: "{app}\{#Exe}"; Parameters: "--seccion=presupuestos"; IconFilename: "{app}\iconos\presupuestos.ico"; AppUserModelID: "Boccanera.SerieJB.Presupuestos"
Name: "{autodesktop}\Calendario JB (Serie JB)"; Filename: "{app}\{#Exe}"; Parameters: "--seccion=calendario"; IconFilename: "{app}\iconos\calendario.ico"; AppUserModelID: "Boccanera.SerieJB.Calendario"

[Registry]
; arranque con Windows, escondida junto al reloj (ver windows/runner/main.cpp)
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Serie JB"; ValueData: """{app}\{#Exe}"" --escondida"; Flags: uninsdeletevalue

[Run]
Filename: "{app}\{#Exe}"; Description: "Abrir {#Nombre}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
; que la app abierta guarde y se cierre antes de desinstalar
Filename: "{app}\{#Exe}"; Parameters: "--salir"; RunOnceId: "SalirSerieJB"; Flags: waituntilterminated skipifdoesntexist

[Code]
// Si la app está abierta, se le pide que guarde y se cierre antes de reemplazar sus archivos.
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Exe: String;
  Res: Integer;
begin
  Result := '';
  Exe := ExpandConstant('{app}\{#Exe}');
  if FileExists(Exe) then
  begin
    Exec(Exe, '--salir', '', SW_HIDE, ewWaitUntilTerminated, Res);
    Sleep(2500);
  end;
end;
