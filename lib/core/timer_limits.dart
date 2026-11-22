/// Shared duration limits for the focus clock.
///
/// A single focus session may run for up to twelve hours, which keeps long
/// reading or writing blocks possible without inventing extra phases. Breaks
/// keep their original, deliberately short bounds.
const minTimerMinutes = 1;
const maxFocusMinutes = 12 * 60;
const maxShortBreakMinutes = 60;
const maxLongBreakMinutes = 120;
const maxTimerSeconds = maxFocusMinutes * 60;
