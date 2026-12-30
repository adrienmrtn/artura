package com.vikstudios.artura

import android.app.Application
import android.content.Context
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import com.vikstudios.artura.app.AppGraph
import com.vikstudios.artura.core.AppLanguage
import com.vikstudios.artura.data.ContentBundle
import com.vikstudios.artura.data.RemoteTranslation
import com.vikstudios.artura.data.TranslatedCatalog
import com.vikstudios.artura.data.current
import com.vikstudios.artura.data.otherLesson
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.util.Locale

/** Simplified and Traditional Chinese: which phone gets which, and the catalog that Traditional Chinese carries in the app. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class ChineseTest {
    private val context: Context get() = ApplicationProvider.getApplicationContext()

    @Before fun start() {
        AppGraph.init(context)
        AppLanguage.init(context)
    }

    @After fun finish() {
        AppLanguage.set("en")
        shadowOf(Looper.getMainLooper()).idle()
    }

    @Test fun thePhoneDecidesTheScript() {
        val traditional = listOf("zh-TW", "zh-HK", "zh-MO", "zh-Hant", "zh-Hant-TW", "zh-Hant-HK", "zh-Hant-MO", "zh-Hant-US", "zh-Hant-CN")
        val simplified = listOf("zh", "zh-CN", "zh-SG", "zh-MY", "zh-Hans", "zh-Hans-CN", "zh-Hans-SG", "zh-Hans-HK", "zh-Hans-TW")
        traditional.forEach { assertEquals(it, "zh-Hant", AppLanguage.match(Locale.forLanguageTag(it))) }
        simplified.forEach { assertEquals(it, "zh-Hans", AppLanguage.match(Locale.forLanguageTag(it))) }
        assertEquals("zh-Hant", AppLanguage.match(Locale.TAIWAN))
        assertEquals("zh-Hans", AppLanguage.match(Locale.CHINA))
    }

    @Test fun eachScriptIsNamedInItsOwnCharacters() {
        assertEquals("简体中文", AppLanguage.name("zh-Hans"))
        assertEquals("繁體中文", AppLanguage.name("zh-Hant"))
    }

    @Test fun traditionalChineseCarriesTheWholeCatalog() {
        AppLanguage.set("zh-Hant")
        val catalog = TranslatedCatalog.current(context)!!
        assertEquals(100, catalog.lessons.size)
        assertEquals(460, catalog.others.size)
        val slug = "campin-merode-altarpiece"
        val lesson = TranslatedCatalog.otherLesson(context, slug, "zh-Hant")!!
        assertTrue(lesson.lesson.isNotEmpty() && lesson.quiz.isNotEmpty())

        // Without the database the app's own text is shown; what the database has wins.
        val online = ContentBundle(emptyList(), listOf(AppGraph.content.artworks.first().copy(id = slug, title = "English")))
        assertEquals(catalog.others.getValue(slug).title, catalog.applied(online, null).artworks.single().title)
        val newer = RemoteTranslation("zh-Hant", emptyMap(), mapOf(slug to catalog.others.getValue(slug).copy(title = "新")))
        assertEquals("新", catalog.applied(online, newer).artworks.single().title)
    }

    @Test fun otherLanguagesCarryOnlyTheHundred() {
        AppLanguage.set("zh-Hans")
        assertTrue(TranslatedCatalog.current(context)!!.others.isEmpty())
        assertNull(TranslatedCatalog.otherLesson(context, "campin-merode-altarpiece", "zh-Hans"))
    }
}
