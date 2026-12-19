package com.boccanera.seriejb

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

// =====================================================================================
//  AL PRENDER EL CELULAR (o al actualizar la app): arranca «Siempre activa» y redibuja el widget.
//  Si Javier apagó «Siempre activa» en Ajustes (lo guarda Dart en las preferencias de Flutter),
//  no se arranca.
// =====================================================================================
class ArranqueReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        WidgetCalendario.actualizarTodos(context)
        val prefs = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
        if (prefs.getBoolean("siempre_activa", true)) ServicioCalendario.iniciar(context)
    }
}
