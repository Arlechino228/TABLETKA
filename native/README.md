# TABLETKA for Windows

The Windows package uses this directory for the main application. Build from the repository root with packaging/windows/build.ps1 for the signed update client, the existing update helper and the Inno Setup and Portable packages. The standalone build.cmd uses an MSVC x64 Qt kit in QTDIR and does not include the installer or update client. Start it with run.cmd.

## 1.2.0-dev.6 — Windows Development

- Native Windows island with adaptive animations, audio session filtering, character previews and resource diagnostics.
- Weather separates daytime highs from the following night's lows. Calendar supports local notes and one-time, daily or weekly reminders.
- Enable Application notifications in Behaviour. Telegram Desktop must use native Windows notifications.
- Manage sign-in startup in General. Setup preselects it for new installations. Updates preserve the existing startup choice.
- This preview uses a new settings profile. Older settings and notes are not migrated. Clipboard history, Smart Auto-Hide and vendor-specific hardware controls are not included. Keep a backup of your existing data if you need those features.

The current and previous interfaces use different profiles. The native interface stores preferences and calendar notes locally under HKCU/Software/TabletkaNative/TABLETKA. Reminder alerts require a running process. Overdue reminders are checked at launch and resume. The privacy options in Widgets control previews and Do Not Disturb.

Use Ctrl+Alt+T to recover Settings. Setup and Portable use the same per-user Run entry. Only the executable it points to starts when you sign in.
