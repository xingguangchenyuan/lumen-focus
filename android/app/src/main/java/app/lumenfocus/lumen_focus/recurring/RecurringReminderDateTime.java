package app.lumenfocus.lumen_focus.recurring;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.time.format.DateTimeParseException;

/** Parses recurring template times written as local civil time or legacy UTC. */
final class RecurringReminderDateTime {
    private RecurringReminderDateTime() { }

    static ZonedDateTime parse(String value, ZoneId zone) {
        try {
            return LocalDateTime.parse(value).atZone(zone);
        } catch (DateTimeParseException ignored) {
            return Instant.parse(value).atZone(zone);
        }
    }
}
