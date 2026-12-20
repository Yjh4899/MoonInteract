# Changelog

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
