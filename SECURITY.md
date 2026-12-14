# Security

## Reporting a problem

Please **don't** open a public issue for a security problem. Instead, use GitHub's private reporting: go to the [Security tab](https://github.com/satheez/viralmark/security) and choose **Report a vulnerability**.

Include what you found, how to reproduce it, and which version of Viralmark and macOS you used.

## What Viralmark does and doesn't do

An input method sees what you type, so this matters:

- It makes no network connections: no accounts, analytics or update checks.
- macOS does not send typing in password fields (secure text fields) to input methods, so Viralmark never sees passwords.
- It keeps what it learns (words you use, and which word you type after which) in `~/Library/Application Support/Viralmark/learned-en.json` and `learned-ta.json`. Numbers, email addresses and very long strings are not learned. You can clear the files from Settings, or delete them.
- It installs only into `~/Library/Input Methods/ViralmarkInput.app`, and its own files into `~/Library/Application Support/Viralmark`.
- It never asks for your password.

## Supported versions

Security fixes go into the latest release.
