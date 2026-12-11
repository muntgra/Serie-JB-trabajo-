package com.boccanera.seriejb

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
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
//  El resto de la app es Flutter.
// =====================================================================================
class MainActivity : FlutterActivity() {
    private val pedidoGuardar = 47324
    private var resultado: MethodChannel.Result? = null
    private var bytes: ByteArray? = null

    private var canalSerie: MethodChannel? = null

    /// La sección del ícono (alias) o del atajo con que se abrió; null si fue un link u otra cosa.
    private fun seccionDe(intent: Intent?): String? {
        if (intent == null) return null
        intent.getStringExtra("seccion")?.let { s ->
            if (s == "trabajo" || s == "gastos" || s == "presupuestos" || s == "inicio") return s
        }
        if (intent.action == Intent.ACTION_VIEW && intent.data != null) return null
        val clase = intent.component?.className ?: return "inicio"
        return when {
            clase.endsWith(".Trabajo") -> "trabajo"
            clase.endsWith(".Gastos") -> "gastos"
            clase.endsWith(".Presupuestos") -> "presupuestos"
            else -> "inicio"
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val s = seccionDe(intent) ?: return
        canalSerie?.invokeMethod("abrir", s)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        canalSerie = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "seriejb/abrir").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "inicial") result.success(seccionDe(intent)) else result.notImplemented()
            }
        }
        for (canal in listOf("registro/guardar_como", "gastos/guardar_como", "presupuestos/guardar_como")) {
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, canal).setMethodCallHandler { call, result -> guardarComo(call, result) }
        }
    }

    private fun guardarComo(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        run {
            if (call.method != "guardar") {
                result.notImplemented()
                return
            }
            // Un pedido viejo que quedó colgado (no debería pasar) se da por cancelado.
            resultado?.success(null)
            resultado = result
            bytes = call.argument<ByteArray>("bytes")
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = call.argument<String>("tipo") ?: "application/octet-stream"
                putExtra(Intent.EXTRA_TITLE, call.argument<String>("nombre") ?: "archivo")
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
        resultado = null
        bytes = null
        val uri = data?.data
        if (r == null) return
        if (resultCode != Activity.RESULT_OK || uri == null || b == null) {
            r.success(null)
            return
        }
        // La escritura va en otro hilo (un PDF grande o Google Drive pueden tardar).
        Thread {
            try {
                escribir(uri, b)
                val nombre = nombreDe(uri)
                runOnUiThread { r.success(nombre) }
            } catch (e: Exception) {
                runOnUiThread { r.error("escritura", e.message ?: e.toString(), null) }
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
}
