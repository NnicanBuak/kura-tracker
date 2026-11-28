package ru.kura.tracker

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Кнопка «Остановить» в уведомлении: ставит флаг, Dart проверяет его между шагами. */
class StopReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) { YaProAccessibilityService.stopRequested = true }
}
