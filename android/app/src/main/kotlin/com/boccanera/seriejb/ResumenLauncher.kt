// ═══════════════════════════════════════════════════════════════════════════════════════════════
//  RESUMEN PARA LAUNCHER JB (ContentProvider de SOLO LECTURA)
// ═══════════════════════════════════════════════════════════════════════════════════════════════
//  Entrega el resumen que arma lib/serie/resumen_launcher.dart (preferencias de home_widget, clave
//  «launcher_resumen») a Launcher JB: content://com.boccanera.seriejb.resumen/todo → una fila con
//  la columna «json».
//  SEGURIDAD: el AndroidManifest lo protege con el permiso «com.boccanera.seriejb.permiso.RESUMEN»,
//  de nivel FIRMA: solo lo obtiene una app firmada con la MISMA llave que Serie JB (Launcher JB).
//  No se puede escribir nada (insert/update/delete no hacen nada).
//  Cuando Serie JB guarda un resumen nuevo, avisa (notifyChange) y el launcher lo vuelve a leer.
// ═══════════════════════════════════════════════════════════════════════════════════════════════
package com.boccanera.seriejb

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.SharedPreferences
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri

class ResumenLauncher : ContentProvider() {
    private var prefs: SharedPreferences? = null

    // (se guarda en un campo: Android solo mantiene referencias débiles a los oyentes)
    private val oyente = SharedPreferences.OnSharedPreferenceChangeListener { _, clave ->
        if (clave == CLAVE) context?.contentResolver?.notifyChange(URI, null)
    }

    override fun onCreate(): Boolean {
        prefs = context?.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)?.also {
            it.registerOnSharedPreferenceChangeListener(oyente)
        }
        return true
    }

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?): Cursor {
        val c = MatrixCursor(arrayOf("json"))
        c.addRow(arrayOf(prefs?.getString(CLAVE, null) ?: "{}"))
        context?.let { c.setNotificationUri(it.contentResolver, URI) }
        return c
    }

    override fun getType(uri: Uri): String = "application/json"
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int = 0

    companion object {
        const val CLAVE = "launcher_resumen"
        val URI: Uri = Uri.parse("content://com.boccanera.seriejb.resumen/todo")
    }
}
