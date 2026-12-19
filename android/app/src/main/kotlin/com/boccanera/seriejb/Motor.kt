package com.boccanera.seriejb

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.CalendarContract
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

// =====================================================================================
//  EL MOTOR DE LA APP (siempre vivo, como la música)
// =====================================================================================
//  Normalmente Android cierra la parte Flutter de una app cuando se cierra su pantalla. Acá NO:
//  el motor de Flutter se crea una sola vez y queda guardado (FlutterEngineCache «principal»).
//  La pantalla (MainActivity) se engancha a ese motor cuando se abre y se suelta cuando se cierra,
//  pero la app sigue corriendo: los avisos, la sincronización con la PC y lo que entra de Google
//  Calendar siguen funcionando. El servicio en primer plano (ServicioCalendario.kt, la
//  notificación fija) es lo que hace que Android no la mate.
//  Si el celular se reinicia, el servicio arranca solo (ArranqueReceiver.kt) y crea el motor sin
//  pantalla.
//
//  (Serie JB: es el motor de TODA la app —las cinco pantallas—, no solo del Calendario.)
//  CANAL «calendariojb/sistema» (lo usa lib/calendario/datos/sistema.dart):
//    Dart → acá:  iniciarServicio · detenerServicio · textoServicio {titulo, texto} ·
//                 bateriaLibre · pedirBateria · permisoCalendario · calendarios ·
//                 eventos {calendarios, desde, hasta} · observarCalendario · pendiente
//    acá → Dart:  calendarioCambio (algo cambió en el calendario de Google: lo que agendás con
//                 Gemini) · abrir (tocaron el widget: hay un pedido en «pendiente»)
// =====================================================================================
object Motor {
    private const val ID = "principal"
    private var canal: MethodChannel? = null
    private var observador: ContentObserver? = null
    private val principal = Handler(Looper.getMainLooper())

    /** Lo que pidió el widget (abrir tal día / agendar) y Dart todavía no leyó. */
    @Volatile var pendiente: Map<String, Any?>? = null

    /** ¿El motor ya está andando? (la app seguía viva de fondo) */
    fun existe(): Boolean = FlutterEngineCache.getInstance().get(ID) != null

    /** El motor (lo crea y arranca el Dart la primera vez). Solo desde el hilo principal. */
    fun obtener(context: Context): FlutterEngine {
        FlutterEngineCache.getInstance().get(ID)?.let { return it }
        val app = context.applicationContext
        val motor = FlutterEngine(app)
        configurar(app, motor)
        motor.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ID, motor)
        return motor
    }

    fun avisarDart(metodo: String, args: Any? = null) {
        principal.post { try { canal?.invokeMethod(metodo, args) } catch (_: Exception) {} }
    }

    private fun configurar(app: Context, motor: FlutterEngine) {
        val c = MethodChannel(motor.dartExecutor.binaryMessenger, "calendariojb/sistema")
        canal = c
        c.setMethodCallHandler { call, r ->
            try {
                when (call.method) {
                    "iniciarServicio" -> { ServicioCalendario.iniciar(app); r.success(true) }
                    "detenerServicio" -> { app.stopService(Intent(app, ServicioCalendario::class.java)); r.success(true) }
                    "textoServicio" -> {
                        ServicioCalendario.titulo = call.argument<String>("titulo") ?: ServicioCalendario.titulo
                        ServicioCalendario.texto = call.argument<String>("texto") ?: ServicioCalendario.texto
                        ServicioCalendario.actualizar(app)
                        r.success(true)
                    }
                    "bateriaLibre" -> {
                        val pm = app.getSystemService(Context.POWER_SERVICE) as PowerManager
                        r.success(pm.isIgnoringBatteryOptimizations(app.packageName))
                    }
                    "pedirBateria" -> {
                        val i = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:${app.packageName}"))
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        try { app.startActivity(i) } catch (_: Exception) {
                            app.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        }
                        r.success(true)
                    }
                    "permisoCalendario" -> r.success(hayPermiso(app))
                    "calendarios" -> {
                        if (!hayPermiso(app)) r.success(emptyList<Any>()) else Thread {
                            val l = try { CalendarioGoogle.calendarios(app) } catch (_: Exception) { emptyList() }
                            principal.post { r.success(l) }
                        }.start()
                    }
                    "eventos" -> {
                        val ids = call.argument<List<String>>("calendarios") ?: emptyList()
                        val desde = (call.argument<Number>("desde") ?: 0).toLong()
                        val hasta = (call.argument<Number>("hasta") ?: 0).toLong()
                        if (!hayPermiso(app)) r.success(null) else Thread {
                            val l = try { CalendarioGoogle.eventos(app, ids, desde, hasta) } catch (_: Exception) { null }
                            principal.post { r.success(l) }
                        }.start()
                    }
                    "observarCalendario" -> { observar(app); r.success(hayPermiso(app)) }
                    "pendiente" -> { val p = pendiente; pendiente = null; r.success(p) }
                    else -> r.notImplemented()
                }
            } catch (e: Exception) {
                r.error("sistema", e.message ?: e.toString(), null)
            }
        }
    }

    fun hayPermiso(app: Context) = ContextCompat.checkSelfPermission(app, Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED

    /** Mira los cambios del calendario de Google al instante (lo que agendás con Gemini, en el
     *  calendario de Google o desde la compu): apenas cambia algo, avisa a Dart (1 s después, para
     *  juntar varios cambios seguidos). */
    private fun observar(app: Context) {
        if (observador != null || !hayPermiso(app)) return
        val aviso = Runnable { avisarDart("calendarioCambio") }
        val o = object : ContentObserver(principal) {
            override fun onChange(selfChange: Boolean) {
                principal.removeCallbacks(aviso)
                principal.postDelayed(aviso, 1000)
            }
        }
        try {
            app.contentResolver.registerContentObserver(CalendarContract.Events.CONTENT_URI, true, o)
            observador = o
        } catch (_: Exception) {}
    }

    /** El widget pidió abrir la app en un día (y quizás agendar ahí). */
    fun pedir(dia: String?, nuevo: Boolean) {
        pendiente = mapOf("dia" to dia, "nuevo" to nuevo)
        avisarDart("abrir")
    }

    @Suppress("unused")
    private fun sdk() = Build.VERSION.SDK_INT
}
