# ═══════════════════════════════════════════════════════════════════════════
#  PRUEBA AUTOMÁTICA EN WINDOWS DE SERIE JB (la ejecuta compilar.yml)
# ═══════════════════════════════════════════════════════════════════════════
#  1. Instala la app con el instalador, como cualquier usuario (sin preguntas): UNA sola entrada
#     en «Agregar o quitar programas» y CUATRO accesos directos (escritorio y menú Inicio), cada
#     uno con su ícono y, los de las secciones, con «--seccion=…».
#  2. Abre «Serie JB (Trabajo)» (la pantalla general): no se cierra sola y arranca VACÍA (sin
#     datos de nadie; nunca toca las carpetas de las apps sueltas).
#  3. Pasa por las tres secciones con la barra de la izquierda (clics) y saca capturas.
#  4. Los accesos directos de cada sección con la app ya abierta: NO abren una segunda copia, la
#     misma ventana pasa a esa sección (capturas).
#  5. Botones laterales del mouse en Presupuestos (Atrás / Adelante).
#  6. Sin segundo plano: no arranca con Windows y la X la CIERRA; lo de Serie JB queda en
#     %APPDATA%\Serie JB (Trabajo) y las carpetas de las apps sueltas no se tocan.
#  7. Abrir directo una sección con la app cerrada (acceso directo de Gastos) y cerrar con
#     «--salir» (lo que hace el instalador antes de actualizar).
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force capturas | Out-Null
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class W {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint code, uint type);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  public struct RECT { public int Left, Top, Right, Bottom; }
  public static void Key(byte vk, bool up) { keybd_event(vk, (byte)MapVirtualKey(vk, 0), up ? 2u : 0u, UIntPtr.Zero); }
  public static void Click(int x, int y) { SetCursorPos(x, y); mouse_event(2, 0, 0, 0, UIntPtr.Zero); mouse_event(4, 0, 0, 0, UIntPtr.Zero); }
  public static void X(uint b) { mouse_event(0x80, 0, 0, b, UIntPtr.Zero); mouse_event(0x100, 0, 0, b, UIntPtr.Zero); }
}
"@
function Shot($name) {
  Start-Sleep -Milliseconds 1500
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $bmp.Save("capturas\$name.png"); $g.Dispose(); $bmp.Dispose()
  "Captura: $name"
}
try { Set-DisplayResolution -Width 1600 -Height 900 -Force -ErrorAction Stop; "Resolución 1600x900" } catch { "Resolución sin cambiar" }

# 1. Instalación
Start-Process dist\Serie-JB-Instalador.exe -ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART' -Wait
$dir = "$env:LOCALAPPDATA\Programs\Serie JB (Trabajo)"
$exe = "$dir\SerieJB.exe"
if (!(Test-Path $exe)) { throw "El instalador no dejó la app instalada" }
"Instalada: $exe"
$nombre = (Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{1C78F3F8-7E56-4C5E-9EA3-E86648E4EE1F}_is1").DisplayName
if ($nombre -ne "Serie JB (Trabajo)") { throw "En Agregar o quitar programas figura «$nombre» (tiene que ser Serie JB (Trabajo))" }
$entradas = @(Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall' | ForEach-Object { (Get-ItemProperty $_.PSPath).DisplayName } | Where-Object { $_ -like '*Serie JB*' })
if ($entradas.Count -ne 1) { throw "Tiene que haber UNA sola app «Serie JB» instalada (hay $($entradas.Count))" }
"En Agregar o quitar programas: una sola entrada, «$nombre»"
$sh = New-Object -ComObject WScript.Shell
$menu = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Serie JB"
$escritorio = [Environment]::GetFolderPath('Desktop')
$accesos = @(
  @{ n = 'Serie JB (Trabajo)'; a = ''; i = 'serie.ico' },
  @{ n = 'Registro de Trabajo (Serie JB)'; a = '--seccion=trabajo'; i = 'trabajo.ico' },
  @{ n = 'Registro de Gastos (Serie JB)'; a = '--seccion=gastos'; i = 'gastos.ico' },
  @{ n = 'Presupuestos (Serie JB)'; a = '--seccion=presupuestos'; i = 'presupuestos.ico' }
)
foreach ($c in @($menu, $escritorio)) {
  foreach ($x in $accesos) {
    $lnk = "$c\$($x.n).lnk"
    if (!(Test-Path $lnk)) { throw "Falta el acceso directo «$($x.n)» en $c" }
    $l = $sh.CreateShortcut($lnk)
    if ($l.TargetPath -ne $exe) { throw "El acceso «$($x.n)» no abre Serie JB ($($l.TargetPath))" }
    if ($l.Arguments -ne $x.a) { throw "El acceso «$($x.n)» tiene «$($l.Arguments)» (tiene que ser «$($x.a)»)" }
    if ($l.IconLocation -notlike "*$($x.i)*") { throw "El acceso «$($x.n)» no tiene su ícono ($($l.IconLocation))" }
  }
}
"Accesos directos: 4 en el escritorio y 4 en el menú Inicio, cada uno con su sección y su ícono"

# 2. Abrir la pantalla general (vacía)
$datos = "$env:APPDATA\Serie JB (Trabajo)"
if (Test-Path $datos) { throw "Antes de abrirla ya había datos de Serie JB (tiene que arrancar vacía)" }
$viejas = @("$env:APPDATA\Registro de Trabajo", "$env:APPDATA\Registro de Gastos", "$env:APPDATA\Presupuestos JB")
$viejasAntes = @{}; foreach ($v in $viejas) { $viejasAntes[$v] = Test-Path $v }
$p = Start-Process $exe -PassThru
# (la intro de Serie JB dura 4 s: una captura a la mitad)
Start-Sleep -Milliseconds 3200
[W]::SetCursorPos(10, 890) | Out-Null
$b0 = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp0 = New-Object System.Drawing.Bitmap $b0.Width, $b0.Height
$g0 = [System.Drawing.Graphics]::FromImage($bmp0); $g0.CopyFromScreen($b0.Location, [System.Drawing.Point]::Empty, $b0.Size)
$bmp0.Save("capturas\00-intro.png"); $g0.Dispose(); $bmp0.Dispose()
"Captura: 00-intro"
Start-Sleep -Seconds 7
if ($p.HasExited) { throw "La app se cerró sola al abrir (código $($p.ExitCode))" }
$h = [W]::FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', 'Serie JB (Trabajo)')
if ($h -eq [IntPtr]::Zero) { throw "No hay una ventana «Serie JB (Trabajo)»" }
[W]::SetForegroundWindow($h) | Out-Null
$r = New-Object W+RECT; [W]::GetWindowRect($h, [ref]$r) | Out-Null
"Ventana: $($r.Left),$($r.Top) - $($r.Right),$($r.Bottom)"
# (la barra de la izquierda: 86 px de ancho; logo arriba y después Trabajo, Gastos, Presupuestos)
$xb = $r.Left + 8 + 43
$y0 = [Math]::Max($r.Top, 0) + 31
[W]::SetCursorPos(900, 600) | Out-Null
Shot "01-general"
foreach ($v in $viejas) { if (Test-Path $v) { "(en esta PC ya había una carpeta de app suelta: $v, que Serie JB no toca)" } }

# 3. Las tres secciones con la barra de la izquierda
$filas = @{ inicio = 50; trabajo = 152; gastos = 228; presupuestos = 304 }
foreach ($s in @('trabajo', 'gastos', 'presupuestos')) {
  [W]::Click($xb, $y0 + $filas[$s])
  Start-Sleep -Seconds 3
  [W]::SetCursorPos(900, 600) | Out-Null
  Shot "02-$s"
  if ($p.HasExited) { throw "La app se cerró al pasar a $s" }
}
# 5. Botones laterales del mouse en Presupuestos (no tienen que romper nada)
[W]::SetCursorPos(900, 450) | Out-Null
[W]::X(1); Start-Sleep -Milliseconds 800
[W]::X(2); Start-Sleep -Milliseconds 800
if ($p.HasExited) { throw "Los botones del mouse cerraron la app" }
"Botones Atrás / Adelante del mouse: sin problemas"

# 4. Los accesos directos de las secciones con la app abierta: la misma ventana
foreach ($s in @('gastos', 'trabajo', 'inicio')) {
  $arg = if ($s -eq 'inicio') { @() } else { @("--seccion=$s") }
  $p2 = if ($arg.Count) { Start-Process $exe -ArgumentList $arg -PassThru } else { Start-Process $exe -PassThru }
  Start-Sleep -Seconds 4
  if (!$p2.HasExited) { Stop-Process $p2 -Force; throw "El acceso de «$s» abrió una segunda copia" }
  if ($p.HasExited) { throw "El acceso de «$s» cerró la que estaba abierta" }
  [W]::SetCursorPos(900, 600) | Out-Null
  Shot "03-acceso-$s"
}
"Accesos directos con la app abierta: la misma ventana pasa a esa sección"
$copias = @(Get-Process SerieJB -ErrorAction SilentlyContinue)
if ($copias.Count -ne 1) { throw "Hay $($copias.Count) copias de Serie JB abiertas" }

# 6. Sin segundo plano: no arranca con Windows; la X la cierra y quedan los datos
$run = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue
if ($run -and ($run.PSObject.Properties.Name -like '*Serie*')) { throw "Quedó anotado el arranque con Windows" }
"No arranca con Windows"
$p.CloseMainWindow() | Out-Null
$p.WaitForExit(15000) | Out-Null
if (!$p.HasExited) { Stop-Process $p -Force; throw "La X no cerró la app (no tiene que quedar en segundo plano)" }
if (Get-Process SerieJB -ErrorAction SilentlyContinue) { throw "Quedó Serie JB funcionando después de la X" }
"La X la cerró del todo"
if (!(Test-Path "$datos\Serie JB\ventana.json")) { throw "No quedó guardado el tamaño de la ventana" }
foreach ($v in $viejasAntes.Keys) { if (!$viejasAntes[$v] -and (Test-Path $v)) { throw "Serie JB creó la carpeta de una app suelta: $v (no la tiene que tocar nunca)" } }
"Datos de Serie JB en $datos (no tocó las carpetas de las apps sueltas):"
Get-ChildItem $datos -Recurse | ForEach-Object { "  · $($_.FullName.Substring($datos.Length))" }

# 7. Abrir directo en Gastos (app cerrada) y cerrar con «--salir»
$p = Start-Process $exe -ArgumentList '--seccion=gastos' -PassThru
Start-Sleep -Seconds 10
if ($p.HasExited) { throw "Abierta directo en Gastos, se cerró sola" }
[W]::SetCursorPos(900, 600) | Out-Null
Shot "04-directo-gastos"
$s = Start-Process $exe -ArgumentList '--salir' -PassThru
$s.WaitForExit(15000) | Out-Null
$p.WaitForExit(15000) | Out-Null
if (!$p.HasExited) { Stop-Process $p -Force; throw "«--salir» no cerró la app abierta (el instalador no podría actualizarla)" }
"«--salir» la cierra (para actualizar)"
"Prueba completa"
