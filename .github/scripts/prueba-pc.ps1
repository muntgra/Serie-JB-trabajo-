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
#  5. Botones laterales del mouse (Atrás / Adelante): vuelven a la sección anterior y rehacen.
#  6. SEGUNDO PLANO: queda anotado el arranque con Windows («--escondida»); la X ESCONDE la
#     ventana (el programa sigue, junto al reloj) y guarda; abrirla de nuevo muestra la misma;
#     «--salir» la cierra del todo. Lo de Serie JB queda en %APPDATA%\Serie JB (Trabajo) y las
#     carpetas de las apps sueltas no se tocan.
#  7. Arranque con Windows («--escondida»): sin ventana; un acceso directo la muestra en su
#     sección; «--salir» la cierra (lo que hace el instalador antes de actualizar).
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force capturas | Out-Null
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class W {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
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
  @{ n = 'Presupuestos (Serie JB)'; a = '--seccion=presupuestos'; i = 'presupuestos.ico' },
  @{ n = 'Calendario JB (Serie JB)'; a = '--seccion=calendario'; i = 'calendario.ico' }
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
"Accesos directos: 5 en el escritorio y 5 en el menú Inicio, cada uno con su sección y su ícono"

# 2. Abrir la pantalla general (vacía)
$datos = "$env:APPDATA\Serie JB (Trabajo)"
# (el instalador solo deja creada, vacía, la carpeta «Respaldo automático», para que esté a la vista)
if (!(Test-Path (Join-Path $datos 'Respaldo automático'))) { throw "El instalador no creó la carpeta «Respaldo automático»" }
$antes = @(Get-ChildItem $datos -Recurse -Force | Where-Object { $_.FullName -ne (Join-Path $datos 'Respaldo automático') })
if ($antes.Count -gt 0) { throw "Antes de abrirla ya había datos de Serie JB (tiene que arrancar vacía): $($antes.FullName -join ', ')" }
$viejas = @("$env:APPDATA\Registro de Trabajo", "$env:APPDATA\Registro de Gastos", "$env:APPDATA\Presupuestos JB")
$viejasAntes = @{}; foreach ($v in $viejas) { $viejasAntes[$v] = Test-Path $v }
$p = Start-Process $exe -PassThru
# (la intro de Serie JB dura 4,2 s: una captura a la mitad, contando desde que aparece la ventana;
# la primera vez Windows tarda en abrirla)
for ($i = 0; $i -lt 60; $i++) {
  $hv = [W]::FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', 'Serie JB (Trabajo)')
  if ($hv -ne [IntPtr]::Zero -and [W]::IsWindowVisible($hv)) { break }
  Start-Sleep -Milliseconds 250
}
Start-Sleep -Milliseconds 2300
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
[W]::SetCursorPos(900, 600) | Out-Null
Shot "01-general"
foreach ($v in $viejas) { if (Test-Path $v) { "(en esta PC ya había una carpeta de app suelta: $v, que Serie JB no toca)" } }

# 3. Las tres secciones con Ctrl + 2 / 3 / 4 (ya no hay pestañas arriba: en la PC, igual que en
# el celular, se pasa con la fila «Serie JB» del menú ☰ o con Ctrl + número; ver marco.dart)
# (con W.Key, que manda también el código de la tecla: Flutter lo necesita; SendKeys no lo manda)
$teclas = @{ inicio = 0x31; trabajo = 0x32; gastos = 0x33; presupuestos = 0x34 }
# un clic en un lugar vacío de la pantalla general (entre el encabezado y el saludo) para que la
# ventana tenga el teclado (Windows no se lo da a una ventana abierta desde otro programa)
[W]::Click([int](($r.Left + $r.Right) / 2), [int]($r.Top + ($r.Bottom - $r.Top) * 0.12))
Start-Sleep -Milliseconds 800
$antes = (Get-FileHash "capturas\01-general.png").Hash
foreach ($s in @('trabajo', 'gastos', 'presupuestos')) {
  [W]::Key(0x11, $false); Start-Sleep -Milliseconds 80
  [W]::Key([byte]$teclas[$s], $false); Start-Sleep -Milliseconds 80
  [W]::Key([byte]$teclas[$s], $true); Start-Sleep -Milliseconds 80
  [W]::Key(0x11, $true)
  Start-Sleep -Seconds 3
  [W]::SetCursorPos(900, 600) | Out-Null
  Shot "02-$s"
  if ($p.HasExited) { throw "La app se cerró al pasar a $s" }
  # (cada sección se ve distinta: si la captura es igual a la anterior, Ctrl + número no anduvo)
  $ahora = (Get-FileHash "capturas\02-$s.png").Hash
  if ($ahora -eq $antes) { throw "Ctrl + número no pasó a $s (la pantalla no cambió)" }
  $antes = $ahora
}
# 5. Botones laterales del mouse: Atrás vuelve a Gastos, Adelante a Presupuestos
[W]::SetCursorPos(900, 450) | Out-Null
[W]::X(1); Start-Sleep -Milliseconds 1500
[W]::SetCursorPos(900, 600) | Out-Null
Shot "02b-mouse-atras"
[W]::SetCursorPos(900, 450) | Out-Null
[W]::X(2); Start-Sleep -Milliseconds 1500
[W]::SetCursorPos(900, 600) | Out-Null
Shot "02c-mouse-adelante"
if ($p.HasExited) { throw "Los botones del mouse cerraron la app" }
"Botones Atrás / Adelante del mouse: ver capturas 02b (Gastos) y 02c (Presupuestos)"

# 4. Los accesos directos de las secciones con la app abierta: la misma ventana
foreach ($s in @('gastos', 'calendario', 'trabajo', 'inicio')) {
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

# 6. Segundo plano: arranque con Windows anotado; la X esconde (sigue funcionando) y guarda
$run = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue
if (!$run -or !($run.'Serie JB' -like '*SerieJB.exe*--escondida*')) { throw "No quedó anotado el arranque con Windows («Serie JB» … --escondida)" }
"Arranca con Windows: $($run.'Serie JB')"
$p.CloseMainWindow() | Out-Null
Start-Sleep -Seconds 4
if ($p.HasExited) { throw "La X cerró la app (tiene que quedar junto al reloj)" }
if ([W]::IsWindowVisible($h)) { throw "La X no escondió la ventana" }
"La X la escondió (sigue abierta junto al reloj)"
Shot "05-escondida-bandeja"
if (!(Test-Path "$datos\Serie JB\ventana.json")) { throw "No quedó guardado el tamaño de la ventana" }
$auto = Join-Path $datos 'Respaldo automático'
if (!(Test-Path (Join-Path $auto 'Serie JB - Respaldo automático.json'))) { throw "No está el respaldo automático en $auto" }
if (!(Test-Path (Join-Path $auto 'LEEME.txt'))) { throw "Falta el LEEME del respaldo automático" }
$lnkAuto = Join-Path ([Environment]::GetFolderPath('Programs')) 'Serie JB\Respaldo automático (Serie JB).lnk'
if (!(Test-Path $lnkAuto)) { throw "Falta el acceso «Respaldo automático (Serie JB)» en el menú Inicio" }
"Respaldo automático: $auto (con acceso en el menú Inicio)"
foreach ($v in $viejasAntes.Keys) { if (!$viejasAntes[$v] -and (Test-Path $v)) { throw "Serie JB creó la carpeta de una app suelta: $v (no la tiene que tocar nunca)" } }
"Datos de Serie JB en $datos (no tocó las carpetas de las apps sueltas):"
Get-ChildItem $datos -Recurse | ForEach-Object { "  · $($_.FullName.Substring($datos.Length))" }
# abrirla de nuevo (el acceso directo general): vuelve LA MISMA ventana
$p2 = Start-Process $exe -PassThru
Start-Sleep -Seconds 4
if (!$p2.HasExited) { Stop-Process $p2 -Force; throw "Escondida, abrirla de nuevo abrió una segunda copia" }
if (![W]::IsWindowVisible($h)) { throw "Escondida, abrirla de nuevo no la mostró" }
Start-Sleep -Seconds 1
$r2 = New-Object W+RECT; [W]::GetWindowRect($h, [ref]$r2) | Out-Null
if (($r2.Right - $r2.Left) -lt ($r.Right - $r.Left) - 20) { throw "Escondida maximizada, volvió más chica ($($r2.Left),$($r2.Top) - $($r2.Right),$($r2.Bottom))" }
[W]::SetCursorPos(900, 600) | Out-Null
Shot "05b-vuelve"
"Abrirla de nuevo muestra la misma ventana"
$s = Start-Process $exe -ArgumentList '--salir' -PassThru
$s.WaitForExit(15000) | Out-Null
$p.WaitForExit(15000) | Out-Null
if (!$p.HasExited) { Stop-Process $p -Force; throw "«--salir» no cerró la app" }
if (Get-Process SerieJB -ErrorAction SilentlyContinue) { throw "Quedó Serie JB funcionando después de «--salir»" }
"«--salir» la cierra del todo"

# 7. Arranque con Windows: escondida; el acceso de Gastos la muestra ahí; «--salir» la cierra
$p = Start-Process $exe -ArgumentList '--escondida' -PassThru
Start-Sleep -Seconds 10
if ($p.HasExited) { throw "Arrancada con Windows («--escondida»), se cerró sola" }
$h = [W]::FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', 'Serie JB (Trabajo)')
if ($h -eq [IntPtr]::Zero) { throw "Arrancada escondida no hay ventana (ni ícono junto al reloj)" }
if ([W]::IsWindowVisible($h)) { throw "Arrancada con Windows se mostró (tiene que quedar escondida)" }
"Arranque con Windows: sin ventana, junto al reloj"
$p2 = Start-Process $exe -ArgumentList '--seccion=gastos' -PassThru
Start-Sleep -Seconds 5
if (!$p2.HasExited) { Stop-Process $p2 -Force; throw "El acceso de Gastos abrió una segunda copia" }
if (![W]::IsWindowVisible($h)) { throw "El acceso de Gastos no mostró la ventana escondida" }
[W]::SetCursorPos(900, 600) | Out-Null
Shot "04-directo-gastos"
$s = Start-Process $exe -ArgumentList '--salir' -PassThru
$s.WaitForExit(15000) | Out-Null
$p.WaitForExit(15000) | Out-Null
if (!$p.HasExited) { Stop-Process $p -Force; throw "«--salir» no cerró la app abierta (el instalador no podría actualizarla)" }
"«--salir» la cierra (para actualizar)"
"Prueba completa"
