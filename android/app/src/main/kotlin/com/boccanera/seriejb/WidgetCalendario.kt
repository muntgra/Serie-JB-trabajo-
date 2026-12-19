package com.boccanera.seriejb

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.util.Calendar

// =====================================================================================
//  WIDGET DEL MES (pantalla de inicio de Android) — con la estética de Calendario JB
// =====================================================================================
//  Arriba: el logo, el mes (y «2026 · Calendario JB» con el JB en azul), ‹ › para cambiar de mes y
//  el + azul para agendar. Abajo: la GRILLA del mes, cuadriculada como la de la app (rayas entre
//  días y entre semanas, dentro de un recuadro redondeado), con lo de cada día en chips del color
//  suave de su tipo y la rayita a la izquierda (trabajo azul, personal violeta, cumpleaños rosa,
//  recordatorio ámbar, fecha celeste, feriado rojo, fecha especial verde agua; lo que YA PASÓ en
//  gris, tachado y con ✓). Hoy: el número en un círculo azul y el día en azul suave. Los feriados
//  ponen el número en rojo.
//  TEMA: el mismo de la app (Gestión y Datos → Apariencia): «tema» en los datos = light / dark /
//  auto (claro de 7 a 19, oscuro de noche: a las 7 y a las 19 se redibuja solo, con alarma).
//  Tocar un día abre la app en ese día; el + abre «Nuevo»; tocar el mes vuelve al mes de hoy.
//  Es un widget NATIVO (no una imagen): se dibuja al instante y no depende de que la app esté
//  abierta. Los datos los deja la app en «calendario_datos» (lib/datos/widget_inicio.dart, cada
//  vez que cambia algo y cada minuto) y acá se arma el mes.
//  AL DÍA SIEMPRE: se redibuja apenas la app cambia algo, a la medianoche EN PUNTO (alarma exacta:
//  el permiso USE_EXACT_ALARM es para apps de calendario), al cambiar la hora o la zona del
//  celular y al prenderlo. Cuántos chips entran por día depende del alto que le des al widget.
// =====================================================================================
class WidgetCalendario : AppWidgetProvider() {
    companion object {
        private const val ACCION_ANTERIOR = "com.boccanera.seriejb.WIDGET_ANTERIOR"
        private const val ACCION_SIGUIENTE = "com.boccanera.seriejb.WIDGET_SIGUIENTE"
        private const val ACCION_HOY = "com.boccanera.seriejb.WIDGET_HOY"
        const val ACCION_MEDIANOCHE = "com.boccanera.seriejb.WIDGET_MEDIANOCHE"
        private val MESES = arrayOf("Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre")

        fun actualizarTodos(context: Context) {
            val am = AppWidgetManager.getInstance(context)
            val ids = am.getAppWidgetIds(ComponentName(context, WidgetCalendario::class.java))
            for (id in ids) dibujar(context, am, id)
            if (ids.isNotEmpty()) programarMedianoche(context)
        }

        /** Alarma para redibujar en el próximo cambio: 00:00:02 (cambia el «hoy»), 07:00 y 19:00
         *  (el tema automático pasa a claro / oscuro). */
        fun programarMedianoche(context: Context) {
            try {
                val ahora = Calendar.getInstance()
                val c = (ahora.clone() as Calendar).apply {
                    set(Calendar.MINUTE, 0); set(Calendar.SECOND, 2); set(Calendar.MILLISECOND, 0)
                    val h = ahora.get(Calendar.HOUR_OF_DAY)
                    when {
                        h < 7 -> set(Calendar.HOUR_OF_DAY, 7)
                        h < 19 -> set(Calendar.HOUR_OF_DAY, 19)
                        else -> { add(Calendar.DAY_OF_YEAR, 1); set(Calendar.HOUR_OF_DAY, 0) }
                    }
                }
                val pi = PendingIntent.getBroadcast(
                    context, 900,
                    Intent(context, WidgetCalendario::class.java).setAction(ACCION_MEDIANOCHE),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                )
                val alarmas = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                val exacta = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmas.canScheduleExactAlarms()
                if (exacta) alarmas.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, c.timeInMillis, pi)
                else alarmas.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, c.timeInMillis, pi)
            } catch (_: Exception) {}
        }

        private fun estado(context: Context) = context.getSharedPreferences("widget_calendario", Context.MODE_PRIVATE)

        private fun iso(c: Calendar) = String.format("%04d-%02d-%02d", c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH))

        /** Los colores del tema (los mismos que la app: lib/ui/estilo.dart → Pal). */
        private class Tema(val oscuro: Boolean) {
            val k = if (oscuro) "o" else "c"
            val texto = if (oscuro) 0xFFFAFAFA.toInt() else 0xFF18181B.toInt()
            val tenue = if (oscuro) 0xFFA1A1AA.toInt() else 0xFF71717A.toInt()
            val apagado = if (oscuro) 0xFF52525B.toInt() else 0xFFC4C4CC.toInt()
            val azul = if (oscuro) 0xFF60A5FA.toInt() else 0xFF2563EB.toInt()
            val rojo = if (oscuro) 0xFFF87171.toInt() else 0xFFDC2626.toInt()
            val icono = if (oscuro) 0xFFD4D4D8.toInt() else 0xFF3F3F46.toInt()
            val fondo = if (oscuro) R.drawable.w_fondo_o else R.drawable.w_fondo_c
            val grilla = if (oscuro) R.drawable.w_grilla_o else R.drawable.w_grilla_c
            val nav = if (oscuro) R.drawable.w_nav_o else R.drawable.w_nav_c
            val hoy = if (oscuro) R.drawable.w_hoy_o else R.drawable.w_hoy_c
            val diaHoy = if (oscuro) R.drawable.w_dia_hoy_o else R.drawable.w_dia_hoy_c
            val pasado = if (oscuro) R.drawable.w_chip_pasado_o else R.drawable.w_chip_pasado_c
            /** Las rayas de un día según dónde está (la última columna / fila no tiene la del borde). */
            fun celda(ultimaCol: Boolean, ultimaFila: Boolean) = when {
                ultimaCol && ultimaFila -> 0
                ultimaCol -> if (oscuro) R.drawable.w_celda_der_o else R.drawable.w_celda_der_c
                ultimaFila -> if (oscuro) R.drawable.w_celda_abajo_o else R.drawable.w_celda_abajo_c
                else -> if (oscuro) R.drawable.w_celda_o else R.drawable.w_celda_c
            }
        }

        private fun chip(tipo: String) = when (tipo) {
            "t" -> R.drawable.w_chip_trabajo
            "p" -> R.drawable.w_chip_personal
            "c" -> R.drawable.w_chip_cumple
            "r" -> R.drawable.w_chip_recordatorio
            "a" -> R.drawable.w_chip_fecha
            "f" -> R.drawable.w_chip_feriado
            "e" -> R.drawable.w_chip_especial
            else -> R.drawable.w_chip_mas
        }

        private fun abrirApp(context: Context, codigo: Int, dia: String?, nuevo: Boolean): PendingIntent {
            val i = Intent(context, MainActivity::class.java).apply {
                action = "com.boccanera.seriejb.ABRIR_$codigo"
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("dia", dia)
                putExtra("nuevo", nuevo)
                // (Serie JB: que abra la sección Calendario)
                putExtra("seccion", "calendario")
            }
            return PendingIntent.getActivity(context, codigo, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }

        private fun alWidget(context: Context, accion: String, id: Int): PendingIntent {
            val i = Intent(context, WidgetCalendario::class.java).setAction(accion).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            val codigo = id * 10 + when (accion) { ACCION_ANTERIOR -> 1; ACCION_SIGUIENTE -> 2; else -> 3 }
            return PendingIntent.getBroadcast(context, codigo, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }

        fun dibujar(context: Context, am: AppWidgetManager, id: Int) {
            val datos = try {
                JSONObject(context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE).getString("calendario_datos", null) ?: "{}")
            } catch (_: Exception) { JSONObject() }
            val dias = datos.optJSONObject("dias") ?: JSONObject()
            val domingo = datos.optBoolean("domingo", true)

            val hoy = Calendar.getInstance()
            val desplazo = estado(context).getInt("mes_$id", 0)
            val mes = Calendar.getInstance().apply {
                set(Calendar.DAY_OF_MONTH, 1)
                add(Calendar.MONTH, desplazo)
            }
            // el tema de la app (light / dark / auto: claro de 7 a 19)
            val modo = datos.optString("tema", "auto")
            val h = hoy.get(Calendar.HOUR_OF_DAY)
            val t = Tema(modo == "dark" || (modo != "light" && (h < 7 || h >= 19)))

            val v = RemoteViews(context.packageName, R.layout.widget_calendario)
            v.setInt(R.id.raiz, "setBackgroundResource", t.fondo)
            v.setInt(R.id.semanas, "setBackgroundResource", t.grilla)
            v.setInt(R.id.anterior, "setBackgroundResource", t.nav)
            v.setInt(R.id.siguiente, "setBackgroundResource", t.nav)
            v.setInt(R.id.anterior, "setColorFilter", t.icono)
            v.setInt(R.id.siguiente, "setColorFilter", t.icono)
            v.setTextViewText(R.id.mes, MESES[mes.get(Calendar.MONTH)])
            v.setTextColor(R.id.mes, t.texto)
            val azulHex = String.format("#%06X", t.azul and 0xFFFFFF)
            v.setTextViewText(R.id.sub, android.text.Html.fromHtml("${mes.get(Calendar.YEAR)} · Calendario <font color='$azulHex'><b>JB</b></font>", 0))
            v.setTextColor(R.id.sub, t.tenue)
            v.setOnClickPendingIntent(R.id.titulos, alWidget(context, ACCION_HOY, id))
            v.setOnClickPendingIntent(R.id.logo, abrirApp(context, 2, null, false))
            v.setOnClickPendingIntent(R.id.anterior, alWidget(context, ACCION_ANTERIOR, id))
            v.setOnClickPendingIntent(R.id.siguiente, alWidget(context, ACCION_SIGUIENTE, id))
            v.setOnClickPendingIntent(R.id.nuevo, abrirApp(context, 1, iso(if (desplazo == 0) hoy else mes), true))

            // letras de los días (el domingo en rojo, como en la app)
            v.removeAllViews(R.id.cabecera)
            val letras = if (domingo) "DLMMJVS" else "LMMJVSD"
            for ((n, l) in letras.withIndex()) {
                val le = RemoteViews(context.packageName, R.layout.widget_letra)
                le.setTextViewText(R.id.letra, l.toString())
                le.setTextColor(R.id.letra, if (l == 'D' && (n == 0 || n == 6)) t.rojo else t.tenue)
                v.addView(R.id.cabecera, le)
            }

            // cuántas semanas y cuántos chips entran por día (según el alto del widget)
            val diaSemana = mes.get(Calendar.DAY_OF_WEEK) // 1 = domingo
            val antes = if (domingo) diaSemana - 1 else (diaSemana + 5) % 7
            val diasMes = mes.getActualMaximum(Calendar.DAY_OF_MONTH)
            val semanas = (antes + diasMes + 6) / 7
            val opciones: Bundle? = am.getAppWidgetOptions(id)
            val alto = (opciones?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT) ?: 0).let { if (it <= 0) 300 else it }
            val altoSemana = (alto - 60 - 20 - 14).toFloat() / semanas
            val entran = ((altoSemana - 27f) / 16.5f).toInt().coerceIn(0, 6)

            v.removeAllViews(R.id.semanas)
            val d = (mes.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, -antes) }
            val claveHoy = iso(hoy)
            for (s in 0 until semanas) {
                val fila = RemoteViews(context.packageName, R.layout.widget_semana)
                for (k in 0 until 7) {
                    val clave = iso(d)
                    val celda = RemoteViews(context.packageName, R.layout.widget_dia)
                    celda.setInt(R.id.celda, "setBackgroundResource", t.celda(k == 6, s == semanas - 1))
                    celda.setTextViewText(R.id.numero, d.get(Calendar.DAY_OF_MONTH).toString())
                    val delMes = d.get(Calendar.MONTH) == mes.get(Calendar.MONTH)
                    val cosas = dias.optJSONArray(clave)
                    val n = cosas?.length() ?: 0
                    var feriado = false
                    for (i in 0 until n) if (cosas!!.optJSONArray(i)?.optString(0) == "f") feriado = true
                    when {
                        clave == claveHoy -> {
                            celda.setInt(R.id.contenido, "setBackgroundResource", t.diaHoy)
                            celda.setInt(R.id.numero, "setBackgroundResource", t.hoy)
                            celda.setTextColor(R.id.numero, if (t.oscuro) 0xFF0B1B4D.toInt() else 0xFFFFFFFF.toInt())
                            celda.setTextViewText(R.id.numero, android.text.Html.fromHtml("<b>${d.get(Calendar.DAY_OF_MONTH)}</b>", 0))
                        }
                        !delMes -> celda.setTextColor(R.id.numero, t.apagado)
                        feriado -> celda.setTextColor(R.id.numero, t.rojo)
                        else -> celda.setTextColor(R.id.numero, t.texto)
                    }
                    if (n > 0 && entran > 0) {
                        val mostrar = if (n > entran) entran - 1 else n
                        for (i in 0 until mostrar) {
                            val c = cosas!!.optJSONArray(i) ?: continue
                            val ch = RemoteViews(context.packageName, R.layout.widget_chip)
                            if (c.optString(0) == "x") {
                                // (lo que ya pasó: gris y tachado)
                                ch.setTextViewText(R.id.chip, android.text.Html.fromHtml("<strike>${android.text.TextUtils.htmlEncode(c.optString(1))}</strike>", 0))
                                ch.setInt(R.id.chip, "setBackgroundResource", t.pasado)
                                ch.setTextColor(R.id.chip, t.tenue)
                            } else {
                                ch.setTextViewText(R.id.chip, c.optString(1))
                                ch.setInt(R.id.chip, "setBackgroundResource", chip(c.optString(0)))
                                ch.setTextColor(R.id.chip, if (delMes) t.texto else t.tenue)
                            }
                            celda.addView(R.id.chips, ch)
                        }
                        if (n > mostrar) {
                            val ch = RemoteViews(context.packageName, R.layout.widget_chip)
                            ch.setTextViewText(R.id.chip, "+${n - mostrar} más")
                            ch.setInt(R.id.chip, "setBackgroundResource", R.drawable.w_chip_mas)
                            ch.setTextColor(R.id.chip, t.tenue)
                            celda.addView(R.id.chips, ch)
                        }
                    } else if (n > 0 && clave != claveHoy) {
                        // (no entra ningún chip: el número en negrita avisa que hay algo)
                        celda.setTextViewText(R.id.numero, android.text.Html.fromHtml("<b>${d.get(Calendar.DAY_OF_MONTH)}</b>", 0))
                    }
                    val codigo = d.get(Calendar.YEAR) * 10000 + (d.get(Calendar.MONTH) + 1) * 100 + d.get(Calendar.DAY_OF_MONTH)
                    celda.setOnClickPendingIntent(R.id.celda, abrirApp(context, codigo, clave, false))
                    fila.addView(R.id.dias, celda)
                    d.add(Calendar.DAY_OF_MONTH, 1)
                }
                v.addView(R.id.semanas, fila)
            }
            v.setViewVisibility(R.id.raiz, View.VISIBLE)
            am.updateAppWidget(id, v)
        }
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) dibujar(context, appWidgetManager, id)
        programarMedianoche(context)
    }

    override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
        dibujar(context, appWidgetManager, appWidgetId)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        val e = estado(context).edit()
        for (id in appWidgetIds) e.remove("mes_$id")
        e.apply()
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACCION_ANTERIOR, ACCION_SIGUIENTE, ACCION_HOY -> {
                val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
                if (id == AppWidgetManager.INVALID_APPWIDGET_ID) return
                val e = estado(context)
                val nuevo = when (intent.action) {
                    ACCION_ANTERIOR -> e.getInt("mes_$id", 0) - 1
                    ACCION_SIGUIENTE -> e.getInt("mes_$id", 0) + 1
                    else -> 0
                }
                e.edit().putInt("mes_$id", nuevo).apply()
                dibujar(context, AppWidgetManager.getInstance(context), id)
            }
            ACCION_MEDIANOCHE, Intent.ACTION_DATE_CHANGED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> {
                // día nuevo: todos los widgets vuelven al mes de hoy (a las 7 y a las 19 solo
                // se redibuja, por el tema automático)
                if (intent.action != ACCION_MEDIANOCHE || Calendar.getInstance().get(Calendar.HOUR_OF_DAY) == 0) estado(context).edit().clear().apply()
                actualizarTodos(context)
                programarMedianoche(context)
            }
            else -> super.onReceive(context, intent)
        }
    }
}
