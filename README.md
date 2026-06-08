# Claude Code Menubar

A lightweight native macOS menu bar app that shows the status of active [Claude Code](https://claude.ai/code) sessions in real time.

## How it works

The app watches `~/.claude/sessions/` for changes using FSEvents. The menu bar icon updates instantly when a session changes state.

### Icons

| Icon | Meaning |
|------|---------|
| ⚪️ | Idle (or no active sessions) |
| 🔵 | Busy |
| 🟡 | Waiting for your input |

One icon is shown per active session. For example, `🔵 🟡` means one session is busy and one needs attention.

## Requirements

- macOS 13 or later
- Swift 5.9+ (comes with Xcode or the Xcode Command Line Tools)

## Run

```bash
git clone <repo>
cd claude-code-menubar
swift run
```

The app runs in the background with no dock icon. To stop it, click the menu bar icon and choose **Quit**.

## Build a release binary

```bash
swift build -c release
# Binary is at .build/release/ClaudeMenuBar
```

You can copy the binary anywhere and launch it at login via **System Settings → General → Login Items**.
