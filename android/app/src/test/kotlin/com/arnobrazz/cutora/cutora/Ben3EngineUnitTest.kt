package com.arnobrazz.cutora.cutora

import com.arnobrazz.cutora.cutora.inference.Ben3InferenceEngine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class Ben3EngineUnitTest {
    @Test
    fun selectBestHypothesisPicksArgmax() {
        val engine = Ben3InferenceEngine()
        assertEquals(0, engine.selectBestHypothesis(floatArrayOf(0.9f, 0.2f, -0.1f)))
        assertEquals(1, engine.selectBestHypothesis(floatArrayOf(-1.2f, 2.5f, 0.8f)))
        assertEquals(2, engine.selectBestHypothesis(floatArrayOf(0.1f, 0.2f, 0.3f)))
    }

    @Test
    fun engineStartsUnloaded() {
        val engine = Ben3InferenceEngine()
        assertFalse(engine.isLoaded())
    }
}
