package com.waypoint.app

import android.animation.ValueAnimator
import android.app.ActivityManager
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

private data class HolidayFlake(
    val xSeed: Float,
    val ySeed: Float,
    val radiusDp: Float,
    val speed: Float,
    val swayAmplitudeDp: Float,
    val swayPhase: Float,
    val alpha: Float,
    val isStar: Boolean,
)

private fun buildHolidayFlakes(count: Int, includeStars: Boolean): List<HolidayFlake> =
    List(count) { i ->
        val f = i + 1
        // Golden-ratio quasirandom spacing gives even, organic drift without per-frame randomness.
        val xSeed = ((f * 0.61803399f) % 1f)
        val ySeed = ((f * 0.38196601f) % 1f)
        val isStar = includeStars && (i % 3 == 0)
        HolidayFlake(
            xSeed = xSeed,
            ySeed = ySeed,
            radiusDp = if (isStar) 2.4f + (i % 3) * 1.1f else 1.5f + (i % 4) * 0.75f,
            speed = if (isStar) 0.45f + (i % 3) * 0.2f else 0.55f + (i % 4) * 0.22f,
            swayAmplitudeDp = 8f + (i % 5) * 3.5f,
            swayPhase = (i * 1.37f) % (2f * PI.toFloat()),
            alpha = if (isStar) 0.38f + (i % 3) * 0.14f else 0.18f + (i % 4) * 0.08f,
            isStar = isStar,
        )
    }

/**
 * Lightweight, touch-transparent seasonal overlay.
 * Never shown during active navigation or Android Auto, and honors reduced-motion and low-RAM limits.
 */
@Composable
internal fun HolidayAmbientOverlay(
    phase: HolidayPhase,
    modifier: Modifier = Modifier,
    intensity: Float = 1f,
) {
    if (phase == HolidayPhase.NONE) return
    val context = LocalContext.current
    val animatorsEnabled = remember { runCatching { ValueAnimator.areAnimatorsEnabled() }.getOrDefault(true) }
    val lowRam = remember(context) {
        runCatching { context.getSystemService(ActivityManager::class.java)?.isLowRamDevice == true }.getOrDefault(false)
    }
    val count = if (lowRam) 14 else 26
    val flakes = remember(count, phase) {
        buildHolidayFlakes(count = count, includeStars = phase == HolidayPhase.NEW_YEAR)
    }
    val palette = holidayPaletteFor(phase)

    val progress = if (animatorsEnabled) {
        val transition = rememberInfiniteTransition(label = "HolidayAmbient")
        val value by transition.animateFloat(
            initialValue = 0f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = 16_000, easing = LinearEasing),
                repeatMode = RepeatMode.Restart,
            ),
            label = "HolidayDrift",
        )
        value
    } else {
        0.18f
    }

    Canvas(modifier.fillMaxSize()) {
        val w = size.width
        val h = size.height
        if (w <= 0f || h <= 0f) return@Canvas

        // Soft festive top vignette so the winter/New Year glow frames the header without obscuring controls.
        val glowColor = if (phase == HolidayPhase.NEW_YEAR) palette.accent else palette.festiveRed
        drawRect(
            brush = Brush.verticalGradient(
                colors = listOf(glowColor.copy(alpha = 0.07f * intensity), Color.Transparent),
                startY = 0f,
                endY = h * 0.16f,
            ),
        )

        val twoPi = (2.0 * PI).toFloat()
        val snowColor = Color(0xFFF7F8F5)
        flakes.forEach { flake ->
            val drift = if (flake.isStar) {
                // New Year gold sparkles gently rise and twinkle.
                (flake.ySeed - progress * flake.speed).let { ((it % 1f) + 1f) % 1f }
            } else {
                // Snowflakes softly descend with sinusoidal horizontal sway.
                (flake.ySeed + progress * flake.speed) % 1f
            }
            val sway = sin(progress * twoPi + flake.swayPhase) * flake.swayAmplitudeDp.dp.toPx()
            val cx = ((flake.xSeed * w + sway) % w + w) % w
            val cy = drift * h
            val r = flake.radiusDp.dp.toPx()

            if (flake.isStar) {
                val twinkle = 0.55f + 0.45f * cos(progress * twoPi * 2f + flake.swayPhase)
                val starAlpha = (flake.alpha * twinkle * intensity).coerceIn(0f, 0.72f)
                val starPath = Path().apply {
                    moveTo(cx, cy - r * 1.45f)
                    lineTo(cx + r * 0.36f, cy - r * 0.36f)
                    lineTo(cx + r * 1.45f, cy)
                    lineTo(cx + r * 0.36f, cy + r * 0.36f)
                    lineTo(cx, cy + r * 1.45f)
                    lineTo(cx - r * 0.36f, cy + r * 0.36f)
                    lineTo(cx - r * 1.45f, cy)
                    lineTo(cx - r * 0.36f, cy - r * 0.36f)
                    close()
                }
                drawPath(starPath, color = palette.accent.copy(alpha = starAlpha))
            } else {
                drawCircle(
                    color = snowColor.copy(alpha = (flake.alpha * intensity).coerceIn(0f, 0.55f)),
                    radius = r,
                    center = Offset(cx, cy),
                )
            }
        }
    }
}

/** Subtle seasonal hairline accent for Settings and non-driving headers; renders nothing when inactive. */
@Composable
internal fun HolidayGarlandDivider(
    phase: HolidayPhase,
    modifier: Modifier = Modifier,
) {
    if (phase == HolidayPhase.NONE) return
    val palette = holidayPaletteFor(phase)
    val stops = if (phase == HolidayPhase.CHRISTMAS) {
        listOf(
            Color.Transparent,
            palette.festiveRed.copy(alpha = 0.75f),
            palette.accent.copy(alpha = 0.90f),
            Color(0xFF2D8A4E).copy(alpha = 0.75f),
            palette.accent.copy(alpha = 0.90f),
            palette.festiveRed.copy(alpha = 0.75f),
            Color.Transparent,
        )
    } else {
        listOf(
            Color.Transparent,
            palette.accent.copy(alpha = 0.45f),
            palette.accentHover.copy(alpha = 0.95f),
            palette.accent.copy(alpha = 0.45f),
            Color.Transparent,
        )
    }
    Box(
        modifier
            .fillMaxWidth()
            .height(2.dp)
            .background(Brush.horizontalGradient(stops)),
    )
}
