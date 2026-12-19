package com.boccanera.seriejb

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

// =====================================================================================
//  SERVICIO «SIEMPRE ACTIVA» (como la app de música que sigue sonando con la pantalla cerrada)
// =====================================================================================
//  Una notificación fija y discreta («Calendario JB · Hoy: …») le dice a Android que la app está
//  trabajando, así no la duerme ni la mata: los avisos llegan a la hora justa, el widget está
//  siempre al día, lo que agendás con Gemini entra solo y la sincronización con la PC sigue.
//  El texto lo arma Dart (lib/datos/sistema.dart → textoServicio) con lo próximo que tenés.
//  Tipo «specialUse» (Android 14+): no tiene límite de horas (el «dataSync» sí).
//  Se apaga desde Ajustes → «Siempre activa». Arranca solo al prender el celular
//  (ArranqueReceiver.kt).
// =====================================================================================
class ServicioCalendario : Service() {
    companion object {
        const val CANAL = "segundo_plano"
        const val ID_NOTIF = 4738
        var titulo = "Calendario JB"
        var texto = "Al día con tu agenda"

        fun iniciar(context: Context) {
            try {
                ContextCompat.startForegroundService(context, Intent(context, ServicioCalendario::class.java))
            } catch (_: Exception) {}
        }

        /** Cambia el texto de la notificación fija (si el servicio está andando). */
        fun actualizar(context: Context) {
            try {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && nm.activeNotifications.none { it.id == ID_NOTIF }) return
                nm.notify(ID_NOTIF, notificacion(context))
            } catch (_: Exception) {}
        }

        private fun notificacion(context: Context): Notification {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (nm.getNotificationChannel(CANAL) == null) {
                    val ch = NotificationChannel(CANAL, "Siempre activa", NotificationManager.IMPORTANCE_LOW)
                    ch.description = "La notificación fija que mantiene Serie JB y su Calendario al día (avisos, widget, Gemini y la PC)."
                    ch.setShowBadge(false)
                    nm.createNotificationChannel(ch)
                }
            }
            val abrir = PendingIntent.getActivity(
                context, 1,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP).putExtra("seccion", "calendario"),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            return NotificationCompat.Builder(context, CANAL)
                .setSmallIcon(R.drawable.ic_notificacion)
                .setColor(0xFF2563EB.toInt())
                .setContentTitle(titulo)
                .setContentText(texto)
                .setStyle(NotificationCompat.BigTextStyle().bigText(texto))
                .setOngoing(true)
                .setSilent(true)
                .setShowWhen(false)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .setCategory(NotificationCompat.CATEGORY_SERVICE)
                .setContentIntent(abrir)
                .build()
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        // la parte Flutter (si el celular recién arrancó, la crea sin pantalla)
        try { Motor.obtener(this) } catch (_: Exception) {}
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            val tipo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0
            ServiceCompat.startForeground(this, ID_NOTIF, notificacion(this), tipo)
        } catch (_: Exception) {
            stopSelf()
            return START_NOT_STICKY
        }
        WidgetCalendario.programarMedianoche(this)
        // si Android lo llega a cerrar, lo vuelve a arrancar
        return START_STICKY
    }
}
