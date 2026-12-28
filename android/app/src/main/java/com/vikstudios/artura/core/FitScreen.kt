package com.vikstudios.artura.core

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

// Small phones and large text: the pictures give their room to the text, what is still too tall scrolls,
// and the buttons stay in sight below it. On an ordinary phone nothing moves. Port of FitScreen.swift.

/** True when the pictures of a screen must be smaller: a phone of 640 dp, or large text. */
@Composable
fun isShortScreen(): Boolean {
    val configuration = LocalConfiguration.current
    return configuration.screenHeightDp < 700 || configuration.fontScale >= 1.2f
}

/**
 * Content that fills the room above the buttons, and scrolls when it is taller than that.
 * `lift`: how far it goes up over the picture above it. `showsEnd`: turning true brings the end of the content
 * into view (an explanation that has just appeared). `key`: another value starts again from the top.
 */
@Composable
fun ColumnScope.FitScroll(
    modifier: Modifier = Modifier,
    verticalArrangement: Arrangement.Vertical = Arrangement.Top,
    horizontalAlignment: Alignment.Horizontal = Alignment.Start,
    lift: Dp = 0.dp,
    showsEnd: Boolean = false,
    key: Any? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val scroll = remember(key) { ScrollState(0) }
    LaunchedEffect(showsEnd, key) {
        if (!showsEnd) return@LaunchedEffect
        // Once the content has grown.
        delay(220)
        scroll.animateScrollTo(scroll.maxValue)
    }
    BoxWithConstraints(Modifier.weight(1f).fillMaxWidth().offset(y = -lift)) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(scroll).heightIn(min = maxHeight).then(modifier),
            verticalArrangement = verticalArrangement,
            horizontalAlignment = horizontalAlignment,
            content = content,
        )
    }
}

/** The Activity behind a context. In a bottom sheet or a dialog, the context only wraps it: a plain cast gives null. */
tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}
