# Privacy

MenubarWindows reads your windows to draw tabs. Everything stays on your Mac, with one exception you start yourself.

## What the app reads

- Window titles, app names, positions and focus, through the macOS Accessibility API. They are used to draw the strip and are never written to disk or sent anywhere.
- Your settings, in the app's macOS defaults. Custom tab names last until the app quits.

## What the app sends

Nothing, unless you open **Report a problem** and press **Send**. There is no analytics, no crash upload, no update ping and no background network call.

The report has only these fields, and **Show what is sent** prints them exactly as they will be posted:

| Field | Content |
| --- | --- |
| `subject` | The first line of what you typed, up to 120 characters. |
| `body` | What you typed, up to 4000 characters. |
| `email` | Only if you typed one, so the owner can reply. |
| `severity` | Always `low`. |
| `context` | Only if **Include diagnostics** is on: one line with the app version, macOS version, chip type, whether Accessibility is on, how many windows were read, and per display whether it is on, has a notch and how many windows it holds. |

The diagnostics line has **no window titles, no app names and no display names**. It is built from counts and fixed words, and a test checks it.

The report goes by HTTPS to the owner's support desk. The address and the access key are written into the app at build time and are not in the source repository. A build without them has no Send button: you can copy the report, or open a GitHub issue. The GitHub issue address carries the text and the diagnostics line but never your email, and your browser opens only when you click that button.

## What the owner sees

The report text, your email if you gave one, the time, and the diagnostics line. The support desk limits how many reports one Mac can send.

## Your choices

- Leave **Include diagnostics** off to send only your text.
- Leave the email empty to stay anonymous.
- Do not press Send. Closing the window discards what you typed.
- **Copy diagnostics** in the Diagnostics window and `--diagnose` print the same line locally and send nothing.

## Known limit

The access key is inside the app bundle, so anyone who unpacks the app can read it. It only allows sending low-severity reports, and the support desk rate-limits it. Treat it as a way to keep casual spam out, not as a secret.
