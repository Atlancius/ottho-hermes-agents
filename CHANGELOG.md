# Changelog

## 2026-12-14

- FIX: agent-mail 1.1.0 : mail events pass Hermes 1.0 admission (no event metadata), tools shown directly to the model (tool search off), Telegram notifications restored under the multiplexed gateway (own profile secrets, platform home channel, deferred turns), plugin code reloaded after a kit update, `folders` aware of the `INBOX.` prefix, published plugin API only, `hermes plugins validate` clean.
- FIX: all agents 1.1.0 : toolset allowlist enforced and verified (Hermes 1.0 default plugins and new toolsets cut), agent SOUL.md written on a new profile, secrets applied without restarting the whole cell, real platform state in `test` and `status`, deny list proof, Hermes Python found on official, Hostinger and native installs.
- TEST: offline Hermes 1.0 tests and an end-to-end bench without real accounts (Dovecot test server, fake model, fake Telegram).

## 2026-11-17

- FEATURE: Add agent-mail 1.0.0 (IMAP IDLE triage, stars, reply drafts, Telegram notices, dictated facts, Markdown knowledge, shadow and live modes, masked IMAP entry tested before saving).
- FEATURE: Add agent-updates 1.0.0 (daily read-only collection of apt, security, reboot, Docker and Hermes versions; daily monitor task and Monday review on Telegram).
- FEATURE: Add agent-securite 1.0.0 (hourly read-only posture collection, known SSH sources, hourly monitor task and Monday review on Telegram).
- FEATURE: Add shared kit (Docker or native target detection, profile created or completed, mandatory guardrails, backup before every change, masked logs).
