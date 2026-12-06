"""The home-screen widgets, written on GitHub after `flutter create` (run from patch_android.py).

Five widgets, all in the app's colours (light and night), right to left:
  «بيت اليوم» medium (the first one, kept under its old name so placed widgets stay),
  «بيت اليوم» small, «بيت اليوم» large (with the next verses and «افتح القصيدة»),
  «منتقيات تُقلَّب» (thirty verses of the day, turned with the arrows inside the widget),
  «قوافي» (the newest quotes the reader saw in the app, turned the same way).
The app writes what they show (home_widget); a tap opens the poem, or «قوافي»."""
import glob
import re
from pathlib import Path

res = Path("android/app/src/main/res")
for d in ["xml", "layout", "drawable", "values", "values-night"]:
    (res / d).mkdir(parents=True, exist_ok=True)


def w(path, text):
    (res / path).write_text(text, encoding="utf-8")


# --- colours ---------------------------------------------------------------
w("values/widget_colors.xml", """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="wg_bg">#F7F4EE</color>
    <color name="wg_card">#FFFFFF</color>
    <color name="wg_line">#E0D9CC</color>
    <color name="wg_ink">#1E1B16</color>
    <color name="wg_muted">#7B746A</color>
    <color name="wg_accent">#8C4A2F</color>
    <color name="wg_soft">#EFE6DA</color>
</resources>
""")
w("values-night/widget_colors.xml", """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="wg_bg">#1C1A17</color>
    <color name="wg_card">#26231F</color>
    <color name="wg_line">#3A352E</color>
    <color name="wg_ink">#F2ECE2</color>
    <color name="wg_muted">#A79F93</color>
    <color name="wg_accent">#D9956F</color>
    <color name="wg_soft">#332D27</color>
</resources>
""")
w("values/widget_strings.xml", """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="wg_verse_desc">بيت اليوم واسم شاعره</string>
    <string name="wg_small_desc">بيت اليوم في مربّع صغير</string>
    <string name="wg_large_desc">بيت اليوم وما بعده، وزر يفتح القصيدة</string>
    <string name="wg_picks_desc">ثلاثون بيتاً كل يوم، تقلّبها بالسهمين</string>
    <string name="wg_qawafi_desc">أحدث اقتباسات «قوافي»، تقلّبها بالسهمين</string>
</resources>
""")
w("drawable/verse_widget_bg.xml", """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="@color/wg_bg" />
    <stroke android:width="1dp" android:color="@color/wg_line" />
    <corners android:radius="26dp" />
</shape>
""")
w("drawable/wg_pill.xml", """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="@color/wg_soft" />
    <corners android:radius="18dp" />
</shape>
""")
w("drawable/wg_button.xml", """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="@color/wg_accent" />
    <corners android:radius="18dp" />
</shape>
""")
w("drawable/wg_rule.xml", """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="@color/wg_line" />
    <size android:height="1dp" />
</shape>
""")


def info(name, layout, min_w, min_h, cw, ch, desc):
    w(f"xml/{name}.xml", f"""<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:minWidth="{min_w}dp"
    android:minHeight="{min_h}dp"
    android:minResizeWidth="{min_w}dp"
    android:minResizeHeight="{min_h // 2 + 20}dp"
    android:targetCellWidth="{cw}"
    android:targetCellHeight="{ch}"
    android:updatePeriodMillis="0"
    android:initialLayout="@layout/{layout}"
    android:previewLayout="@layout/{layout}"
    android:description="@string/{desc}"
    android:resizeMode="horizontal|vertical"
    android:widgetCategory="home_screen" />
""")


info("verse_widget_info", "verse_widget", 250, 110, 4, 2, "wg_verse_desc")
info("versesmallwidget_info", "verse_small", 110, 110, 2, 2, "wg_small_desc")
info("verselargewidget_info", "verse_large", 250, 250, 4, 4, "wg_large_desc")
info("pickswidget_info", "flip_widget", 250, 180, 4, 3, "wg_picks_desc")
info("qawafiwidget_info", "flip_widget", 250, 180, 4, 3, "wg_qawafi_desc")

ROOT = '''<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:orientation="vertical"
    android:padding="{pad}dp"
    android:layoutDirection="rtl"
    android:background="@drawable/verse_widget_bg">'''


def tv(id_, text, size, color="wg_ink", extra=""):
    i = f'android:id="@+id/{id_}"\n        ' if id_ else ""
    return f'''
    <TextView
        {i}android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:text="{text}"
        android:textColor="@color/{color}"
        android:textSize="{size}sp"
        android:textDirection="rtl"
        {extra} />'''


HEAD = '''
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:orientation="horizontal"
        android:gravity="center_vertical">
        <TextView
            android:id="@+id/wg_title"
            android:layout_width="0dp"
            android:layout_weight="1"
            android:layout_height="wrap_content"
            android:text="{title}"
            android:textColor="@color/wg_accent"
            android:textSize="{size}sp"
            android:textStyle="bold" />
        <TextView
            android:id="@+id/wg_side"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:text="{side}"
            android:textColor="@color/wg_muted"
            android:textSize="11sp" />
    </LinearLayout>'''

SERIF = 'android:fontFamily="serif" android:lineSpacingMultiplier="1.2"'
RULE = '''
    <ImageView
        android:layout_width="match_parent"
        android:layout_height="1dp"
        android:layout_marginTop="8dp"
        android:layout_marginBottom="6dp"
        android:src="@drawable/wg_rule" />'''

# medium: the old ids (widget_verse, widget_poet) stay, with the two hemistichs set apart
w("layout/verse_widget.xml", '<?xml version="1.0" encoding="utf-8"?>\n' + ROOT.format(pad=14)
  + HEAD.format(title="بيت اليوم", side="منتقيات الشعر", size=13)
  + '''
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="0dp"
        android:layout_weight="1"
        android:orientation="vertical"
        android:gravity="center_vertical">'''
  + tv("widget_verse", "افتح التطبيق لترى بيت اليوم", 18, extra=SERIF + ' android:gravity="start" android:maxLines="2" android:ellipsize="end"')
  + tv("wg_b", "", 18, extra=SERIF + ' android:gravity="end" android:maxLines="2" android:ellipsize="end"')
  + '''
    </LinearLayout>'''
  + tv("widget_poet", "منتقيات الشعر", 13, extra='android:textStyle="bold" android:maxLines="1" android:ellipsize="end"')
  + tv("wg_meta", "", 11, "wg_muted", 'android:maxLines="1" android:ellipsize="end"')
  + "\n</LinearLayout>\n")

w("layout/verse_small.xml", '<?xml version="1.0" encoding="utf-8"?>\n' + ROOT.format(pad=11)
  + tv("wg_title", "بيت اليوم", 11, "wg_accent", 'android:textStyle="bold"')
  + '''
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="0dp"
        android:layout_weight="1"
        android:orientation="vertical"
        android:gravity="center_vertical">'''
  + tv("wg_a", "افتح التطبيق", 14, extra=SERIF + ' android:gravity="start" android:maxLines="3" android:ellipsize="end"')
  + tv("wg_b", "", 14, extra=SERIF + ' android:gravity="end" android:maxLines="3" android:ellipsize="end" android:layout_marginTop="2dp"')
  + '''
    </LinearLayout>'''
  + tv("wg_poet", "", 11, "wg_muted", 'android:maxLines="1" android:ellipsize="end"')
  + "\n</LinearLayout>\n")

w("layout/verse_large.xml", '<?xml version="1.0" encoding="utf-8"?>\n' + ROOT.format(pad=16)
  + HEAD.format(title="بيت اليوم", side="منتقيات الشعر", size=14)
  + '''
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="0dp"
        android:layout_weight="1"
        android:orientation="vertical"
        android:gravity="center_vertical">'''
  + tv("wg_a", "افتح التطبيق لترى بيت اليوم", 21, extra=SERIF + ' android:gravity="start" android:maxLines="2" android:ellipsize="end"')
  + tv("wg_b", "", 21, extra=SERIF + ' android:gravity="end" android:maxLines="2" android:ellipsize="end"')
  + RULE
  + tv("wg_more", "", 15, "wg_muted", SERIF + ' android:gravity="center" android:maxLines="6" android:ellipsize="end"')
  + '''
    </LinearLayout>'''
  + tv("wg_poet", "", 14, extra='android:textStyle="bold" android:maxLines="1" android:ellipsize="end"')
  + tv("wg_meta", "", 11, "wg_muted", 'android:maxLines="1" android:ellipsize="end"')
  + '''
    <TextView
        android:id="@+id/wg_open"
        android:layout_width="match_parent"
        android:layout_height="36dp"
        android:layout_marginTop="8dp"
        android:gravity="center"
        android:background="@drawable/wg_button"
        android:text="افتح القصيدة"
        android:textColor="#FFFFFF"
        android:textSize="14sp"
        android:textStyle="bold" />
</LinearLayout>
''')

# the widgets that turn: arrows inside, a counter, and the verse in the middle
w("layout/flip_widget.xml", '<?xml version="1.0" encoding="utf-8"?>\n' + ROOT.format(pad=14)
  + HEAD.format(title="منتقيات", side="", size=13)
  + '''
    <LinearLayout
        android:id="@+id/wg_body"
        android:layout_width="match_parent"
        android:layout_height="0dp"
        android:layout_weight="1"
        android:orientation="vertical"
        android:gravity="center_vertical">'''
  + tv("wg_a", "افتح التطبيق", 18, extra=SERIF + ' android:gravity="start" android:maxLines="2" android:ellipsize="end"')
  + tv("wg_b", "", 18, extra=SERIF + ' android:gravity="end" android:maxLines="2" android:ellipsize="end"')
  + tv("wg_poet", "", 12, "wg_muted", 'android:layout_marginTop="4dp" android:maxLines="1" android:ellipsize="end"')
  + '''
    </LinearLayout>
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="6dp"
        android:orientation="horizontal"
        android:gravity="center_vertical">
        <TextView
            android:id="@+id/wg_prev"
            android:layout_width="52dp"
            android:layout_height="34dp"
            android:gravity="center"
            android:background="@drawable/wg_pill"
            android:text="›"
            android:textColor="@color/wg_accent"
            android:textSize="22sp"
            android:textStyle="bold" />
        <TextView
            android:id="@+id/wg_count"
            android:layout_width="0dp"
            android:layout_weight="1"
            android:layout_height="wrap_content"
            android:gravity="center"
            android:text=""
            android:textColor="@color/wg_muted"
            android:textSize="12sp" />
        <TextView
            android:id="@+id/wg_next"
            android:layout_width="52dp"
            android:layout_height="34dp"
            android:gravity="center"
            android:background="@drawable/wg_pill"
            android:text="‹"
            android:textColor="@color/wg_accent"
            android:textSize="22sp"
            android:textStyle="bold" />
    </LinearLayout>
</LinearLayout>
''')

# --- the providers -----------------------------------------------------------
KT = r'''package PKG

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray

private const val EMPTY = "افتح التطبيق لترى بيت اليوم"

private fun arabicDigits(n: Int): String = n.toString().map { if (it in '0'..'9') '٠' + (it - '0') else it }.joinToString("")

private fun open(context: Context, uri: String): PendingIntent =
    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse(uri))

private fun poemUri(d: SharedPreferences): String = "muntaqayat://p/" + (d.getString("pid", "") ?: "")

private fun hemistichA(d: SharedPreferences): String =
    d.getString("vA", null)?.takeIf { it.isNotEmpty() } ?: (d.getString("verse", EMPTY) ?: EMPTY).substringBefore("\n")

private fun hemistichB(d: SharedPreferences): String =
    d.getString("vB", null) ?: (d.getString("verse", "") ?: "").substringAfter("\n", "")

private fun show(v: RemoteViews, id: Int, text: String) {
    v.setTextViewText(id, text)
    v.setViewVisibility(id, if (text.isEmpty()) View.GONE else View.VISIBLE)
}

class VerseWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        appWidgetIds.forEach { id ->
            val v = RemoteViews(context.packageName, R.layout.verse_widget)
            v.setTextViewText(R.id.widget_verse, hemistichA(widgetData))
            show(v, R.id.wg_b, hemistichB(widgetData))
            v.setTextViewText(R.id.widget_poet, widgetData.getString("poet", "منتقيات الشعر"))
            show(v, R.id.wg_meta, widgetData.getString("meta", "") ?: "")
            v.setOnClickPendingIntent(R.id.widget_root, open(context, poemUri(widgetData)))
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}

class VerseSmallWidget : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        appWidgetIds.forEach { id ->
            val v = RemoteViews(context.packageName, R.layout.verse_small)
            v.setTextViewText(R.id.wg_a, hemistichA(widgetData))
            show(v, R.id.wg_b, hemistichB(widgetData))
            show(v, R.id.wg_poet, widgetData.getString("poet", "") ?: "")
            v.setOnClickPendingIntent(R.id.widget_root, open(context, poemUri(widgetData)))
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}

class VerseLargeWidget : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        appWidgetIds.forEach { id ->
            val v = RemoteViews(context.packageName, R.layout.verse_large)
            v.setTextViewText(R.id.wg_a, hemistichA(widgetData))
            show(v, R.id.wg_b, hemistichB(widgetData))
            show(v, R.id.wg_more, widgetData.getString("more", "") ?: "")
            show(v, R.id.wg_poet, widgetData.getString("poet", "") ?: "")
            show(v, R.id.wg_meta, widgetData.getString("meta", "") ?: "")
            v.setOnClickPendingIntent(R.id.widget_root, open(context, poemUri(widgetData)))
            v.setOnClickPendingIntent(R.id.wg_open, open(context, poemUri(widgetData)))
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}

/** A widget that turns: its list (written by the app as JSON), and arrows that move inside it. */
abstract class FlipWidget : HomeWidgetProvider() {
    abstract val key: String
    abstract val title: String
    abstract val emptyText: String
    abstract fun tapUri(item: org.json.JSONObject?): String
    abstract fun footer(item: org.json.JSONObject): String

    private fun items(d: SharedPreferences): JSONArray = try { JSONArray(d.getString(key, "[]") ?: "[]") } catch (e: Exception) { JSONArray() }
    private fun state(context: Context) = context.getSharedPreferences("muntaqayat_flip", Context.MODE_PRIVATE)

    private fun draw(context: Context, m: AppWidgetManager, id: Int, d: SharedPreferences) {
        val list = items(d)
        val v = RemoteViews(context.packageName, R.layout.flip_widget)
        v.setTextViewText(R.id.wg_title, title)
        val n = list.length()
        if (n == 0) {
            v.setTextViewText(R.id.wg_a, emptyText)
            show(v, R.id.wg_b, "")
            show(v, R.id.wg_poet, "")
            v.setTextViewText(R.id.wg_count, "")
            v.setTextViewText(R.id.wg_side, "")
            v.setOnClickPendingIntent(R.id.widget_root, open(context, tapUri(null)))
        } else {
            val i = ((state(context).getInt("$key:$id", 0) % n) + n) % n
            val x = list.getJSONObject(i)
            v.setTextViewText(R.id.wg_a, x.optString("a"))
            show(v, R.id.wg_b, x.optString("b"))
            show(v, R.id.wg_poet, footer(x))
            v.setTextViewText(R.id.wg_count, arabicDigits(i + 1) + " / " + arabicDigits(n))
            v.setTextViewText(R.id.wg_side, "منتقيات الشعر")
            v.setOnClickPendingIntent(R.id.wg_body, open(context, tapUri(x)))
        }
        v.setOnClickPendingIntent(R.id.wg_next, turn(context, id, 1))
        v.setOnClickPendingIntent(R.id.wg_prev, turn(context, id, -1))
        m.updateAppWidget(id, v)
    }

    private fun turn(context: Context, id: Int, step: Int): PendingIntent {
        val i = Intent(context, this::class.java).setAction(if (step > 0) NEXT else PREV).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        return PendingIntent.getBroadcast(context, id * 4 + (if (step > 0) 1 else 2) + key.hashCode() % 1000 * 8, i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        appWidgetIds.forEach { draw(context, appWidgetManager, it, widgetData) }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val step = when (intent.action) { NEXT -> 1; PREV -> -1; else -> return }
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) return
        val s = state(context)
        s.edit().putInt("$key:$id", s.getInt("$key:$id", 0) + step).apply()
        draw(context, AppWidgetManager.getInstance(context), id, HomeWidgetPlugin.getData(context))
    }

    companion object {
        const val NEXT = "PKG.WIDGET_NEXT"
        const val PREV = "PKG.WIDGET_PREV"
    }
}

class PicksWidget : FlipWidget() {
    override val key = "picks"
    override val title = "منتقيات تُقلَّب"
    override val emptyText = "افتح التطبيق مرة لتظهر أبيات اليوم"
    override fun tapUri(item: org.json.JSONObject?) = if (item == null) "muntaqayat://p/" else "muntaqayat://p/" + item.optInt("id")
    override fun footer(item: org.json.JSONObject) = item.optString("p")
}

class QawafiWidget : FlipWidget() {
    override val key = "qawafi"
    override val title = "قوافي"
    override val emptyText = "افتح «قوافي» في التطبيق مرة لتظهر هنا أحدث الاقتباسات"
    override fun tapUri(item: org.json.JSONObject?) = "muntaqayat://q"
    override fun footer(item: org.json.JSONObject): String {
        val p = item.optString("p")
        val n = item.optString("n")
        return listOf(p, if (n.isEmpty()) "" else "اقتبسه $n").filter { it.isNotEmpty() }.joinToString(" · ")
    }
}
'''

for f in glob.glob("android/app/src/main/kotlin/**/MainActivity.kt", recursive=True):
    pkg = re.search(r"^package\s+(\S+)", Path(f).read_text(encoding="utf-8"), re.M).group(1)
    old = Path(f).with_name("VerseWidgetProvider.kt")
    if old.exists():
        old.unlink()
    Path(f).with_name("HomeWidgets.kt").write_text(KT.replace("PKG", pkg), encoding="utf-8")
    print("Widgets written in", pkg)
