package com.siraj.daur

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.text.TextPaint
import android.text.TextUtils
import java.util.Calendar

/**
 * Each widget's face drawn as one image, at the widget's real size, to the same design as the
 * iPhone widgets (ios/DaurWidget/DaurWidget.swift): the app's white card, one green, a ring for the
 * day. Launchers ignore an app's own fonts in widget layouts, so drawn text is the only way to get
 * Figtree on Android; the buttons (+, Log) stay real views on top. Coordinates are in dp; the canvas
 * is scaled to pixels. Colours are lib/theme.dart's, by day and by night.
 */
object WidgetFace {
    private const val PAD = 16f

    /** lib/theme.dart's light and dark tokens. The card itself is the view behind (daur_widget_bg). */
    private class Pal(val ink: Int, val ink2: Int, val faint: Int, val accent: Int, val onAccent: Int, val soft: Int, val alert: Int)
    private val DAY = Pal(0xFF16211B.toInt(), 0xFF5B6861.toInt(), 0xFFE3E9E4.toInt(), 0xFF1B7A4B.toInt(), 0xFFFFFFFF.toInt(), 0xFFE2F2E8.toInt(), 0xFFB4472E.toInt())
    private val NIGHT = Pal(0xFFEDF3EF.toInt(), 0xFFA0ADA5.toInt(), 0xFF2B352F.toInt(), 0xFF5ED199.toInt(), 0xFF05281A.toInt(), 0xFF1D3A2B.toInt(), 0xFFF09B82.toInt())

    /** The widget's size in dp (portrait: min width × max height), or [def] before the launcher says. */
    fun sizeDp(manager: AppWidgetManager, id: Int, def: Pair<Float, Float>): Pair<Float, Float> {
        val o = manager.getAppWidgetOptions(id)
        val w = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        val h = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
        return if (w > 0 && h > 0) w.toFloat() to h.toFloat() else def
    }

    private class Face(private val ctx: Context, val w: Float, val h: Float, private val night: Boolean) {
        val p = if (night) NIGHT else DAY
        private val px = ctx.resources.displayMetrics.density
        val bmp: Bitmap = Bitmap.createBitmap((w * px).toInt().coerceAtLeast(1), (h * px).toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp).apply { scale(px, px) }
        private fun font(ctx: Context, id: Int) = runCatching { ctx.resources.getFont(id) }.getOrDefault(Typeface.DEFAULT_BOLD)
        val heavy: Typeface = font(ctx, R.font.figtree_800)
        val bold: Typeface = font(ctx, R.font.figtree_700)
        val medium: Typeface = font(ctx, R.font.figtree_500)

        fun paint(face: Typeface, size: Float, color: Int) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = face; textSize = size; this.color = color
            letterSpacing = if (size >= 18f) -.022f else 0f
            fontFeatureSettings = "tnum"
        }

        /** Text with its top at [top]; shrinks to fit [maxW] (down to 70%), then ellipsizes. Returns its bottom. */
        fun text(s: String, left: Float, top: Float, p: TextPaint, maxW: Float = w - left - PAD, align: Paint.Align = Paint.Align.LEFT): Float {
            val min = p.textSize * .7f
            while (p.measureText(s) > maxW && p.textSize > min) p.textSize -= .5f
            val t = TextUtils.ellipsize(s, p, maxW, TextUtils.TruncateAt.END).toString()
            val fm = p.fontMetrics
            p.textAlign = align
            c.drawText(t, left, top - fm.ascent, p)
            return top - fm.ascent + fm.descent
        }

        /** Text centred on ([cx], [cy]) by its capitals and figures, so it sits in the middle of a ring. */
        fun centred(s: String, cx: Float, cy: Float, p: TextPaint, maxW: Float) {
            val min = p.textSize * .6f
            while (p.measureText(s) > maxW && p.textSize > min) p.textSize -= .5f
            p.textAlign = Paint.Align.CENTER
            c.drawText(s, cx, cy + p.textSize * .355f, p)
        }

        fun fill(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }
        fun line(color: Int, width: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE; strokeWidth = width; this.color = color; strokeCap = Paint.Cap.ROUND
        }

        /** The app's ring: [frac] of the way round from the top, or a dial open at the bottom with [gap]. */
        fun ring(cx: Float, cy: Float, size: Float, width: Float, frac: Float, color: Int = p.accent, gap: Boolean = false) {
            val r = (size - width) / 2
            val box = RectF(cx - r, cy - r, cx + r, cy + r)
            val from = if (gap) 135f else -90f
            val sweep = if (gap) 270f else 360f
            c.drawArc(box, from, sweep, false, line(p.faint, width))
            val f = frac.coerceIn(0f, 1f)
            if (f > .004f) c.drawArc(box, from, sweep * f, false, line(color, width))
        }

        /** The day's four meals as steps: done green, the next one outlined, the rest faint. */
        fun steps(left: Float, top: Float, width: Float, d: SharedPreferences) {
            val gap = 4f
            val sw = (width - 3 * gap) / 4
            for (i in 0 until 4) {
                val r = RectF(left + i * (sw + gap), top, left + i * (sw + gap) + sw, top + 7f)
                c.drawRoundRect(r, 3.5f, 3.5f, fill(if (d.str("leg${i + 1}_state") == "done") p.accent else p.faint))
            }
        }

        fun button(right: Float, bottom: Float, width: Float) =
            RectF(right - width, bottom - 44f, right, bottom).also { c.drawRoundRect(it, 22f, 22f, fill(p.accent)) }

        /** The green pill (Log): drawn here, the tappable view sits on top at the same spot. */
        fun pill(label: String, right: Float, bottom: Float) {
            val r = button(right, bottom, 76f)
            centred(label, r.centerX(), r.centerY(), paint(bold, 16f, p.onAccent), 60f)
        }

        /**
         * Dau (tool/widget_birds.dart draws him from the app's own), standing on [ground] with his box
         * ending at [right], turned to face the words: waiting, pleased, or asleep at night. Never cross.
         */
        fun bird(d: SharedPreferences, right: Float, ground: Float, size: Float) {
            val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
            val id = when {
                hour >= 22 || hour < 6 -> if (night) R.drawable.dau_tired_night else R.drawable.dau_tired
                d.str("dau") == "cheer" -> if (night) R.drawable.dau_cheer_night else R.drawable.dau_cheer
                else -> if (night) R.drawable.dau_waiting_night else R.drawable.dau_waiting
            }
            val b = BitmapFactory.decodeResource(ctx.resources, id) ?: return
            c.save()
            c.translate(right, ground - size * .945f)
            c.scale(-1f, 1f)
            c.drawBitmap(b, null, RectF(0f, 0f, size, size), Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG))
            c.restore()
        }

        fun plus(right: Float, bottom: Float) {
            val r = button(right, bottom, 44f)
            val l = line(p.onAccent, 2.6f)
            c.drawLine(r.centerX() - 7f, r.centerY(), r.centerX() + 7f, r.centerY(), l)
            c.drawLine(r.centerX(), r.centerY() - 7f, r.centerX(), r.centerY() + 7f, l)
        }
    }

    private fun SharedPreferences.num(key: String, def: Int = 0): Int =
        runCatching { getInt(key, def) }.getOrElse { runCatching { getLong(key, def.toLong()).toInt() }.getOrDefault(def) }
    private fun SharedPreferences.str(key: String, def: String = "") = getString(key, null) ?: def
    private fun dayLine(d: SharedPreferences): String {
        val s = streakLine(d)
        return if (s.isEmpty()) day(d) else "${day(d)} · $s"
    }
    // the words come from the app in its language (lib/widget_sync.dart, "w_…"); English until it has run
    private fun day(d: SharedPreferences) = d.str("w_day", "Day ${d.num("lap_n", 1)}")
    private fun meals(d: SharedPreferences) = d.str("w_meals", "${d.num("meters") / 100} of 4 meals")
    private fun streakLine(d: SharedPreferences) = d.str("w_streak", d.num("streak").let { if (it > 1) "$it-day streak" else "" })

    /** The calorie ring with what's left (or to burn) in it. */
    private fun Face.calories(d: SharedPreferences, cx: Float, cy: Float, size: Float) {
        val over = d.num("burn_over") == 1
        ring(cx, cy, size, size * .095f, if (over) 1f else d.num("kcal_pct") / 100f, if (over) p.alert else p.accent)
        centred(d.str("kcal_big", "–"), cx, cy - size * .055f, paint(heavy, size * .235f, if (over) p.alert else p.ink), size * .66f)
        centred(d.str("kcal_label", "kcal left"), cx, cy + size * .15f, paint(medium, (size * .1f).coerceIn(10f, 14f), p.ink2), size * .62f)
    }

    /** Today, medium: the calorie ring on the left; the day, the next meal and the four steps on the right. */
    fun today(ctx: Context, w: Float, h: Float, d: SharedPreferences, night: Boolean): Bitmap {
        val f = Face(ctx, w, h, night)
        val size = minOf(h - 2 * PAD, w * .42f)
        f.calories(d, PAD + size / 2, h / 2, size)
        val left = PAD + size + 18f
        // Dau has the corner when there's room for him above the meal; the day then takes two lines
        val dau = minOf(h - PAD - 54f - PAD + 8f, 60f)
        if (dau >= 40f && w - left >= 130f) {
            f.bird(d, w - PAD + 4f, PAD - 6f + dau, dau)
            val room = w - PAD - dau - left
            val b = f.text(day(d), left, PAD, f.paint(f.bold, 14f, f.p.ink), room)
            f.text(streakLine(d), left, b, f.paint(f.medium, 12f, f.p.ink2), room)
        } else {
            f.text(dayLine(d), left, PAD, f.paint(f.medium, 12f, f.p.ink2))
        }
        var y = h - PAD - 7f
        f.steps(left, y, w - left - PAD, d)
        y -= 24f
        f.text(d.str("next_when"), left, y, f.paint(f.medium, 13f, f.p.ink2))
        y -= 25f
        f.text(d.str("next_name", "Open Daur"), left, y, f.paint(f.heavy, 20f, f.p.ink))
        return f.bmp
    }

    /** Today, large: the ring and the day on top, the four meals as rows under it. */
    fun large(ctx: Context, w: Float, h: Float, d: SharedPreferences, night: Boolean): Bitmap {
        val f = Face(ctx, w, h, night)
        val rowH = ((h - 2 * PAD) * .13f).coerceIn(34f, 44f)
        val size = minOf(h - 2 * PAD - 4 * rowH - 14f, w * .46f)
        f.calories(d, PAD + size / 2, PAD + size / 2, size)
        val left = PAD + size + 20f
        // beside a big enough ring Dau stands on the words, and both sit in the middle of it
        val dau = if (size >= 132f) 48f else 0f
        val mid = PAD + size / 2 + dau / 2
        if (dau > 0f) f.bird(d, left + dau - 4f, mid - 48f, dau)
        f.text(d.str("date"), left, mid - 48f, f.paint(f.medium, 13f, f.p.ink2))
        f.text(meals(d), left, mid - 30f, f.paint(f.heavy, 21f, f.p.ink))
        f.steps(left, mid + 3f, w - left - PAD, d)
        f.text(dayLine(d), left, mid + 19f, f.paint(f.medium, 13f, f.p.ink2))
        for (i in 0 until 4) {
            val cy = h - PAD - (4 - i) * rowH + rowH / 2
            val state = d.str("leg${i + 1}_state", "todo")
            val cx = PAD + 11f
            when (state) {
                "done" -> {
                    f.c.drawCircle(cx, cy, 11f, f.fill(f.p.accent))
                    val tick = Path().apply { moveTo(cx - 4.6f, cy + .4f); lineTo(cx - 1.4f, cy + 3.6f); lineTo(cx + 4.8f, cy - 3.4f) }
                    f.c.drawPath(tick, f.line(f.p.onAccent, 2.2f).apply { strokeJoin = Paint.Join.ROUND })
                }
                "next" -> f.c.drawCircle(cx, cy, 9.8f, f.line(f.p.accent, 2.4f))
                else -> f.c.drawCircle(cx, cy, 10f, f.line(f.p.faint, 2f))
            }
            val name = f.paint(f.bold, 15f, if (state == "skip") f.p.ink2 else f.p.ink)
            f.text(d.str("leg${i + 1}_name"), PAD + 34f, cy - 9.5f, name, maxW = w * .36f)
            f.text(d.str("leg${i + 1}_sub"), w - PAD, cy - 8.5f, f.paint(f.medium, 13f, f.p.ink2), maxW = w * .46f, align = Paint.Align.RIGHT)
        }
        return f.bmp
    }

    /** Water: litres big, the card filling with water as the day goes, + glass (the button view sits on the drawn disc). */
    fun water(ctx: Context, w: Float, h: Float, d: SharedPreferences, night: Boolean): Bitmap {
        val f = Face(ctx, w, h, night)
        val g = d.num("water_glasses")
        val goal = d.num("water_goal", 14).coerceAtLeast(1)
        val full = g >= goal
        val frac = (g.toFloat() / goal).coerceIn(0f, 1f)
        if (frac > 0) {
            // the water line: a slow wave, higher with every glass
            val top = h - (h * .92f) * frac
            val a = if (full) 0f else 4f
            val water = Path().apply {
                moveTo(0f, top)
                cubicTo(w * .18f, top - a * 1.6f, w * .32f, top - a * 1.6f, w * .5f, top)
                cubicTo(w * .68f, top + a * 1.6f, w * .82f, top + a * 1.6f, w, top)
                lineTo(w, h); lineTo(0f, h); close()
            }
            f.c.drawPath(water, f.fill(f.p.soft))
        }
        val y = f.text(d.str("w_water", "Water"), PAD, PAD, f.paint(f.bold, 14f, f.p.ink))
        val big = f.paint(f.heavy, 36f, f.p.ink)
        val litres = if (g % 4 == 0) "${g / 4}" else "${g / 4.0}"
        val by = f.text(litres, PAD, y + 2f, big, maxW = w - 2 * PAD - 18f)
        f.text(d.str("w_litre", "L"), PAD + big.measureText(litres) + 4f, by - 26f, f.paint(f.bold, 17f, f.p.ink))
        f.text(if (full) d.str("w_full", "Done for today") else d.str("water_goal_text", "of 3.5 L"), PAD, by - 3f, f.paint(f.medium, 13f, f.p.ink2))
        if (!full) f.plus(w - PAD, h - PAD)
        return f.bmp
    }

    /** Walk: a dial with the steps in it and what's left in its opening. */
    fun walk(ctx: Context, w: Float, h: Float, d: SharedPreferences, night: Boolean): Bitmap {
        val f = Face(ctx, w, h, night)
        val has = d.contains("walk_steps")
        val steps = d.num("walk_steps")
        val target = d.num("walk_target", 7000).coerceAtLeast(1000)
        val size = minOf(w, h) - 2 * PAD + 4f
        val cx = w / 2
        val cy = h / 2 + 4f
        f.ring(cx, cy, size, size * .095f, if (has) steps.toFloat() / target else 0f, gap = true)
        f.centred(if (has) "%,d".format(steps) else "–", cx, cy - size * .06f, f.paint(f.heavy, size * .225f, f.p.ink), size * .68f)
        f.centred(d.str("w_steps", "steps"), cx, cy + size * .14f, f.paint(f.medium, 13f, f.p.ink2), size * .6f)
        f.centred(d.str("walk_sub", "Open Daur"), cx, cy + size * .4f, f.paint(f.bold, 12.5f, f.p.accent), size * .66f)
        return f.bmp
    }

    /** Next meal: when, what and how much, the day's four steps, and Log (or a slim one-row version). */
    fun meal(ctx: Context, w: Float, h: Float, d: SharedPreferences, slim: Boolean, night: Boolean): Bitmap {
        val f = Face(ctx, w, h, night)
        val done = d.num("meal_done") == 1
        val leg = d.num("meal_num", 100) / 100
        val btn = d.str("meal_btn", "Log")
        val room = w - 2 * PAD - (if (done) 0f else 90f)
        if (slim) {
            val mid = h / 2
            f.ring(PAD + 22f, mid, 44f, 4.5f, (if (done) 4 else leg - 1) / 4f)
            f.centred("${if (done) 4 else leg - 1}/4", PAD + 22f, mid, f.paint(f.heavy, 14f, f.p.ink), 34f)
            val left = PAD + 58f
            val b = f.text(d.str("meal_title", "Open Daur"), left, mid - 20f, f.paint(f.heavy, 17f, f.p.ink), room - 58f)
            f.text(d.str("meal_sub"), left, b, f.paint(f.medium, 13f, f.p.ink2), room - 58f)
            if (!done) f.pill(btn, w - PAD, mid + 22f)
            return f.bmp
        }
        val when_ = if (done) d.str("meal_cap") else d.str("w_next", "Next · ${d.str("meal_when")}")
        var y = f.text(when_, PAD, PAD, f.paint(f.medium, 13f, f.p.ink2), maxW = w * .55f)
        f.text(dayLine(d), w - PAD, PAD, f.paint(f.medium, 13f, f.p.ink2), maxW = w * .36f, align = Paint.Align.RIGHT)
        // Dau stands on the Log button, or on the card's own edge once there's nothing to log
        val ground = h - PAD - (if (done) 0f else 44f)
        val dau = minOf(ground - y - 2f, if (done) 76f else 56f)
        val words = w - 2 * PAD - (if (dau >= 36f) dau + 4f else 0f)
        if (dau >= 36f) f.bird(d, w - PAD - (if (done) 0f else 38f - dau / 2), ground, dau)
        y = f.text(d.str("meal_title", "Open Daur"), PAD, y + 4f, f.paint(f.heavy, 25f, f.p.ink), words)
        f.text(d.str("meal_sub"), PAD, y, f.paint(f.medium, 14f, f.p.ink2), words)
        // the steps line up with the middle of the button
        f.steps(PAD, h - PAD - 22f - 3.5f, minOf(room, 190f), d)
        if (!done) f.pill(btn, w - PAD, h - PAD)
        return f.bmp
    }

    /** Spoken by TalkBack in place of the drawn face. */
    fun describe(kind: String, d: SharedPreferences): String = when (kind) {
        "water" -> "${d.str("w_water", "Water")}: ${d.num("water_glasses") / 4.0} ${d.str("w_litre", "L")} ${d.str("water_goal_text")}"
        "walk" -> "${d.str("w_walk", "Walk")}: ${d.num("walk_steps")} ${d.str("w_steps", "steps")}, ${d.str("walk_sub")}"
        "meal" -> "${d.str("meal_title")}, ${d.str("meal_sub")}. ${meals(d)}"
        else -> "${day(d)}: ${meals(d)}. ${d.str("next_name")} ${d.str("next_when")}. ${d.str("kcal_text")}"
    }
}
