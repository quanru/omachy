# Working on Omarchy Setup

- Track only portable configuration, source, patches and documentation. Exclude credentials, personal backups, runtime data, models and generated installers.
- Use English by default. Update README.md and README.zh-CN.md together.
- Inspect install.py and desktop.py for file destinations. Keep pack.py's source list in sync. Keep the bundled OMacKey revision and license together.
- Preserve global Ctrl+H/J/K/L navigation above all editing shortcuts, including in terminals. Keep Pinyin composition safe and Ctrl+W whitespace-aware.
- Run ./setup --check and ./setup --rehearse. For packaging changes, run python3 -B pack.py dist and bash dist/Omarchy-Keys.sh --rehearse.
- Only apply or restore live desktop settings on explicit request. Record the backup path and verify the live session using the README. Never send personal text to translation services during tests.

## Maintenance workflow

- Read skills/omarchy-setup/SKILL.md. Start with ./setup --doctor --json and parse stdout on status 1. Consult features.yaml for verification steps. Keep the catalog in JSON-compatible YAML 1.2.
- Preview desktop imports with ./setup --sync --json. Inspect one file locally and confirm the intended direction before applying its review digest. Check git diff after import. Keep generated settings and credentials out of the sync allowlist.
- Run python3 -B -m unittest discover -s tests for diagnostic and sync changes.
- Keep module IDs consistent between features.yaml, Lua and installation logic. Verify enabled, disabled and restored states. Never commit the local disabled list.

## Source of truth

Maintain feature IDs, action defaults, options and bilingual labels in features.yaml. Reuse the settings model for CLI and panel changes. Run ./maintain and inspect ./setup --audit --json before handoff. Distinguish Git changes, desktop drift and bundle mismatches.
