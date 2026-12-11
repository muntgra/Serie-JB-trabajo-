# Serie JB (Trabajo)

Las tres apps del día a día de trabajo de Javier Boccanera, **juntas en una sola aplicación** para
Windows y Android:

| Sección | Qué es |
|---|---|
| **Registro de Trabajo** | Jornadas, entornos (Tío José, Papá (Luis), Trabajos Propios), cobros, contactos, lugares, PDF e IA. |
| **Registro de Gastos** | Gastos e ingresos del día a día, categorías, PDF e IA. |
| **Presupuestos** | Presupuestos de electricista, PDF para el cliente, estados e IA. |

Cada sección es **la misma app de siempre** (mismo código, misma pantalla, mismos entornos). Lo
nuevo es lo que las une:

- **Una sola instalación.** En «Agregar o quitar programas» (PC) y en Ajustes → Aplicaciones
  (celular) figura una sola app, *Serie JB (Trabajo)*. Desinstalarla saca todo junto.
- **Un acceso directo por sección.** En la PC, el instalador deja cuatro accesos (escritorio y
  menú Inicio, carpeta «Serie JB»): la app general y uno por sección. En el celular aparecen cuatro
  íconos. El de la app general abre la **pantalla general**; el de una sección abre **directo esa
  sección**. Si la app ya estaba abierta, la misma ventana pasa a esa sección (nunca dos copias).
- **Pasar de una sección a otra:** en la PC, la barra de la izquierda; en el celular, la fila
  «Serie JB» arriba del menú ☰ de cada sección (y «atrás» vuelve a la pantalla general).
- **Arranca vacía.** Los datos de Serie JB viven aparte, en `%APPDATA%\Serie JB (Trabajo)` (cada
  sección en su carpeta). Nunca lee ni toca los datos de las apps sueltas.
- **Sin segundo plano:** la X guarda todo y cierra.

## Descargar

En **Releases**: `Serie-JB-Instalador.exe` (PC) y `Serie-JB-Celular.apk` (celular).

## Para desarrollar

Ver el comentario del principio de `lib/main.dart` (mapa del código y reglas). Cada cambio en
una rama `revisar/…` corre las pruebas y saca capturas (rama `capturas-pruebas`); en `main` se
compila, se prueba el instalador en Windows de verdad y se publica la versión.
