# Security

Only the latest release and the current `main` get fixes.

## Report a problem

Please [report it in private](https://github.com/nilsbtr/lift-flow/security/advisories/new) and not in an issue. Say what an attacker could do and how to reproduce it. This is a hobby project, so an answer can take a few days. You will be named in the advisory if you like.

## What matters most here

- **Training data.** It stays on the device. The app has no server and does not ask for access to the internet.
- **Imported backups.** They can come from anywhere and must never do more than replace the data in the app.
- **The app lock.** It hides the app from somebody who holds the unlocked phone. It does not encrypt the database.
- **The build.** Workflows, packages and the key that signs releases.

Not in scope: rooted devices, and backup files that somebody shared on purpose.
