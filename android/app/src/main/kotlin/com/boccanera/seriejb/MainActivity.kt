package com.boccanera.seriejb

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// =====================================================================================
//  MAINACTIVITY DE SERIE JB (la única pantalla; los íconos de las secciones son alias de ella)
// =====================================================================================
//  1. CON QUÉ ÍCONO SE ABRIÓ (canal "seriejb/abrir"): Dart pregunta «inicial» al arrancar y
//     recibe "inicio", "trabajo", "gastos" o "presupuestos" (según el alias del ícono, o el dato
//     «seccion» de los atajos de res/xml/shortcuts.xml). Con la app ya abierta (singleTask),
//     tocar el ícono de otra sección llega por onNewIntent y se le avisa a Dart con «abrir».
//     Los links del QR de la sincronización los lee app_links (en Dart), no esto.
//
//  2. «GUARDAR COMO…» DE ANDROID (canales "registro/guardar_como", "gastos/guardar_como" y
//     "presupuestos/guardar_como": uno por sección, los usa el ui/acciones.dart de cada una).
// =====================================================================================
//  Para «Descargar» (el PDF y el .json del presupuesto) en el celular: abre el selector del sistema
//  (ACTION_CREATE_DOCUMENT), se elige la carpeta (Descargas, Documentos, Google Drive...) y el
//  nombre, y acá se escribe el archivo ahí. No hace falta ningún permiso de almacenamiento: el
//  sistema le da a la app acceso solo a ese archivo. Devuelve a Dart el nombre con el que quedó
//  (Android le agrega « (1)» si ya había uno igual) o null si se canceló.
//
//  3. RESPALDO ÚNICO DE SERIE JB (canal "seriejb/respaldo", lo usa lib/serie/respaldo_serie.dart):
//     · «guardar»: el mismo «Guardar como», pero abre en la carpeta del respaldo anterior
//       (EXTRA_INITIAL_URI) y se queda con el permiso de ESE archivo (takePersistableUriPermission)
//       para poder reemplazarlo. Devuelve {nombre, uri}.
//     · «reemplazar»: escribe directo sobre el respaldo del mes guardado antes (sin preguntar
//       dónde). Si ya no existe o Android no deja, da error y Dart vuelve a «guardar».
//
//  5. CALENDARIO JB (dic 2026; lo nativo del Calendario está en Motor.kt, ServicioCalendario.kt,
//     WidgetCalendario.kt, CalendarioGoogle.kt y ArranqueReceiver.kt):
//     · MOTOR COMPARTIDO: la pantalla usa el motor de Flutter que queda siempre vivo (Motor.kt) y
//       NO lo destruye al cerrarse: así los avisos, el widget, Gemini y la sincronización siguen
//       de fondo (como la música). Si la pantalla se abre de nuevo con el motor ya andando, Dart no
//       vuelve a arrancar: se le avisa con «abrir» qué sección pidió el ícono.
//     · WIDGET: un toque en un día (o el +) abre la sección Calendario y se lo pasa a Dart
//       (Motor.pedir).
//     · canales «calendariojb/guardar_como» (el .json del Calendario) y «calendariojb/actividad»
//       (el cartel de Android para leer el calendario de Google).
//
//  4. «MANDAR A LA IA» (canal "seriejb/compartir"): el «Compartir» de Android con el prompt entero,
//     como texto («texto») o como archivo .txt («archivo», ArchivoCompartido.kt: llega siempre entero).
//  El resto de la app es Flutter.
// =====================================================================================
class MainActivity : FlutterActivity() {
    private val pedidoGuardar = 47324
    private var resultado: MethodChannel.Result? = null
    private var bytes: ByteArray? = null

    private var canalSerie: MethodChannel? = null
    /// true = el pedido de «Guardar como» en curso es el respaldo de Serie JB (devuelve {nombre, uri}).
    private var esRespaldo = false

    private val pedidoPermiso = 47325
    private var resultadoPermiso: MethodChannel.Result? = null
    /// true si el motor ya estaba andando al abrir esta pantalla (ver onCreate).
    private var motorViejo = false

    override fun provideFlutterEngine(context: Context): FlutterEngine {
        motorViejo = Motor.existe()
        return Motor.obtener(context)
    }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) {
            delWidget(intent)
            delLauncher(intent)
        }
        // (el motor ya corría —la app seguía viva de fondo—: Dart no vuelve a preguntar «inicial»,
        //  así que se le dice ahora qué sección pidió el ícono)
        if (motorViejo) {
            seccionDe(intent)?.let { canalSerie?.invokeMethod("abrir", it) }
            vinculoPendiente?.let { canalSerie?.invokeMethod("ir", it); vinculoPendiente = null }
        }
    }

    private fun delWidget(i: Intent?) {
        if (i == null || !(i.hasExtra("dia") || i.hasExtra("nuevo"))) return
        Motor.pedir(i.getStringExtra("dia"), i.getBooleanExtra("nuevo", false))
        i.removeExtra("dia")
        i.removeExtra("nuevo")
    }

    /// LAUNCHER JB: «ir directo» a una jornada, un presupuesto o un movimiento (extra «ir» =
    /// «jornada:<id>», «presupuesto:<id>» o «movimiento:<id>»). Solo navega: no cambia nada.
    private fun delLauncher(i: Intent?) {
        val v = i?.getStringExtra("ir") ?: return
        if (Regex("^(jornada|presupuesto|movimiento):[A-Za-z0-9_.-]{1,64}$").matches(v)) vinculoPendiente = v
        i.removeExtra("ir")
    }

    /// La sección del ícono (alias) o del atajo con que se abrió; null si fue un link u otra cosa.
    private fun seccionDe(intent: Intent?): String? {
        if (intent == null) return null
        intent.getStringExtra("seccion")?.let { s ->
            if (s == "trabajo" || s == "gastos" || s == "presupuestos" || s == "calendario" || s == "inicio") return s
        }
        if (intent.action == Intent.ACTION_VIEW && intent.data != null) return null
        val clase = intent.component?.className ?: return "inicio"
        return when {
            clase.endsWith(".Trabajo") -> "trabajo"
            clase.endsWith(".Gastos") -> "gastos"
            clase.endsWith(".Presupuestos") -> "presupuestos"
            clase.endsWith(".Calendario") -> "calendario"
            else -> "inicio"
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        delWidget(intent)
        delLauncher(intent)
        val s = seccionDe(intent) ?: return
        canalSerie?.invokeMethod("abrir", s)
        vinculoPendiente?.let { canalSerie?.invokeMethod("ir", it); vinculoPendiente = null }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        canalSerie = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "seriejb/abrir").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "inicial" -> result.success(seccionDe(intent))
                    // (lo que pidió Launcher JB al abrir: Dart lo pregunta una vez, ya arrancado)
                    "vinculo" -> { result.success(vinculoPendiente); vinculoPendiente = null }
                    else -> result.notImplemented()
                }
            }
        }
        for (canal in listOf("registro/guardar_como", "gastos/guardar_como", "presupuestos/guardar_como", "calendariojb/guardar_como")) {
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, canal).setMethodCallHandler { call, result -> guardarComo(call, result, false) }
        }
        // «Mandar a la IA»: el prompt va directo a la app elegida (sin portapapeles: lib/serie/compartir.dart)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "seriejb/compartir").setMethodCallHandler { call, result ->
            if (call.method == "archivo") {
                // el prompt como archivo .txt (llega siempre entero: ArchivoCompartido.kt)
                try {
                    val dir = java.io.File(cacheDir, "compartidos").apply { mkdirs() }
                    dir.listFiles()?.forEach { it.delete() }
                    val nombre = (call.argument<String>("nombre") ?: "Prompt.txt").replace(Regex("[^A-Za-z0-9ÁÉÍÓÚáéíóúÑñ ._()-]"), "")
                    val f = java.io.File(dir, nombre)
                    f.writeText(call.argument<String>("texto") ?: "", Charsets.UTF_8)
                    val uri = Uri.parse("content://${packageName}.compartidos/" + Uri.encode(nombre))
                    val enviar = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        putExtra(Intent.EXTRA_TEXT, call.argument<String>("mensaje") ?: "")
                        clipData = android.content.ClipData.newUri(contentResolver, nombre, uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(Intent.createChooser(enviar, call.argument<String>("titulo") ?: "Mandar a…").apply { addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION) })
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
                return@setMethodCallHandler
            }
            if (call.method != "texto") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val enviar = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, call.argument<String>("texto") ?: "")
                }
                startActivity(Intent.createChooser(enviar, call.argument<String>("titulo") ?: "Mandar a…"))
                result.success(true)
            } catch (e: Exception) {
                result.success(false)
            }
        }
        // Calendario: el permiso de Android para leer el calendario de Google (lo de Gemini)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "calendariojb/actividad").setMethodCallHandler { call, result ->
            if (call.method != "pedirPermisoCalendario") return@setMethodCallHandler result.notImplemented()
            if (Motor.hayPermiso(applicationContext)) return@setMethodCallHandler result.success(true)
            resultadoPermiso?.success(false)
            resultadoPermiso = result
            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.READ_CALENDAR), pedidoPermiso)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "seriejb/respaldo").setMethodCallHandler { call, result ->
            when (call.method) {
                "guardar" -> guardarComo(call, result, true)
                "reemplazar" -> reemplazar(call, result)
                else -> result.notImplemented()
            }
        }
    }

    // La pantalla se cierra pero el motor sigue (Motor.kt): se sueltan los canales que dependen de
    // ESTA pantalla (los vuelve a poner la próxima que se abra).
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        val m = flutterEngine.dartExecutor.binaryMessenger
        for (canal in listOf("seriejb/abrir", "registro/guardar_como", "gastos/guardar_como", "presupuestos/guardar_como", "calendariojb/guardar_como", "seriejb/compartir", "calendariojb/actividad", "seriejb/respaldo")) {
            MethodChannel(m, canal).setMethodCallHandler(null)
        }
        canalSerie = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != pedidoPermiso) return
        val r = resultadoPermiso
        resultadoPermiso = null
        r?.success(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)
    }

    private fun guardarComo(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result, respaldo: Boolean) {
        run {
            if (call.method != "guardar") {
                result.notImplemented()
                return
            }
            // Un pedido viejo que quedó colgado (no debería pasar) se da por cancelado.
            resultado?.success(null)
            resultado = result
            esRespaldo = respaldo
            bytes = call.argument<ByteArray>("bytes")
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = call.argument<String>("tipo") ?: (if (respaldo) "application/json" else "application/octet-stream")
                putExtra(Intent.EXTRA_TITLE, call.argument<String>("nombre") ?: "archivo")
                // el respaldo abre en la carpeta del anterior
                val carpeta = call.argument<String>("carpeta")
                if (respaldo && carpeta != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    try {
                        putExtra(DocumentsContract.EXTRA_INITIAL_URI, Uri.parse(carpeta))
                    } catch (_: Exception) {}
                }
                if (respaldo) addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            }
            try {
                startActivityForResult(intent, pedidoGuardar)
            } catch (e: Exception) {
                resultado = null
                bytes = null
                result.error("sin_selector", "Este celular no tiene el selector de archivos del sistema.", null)
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != pedidoGuardar) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val r = resultado
        val b = bytes
        val respaldo = esRespaldo
        resultado = null
        bytes = null
        esRespaldo = false
        val uri = data?.data
        if (r == null) return
        if (resultCode != Activity.RESULT_OK || uri == null || b == null) {
            r.success(null)
            return
        }
        // La escritura va en otro hilo (un PDF grande o Google Drive pueden tardar).
        if (respaldo) {
            try {
                contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            } catch (_: Exception) {}
        }
        Thread {
            try {
                escribir(uri, b)
                val nombre = nombreDe(uri)
                runOnUiThread { if (respaldo) r.success(mapOf("nombre" to nombre, "uri" to uri.toString())) else r.success(nombre) }
            } catch (e: Exception) {
                runOnUiThread { r.error("escritura", e.message ?: e.toString(), null) }
            }
        }.start()
    }

    /// Reemplaza el respaldo del mes guardado antes (con el permiso que se guardó al crearlo).
    private fun reemplazar(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        val u = call.argument<String>("uri")
        val b = call.argument<ByteArray>("bytes")
        if (u == null || b == null) {
            result.error("datos", "Falta el archivo.", null)
            return
        }
        val uri = Uri.parse(u)
        Thread {
            try {
                escribir(uri, b)
                val nombre = nombreDe(uri)
                runOnUiThread { result.success(nombre) }
            } catch (e: Exception) {
                runOnUiThread { result.error("escritura", e.message ?: e.toString(), null) }
            }
        }.start()
    }

    // "wt" = escribir desde cero (si el proveedor lo permite); algunos (como Drive) solo aceptan "w".
    private fun escribir(uri: Uri, b: ByteArray) {
        val salida = try {
            contentResolver.openOutputStream(uri, "wt")
        } catch (e: Exception) {
            contentResolver.openOutputStream(uri, "w")
        } ?: throw IllegalStateException("No se pudo abrir el archivo elegido.")
        salida.use { it.write(b); it.flush() }
        // Comprobación: se vuelve a leer lo que quedó guardado. Si el proveedor no deja leerlo
        // enseguida (algunos de la nube), no se puede comprobar y se da por bueno; si se lee y no
        // es igual, se avisa (un respaldo a medias no tiene que pasar por bueno).
        val leido = try {
            contentResolver.openInputStream(uri)?.use { it.readBytes() }
        } catch (e: Exception) {
            null
        }
        if (leido != null && !leido.contentEquals(b)) {
            throw IllegalStateException("El archivo quedó incompleto (se escribieron ${leido.size} de ${b.size} bytes). Guardalo de nuevo.")
        }
    }

    private fun nombreDe(uri: Uri): String {
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val n = c.getString(0)
                    if (!n.isNullOrEmpty()) return n
                }
            }
        } catch (_: Exception) {}
        return uri.lastPathSegment ?: "archivo"
    }

    companion object {
        /// Lo que pidió Launcher JB y Dart todavía no atendió (sobrevive a que se recree la pantalla).
        @JvmStatic var vinculoPendiente: String? = null
    }
}
