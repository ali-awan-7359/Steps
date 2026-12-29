package com.aliawan.steps

import android.app.Activity
import android.os.Bundle
import android.widget.TextView

/** Shown by Health Connect when the user asks how their health data is used. */
class PrivacyActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val pad = (24 * resources.displayMetrics.density).toInt()
        title = "How Steps uses your health data"
        setContentView(
            TextView(this).apply {
                setPadding(pad, pad / 2, pad, pad)
                textSize = 16f
                text = "Steps reads your earlier steps, weight and sleep to fill in your history, and " +
                    "saves the steps, workouts, weight and water you record, so other health apps can " +
                    "use them.\n\nEverything stays on this phone. Nothing is sent to a server."
            },
        )
    }
}
