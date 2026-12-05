package `in`.sarathi.app.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import `in`.sarathi.app.MainActivity
import `in`.sarathi.app.R

/** Mandi price widget (W-2). Keys are written by lib/platform/widgets (PriceWidgetData.toWidgetData). */
class PriceWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        manager: AppWidgetManager,
        ids: IntArray,
        prefs: SharedPreferences,
    ) {
        val open = PendingIntent.getActivity(
            context, 1,
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val price = prefs.getString("price_value", null)
        val dir = prefs.getString("price_dir", "flat")
        for (id in ids) {
            val v = RemoteViews(context.packageName, R.layout.widget_price)
            v.setOnClickPendingIntent(R.id.price_root, open)
            if (price == null) {
                v.setTextViewText(R.id.price_crop, context.getString(R.string.widget_price_empty))
                v.setViewVisibility(R.id.price_body, View.GONE)
            } else {
                v.setViewVisibility(R.id.price_body, View.VISIBLE)
                v.setTextViewText(R.id.price_crop, prefs.getString("price_crop", ""))
                v.setTextViewText(R.id.price_value, price)
                val change = prefs.getString("price_change", "") ?: ""
                val arrow = when (dir) { "up" -> "\u25B2 "; "down" -> "\u25BC "; else -> "" }
                v.setTextViewText(R.id.price_change, if (change.isEmpty()) "" else arrow + change)
                v.setTextColor(R.id.price_change, if (dir == "down") Color.parseColor("#C62828") else Color.parseColor("#2E7D32"))
                v.setTextViewText(
                    R.id.price_as_of,
                    context.getString(R.string.widget_price_as_of, prefs.getString("price_as_of", "")),
                )
            }
            manager.updateAppWidget(id, v)
        }
    }
}
