# Bitfall

Bitfall fills your terminal with falling green `0`s and `1`s. Each column starts at a different position and gets its own speed, trail length, and pattern. The animation adapts when you resize the window.

## Run

Use an ANSI-compatible terminal with alternate-screen support on macOS or Linux and Bash 3.2 or later. The streaming command requires `curl` and an internet connection.

```bash
curl -fsSL https://raw.githubusercontent.com/Abinsanth/bitfall/main/bitfall.sh | bash
```

Press **Esc** or **Ctrl+C** to exit without pressing Enter. Bitfall uses the alternate screen and restores your terminal settings and cursor on exit. It runs locally, with no installation, telemetry, or network requests from the script.

## Inspect before running

Piping a URL into Bash executes whatever the server returns. If you prefer to review the script first, download a copy, read it, then run that same file.

```bash
curl -fsSLo bitfall.sh https://raw.githubusercontent.com/Abinsanth/bitfall/main/bitfall.sh
less bitfall.sh
bash bitfall.sh
```
