package com.aliawan.steps

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import android.util.Log
import com.google.android.gms.location.ActivityRecognition
import com.google.android.gms.location.ActivityTransition
import com.google.android.gms.location.ActivityTransitionRequest
import com.google.android.gms.location.ActivityTransitionResult
import com.google.android.gms.location.DetectedActivity

/** Hears from Android when the user starts or ends a ride. Uses no location. */
class VehicleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val events = ActivityTransitionResult.extractResult(intent)?.transitionEvents ?: return
        val store = StepStore.get(context)
        for (e in events) {
            val at = System.currentTimeMillis() - (SystemClock.elapsedRealtimeNanos() - e.elapsedRealTimeNanos) / 1_000_000
            val enters = e.transitionType == ActivityTransition.ACTIVITY_TRANSITION_ENTER
            store.onRide(e.activityType, enters, at)
        }
        StepService.rideChanged(context)
    }

    companion object {
        fun isOn(context: Context) = StepStore.prefs(context).getBoolean("skipVehicle", true)

        /** Asks for the news, or stops asking. Has to be repeated after a restart. */
        @SuppressLint("MissingPermission") // The service only runs with it.
        fun listen(context: Context) {
            val intent = PendingIntent.getBroadcast(
                context, 0, Intent(context, VehicleReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0,
            )
            fun on(activity: Int, transition: Int) = ActivityTransition.Builder()
                .setActivityType(activity).setActivityTransition(transition).build()
            try {
                val client = ActivityRecognition.getClient(context)
                val task = if (isOn(context)) client.requestActivityTransitionUpdates(
                    ActivityTransitionRequest(
                        listOf(
                            on(DetectedActivity.IN_VEHICLE, ActivityTransition.ACTIVITY_TRANSITION_ENTER),
                            on(DetectedActivity.IN_VEHICLE, ActivityTransition.ACTIVITY_TRANSITION_EXIT),
                            // Some phones take a motorbike for a bicycle.
                            on(DetectedActivity.ON_BICYCLE, ActivityTransition.ACTIVITY_TRANSITION_ENTER),
                            on(DetectedActivity.ON_BICYCLE, ActivityTransition.ACTIVITY_TRANSITION_EXIT),
                            on(DetectedActivity.WALKING, ActivityTransition.ACTIVITY_TRANSITION_ENTER),
                            on(DetectedActivity.RUNNING, ActivityTransition.ACTIVITY_TRANSITION_ENTER),
                        ),
                    ),
                    intent,
                ) else client.removeActivityTransitionUpdates(intent)
                task.addOnFailureListener { Log.w("Vehicle", "No ride detection", it) }
            } catch (e: RuntimeException) {
                // A phone without Google Play services counts as before.
                Log.w("Vehicle", "No ride detection", e)
            }
        }
    }
}
