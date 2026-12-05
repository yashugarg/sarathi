package `in`.sarathi.app.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews
import `in`.sarathi.app.MainActivity
import `in`.sarathi.app.R

/** Bolo mic widget (W-1): one tap opens sarathi://talk, which starts listening. */
class TalkWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("sarathi://talk"), context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val pending = PendingIntent.getActivity(
            context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_talk)
            views.setOnClickPendingIntent(R.id.talk_root, pending)
            manager.updateAppWidget(id, views)
        }
    }
}
