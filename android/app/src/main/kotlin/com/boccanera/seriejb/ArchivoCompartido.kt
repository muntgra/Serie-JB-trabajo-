package com.boccanera.seriejb

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import java.io.File

// =====================================================================================
//  ARCHIVO COMPARTIDO — el prompt de la IA como archivo .txt («Mandar a la IA» → «Como archivo»)
// =====================================================================================
//  Algunos teclados (la sugerencia del portapapeles) y algunas apps cortan un texto largo al
//  pegarlo o al recibirlo por «Compartir». Un ARCHIVO llega siempre entero: la app de la IA lo
//  adjunta y lo lee completo. Este proveedor deja leer SOLO los archivos que la app escribe en
//  cache/compartidos (los arma MainActivity, canal «seriejb/compartir», método «archivo»), y
//  solo a la app a la que se le dio permiso al compartir (no es público: exported=false).
//  Es propio (sin androidx) para no sumar dependencias.
// =====================================================================================
class ArchivoCompartido : ContentProvider() {
    private fun archivo(uri: Uri): File? {
        val nombre = uri.lastPathSegment ?: return null
        if (nombre.contains('/') || nombre.contains("..")) return null
        val f = File(File(context!!.cacheDir, "compartidos"), nombre)
        return if (f.isFile) f else null
    }

    override fun onCreate(): Boolean = true

    override fun getType(uri: Uri): String = "text/plain"

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor? {
        val f = archivo(uri) ?: throw java.io.FileNotFoundException()
        return ParcelFileDescriptor.open(f, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?): Cursor? {
        val f = archivo(uri) ?: return null
        val c = MatrixCursor(arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE))
        c.addRow(arrayOf<Any>(f.name, f.length()))
        return c
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int = 0
}
