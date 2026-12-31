---
name: omarchy-setup
description: Install, diagnose, sync or maintain the Omarchy Setup desktop configuration. Use for its shortcuts, Vim navigation, window layouts, hot corners, switcher, OCR and gestures.
---

# Omarchy Setup

Find the checkout containing this skill under `skills/omarchy-setup` (resolve symlinks first), or use the user's checkout. Read AGENTS.md there.

## Personal Pinyin data

Use `./setup --pinyin --help` for the separate Pinyin flow. Preview first. Never include words, mail addresses, history or snapshots in repository changes or logs. Prefer a private snapshot to preserve local pins. Verify comma and period with and without candidates.

## Inspect

- Run `./setup --doctor --json`. Parse stdout even on exit 1. Distinguish missing dependencies, potential collisions, Vim issues, drift and incomplete checks. A null result means unknown. A duplicate consuming binding can be context-dependent.
- Read features.yaml as JSON. Use each feature's files and verify fields to locate its implementation and plan a behavior check. Check the active app and submap before changing competing bindings.
- Preserve Ctrl+H/J/K/L as global repeating arrows, including during composition and in terminals. Keep Ctrl+W whitespace-aware. Command+Backspace cancels Pinyin first.

Use `./setup --diff` locally for portable text differences. Check `unbound` for missing global shortcuts. Ctrl+C is focus-dependent. Use `--install` when dependency installation is requested, and `--update` for guarded updates from the current checkout. On a requested uninstall, `--uninstall` restores the managed baseline and leaves older customizations and packages in place.

## Settings panel and preferences

Use `./setup --ui` to open the interactive panel. For requested settings changes read `./setup --settings`, use the original key IDs from defaults, and preview `./setup --configure JSON --base BASE`. Inspect all affected files, including pending checkout changes. Apply an authorized change by repeating the same command with `--apply REVIEW`. Do not edit the local preferences file directly. Re-read settings and run doctor after applying.

## Feature switches

Use `./setup --list --json` to get configured IDs and verification steps. Preview with `./setup --disable hot-corners --check`. A requested `--enable` or `--disable` accepts multiple IDs and applies all pending guarded checkout updates. Inspect the preview first. Prefer switches to editing bindings. Leave Vim navigation on unless explicitly asked to disable it. Verify the result with the list, doctor and the relevant behavior check. Keep the machine-local disabled list out of Git.

## Choose the direction

- **Desktop to checkout** — Use `./setup --sync --json` for a read-only preview. For a requested import, inspect the selected file locally against its repository version. Do not expose secrets, discard repository-only improvements or import generated settings. If the user has authorized that change, run `./setup --sync --only FILE --apply REVIEW` with the exact preview digest. Stop on stale or blocked files. Review the Git diff. Commit and push only as requested.
- **Checkout to desktop** — Edit portable sources and update both READMEs and the catalog. If adding files, update packaging and assess sync eligibility. Run `./setup --check` and `./setup --rehearse`. Review drift before applying. Run `./setup` only for a requested installation, and record the printed backup path.
- **Restore** — For a requested rollback use `./setup --restore BACKUP`, newest first. Preserve local edits if the guard refuses restoration.

Re-run diagnostics after changes. Separate rehearsal from live verification. Report remaining drift, unavailable checks and any untested interactions. Use disposable text for editing tests and avoid submitting text to external services.

## Keeping source and recovery in sync

- Start with `./setup --audit --json` in a checkout. Inspect catalog, bundle, Git and desktop separately. Read `--doctor --json` for runtime details. Compare any supplied installer with `--bundle PATH`. Never run an unknown installer for an audit.
- Use features.yaml for IDs, bilingual labels, shortcuts and choice groups. The GUI consumes the CLI model. Keep generated action-defaults and personal overrides out of sync. For a new action, implement the runtime handler and verify the behavior. Do not add a dedicated panel page for ordinary choices.
- Check both READMEs and the pack allowlist. Run `./maintain` after a source change, review the final audit even on exit 1 and report the bundle path and SHA-256. The audit can flag uncommitted work independently of test results. Preserve existing work and never auto-push.
- Preview pending desktop files with `./setup --configure '{}'`. For requested rollback preview `./setup --rollback` and re-use its review digest for the same backup. Never bypass an unexpected desktop edit.
- For legacy Pinyin use `--pinyin --legacy ORIGINAL --review-file PRIVATE_LIST` outside Git. Only uncomment confirmed mistakes. Preserve ambiguous English and manual pins. Never print candidate lists.
