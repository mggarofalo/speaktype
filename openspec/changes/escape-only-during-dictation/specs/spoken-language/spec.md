## MODIFIED Requirements

### Requirement: Picker keyboard use
The picker's keyboard order SHALL be: the current language, the recent languages, "auto" if it is not current, then the rest. Up and Down SHALL move the highlight and stop at the ends, Return SHALL choose the highlighted language, and Escape SHALL close the popover when no dictation is running (see `dictation-session`). Typing SHALL clear the highlight.

#### Scenario: Down at the end
- **WHEN** the last language is highlighted and the user presses Down
- **THEN** the highlight stays on the last language

#### Scenario: Escape closes the popover
- **WHEN** no dictation is running and the user presses Escape in the open popover
- **THEN** the popover closes
