"""The home-screen widgets, written on GitHub after `flutter create` (run from patch_android.py).

Five widgets, all in the app's colours (light and night), right to left:
  «بيت اليوم» medium (the first one, kept under its old name so placed widgets stay),
  «بيت اليوم» small, «بيت اليوم» large (with the next verses and «افتح القصيدة»),
  «منتقيات تُقلَّب» (thirty verses of the day, turned with the arrows inside the widget),
  «قوافي» (the newest quotes the reader saw in the app, turned the same way).
The app writes what they show (home_widget); a tap opens the poem, or «قوافي»."""
import glob
import re
import shutil
from pathlib import Path

res = Path("android/app/src/main/res")
for d in ["xml", "layout", "drawable", "values", "values-night"]:
    (res / d).mkdir(parents=True, exist_ok=True)


def w(path, text):
    (res / path).write_text(text, encoding="utf-8")


# --- colours ---------------------------------------------------------------
w("values/widget_colors.xml", """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="wg_bg">#FFFFFF</color>
    <color name="wg_line">#ECE6DB</color>
    <color name="wg_ink">#1E1B16</color>
    <color name="wg_muted">#8A8378</color>
    <color name="wg_accent">#8C4A2F</color>
    <color name="wg_soft">#F4EEE5</color>
</resources>
""")
w("values-night/widget_colors.xml", """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="wg_bg">#1F1C19</color>
    <color name="wg_line">#35302A</color>
    <color name="wg_ink">#F2ECE2</color>
    <color name="wg_muted">#A79F93</color>
    <color name="wg_accent">#D9956F</color>
    <color name="wg_soft">#2C2722</color>
</resources>
""")
w("values/widget_strings.xml", """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="wg_verse_desc">بيت اليوم واسم شاعره، وزر يأتيك ببيت آخر</string>
    <string name="wg_small_desc">بيت اليوم في مربّع صغير</string>
    <string name="wg_large_desc">بيت اليوم وما بعده، وزر يفتح القصيدة</string>
    <string name="wg_picks_desc">ثلاثون بيتاً كل يوم، تقلّبها بالسهمين</string>
    <string name="wg_qawafi_desc">أحدث اقتباسات «قوافي»، تقلّبها بالسهمين</string>
</resources>
""")
# one clean card: white (dark at night), wide round corners, nothing around it
w("drawable/verse_widget_bg.xml", """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="@color/wg_bg" />
    <corners android:radius="28dp" />
</shape>
""")
w("drawable/wg_pill.xml", """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="oval">
    <solid android:color="@color/wg_soft" />
</shape>
""")
w("drawable/wg_button.xml", """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="@color/wg_accent" />
    <corners android:radius="20dp" />
</shape>
""")
w("drawable/wg_rule.xml", """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="@color/wg_line" />
    <size android:height="1dp" />
</shape>
""")
# the verses in the app's own verse font
(res / "font").mkdir(parents=True, exist_ok=True)
shutil.copy("assets/fonts/Amiri-Regular.ttf", res / "font" / "amiri.ttf")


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

ROOT = """<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:orientation="vertical"
    android:paddingTop="{top}dp"
    android:paddingBottom="{pad}dp"
    android:paddingLeft="{pad}dp"
    android:paddingRight="{pad}dp"
    android:layoutDirection="rtl"
    android:background="@drawable/verse_widget_bg">"""


def tv(id_, text, size, color="wg_ink", extra=""):
    i = f'android:id="@+id/{id_}"\n        ' if id_ else ""
    return f"""
    <TextView
        {i}android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:text="{text}"
        android:textColor="@color/{color}"
        android:textSize="{size}sp"
        android:textDirection="rtl"
        {extra} />"""


def head(title, size=12, turn=True):
    """The quiet line at the top: what this is (in the app's colour), and the round button that brings another verse."""
    btn = """
        <TextView
            android:id="@+id/wg_turn"
            android:layout_width="28dp"
            android:layout_height="28dp"
            android:gravity="center"
            android:background="@drawable/wg_pill"
            android:text="↻"
            android:textColor="@color/wg_accent"
            android:textSize="16sp"
            android:textStyle="bold" />""" if turn else ""
    return f"""
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="28dp"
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
            android:textStyle="bold"
            android:maxLines="1" />
        <TextView
            android:id="@+id/wg_side"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_marginEnd="8dp"
            android:text=""
            android:textColor="@color/wg_muted"
            android:textSize="11sp" />{btn}
    </LinearLayout>"""


def verse(a_id, size, lines=2, hint="افتح التطبيق لترى بيت اليوم"):
    """The verse in the middle of the card: each hemistich on its own line, centred."""
    v = 'android:fontFamily="@font/amiri" android:gravity="center" android:ellipsize="end" android:includeFontPadding="false" android:lineSpacingMultiplier="1.05"'
    return tv(a_id, hint, size, extra=f'{v} android:maxLines="{lines}"') + tv("wg_b", "", size, extra=f'{v} android:maxLines="{lines}" android:layout_marginTop="3dp"')


MID = """
    <LinearLayout
        android:id="@+id/wg_body"
        android:layout_width="match_parent"
        android:layout_height="0dp"
        android:layout_weight="1"
        android:orientation="vertical"
        android:gravity="center">"""
END = """
    </LinearLayout>"""
POET = 'android:gravity="center" android:maxLines="1" android:ellipsize="end" android:layout_marginTop="6dp"'
RULE = """
    <ImageView
        android:layout_width="60dp"
        android:layout_height="1dp"
        android:layout_gravity="center_horizontal"
        android:layout_marginTop="10dp"
        android:layout_marginBottom="8dp"
        android:src="@drawable/wg_rule" />"""
X = '<?xml version="1.0" encoding="utf-8"?>\n'

# medium: the old ids (widget_verse, widget_poet) stay
w("layout/verse_widget.xml", X + ROOT.format(pad=16, top=10) + head("بيت اليوم")
  + MID + verse("widget_verse", 19) + tv("widget_poet", "منتقيات الشعر", 12, "wg_muted", POET) + END
  + "\n</LinearLayout>\n")

w("layout/verse_small.xml", X + ROOT.format(pad=12, top=10)
  + tv("wg_title", "بيت اليوم", 11, "wg_accent", 'android:textStyle="bold" android:gravity="center"')
  + MID + verse("wg_a", 14, 3, "افتح التطبيق") + tv("wg_poet", "", 10.5, "wg_muted", POET) + END
  + "\n</LinearLayout>\n")

w("layout/verse_large.xml", X + ROOT.format(pad=18, top=12) + head("بيت اليوم", 13)
  + MID + verse("wg_a", 22)
  + tv("wg_poet", "", 13, "wg_muted", POET)
  + RULE
  + tv("wg_more", "", 16, "wg_ink", 'android:fontFamily="@font/amiri" android:gravity="center" android:maxLines="6" android:ellipsize="end" android:lineSpacingMultiplier="1.1" android:alpha="0.75"')
  + END
  + tv("wg_meta", "", 11, "wg_muted", 'android:gravity="center" android:maxLines="1" android:ellipsize="end"')
  + """
    <TextView
        android:id="@+id/wg_open"
        android:layout_width="match_parent"
        android:layout_height="38dp"
        android:layout_marginTop="8dp"
        android:gravity="center"
        android:background="@drawable/wg_button"
        android:text="افتح القصيدة"
        android:textColor="#FFFFFF"
        android:textSize="14sp"
        android:textStyle="bold" />
</LinearLayout>
""")


def arrow(id_, glyph):
    return f"""
        <TextView
            android:id="@+id/{id_}"
            android:layout_width="34dp"
            android:layout_height="34dp"
            android:gravity="center"
            android:background="@drawable/wg_pill"
            android:text="{glyph}"
            android:textColor="@color/wg_accent"
            android:textSize="20sp"
            android:textStyle="bold" />"""


# the widgets that turn: the verse in the middle, and under it an arrow at each side with the count between them
w("layout/flip_widget.xml", X + ROOT.format(pad=16, top=10) + head("منتقيات", turn=False)
  + MID + verse("wg_a", 19, hint="افتح التطبيق") + tv("wg_poet", "", 12, "wg_muted", POET) + END
  + """
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="4dp"
        android:orientation="horizontal"
        android:gravity="center_vertical">""" + arrow("wg_prev", "›") + """
        <TextView
            android:id="@+id/wg_count"
            android:layout_width="0dp"
            android:layout_weight="1"
            android:layout_height="wrap_content"
            android:gravity="center"
            android:text=""
            android:textColor="@color/wg_muted"
            android:textSize="12sp" />""" + arrow("wg_next", "‹") + """
    </LinearLayout>
</LinearLayout>
""")

# --- the providers -----------------------------------------------------------
KT = r"""package PKG

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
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
import org.json.JSONObject

private const val EMPTY = "افتح التطبيق لترى بيت اليوم"
private const val NEXT = "PKG.WIDGET_NEXT"
private const val PREV = "PKG.WIDGET_PREV"

private fun arabicDigits(n: Int): String = n.toString().map { if (it in '0'..'9') '٠' + (it - '0') else it }.joinToString("")

private fun open(context: Context, uri: String): PendingIntent =
    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse(uri))

private fun show(v: RemoteViews, id: Int, text: String) {
    v.setTextViewText(id, text)
    v.setViewVisibility(id, if (text.isEmpty()) View.GONE else View.VISIBLE)
}

private fun list(d: SharedPreferences, key: String): JSONArray = try { JSONArray(d.getString(key, "[]") ?: "[]") } catch (e: Exception) { JSONArray() }
private fun state(context: Context) = context.getSharedPreferences("muntaqayat_flip", Context.MODE_PRIVATE)

/** The verse of the day as the app wrote it, as one item like those of the turning widgets. */
private fun today(d: SharedPreferences): JSONObject {
    val a = d.getString("vA", null)?.takeIf { it.isNotEmpty() } ?: (d.getString("verse", EMPTY) ?: EMPTY).substringBefore("\n")
    val b = d.getString("vB", null) ?: (d.getString("verse", "") ?: "").substringAfter("\n", "")
    return JSONObject().put("a", a).put("b", b).put("p", d.getString("poet", "") ?: "").put("id", d.getString("pid", "") ?: "")
        .put("meta", d.getString("meta", "") ?: "").put("more", d.getString("more", "") ?: "").put("day", true)
}

/** A button inside a widget: it comes back to the same provider with the widget's number. */
private fun turn(context: Context, cls: Class<*>, id: Int, step: Int): PendingIntent {
    val i = Intent(context, cls).setAction(if (step > 0) NEXT else PREV).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
    return PendingIntent.getBroadcast(context, id * 4 + (if (step > 0) 1 else 2) + (cls.name.hashCode() and 0xFFF) * 8, i,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
}

/** «بيت اليوم» in its three sizes: the verse of the day first, and «↻» brings another of today's verses.
 *  A new day starts again from the verse of the day. */
abstract class DayWidget : HomeWidgetProvider() {
    abstract val layout: Int
    open val hasTurn: Boolean = true
    abstract fun fill(v: RemoteViews, x: JSONObject)

    private fun draw(context: Context, m: AppWidgetManager, id: Int, d: SharedPreferences) {
        val day = today(d)
        val picks = list(d, "picks")
        val s = state(context)
        val key = "day:$id"
        if (s.getString("$key:of", "") != day.optString("id")) s.edit().putInt(key, 0).putString("$key:of", day.optString("id")).apply()
        val n = picks.length() + 1
        val i = ((s.getInt(key, 0) % n) + n) % n
        val x = if (i == 0) day else picks.getJSONObject(i - 1)
        val v = RemoteViews(context.packageName, layout)
        v.setTextViewText(R.id.wg_title, if (i == 0) "بيت اليوم" else "من منتقيات اليوم")
        fill(v, x)
        if (hasTurn) v.setOnClickPendingIntent(R.id.wg_turn, turn(context, this::class.java, id, 1))
        v.setOnClickPendingIntent(R.id.widget_root, open(context, "muntaqayat://p/" + x.optString("id")))
        m.updateAppWidget(id, v)
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        appWidgetIds.forEach { id ->
            draw(context, appWidgetManager, id, widgetData)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action != NEXT) return
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) return
        val s = state(context)
        s.edit().putInt("day:$id", s.getInt("day:$id", 0) + 1).apply()
        draw(context, AppWidgetManager.getInstance(context), id, HomeWidgetPlugin.getData(context))
    }
}

class VerseWidgetProvider : DayWidget() {
    override val layout = R.layout.verse_widget
    override fun fill(v: RemoteViews, x: JSONObject) {
        v.setTextViewText(R.id.widget_verse, x.optString("a"))
        show(v, R.id.wg_b, x.optString("b"))
        v.setTextViewText(R.id.widget_poet, x.optString("p").ifEmpty { "منتقيات الشعر" })
    }
}

class VerseSmallWidget : DayWidget() {
    override val layout = R.layout.verse_small
    override val hasTurn = false
    override fun fill(v: RemoteViews, x: JSONObject) {
        v.setTextViewText(R.id.wg_a, x.optString("a"))
        show(v, R.id.wg_b, x.optString("b"))
        show(v, R.id.wg_poet, x.optString("p"))
    }
}

class VerseLargeWidget : DayWidget() {
    override val layout = R.layout.verse_large
    override fun fill(v: RemoteViews, x: JSONObject) {
        v.setTextViewText(R.id.wg_a, x.optString("a"))
        show(v, R.id.wg_b, x.optString("b"))
        show(v, R.id.wg_more, x.optString("more"))
        show(v, R.id.wg_poet, x.optString("p"))
        show(v, R.id.wg_meta, x.optString("meta"))
    }
}

/** A widget that turns: its list (written by the app as JSON), and arrows that move inside it. */
abstract class FlipWidget : HomeWidgetProvider() {
    abstract val key: String
    abstract val title: String
    abstract val emptyText: String
    abstract fun tapUri(item: JSONObject?): String
    abstract fun footer(item: JSONObject): String

    private fun draw(context: Context, m: AppWidgetManager, id: Int, d: SharedPreferences) {
        val items = list(d, key)
        val v = RemoteViews(context.packageName, R.layout.flip_widget)
        v.setTextViewText(R.id.wg_title, title)
        val n = items.length()
        if (n == 0) {
            v.setTextViewText(R.id.wg_a, emptyText)
            show(v, R.id.wg_b, "")
            show(v, R.id.wg_poet, "")
            v.setTextViewText(R.id.wg_count, "")
            v.setOnClickPendingIntent(R.id.widget_root, open(context, tapUri(null)))
        } else {
            val i = ((state(context).getInt("$key:$id", 0) % n) + n) % n
            val x = items.getJSONObject(i)
            v.setTextViewText(R.id.wg_a, x.optString("a"))
            show(v, R.id.wg_b, x.optString("b"))
            show(v, R.id.wg_poet, footer(x))
            v.setTextViewText(R.id.wg_count, arabicDigits(i + 1) + " / " + arabicDigits(n))
            v.setOnClickPendingIntent(R.id.wg_body, open(context, tapUri(x)))
        }
        v.setOnClickPendingIntent(R.id.wg_next, turn(context, this::class.java, id, 1))
        v.setOnClickPendingIntent(R.id.wg_prev, turn(context, this::class.java, id, -1))
        m.updateAppWidget(id, v)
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
}

class PicksWidget : FlipWidget() {
    override val key = "picks"
    override val title = "منتقيات تُقلَّب"
    override val emptyText = "افتح التطبيق مرة لتظهر أبيات اليوم"
    override fun tapUri(item: JSONObject?) = if (item == null) "muntaqayat://p/" else "muntaqayat://p/" + item.optInt("id")
    override fun footer(item: JSONObject) = item.optString("p")
}

class QawafiWidget : FlipWidget() {
    override val key = "qawafi"
    override val title = "قوافي"
    override val emptyText = "افتح «قوافي» في التطبيق مرة لتظهر هنا أحدث الاقتباسات"
    override fun tapUri(item: JSONObject?) = "muntaqayat://q"
    override fun footer(item: JSONObject): String {
        val p = item.optString("p")
        val n = item.optString("n")
        return listOf(p, if (n.isEmpty()) "" else "اقتبسه $n").filter { it.isNotEmpty() }.joinToString(" · ")
    }
}
"""

for f in glob.glob("android/app/src/main/kotlin/**/MainActivity.kt", recursive=True):
    pkg = re.search(r"^package\s+(\S+)", Path(f).read_text(encoding="utf-8"), re.M).group(1)
    old = Path(f).with_name("VerseWidgetProvider.kt")
    if old.exists():
        old.unlink()
    Path(f).with_name("HomeWidgets.kt").write_text(KT.replace("PKG", pkg), encoding="utf-8")
    print("Widgets written in", pkg)
