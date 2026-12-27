package com.psyche.kelivo

import android.app.Application
import android.content.ContentProvider
import android.content.ContentProviderOperation
import android.content.ContentProviderResult
import android.content.ContentUris
import android.content.ContentValues
import android.database.MatrixCursor
import android.net.Uri
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Instances
import android.provider.CalendarContract.Reminders
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.time.Instant
import java.time.ZoneOffset

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE, application = Application::class)
class CalendarEventStoreTest {
    class Provider : ContentProvider() {
        val event = mutableMapOf<String, Any>(
            Events._ID to 7L, Events.TITLE to "Meeting", Events.CALENDAR_DISPLAY_NAME to "Work",
            Events.CALENDAR_ACCESS_LEVEL to Calendars.CAL_ACCESS_OWNER, Events.CALENDAR_ID to 1L,
            Events.DTSTART to 1000L, Events.DTEND to 2000L, Events.ALL_DAY to 0,
            Instances.EVENT_ID to 7L, Instances.BEGIN to 1000L, Instances.END to 2000L,
        )
        var reminderQueries = 0
        var alarms = mutableListOf(10)
        var deleted = false
        var batches = 0
        var beforeBatch: (() -> Unit)? = null
        var insertedMethod: Int? = null
        var updated: ContentValues? = null

        override fun onCreate() = true
        override fun getType(uri: Uri) = null
        override fun query(
            uri: Uri, projection: Array<out String>?, selection: String?, args: Array<out String>?, order: String?,
        ): MatrixCursor {
            val cursor = MatrixCursor(projection!!)
            when (uri) {
                Reminders.CONTENT_URI -> {
                    reminderQueries++
                    assertArrayEquals(arrayOf("7"), args)
                    for (minute in alarms) cursor.addRow(arrayOf<Any>(7L, minute, Reminders.METHOD_ALERT))
                }
                Instances.CONTENT_URI -> repeat(3) { cursor.addRow(projection.map { event[it] }) }
                else -> if (!deleted && ContentUris.parseId(uri) == 7L) cursor.addRow(projection.map { event[it] })
            }
            return cursor
        }

        override fun applyBatch(operations: ArrayList<ContentProviderOperation>): Array<ContentProviderResult> {
            batches++
            beforeBatch?.invoke()
            return super.applyBatch(operations)
        }
        override fun delete(uri: Uri, selection: String?, args: Array<out String>?): Int {
            if (uri == Reminders.CONTENT_URI) {
                assertArrayEquals(arrayOf("7"), args)
                return alarms.size.also { alarms.clear() }
            }
            assertEquals(ContentUris.withAppendedId(Events.CONTENT_URI, 7), uri)
            deleted = true
            return 1
        }
        override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<out String>?): Int {
            assertEquals(ContentUris.withAppendedId(Events.CONTENT_URI, 7), uri)
            updated = values
            return 1
        }
        override fun insert(uri: Uri, values: ContentValues?): Uri {
            assertEquals(Reminders.CONTENT_URI, uri)
            assertEquals(7L, values!!.getAsLong(Reminders.EVENT_ID))
            insertedMethod = values.getAsInteger(Reminders.METHOD)
            alarms.add(values.getAsInteger(Reminders.MINUTES))
            return ContentUris.withAppendedId(uri, alarms.size.toLong())
        }
    }

    private lateinit var provider: Provider
    private lateinit var store: CalendarEventStore
    private val args = JSONObject().put("event_id", "7")
    private fun preview() = store.handle("getCalendarEvent", args)

    @Before fun setUp() {
        provider = Robolectric.buildContentProvider(Provider::class.java).create(CalendarContract.AUTHORITY).get()
        store = CalendarEventStore(RuntimeEnvironment.getApplication().contentResolver)
    }

    @Test fun remindersAreFetchedOnceForAllInstances() {
        provider.event[Events.RRULE] = "FREQ=DAILY"
        val items = store.query(Instances.CONTENT_URI, null, null, 2, ZoneOffset.UTC)
        assertEquals(2, items.length())
        assertEquals(1, provider.reminderQueries)
        assertTrue(items.getJSONObject(0).getBoolean("recurring"))
        assertEquals("[10]", items.getJSONObject(1).getJSONArray("reminders").toString())
        assertEquals("RECURRING_EVENT", JSONObject(preview()).getString("error"))
        provider.event.remove(Events.RRULE)
        provider.event[Events.ORIGINAL_ID] = 3L
        assertEquals("RECURRING_EVENT", JSONObject(preview()).getString("error"))
        assertEquals(0, provider.batches)
    }

    @Test fun partialEditLeavesUnspecifiedFieldsAndAlarmsIntact() {
        args.put("expected", preview()).put("changes", JSONObject().put("title", "Edited"))
        assertTrue(JSONObject(store.handle("updateCalendarEvent", args)).getBoolean("success"))
        assertEquals(setOf(Events.TITLE), provider.updated!!.keySet())
        assertEquals("Edited", provider.updated!!.getAsString(Events.TITLE))
        assertEquals(listOf(10), provider.alarms)
    }

    @Test fun allDayDatesUseUtcAndReminderReplacementIsBatched() {
        val patch = JSONObject().put("all_day", true).put("start", "2026-12-24").put("end", "2026-12-25")
            .put("reminders", JSONArray(listOf(20, 0)))
        args.put("expected", preview()).put("changes", patch)
        store.handle("updateCalendarEvent", args)
        assertEquals(1, provider.batches)
        assertEquals(Instant.parse("2026-12-24T00:00:00Z").toEpochMilli(), provider.updated!!.getAsLong(Events.DTSTART))
        assertEquals("UTC", provider.updated!!.getAsString(Events.EVENT_TIMEZONE))
        assertEquals(listOf(20, 0), provider.alarms)
        args.put("expected", preview()).put("changes", JSONObject().put("reminders", JSONArray()))
        store.handle("updateCalendarEvent", args)
        assertTrue(provider.alarms.isEmpty())
    }

    @Test fun deleteRequiresCurrentSnapshotOfWritableSingleEvent() {
        args.put("expected", preview())
        provider.event[Events.TITLE] = "Other"
        assertEquals("EVENT_CHANGED", JSONObject(store.handle("deleteCalendarEvent", args)).getString("error"))
        provider.event[Events.CALENDAR_ACCESS_LEVEL] = Calendars.CAL_ACCESS_READ
        assertEquals("READ_ONLY", JSONObject(preview()).getString("error"))
        assertEquals(0, provider.batches)
        provider.event[Events.CALENDAR_ACCESS_LEVEL] = Calendars.CAL_ACCESS_OWNER
        args.put("expected", preview())
        assertTrue(JSONObject(store.handle("deleteCalendarEvent", args)).getBoolean("success"))
        assertTrue(provider.deleted)
        assertEquals("EVENT_NOT_FOUND", JSONObject(preview()).getString("error"))
    }

    @Test fun syncTurningAnEventIntoASeriesCannotDeleteItDuringCommit() {
        args.put("expected", preview())
        provider.beforeBatch = { provider.event[Events.RRULE] = "FREQ=WEEKLY" }
        assertEquals("CALENDAR_WRITE_FAILED", JSONObject(store.handle("deleteCalendarEvent", args)).getString("error"))
        assertFalse(provider.deleted)
    }

    @Test fun accountLimitsRejectTheWholeEditAndRespectDefaultMethod() {
        provider.event[Events.MAX_REMINDERS] = 1
        provider.event[Events.ALLOWED_REMINDERS] = "0"
        val patch = JSONObject().put("title", "Edited").put("reminders", JSONArray(listOf(30, 0)))
        args.put("expected", preview()).put("changes", patch)
        assertEquals("UNSUPPORTED_REMINDERS", JSONObject(store.handle("updateCalendarEvent", args)).getString("error"))
        assertEquals(0, provider.batches)
        assertEquals(listOf(10), provider.alarms)
        patch.put("reminders", JSONArray(listOf(30)))
        assertTrue(JSONObject(store.handle("updateCalendarEvent", args)).getBoolean("success"))
        assertEquals(Reminders.METHOD_DEFAULT, provider.insertedMethod)
        assertEquals(listOf(30), provider.alarms)
    }
}
