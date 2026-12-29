# Changelog

## 0.1.17

- Reject regexes matching empty input before spawning a PTY. Keep a consuming match when a context-dependent zero-width candidate also matches.
- Resolve an incomplete SGR sequence at EOF when it exactly fills the scan budget. Preserve lookahead for the next wait.
- Accept a leading UTF-8 BOM, validate the type of `$schema` and support opt-in field checking via `check FILE --strict`.

## 0.1.16

- Add opt-in step traces for single scenarios and suites, with selected prompt alternatives.
- Distinguish failed steps from steps interrupted by the whole-scenario deadline.
- Verify trace output in JSON, JUnit failure details, and the standalone Linux archive.

## 0.1.15

- Publish a standalone Linux x86-64 CLI archive with examples, schema, licenses, and build metadata.
- Run the packaged binary outside the repository without relying on MoonBit in PATH.
- Verify the ten passing examples and the expected timeout from the extracted release archive.

## 0.1.14

- Configure the initial PTY dimensions and resize the session during a scenario.
- Verify that a real child observes the new dimensions after a window-change signal.
- Validate dimension bounds in the scenario schema, CLI, and session API.

## 0.1.13

- Send six common terminal keys from scenario files or the session API, without appending a newline.
- Verify Ctrl+D in canonical mode and each key byte in raw mode on Linux.
- Add key declarations to the scenario schema and reject conflicting send sources.

## 0.1.12

- Publish an editor-ready JSON Schema for the scenario format.
- Compare structural validation with CLI preflight across shipped examples and malformed inputs.
- Bound scenario reads to 1 MiB and return clear configuration errors for invalid UTF-8.

## 0.1.11

- Allow per-step prompt deadlines and raw byte scan limits in expect and expect_any.
- Keep the scenario deadline active across all operations and reject budget options on individual choices.
- Exercise long startup output and sustained unrelated output on real Linux PTYs.

## 0.1.10

- Add a reproducible benchmark for exact matching, regex captures, and SGR projection.
- Export per-sample timings and environment metadata as a CI artifact.

## 0.1.9

- Send private input from a named environment variable without storing its value in scenario files.
- Validate the input before starting a child and remove the variable from the child environment.
- Suppress terminal output tails in JSON and JUnit reports for scenarios that use private input.

## 0.1.8

- Optionally ignore ANSI SGR styling when matching exact prompts or byte regexes.
- Preserve raw byte offsets, unread terminal output, and diagnostic tails.
- Verify colored prompts on a real PTY and exercise split, incomplete, and oversized sequences.

## 0.1.7

- Save numbered regex captures under scenario variables and send them back in later steps.
- Check that variables have been assigned on every possible path before running a scenario.
- Validate capture replay, missing groups, and branch-dependent declarations in Linux CI.

## 0.1.6

- Configure child working directories relative to the input scenario file.
- Override child environment variables and optionally disable parent environment inheritance.
- Verify fixture lookup, file writes, and both environment inheritance modes on Linux.

## 0.1.5

- Export ordered suite results to JUnit XML while preserving the JSON report.
- Keep workflow artifacts for acceptance runs, with separate failure and invalid-input counts.
- Test XML escaping, output-tail suppression, and existing report protection on Linux.

## 0.1.4

- Run multiple scenario files in order with the suite command and emit a single JSON summary.
- Keep running after a failed or invalid case, and report each case with its path and exit code.
- Verify all-pass, mixed-result, unreadable-input, and argument-limit behavior in Ubuntu CI.

## 0.1.3

- Drain pending PTY output during the final exit step so verbose children can finish.
- Bound the final drain with a configurable byte limit and retain only a short diagnostic tail.
- Verify large output, exit mismatch, and exact drain limits in Linux CI.

## 0.1.2

- Match exact prompt sets incrementally rather than repeatedly scanning the entire output window.
- Validate scenario files and compile prompt regexes before launching any child with the check command.
- Identify the step with an invalid declaration and exercise the validation command through Linux CI.

## 0.1.1

- Preserve bytes beyond the exact-prompt scan budget for subsequent waits.
- Report scenario-wide deadlines separately from per-step deadlines.
- Add a CLI flag to omit the terminal output tail from structured diagnostics.
- Verify PTY child cleanup on cancellation, regex suffix preservation, and diagnostics through Linux integration tests.
- Add a repository guide for reproducing the acceptance scenarios.

## 0.1.0

- Linux PTY sessions with exact and byte regex matching, captures, branching, and bounded diagnostics.
- JSON scenario runner with exit-code assertions and machine-readable reports.
- Examples for a setup wizard, SQLite, input retry, and timeout.
