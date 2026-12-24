package com.psyche.kelivo

import android.content.ContentProviderOperation
import android.content.ContentResolver
import android.content.ContentUris
import android.content.ContentValues
import android.content.OperationApplicationException
import android.database.Cursor
import android.database.DatabaseUtils
import android.net.Uri
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Instances
import android.provider.CalendarContract.Reminders
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

/** Calendar provider access on the device tool executor. Instances are read-only;
 * a write always resolves a single non-recurring Events row again. */
internal class CalendarEventStore(private val resolver: ContentResolver) {
    private val columns = arrayOf(
        Events.TITLE, Events.DESCRIPTION, Events.EVENT_LOCATION, Events.ALL_DAY,
        Events.CALENDAR_DISPLAY_NAME, Events.RRULE, Events.RDATE,
        Events.ORIGINAL_ID, Events.ORIGINAL_SYNC_ID, Events.ORIGINAL_INSTANCE_TIME,
    )

    private fun event(cursor: Cursor, zone: ZoneId): JSONObject {
        fun text(column: String) = cursor.getString(cursor.getColumnIndexOrThrow(column)).orEmpty()
        val allDay = text(Events.ALL_DAY) == "1"
        fun time(index: Int): String {
            if (cursor.isNull(index)) return ""
            val instant = Instant.ofEpochMilli(cursor.getLong(index))
            return if (allDay) instant.atZone(ZoneOffset.UTC).toLocalDate().toString()
            else instant.atZone(zone).toOffsetDateTime().toString()
        }
        return JSONObject()
            .put("id", cursor.getLong(0))
            .put("start", time(1))
            .put("end", time(2))
            .put("title", text(Events.TITLE))
            .put("description", text(Events.DESCRIPTION))
            .put("location", text(Events.EVENT_LOCATION))
            .put("all_day", allDay)
            .put("calendar", text(Events.CALENDAR_DISPLAY_NAME))
            .put("recurring", text(Events.RRULE).isNotEmpty() || text(Events.RDATE).isNotEmpty() ||
                text(Events.ORIGINAL_ID).isNotEmpty() || text(Events.ORIGINAL_SYNC_ID).isNotEmpty() ||
                text(Events.ORIGINAL_INSTANCE_TIME).isNotEmpty())
    }

    fun query(uri: Uri, selection: String?, args: Array<String>?, limit: Int, zone: ZoneId): JSONArray {
        val items = mutableListOf<JSONObject>()
        val projection = arrayOf(Instances.EVENT_ID, Instances.BEGIN, Instances.END, *columns)
        resolver.query(uri, projection, selection, args, "${Instances.BEGIN} ASC")?.use { cursor ->
            while (items.size < limit && cursor.moveToNext()) items.add(event(cursor, zone))
        }
        attachReminders(items)
        return JSONArray(items)
    }

    // Query the bounded list of event IDs once, even if an event occurs many times.
    private fun attachReminders(items: List<JSONObject>) {
        if (items.isEmpty()) return
        val ids = items.map { it.getString("id") }.distinct()
        val minutes = mutableMapOf<Long, MutableList<Int>>()
        val other = mutableSetOf<Long>()
        val cursor = resolver.query(
            Reminders.CONTENT_URI,
            arrayOf(Reminders.EVENT_ID, Reminders.MINUTES, Reminders.METHOD),
            "${Reminders.EVENT_ID} IN (${ids.joinToString(",") { "?" }})",
            ids.toTypedArray(),
            "${Reminders.MINUTES} ASC",
        ) ?: error("Failed to read calendar reminders.")
        cursor.use {
            while (it.moveToNext()) {
                val id = it.getLong(0)
                val minute = it.getInt(1)
                val method = it.getInt(2)
                if (minute < 0 || (method != Reminders.METHOD_ALERT && method != Reminders.METHOD_DEFAULT)) {
                    other.add(id)
                } else {
                    minutes.getOrPut(id) { mutableListOf() }.add(minute)
                }
            }
        }
        for (item in items) {
            val id = item.getLong("id")
            item.put("reminders", JSONArray(minutes[id].orEmpty()))
            if (id in other) item.put("has_other_reminders", true)
        }
    }

    fun handle(method: String, params: JSONObject): String {
        fun failure(code: String, message: String) =
            JSONObject().put("error", code).put("message", message).toString()
        val id = params.optString("event_id").toLongOrNull()?.takeIf { it > 0 }
            ?: return failure("INVALID_ID", "Use an event id from calendar_query.")
        val uri = ContentUris.withAppendedId(Events.CONTENT_URI, id)
        val projection = arrayOf(
            Events._ID, Events.DTSTART, Events.DTEND, *columns, Events.DELETED,
            Events.CALENDAR_ACCESS_LEVEL, Events.CALENDAR_ID, Events.EVENT_TIMEZONE,
            Events.MAX_REMINDERS, Events.ALLOWED_REMINDERS,
        )
        val zone = ZoneId.systemDefault()
        val original = ContentValues()
        val item = resolver.query(uri, projection, null, null, null)?.use { cursor ->
            if (!cursor.moveToFirst() || cursor.getInt(cursor.getColumnIndexOrThrow(Events.DELETED)) != 0) {
                return@use null
            }
            if (cursor.getInt(cursor.getColumnIndexOrThrow(Events.CALENDAR_ACCESS_LEVEL)) < Calendars.CAL_ACCESS_CONTRIBUTOR) {
                return failure("READ_ONLY", "This calendar is read-only.")
            }
            DatabaseUtils.cursorRowToContentValues(cursor, original)
            event(cursor, zone)
                .put("calendar_id", cursor.getLong(cursor.getColumnIndexOrThrow(Events.CALENDAR_ID)))
                .put("time_zone", cursor.getString(cursor.getColumnIndexOrThrow(Events.EVENT_TIMEZONE)))
        } ?: return failure("EVENT_NOT_FOUND", "Event not found. Run calendar_query again.")
        if (item.getBoolean("recurring")) {
            return failure("RECURRING_EVENT", "Manage recurring events in the calendar app.")
        }
        attachReminders(listOf(item))
        val snapshot = item.toString()
        if (method == "getCalendarEvent") return snapshot
        if (params.optString("expected") != snapshot) {
            return failure("EVENT_CHANGED", "Event changed. Run calendar_query again before retrying.")
        }
        // Recheck inside the write transaction too. A sync can turn this row
        // into a recurring series between the snapshot read and applyBatch.
        val operations = arrayListOf(
            ContentProviderOperation.newAssertQuery(uri).withValues(original).withExpectedCount(1).build(),
        )
        when (method) {
            "deleteCalendarEvent" -> operations.add(
                ContentProviderOperation.newDelete(uri).withExpectedCount(1).build(),
            )
            "updateCalendarEvent" -> {
                val patch = params.getJSONObject("changes")
                val values = updateValues(patch, item.getBoolean("all_day"), zone)
                if (values.size() > 0) {
                    operations.add(ContentProviderOperation.newUpdate(uri)
                        .withValues(values).withExpectedCount(1).build())
                }
                if (patch.has("reminders")) {
                    val reminders = patch.getJSONArray("reminders")
                    val limit = original.getAsInteger(Events.MAX_REMINDERS)
                    val alert = alertMethod(original.getAsString(Events.ALLOWED_REMINDERS))
                    if (item.optBoolean("has_other_reminders") ||
                        (limit != null && limit >= 0 && reminders.length() > limit) ||
                        (reminders.length() > 0 && alert == null)) {
                        return failure("UNSUPPORTED_REMINDERS", "Calendar does not support these reminders. No changes made.")
                    }
                    operations.add(ContentProviderOperation.newDelete(Reminders.CONTENT_URI)
                        .withSelection("${Reminders.EVENT_ID} = ? AND ${Reminders.MINUTES} >= 0 AND " +
                            "${Reminders.METHOD} IN (${Reminders.METHOD_DEFAULT},${Reminders.METHOD_ALERT})",
                            arrayOf(id.toString()))
                        .withExpectedCount(item.getJSONArray("reminders").length()).build())
                    for (i in 0 until reminders.length()) {
                        operations.add(ContentProviderOperation.newInsert(Reminders.CONTENT_URI)
                            .withValue(Reminders.EVENT_ID, id)
                            .withValue(Reminders.MINUTES, reminders.getInt(i))
                            .withValue(Reminders.METHOD, alert).build())
                    }
                }
            }
            else -> error("Unknown calendar operation.")
        }
        try {
            resolver.applyBatch(CalendarContract.AUTHORITY, operations)
        } catch (_: OperationApplicationException) {
            // Assertion failures may contain the unapproved event's private values.
            return failure("CALENDAR_WRITE_FAILED", "Could not apply changes. Run calendar_query again.")
        }
        return JSONObject().put("success", true).put("event_id", id).toString()
    }

    private fun alertMethod(allowed: String?): Int? {
        val methods = allowed?.split(",")?.mapNotNull { it.trim().toIntOrNull() }
        return when {
            methods == null || Reminders.METHOD_ALERT in methods -> Reminders.METHOD_ALERT
            Reminders.METHOD_DEFAULT in methods -> Reminders.METHOD_DEFAULT
            else -> null
        }
    }

    private fun updateValues(patch: JSONObject, wasAllDay: Boolean, zone: ZoneId): ContentValues {
        val values = ContentValues()
        if (patch.has("title")) values.put(Events.TITLE, patch.getString("title"))
        if (patch.has("description")) values.put(Events.DESCRIPTION, patch.getString("description"))
        if (patch.has("location")) values.put(Events.EVENT_LOCATION, patch.getString("location"))
        val allDay = patch.optBoolean("all_day", wasAllDay)
        if (allDay != wasAllDay) {
            values.put(Events.ALL_DAY, if (allDay) 1 else 0)
            values.put(Events.EVENT_TIMEZONE, if (allDay) "UTC" else zone.id)
            values.putNull(Events.EVENT_END_TIMEZONE)
        }
        fun millis(key: String): Long {
            val raw = patch.getString(key)
            return if (allDay) LocalDate.parse(raw).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
            else Instant.parse(raw).toEpochMilli()
        }
        if (patch.has("start")) values.put(Events.DTSTART, millis("start"))
        if (patch.has("end")) values.put(Events.DTEND, millis("end"))
        return values
    }
}
