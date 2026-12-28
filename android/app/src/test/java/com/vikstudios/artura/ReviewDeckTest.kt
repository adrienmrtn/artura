package com.vikstudios.artura

import com.vikstudios.artura.core.L
import com.vikstudios.artura.data.Artwork
import com.vikstudios.artura.review.ReviewDeck
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class ReviewDeckTest {
    /** Klimt, Rodin and Hayez all made a "Kiss": offered together, the right answer was there twice, once marked wrong. */
    @Test fun aTitleIsNeverOfferedTwice() {
        val all = listOf("The Kiss", "The Kiss", "The Kiss", "David", "David", "Medusa", "Ophelia").mapIndexed { i, title ->
            Artwork(id = "$i", title = title, artist = "Artist $i", year = 1900 + i, yearLabel = "${1900 + i}", museum = "", movementId = "m", image = "art_nuit")
        }
        repeat(50) {
            val named = ReviewDeck.practice("", all, all, limit = 100).cards.filter { it.prompt == L("What is this artwork called?") }
            assertTrue(named.isNotEmpty())
            for (card in named) {
                assertEquals(4, card.choices.map { it.title }.toSet().size)
                assertTrue(card.choices.any { it.id == card.correct })
            }
        }
    }
}
