# Reference deployment capture

This folder is a **reference capture of a real Ubuntu 20.04 VM** where `../Yoga_Installation.sh` was actually run, used to validate that the installer's templates match what a working deployment looks like on disk, and to document the real post-install `/etc` state for anyone debugging a divergent deployment.

## What is here

| Path | Content |
|---|---|
| `Vagrantfile`, `provision.sh` | Reconstruct an equivalent VM from scratch with Vagrant + the recorded package set (see below). |
| `etc/` | A full copy of the VM's `/etc` after installation, **with every credential redacted** (see next section). |
| `pacchetti_installati.txt`, `pacchetti_espliciti_apt.txt` | Full and explicitly-installed `apt` package lists, for an exact rebuild. |
| `etc_os-release`, `info.xml` | OS identification and original VM metadata (from the `.ova` export). |
| `esplora.txt` | A filesystem tree snapshot taken at capture time. |

## What is deliberately NOT here

The original capture (`essenziali.tar.gz`, kept only on the author's local archive, not published) also contained:

- `var_lib_mysql.tar.gz` — a full MariaDB data directory dump (Keystone/Nova/Neutron/Glance/Placement databases: real, if lab-scale, service and project rows). Database dumps are operational state, not reproducibility material, and are never suitable for a public repository.
- `home.tar.gz` — the VM user's home directory (shell history, dotfiles). Not reviewed for personal content, so not published.
- `var_log_apt.tar.gz`, `var_spool_cron.tar.gz`, `root.tar.gz`, `opt.tar.gz`, `srv.tar.gz`, `usr_local.tar.gz`, `var_www.tar.gz` — empty or log-only on this VM; no reproducibility value.

Anyone with a legitimate need for the full capture (e.g. restoring this exact lab instance) can ask the author for the local archive; its SHA-256 is recorded below for integrity verification.

## Credential redaction

Every file under `etc/` was scanned and automatically redacted before being committed:

- Any `key = value` / `key: value` pair whose key matched `password`, `secret`, `token`, `*_key`, `jwt_secret`, `client_secret`, `api_secret`, `bind_credentials` (case-insensitive) had its value replaced with the literal `REDACTED`.
- Any `scheme://user:password@host` connection string (MariaDB/RabbitMQ URLs in `nova.conf`, `neutron.conf`, `keystone.conf`, `placement.conf`) had the password component replaced with `REDACTED`.

95 values were redacted in this capture. **The passwords that were here are lab/test-only defaults from `../Yoga_Installation.sh` (see its own security notes in the main README) — never values used on any production or externally reachable system.**

## Provenance

| | |
|---|---|
| Source VM | `OpenStack Yoga.ova` (UNIME_corsi_e_progetti) |
| Captured | 2026-12 (VM essentials extraction pipeline) |
| Full local archive | `essenziali.tar.gz`, 30 MB, SHA-256 `229b4e07742518ab28e6ef2ca155f40549d89c302d2a025434032f4394a6df36` |
