# usage-statistics Specification

## Purpose

Defines the usage figures shown on the Dashboard, the Statistics screen and the menu bar window: what they count, the periods, the time-saved estimate and how numbers are formatted.

## Requirements

### Requirement: Statistics come from statistics records
Every figure on the Dashboard, the Statistics screen and the menu bar SHALL be computed from the statistics records described in `history-storage`, not from the History list, except the recent-transcript lists and the Dashboard's "<n> total transcriptions" link. Figures SHALL be recomputed when history changes, when the day changes and when the time zone changes.

#### Scenario: After deleting a transcript
- **WHEN** the user deletes a 100-word transcript from History
- **THEN** total words on the Dashboard do not go down

### Requirement: Time saved
Time saved SHALL assume typing at 40 words per minute: total words divided by 40, rounded down to whole minutes.

#### Scenario: 1,000 words
- **WHEN** the statistics hold 1,000 words in total
- **THEN** time saved is 25 minutes

### Requirement: Dashboard greeting
The Dashboard SHALL greet the user by the hour: "Good morning," from 6 to 11, "Good afternoon," from 12 to 16, "Good evening," from 17 to 21, and "Welcome back," otherwise.

#### Scenario: Greeting at 13:00
- **WHEN** the Dashboard is shown at 13:00
- **THEN** it says "Good afternoon,"

### Requirement: Dashboard figures
The Dashboard SHALL show total words with "words transcribed", "Saving you <n> minutes of typing time" when time saved is above 0, and 4 figures: "Transcriptions today", "Total transcriptions", "Time saved typing" as "<n>m", and "Avg words per note" as total words divided by count, rounded down, or 0.

#### Scenario: Average words
- **WHEN** the statistics hold 3 transcriptions with 100 words in total
- **THEN** "Avg words per note" is 33

### Requirement: Dashboard week chart
A "This week" chart SHALL show transcriptions per day for the last 7 days including today, labelled with 3-letter day names. It SHALL show "<n> transcriptions" and, when n is above 0, "Most active: <day>".

#### Scenario: Quiet week
- **WHEN** there were no transcriptions in the last 7 days
- **THEN** the chart reads "0 transcriptions" with no "Most active" label

### Requirement: Dashboard recent transcripts
The Dashboard SHALL list the 5 newest transcripts with up to 3 lines of text, a relative time ("just now", "<n>m ago", "<n>h ago" or "<n>d ago"), the word count, the duration ("<n>s" or "<m>m <s>s") and a "Copy" button that shows "Copied" for 1.5 seconds. A transcript with a recording SHALL also show a "Play" button, which does nothing.

#### Scenario: Copy on the Dashboard
- **WHEN** the user clicks "Copy" on a recent transcript
- **THEN** its text is on the clipboard and the button reads "Copied" for 1.5 seconds

### Requirement: Dashboard history link
With transcripts present it SHALL show "<n> total transcriptions" from the History list and "View all", which opens History. With none it SHALL show "No transcriptions yet" and "Use your recording shortcut to start dictating".

#### Scenario: View all
- **WHEN** the user clicks "View all"
- **THEN** the History screen opens

### Requirement: Statistics periods
The Statistics screen SHALL offer "Week", "Month" and "Year", with Week first. Each period SHALL be a rolling window of 7, 30 or 365 days ending today, counting from the start of each day in the user's calendar. Week and Month SHALL chart words per day, with every day in the window present even when empty; Year SHALL chart words per calendar month.

#### Scenario: Week across a daylight-saving change
- **WHEN** the clocks changed during the last 7 days
- **THEN** the Week window still includes all of its first day

### Requirement: Statistics figures
The Statistics screen SHALL show "<n> words this week", "this month" or "this year", and 4 cards: "Total Words", "Daily Average" (words divided by the number of chart bars, rounded down), "Best Day" (the largest bar) and "Transcriptions". It SHALL also show "Avg. words per note", "Most active day" (the date of the largest bar, or "N/A" when all are 0) and "Total duration".

#### Scenario: Empty week
- **WHEN** there were no transcriptions in the last 7 days and Week is selected
- **THEN** "Most active day" reads "N/A" and "Total Words" is 0

### Requirement: Year period figures
In the Year period each bar SHALL be a calendar month, so "Daily Average" is per month, "Best Day" is the best month, and "Most active day" shows that month's first day, for example "Mar 1".

#### Scenario: Year view
- **WHEN** Year is selected and March had the most words
- **THEN** "Most active day" reads "Mar 1"

### Requirement: Statistics duration format
Durations SHALL read "<n>s" under 60 seconds, then "<h>h <m>m" or "<m>m". A dictation still recording SHALL NOT count towards the total duration.

#### Scenario: Duration format
- **WHEN** the week's recordings total 3,900 seconds
- **THEN** total duration reads "1h 5m"

### Requirement: Menu bar summary
The menu bar window SHALL show "Ready when you are" when there are no statistics, otherwise "<n> transcript(s) today • <words> words total". It SHALL show the cards "Today", "Total", "Words" and "Saved". Words SHALL be abbreviated with "K" from 1,000 and "M" from 1,000,000 to one decimal place, dropping ".0". Saved SHALL read "<n>m" under 60 minutes, otherwise hours to one decimal place with "h", dropping ".0".

#### Scenario: Abbreviated words
- **WHEN** the statistics hold 12,000 words
- **THEN** the menu bar shows "12K" words and "5h" saved
