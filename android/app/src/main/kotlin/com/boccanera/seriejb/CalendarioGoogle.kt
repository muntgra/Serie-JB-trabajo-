package com.boccanera.seriejb

import android.content.ContentUris
import android.content.Context
import android.provider.CalendarContract

// =====================================================================================
//  LEER EL CALENDARIO DE GOOGLE DEL CELULAR (donde agenda Gemini)
// =====================================================================================
//  Cuando le decís a Gemini «agendame el martes a las 10 cambiar el tablero en tal lado», Gemini
//  lo guarda en Google Calendar. Android guarda una copia de ese calendario en el celular
//  (CalendarContract) y acá se lee (solo LEER: nunca se cambia ni se borra nada de Google).
//  Dart (lib/datos/agenda.dart → importarGoogle) lo pasa a Calendario JB.
//  Se usa la tabla Instances: los eventos que se repiten vienen ya separados día por día.
// =====================================================================================
object CalendarioGoogle {
    /** Los calendarios del celular: [{id, nombre, cuenta, color, principal}]. */
    fun calendarios(app: Context): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        val cols = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            CalendarContract.Calendars.ACCOUNT_NAME,
            CalendarContract.Calendars.CALENDAR_COLOR,
            CalendarContract.Calendars.OWNER_ACCOUNT,
            CalendarContract.Calendars.VISIBLE,
        )
        app.contentResolver.query(CalendarContract.Calendars.CONTENT_URI, cols, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val cuenta = c.getString(2) ?: ""
                val duenio = c.getString(4) ?: ""
                out.add(mapOf(
                    "id" to c.getLong(0).toString(),
                    "nombre" to (c.getString(1) ?: "Calendario"),
                    "cuenta" to cuenta,
                    "color" to c.getInt(3),
                    // el calendario principal de la cuenta (el que usa Gemini) es el que tiene de dueño a la misma cuenta
                    "principal" to (duenio.isNotEmpty() && duenio == cuenta),
                    "visible" to (c.getInt(5) == 1),
                ))
            }
        }
        return out
    }

    /** Los eventos entre [desde] y [hasta] (milisegundos) de esos calendarios. */
    fun eventos(app: Context, calendarios: List<String>, desde: Long, hasta: Long): List<Map<String, Any?>> {
        if (calendarios.isEmpty()) return emptyList()
        val b = CalendarContract.Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(b, desde)
        ContentUris.appendId(b, hasta)
        val cols = arrayOf(
            CalendarContract.Instances.EVENT_ID,
            CalendarContract.Instances.CALENDAR_ID,
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.DESCRIPTION,
            CalendarContract.Instances.EVENT_LOCATION,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.END,
            CalendarContract.Instances.ALL_DAY,
            CalendarContract.Instances.RRULE,
            CalendarContract.Instances.STATUS,
        )
        val filtro = "${CalendarContract.Instances.CALENDAR_ID} IN (${calendarios.joinToString(",") { "?" }})"
        val out = mutableListOf<Map<String, Any?>>()
        app.contentResolver.query(b.build(), cols, filtro, calendarios.toTypedArray(), "${CalendarContract.Instances.BEGIN} ASC")?.use { c ->
            while (c.moveToNext() && out.size < 3000) {
                if (!c.isNull(9) && c.getInt(9) == CalendarContract.Instances.STATUS_CANCELED) continue
                out.add(mapOf(
                    "id" to c.getLong(0).toString(),
                    "cal" to c.getLong(1).toString(),
                    "titulo" to (c.getString(2) ?: ""),
                    "notas" to (c.getString(3) ?: ""),
                    "lugar" to (c.getString(4) ?: ""),
                    "inicio" to c.getLong(5),
                    "fin" to c.getLong(6),
                    "todoElDia" to (c.getInt(7) == 1),
                    "repite" to !c.isNull(8),
                ))
            }
        }
        return out
    }
}
