package com.vikstudios.artura.core

import android.graphics.drawable.Drawable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import coil.imageLoader
import coil.request.ImageRequest
import com.vikstudios.artura.data.Artwork

// Wide screens (tablets, open foldables), port of WideLayout.swift: headers cross the whole screen, texts and
// buttons stay in a readable column in the middle.

/** True from 600 dp: tablets and open foldables. */
@Composable
fun isWideScreen(): Boolean = LocalConfiguration.current.screenWidthDp >= 600

/** Keeps the content in a readable column, in the middle of a wide screen. Changes nothing on a phone. */
fun Modifier.pageColumn(max: Dp = 640.dp): Modifier =
    fillMaxWidth().wrapContentWidth(Alignment.CenterHorizontally).widthIn(max = max).fillMaxWidth()

/** Crosses the whole screen from inside the onboarding column. */
fun Modifier.bleeds(): Modifier = composed {
    val screen = LocalConfiguration.current.screenWidthDp
    if (screen < 600) Modifier
    else Modifier.layout { measurable, constraints ->
        val width = maxOf(screen.dp.roundToPx(), constraints.maxWidth)
        val placeable = measurable.measure(constraints.copy(minWidth = width, maxWidth = width))
        layout(constraints.maxWidth, placeable.height) { placeable.place((constraints.maxWidth - placeable.width) / 2, 0) }
    }
}

/** A color behind the content and beyond the onboarding column, on both sides. */
fun Modifier.bleedingBackground(color: Color): Modifier = drawBehind {
    drawRect(color, Offset(-size.width * 3, 0f), Size(size.width * 7, size.height))
}

/**
 * The whole painting, never cropped, at most `maxHeight` tall. For wide screens, where a full-width frame of a
 * phone's height would only show a strip of it.
 */
@Composable
fun WholePainting(artwork: Artwork, maxHeight: Dp, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    var ratio by remember(artwork.image) { mutableFloatStateOf(4f / 3f) }
    val id = if (artwork.image.startsWith("http")) 0 else drawableId(artwork.image)
    LaunchedEffect(artwork.image) {
        val picture: Drawable? = if (id != 0) ContextCompat.getDrawable(context, id)
        else context.imageLoader.execute(ImageRequest.Builder(context).data(artwork.image).build()).drawable
        if (picture != null && picture.intrinsicWidth > 0 && picture.intrinsicHeight > 0) {
            ratio = picture.intrinsicWidth.toFloat() / picture.intrinsicHeight
        }
    }
    Box(modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        ArtImage(
            artwork.image,
            Modifier.widthIn(max = maxHeight * ratio).fillMaxWidth().aspectRatio(ratio).clip(RoundedCornerShape(16.dp)).zoomable(artwork),
        )
    }
}
