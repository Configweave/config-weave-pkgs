# config-weave-pkgs

Standard package library for Config Weave: Linux, Windows and SQL Server.

See the behaviour changes [after 0.5.0](#behaviour-changes-after-050)
and [in 0.5.0](#behaviour-changes-in-050) before upgrading.

This repository is meant to live next to `config-weave` and be vendored into
playbooks by copying or symlinking selected package directories. Run this
example from a playbook directory beside `config-weave-pkgs`.

```sh
mkdir -p ./pkgs
ln -s ../../config-weave-pkgs/pkgs/linux_files ./pkgs/linux_files
ln -s ../../config-weave-pkgs/pkgs/linux_facts ./pkgs/linux_facts
```

Config Weave v1 loads packages from a playbook's local `pkgs/` directory only,
so this repository intentionally does not require Config Weave loader changes.

Every package follows the same layout — Jarrah scripts have the `.jrh`
extension:

```
pkgs/<name>/
  package.wcl               # resource, gatherer and test declarations
  resources/<r>.jrh         # exports check() and apply()
  gatherers/<g>.jrh         # exports gather()
  tests/<t>.jrh             # optional verify() / scenario drivers
```

`weave.jrhi` and `jarrah.toml` in the repo root give the Jarrah LSP the exact
host API; regenerate them with `just jrhi` after a config-weave upgrade.

## Behaviour changes after 0.5.0

- **windows_powershell** — With `:tarball` and `:present`, `pwsh_installed`
  now refuses a non-symlink at `symlink` on first install and version changes
  as well as during link repair. It reports the path before downloading or
  changing anything.

## Behaviour changes in 0.5.0

**Upgrade config-weave to v0.13.0-alpha or newer on every machine before
updating the packages.** Older versions cannot read the new `.jrh` extension
for Jarrah scripts (formerly wscript). Some steps that used to report success
now fail if they cannot verify or apply the requested state.

### Do this after the upgrade

- **linux_network** — Add `nftables_saved` after your rules to keep the
  running ruleset across reboots.
- **linux_ssh** — Give each port its own `known_host` step. A bare `name`
  takes the port from the first matching host in `key`. With `ensure = :absent`
  and no key, it removes only port 22 entries. Use `[host]:2222` for port 2222.
- **linux_dnf and linux_zypper** — Changing `gpg_key` content removes the
  old file's keys from RPM before importing the new keys. To revoke a key
  replaced before this upgrade, use `ensure = :absent` with the old key as
  `content` and a separate `name` so you keep the current file.
- **linux_zypper** — Move repository logins to `username` and `password`.
  `repository` rejects passwords in `url`. With `username` set, remove any
  user name, fragment or `credentials=` option from the URL. If you ran
  zypper as root, check `/root/.zypp/credentials.cat` for old credentials
  ([zypp.conf](https://manpages.debian.org/testing/libzypp-config/zypp.conf.5.en.html)).
- **windows_installers, windows_updates, visual_studio and vsix** — Downloads,
  scripts and logs now go under `C:\Program Files\config-weave` or, without
  elevation, `%LOCALAPPDATA%\config-weave`. Expect fresh downloads when
  installers run again. Delete old msiexec logs in
  `C:\ProgramData\config-weave\installers\logs`. Keep the old MSIs while
  their products are installed.
- **Windows update schedules** — Registry timestamps replace the old files.
  Expect `windows_updates.updated`, `windows_packages.chocolatey_updated`
  and `windows_packages.winget_cache_updated` to run again. This also
  applies to `windows_powershell` steps `modules_updated` and `help_updated`
  on Windows unless you set `stamp_path`.

### Linux

- Across Linux packages, Git and Subversion, `check` warns and reports
  the step as unconfigured if an earlier step could supply a missing
  prerequisite. `apply` fails if it is still missing when needed.
- **linux_files and linux_kde** — Writes through file symlinks and edits
  to KDE configuration files normally replace the target. Other hard links
  keep the old content. A failed replacement leaves the old file or no file.
  Mount points can still require in-place writes. Special files such as
  named pipes are refused.
- **linux_files** — `file` and `template` preserve the symlink target's
  mode unless you set it. `line_in_file`, `block_in_file` and
  `file_substitution` run one at a time. Use `requires` to set their order.
- **linux_ssh, linux_kde and git** — On paths to user configuration files,
  symlinks owned by anyone except root or the account running config-weave
  must lead to a directory owned by the link owner. KDE and SSH reject links
  at the file itself. With `:present`, `authorized_key` and `known_host`
  also reject a symlink at `.ssh` in a home directory. SSH writes key and
  host files with ownership and mode set before replacement.
- **linux_accounts** — `sudoers_user` now maps `john.doe` to
  `/etc/sudoers.d/john^doe`. Migration fails if the old file is unreadable,
  contains a NUL byte or includes anything besides that user's single rule,
  comments and blank lines.
  `user` fails if `remove_home = true` leaves the home behind. It accepts
  `groups`, `groups_mode`, `comment`, `password_hash`, `expires`, `locked`
  and `create_home`.
- **linux_apt** — `cache_updated` fails on fetch errors. With no `version`
  and no real package in the index, an installed provider satisfies
  `:present`. Removing providers requires `remove_providers = true`.
  `package` and `hold` recognise names with the native architecture suffix.
- **linux_systemd** — Writing a masked `unit_file` fails. When content
  differs, a real file replaces any other link. Removing a unit file stops
  and disables the unit if it would disappear. A starting service no longer
  counts as stopped. The new `unit` manages all unit types and their masks.
- **linux_system** — `fstab_mount` matches swap by `spec`, so a different
  device adds an entry. `cron_job` supports BusyBox on Alpine and systemd-cron.
  Creating a job requires an installed scheduler. Removal still works without one.
- **linux_network** — `ufw_rule` compares IPv4 sources by network, treats
  `/32` as a single host and preserves IPv6 host bits.
- **git** — `checkout` refuses removal with unpushed commits, stashes or
  ignored files unless you set `force = true`. Global configuration steps
  report failures to create the home directory.

### Windows

- **windows_storage** — To clear a disk with any data partition outside
  `drive_letter`, `volume` needs both `allow_reformat = true` and
  `allow_clear_other_partitions = true`. This includes a single partition
  on a disk where the requested letter is free.
- **windows_network** — `firewall_rule` now compares program, service,
  remote port, local address and interface. It recognises equivalent IPv6
  addresses and treats all three profiles together as `:any`. An omitted
  limit when updating a rule causes an error without changes. Specify the
  limit to keep it or use `"any"` to clear it (`profile = :any` for profiles).
  A step that specifies a local or remote port other than `"any"` with a
  protocol other than TCP or UDP now fails instead of silently ignoring
  the port. The new `firewall_profile` manages profile settings.
- **windows_powershell** — With `:msi` or `:winget`, `pwsh_installed` picks
  the newest eligible release with an MSI for stable `"latest"` or a range.
  A matching installed version satisfies a range. Ranges respect `channel`,
  except that archive methods also accept explicitly requested prereleases.
  `:msi`, `:winget` and `:repo` reject exact versions from the wrong channel
  on install. `module` and `script_resource` check installed versions against
  ranges. When the installed version matches, `:tarball` repairs the `pwsh`
  link without reinstalling and refuses to replace a regular file or
  directory at `symlink`. On installation or a version change, v0.5.0-alpha
  replaced a regular file there and failed if it found a directory.
- **windows_iis** — Expired certificates no longer satisfy `:present`.
  Use `renew_before` with `subject` alone for early renewal. `binding` lets
  you set TLS flags and preserves unspecified flags. `central_certificate_store`
  restricts its registry state to SYSTEM and administrators.
- **windows_iis, windows_share and windows_powershell** — With `:absent`,
  IIS configuration, `share` and `psremoting` checks report read errors.
  A missing site directory still counts as an absent `web.config` element.
- **windows_updates** — `updated` retries for up to 30 minutes while another
  installation runs and reports `RebootRequired` if Windows needs a restart first.
- **windows_service** — A spaced hyphen before `.exe` is valid even before
  installation. Keep arguments in `arguments`, separate from `path`.
- **windows_domain** — `domain_member` locates a responding domain controller
  and uses the supplied credentials to check `ou_path` as a local administrator.

### SQL Server (mssql)

- `login` defaults to `check_policy = true` for SQL logins. By default,
  `sqlcmd` skips certificate validation only for local connections. Setting
  `trust_server_certificate = false` enforces validation even with go-sqlcmd
  and ODBC `sqlcmd` before version 18.
- Windows `instance` downloads of setup and go-sqlcmd must match
  `setup_sha256` or `tools_sha256` respectively, or carry a valid Microsoft
  signature when the hash is omitted.
- `sqlcmd` passes `$(...)` through to T-SQL without variable substitution.
- `instance` installs missing `sqlcmd` by default on Linux and Windows
  and adds missing engine features from `features` on Windows only.
  Adding features requires `setup_path`. With `config_file`, add missing
  features yourself.
- Incomplete engine or sub-feature installations now fail with recovery
  instructions unless `config_file` controls setup. Back up databases before
  uninstalling an engine. If setup succeeds without recording a requested
  sub-feature, the step fails and skips further attempts until the record changes.
- To add `POLYBASE` to an existing SQL Server 2022 engine, run as an
  administrator with `sysadmin` rights. The engine restarts afterwards.
  The step refuses SYSTEM for this addition and for a new 2022 installation
  with `POLYBASE` outside a domain.
- The next run retries failed restarts and starts SQL Server Agent if a
  restart left it stopped.
- `server_role`, `database_role` and `permission` manage roles and permissions.

### New packages

- **linux_certs** manages trusted CA certificates, private keys, certificate
  requests and certificates.
- **linux_storage** manages partitions, file systems, swap files and LVM.
- **windows_environment** manages environment variables and `PATH` entries.
- **windows_task** manages scheduled tasks and their folders.

## Packages

Removal is expressed with `ensure = :absent` on the same resource that
creates the thing — every install/remove resource takes an `ensure` param
(`:present`, the default, or `:absent`) instead of a separate `*_absent`
resource. `ensure` is a symbol, so it must be written `:absent`; the string
spelling `"absent"` is a validation error. Each resource's page lists the
legal values under **Symbol values**.

`config-weave check` checks every step before anything is applied, so a step can
meet a host where an earlier step has yet to make what it needs. The Linux
packages, `git` and `subversion` then report the step as not configured, with a
warning that names what is missing: the file or the user, the program, the
environment, the unit. `apply` checks each step after the steps it `requires`,
and there the same thing is an error.

### Version ranges

A `version` param that says which version of Windows software must be
installed takes a version range in the npm (node-semver) syntax, matched by
config-weave's [`version` module](https://github.com/Configweave/config-weave/blob/main/docs/manual/pages/reference/mod-version.wcl).
This covers `windows_installers.msi_package` and `exe_installer`,
`windows_packages.winget_package` and `chocolatey_package`,
`windows_powershell.pwsh_installed`, `vsix.extension` and
`mssql.reporting_services`.

| Range | Matches |
|---|---|
| `1.2.3`, `15.0.4490.9` | exactly that version (three or more parts); missing parts are 0 |
| `7`, `7.4`, `7.x`, `20.2.*` | any version with that prefix: `7.4` is any 7.4.x |
| `>=14.38`, `>1.2`, `<2`, `<=1.4.7` | comparisons |
| `>=14.38 <15` | both (space-separated AND) |
| `^7.5.0`, `~20.2.1` | same major (`<8`), same minor (`<20.3`) |
| `1.2.3 - 2.3.4` | inclusive range |
| `^6 \|\| ^7` | either |
| empty or `*` | any installed version |

Versions compare part by part as integers with any number of parts
(`14.9 < 14.38`), a leading `v` is accepted (`v14.38.33130.00`), and a
pre-release such as `7.6.0-preview.3` matches only a range that names a
pre-release. An installed version spelled exactly like the param always
matches. `check` reports the step converged when the installed version
satisfies the range; an installed version that is not a version at all is
an error naming where it was read. When the range is not one exact version,
the resources that install from a feed (`winget_package`,
`chocolatey_package`, `pwsh_installed`, Marketplace `vsix.extension`)
install the newest version the feed offers that satisfies it, and an error
lists the newest available when none does; the installer resources
(`msi_package`, `exe_installer`, `reporting_services`, a `vsix` file) run
what `path` or `setup_path` names, and the re-check after `apply` fails the
step if it left a version outside the range.

**Migrating:** a one- or two-part pin is now a prefix, so `version = "7.4"`
accepts any 7.4.x build, where it used to match only 7.4 itself (or
7.4.0). Write `7.4.0` to keep an exact pin.

The Linux package managers (`linux_apt`, `linux_dnf`, `linux_zypper`) keep
`version` an exact pin, because distro versions follow their own ordering
rules (epochs, `~`, `-release`); a value that reads as a range is an error.

- `linux_facts`: Linux OS, init system, services, mounts, network and getent (passwd, group, hosts) facts.
- `linux_files`: files (exact content or URL-fetched), single lines,
  blocks and regex substitutions in text files, directories, symlinks/hard
  links, archives and modes.
- `linux_packages`: the package-manager detection gatherer.
- `linux_apt` / `linux_dnf` / `linux_pacman` / `linux_apk` / `linux_zypper`:
  one package per package manager — install, cache refresh and, where the
  manager supports them, repositories, keys and holds (`linux_pacman` also
  installs AUR packages via yay/paru).
- `linux_flatpak`: Flatpak apps, runtimes and remotes per installation, and
  `updated`, which upgrades every installed app rather than refreshing a
  cache. See [Package managers](#package-managers).
- `linux_systemd` / `linux_openrc` / `linux_runit` / `linux_sysvinit`: one
  `service` resource per init system covering the service script/unit, boot
  enablement and running state, with `ensure = :absent` removing the service
  outright (systemd also has `unit` for timers, sockets, mounts and every
  other unit type, with masking, and `unit_file` for the file alone).
- `linux_accounts`: users, groups and per-user sudo rules.
- `linux_ssh`: authorized keys, known hosts and ssh/sshd config drop-ins.
- `linux_certs`: trusted CA certificates in the system trust store, and
  private keys, certificate requests and certificates.
- `git`: global and system git config — typed resources per section (`user`,
  `core`, `commit`, `push`, `pull`, `fetch`, `merge`, `diff`, `rebase`, `init`,
  `status`, `log`, `color`), plus `alias`, `safe_directory` and `config_entry`
  for anything else. Shells out to `git config`, so the target needs git
  installed: without it, check reports not configured and apply fails.
  `checkout` clones and updates a working tree at a branch, tag or commit, and
  removes it with `ensure = :absent` (Linux).
- `subversion`: `checkout` checks out and updates a Subversion working copy
  at HEAD or a pinned revision, and removes it with `ensure = :absent`
  (Linux; needs svn installed).
- `linux_system`: sysctl, hostname, timezone, locales, cron and fstab.
- `linux_network`: hosts entries, firewalld/ufw rules and nftables
  tables/chains/rules, saved over a reboot.
- `linux_storage`: partitions, LVM volume groups and logical volumes, file
  systems and swap files on data disks.
- `linux_kde`: KDE Plasma KConfig entries.
- `linux_python`: Python distributions installed with pip, in an existing
  virtual environment or through a chosen pip.

Windows packages (`windows_installers`, `windows_packages`, `windows_features`,
`windows_registry`, `windows_updates`, `windows_domain`, `windows_sysprep`,
`windows_account`,
`windows_service`, `windows_network`, `windows_share`, `windows_files`,
`windows_storage`, `windows_environment`, `windows_task`,
`windows_defender`, `windows_iis`, `windows_powershell`) and the
cross-platform `mssql` package round out the library.
`visual_studio` installs Visual Studio itself and `vsix` installs
extensions into Visual Studio and VS Code.

### `linux_files`

Files, lines, blocks, regex substitutions, directories, links, archives and
modes. 9 resources and 2 gatherers:

- `file` — exact `content`, or fetched from `url`. Writes go to a new temp
  file beside the target, which gets its owner, group and mode before it is
  renamed into place, so other users cannot read content that `mode` closes
  to them, and a step that fails leaves the old file, or no file. The old
  file's owner, group and mode (those of the target, when `path` is a
  symlink) are kept unless `mode`/`owner`/`group` say otherwise. A symlink to
  something that is not a regular file is an error. Another hard link of the
  file keeps the old content. A download
  goes to a private directory `.<name>.cw-tmp` beside the target, is
  verified against `size` and `sha256` before it replaces anything, and a
  failed or short download is retried (`retries`, default 3), so an
  interrupted run never leaves a file that `check` accepts. `size` is
  checked first and costs nothing, so a large file with only `size` set is
  never hashed. Without either, a url is fetched once and never re-checked,
  so set one whenever the content matters. With no `mode`, `owner` or
  `group`, `check` runs no shell command.
- `template` — a Tera template rendered the same way as `file`; takes
  `ensure`.
- `line_in_file` — one literal `line` in a text file. `:present` keeps
  exactly one copy: it appends the line when missing and collapses duplicate
  matches to the first; `:absent` removes every match. Lines are compared
  whole and byte for byte (no regex, no trimming, and a line ending in CR
  does not match); an empty `line` or one holding CR or LF is an error.
  Other lines keep their content and order. A missing file is created
  (with its parent directories) when `create` is true, the default, and is
  an error when it is false; `:absent` never creates a file. Newline policy:
  a file that already holds the right lines is never rewritten, so a missing
  final newline alone is not drift; every write ends the file with a newline,
  and removing the only line leaves an empty file. Writes keep the file's
  owner, group and mode and go through a symlink at `path`. A file that is
  not valid UTF-8, or a directory at `path`, is an error, never rewritten.
  `line_in_file`, `block_in_file` and `file_substitution` steps run one at a
  time, so several can edit one file. Use `requires` when their order
  matters, and always between one of them and another resource on the same
  file, such as `file`, `template` or `permissions`.
- `block_in_file` — one managed `block` of lines between the marker lines
  `# BEGIN <marker_label>` and `# END <marker_label>` (`marker_label`
  defaults to `config-weave`). `:present` appends the block when the file
  has none and replaces only the lines between its own markers; `:absent`
  removes the block and both markers and needs no `block`. Text outside the
  block and blocks with other labels keep their bytes and order. Markers
  are whole lines compared byte for byte, so a marker with extra spaces or a
  trailing CR is ordinary text. Malformed markers are an error and leave the
  file untouched: a BEGIN without a later END, an END without an earlier
  BEGIN, or more than one BEGIN or END line for the label (nested or
  duplicate blocks). An empty `block` with `:present`, a `block` holding its
  own marker line, and an empty or multi-line `marker_label` are errors.
  `create` works as in `line_in_file`. Newline policy: one trailing newline
  of `block` is dropped, so `"a"` and `"a\n"` are the same block; a file
  that already holds the wanted state is never rewritten, so a missing final
  newline alone is not drift; every write ends the file with a newline, and
  removing a block that was the whole file leaves an empty file. Writes keep
  the file's owner, group and mode and go through a symlink at `path`. A
  file that is not valid UTF-8, or a directory at `path`, is an error. Several
  steps can edit one file, as for `line_in_file`.
- `file_substitution` — replaces every match of the regex `pattern` in an
  existing text file with `replacement`. Every byte outside a match is kept,
  the final-newline state included, and a file with no match is already
  configured. `pattern` uses Rust regex syntax on the whole file as one
  string: `^`/`$` match at its start and end and `.` does not match a
  newline unless inline flags say otherwise (`(?m)` line anchors, `(?s)` `.`
  matches newline, `(?i)` ignore case, `(?x)` verbose); no look-around or
  backreferences. In `replacement`, `$1` or `$name` expands a capture group;
  write `${1}` when letters, digits or `_` follow (`$1a` names group `1a`,
  which expands to nothing), and `$$` for a literal `$`. An empty
  `replacement` deletes the matched text. Fixed-point rule: when applying
  the substitution to its own output would change it again (`a` with `aa`,
  or a pattern that matches the empty string), the step is an error in
  `check` and in apply, and nothing is written; a stable substitution
  converges. There is no `ensure`: a substitution has no inverse. A missing
  file is an error at apply (`check` reports it as not configured, so a
  check-only run does not fail on a file an earlier step creates); a
  directory at `path`, a file that is not valid UTF-8, and an empty or
  invalid `pattern` are errors. Writes keep the file's owner, group and mode
  and go through a symlink at `path`, whose target keeps its owner, group
  and mode. Several steps can edit one file, as for `line_in_file`.
- `directory` — creates missing parents. `:absent` is recursive and refuses
  `/` and every top-level directory.
- `symlink` — symbolic or hard links. A dangling link at `path` is replaced,
  and a symlink may point at a target that does not exist yet.
- `archive_extracted` — extracts a local `.zip`/`.tar.gz` into `dest` and
  records the archive's SHA-256 in `dest/.config-weave-archive`, so a changed
  archive is extracted again. `owner`/`group`/`file_mode`/`dir_mode` apply to
  the whole tree; `:absent` deletes `dest`.
- `permissions` — owner, group and mode on an existing path (not recursive).
  A missing path is reported as not configured by `check` and is an error at
  apply.
- `path_stat` and `paths_matching` gatherers. `path_stat` describes the path
  itself and never follows a symlink; `mode` is the permission bits (420 for
  0644). `uid` and `gid` are the numeric owner and group of the path itself
  (a link's own owner, not its target's); a missing path has neither key.

Paths must be absolute and free of `..`. `mode` is 3 or 4 octal digits;
`owner` and `group` take a name or a numeric id. Every resource follows a
symlink at `path` for content and attributes, so `mode` on a symlinked path
changes the target.

### `linux_system`

Core system settings. 6 resources:

- `sysctl` — sets the value now and persists it in its own
  `/etc/sysctl.d/99-config-weave-<key>.conf`. Multi-value keys compare field
  by field. `:absent` deletes the drop-in and leaves the running value until
  the next boot. A key that the kernel does not have is reported as not
  configured by check, because a module or a network interface can bring it,
  and is an error in apply.
- `hostname` — `/etc/hostname` and the running hostname (RFC 1123 names).
- `timezone` — `/etc/localtime`, plus `/etc/timezone` where it exists. Uses
  `timedatectl` only when systemd is PID 1, and an unknown zone is an error.
- `locale` — enables the `/etc/locale.gen` line and runs `locale-gen` where
  that exists (Debian, Ubuntu, Arch), and uses `localedef` elsewhere (RHEL,
  Fedora: needs `glibc-locale-source` or a `glibc-langpack-*`). With
  neither tool, check reports not configured and apply fails. `:absent`
  comments the line out.
- `cron_job` needs `cron`, `crond` or `systemd-cron` when applying `:present`.
  It detects `systemd-cron` by its executable `systemd-crontab-generator`.
  Without any of these,
  check reports `not_configured` for a valid job so an earlier step can
  install cron. Apply fails if cron is still missing. Removal with `:absent`
  still deletes a stale `/etc/cron.d/<name>` file. Start the scheduler
  separately. Names must match `[A-Za-z0-9_-]+`. Debian cron, Cronie
  (`crond`) and systemd-cron use one `/etc/cron.d/<name>` file per job
  with a user field. With Debian cron, Cronie or systemd-cron 2.4.0 or later,
  escape a literal `%` as `\%`. Older systemd-cron versions, including the
  one on Debian 12, pass the command unchanged to the shell. Other standalone
  `cron` or `crond` programs must accept this format. dcron and fcron
  are unsupported.
  With only BusyBox cron (as on Alpine), the resource uses `crontab` to
  manage the line after `# config-weave: <name>` in the selected user's
  table. BusyBox passes the command unchanged to the shell. Use the same
  `user` (default `root`) for removal, including when moving a job to
  another user.
- `fstab_mount` — exactly one fstab entry per mount point, written through a
  temp file. With `mount = true` it also keeps the mount live: it creates the
  mount point, mounts it, remounts when the options change, and unmounts
  before `:absent` removes the entry. Swap entries have no mount point, so
  with `mountpoint = "none"` or `"swap"` (the two mean the same) `spec`
  identifies the entry, compared as text: `/dev/sdb2` and its `UUID=` are two
  entries. A step whose `spec` changes leaves the old entry in place; remove
  it with an `:absent` step. `:absent` without a `spec` removes every entry
  whose mount point is that word.

### `linux_facts`

OS facts as gatherers: `os_release` (with `/usr/lib/os-release` as
fallback), `init_system`, `network`, `services`, `mounts` and `getent`.
`init_system` reads PID 1, so a container whose PID 1 is an entrypoint
reports `:unknown`. `network.network_system` is a symbol (`:netplan`,
`:network_manager`, `:systemd_networkd`, `:wicked`, `:ifupdown`,
`:unknown`), and a daemon counts as running under any init system, not
only when systemd reports it. `services` includes installed unit files that
are not loaded, each with an `enabled` state.

`services` reads the first service manager present: systemd when
`systemctl` reaches it, else OpenRC (`/run/openrc` exists and `rc-status`
works), else runit (`runsv` supervises an entry of `/var/service`,
`/etc/service`, `/service` or `/run/runit/service`), else SysV (`/etc/init.d`
holds scripts and `service` exists), else none (`[]`). It does not use
`init_system`, so a container whose PID 1 is an entrypoint still reports its
services. Every entry is `{ name, active, sub, enabled }`; systemd's values
are unchanged. The other managers use systemd's `active` words, their own
`sub` word, and `enabled` = `enabled` or `disabled`:

| Manager | Source | active / sub | enabled |
|---|---|---|---|
| OpenRC | `rc-service <name> status` exit code | 0 `active`/`started`, 3 `inactive`/`stopped`, 4 `deactivating`/`stopping`, 8 `activating`/`starting`, 16 `inactive`/`inactive`, 32 `failed`/`crashed` | linked into any `/etc/runlevels/<runlevel>` |
| runit | `sv status` of the service-dir entry | `run` `active`/`run`, `down` `inactive`/`down`, `finish` `deactivating`/`finish`; a definition in `/etc/sv` or `/etc/runit/sv` that is not linked is `inactive`/`down` | linked into the service dir |
| SysV | the script's `status` verb (LSB codes) | 0 `active`/`running`, 1 or 2 `failed`/`dead`, 3 `inactive`/`stopped` | an `/etc/rc?.d/S??<name>` start link |

Installed but stopped services are listed. A service whose state command
fails or answers another code (a runit link that nothing supervises yet, a
SysV script whose missing `status` verb exits with a code other than 0 to
3) is left out, and the gather does not fail. Such a script that exits 1
reads as `failed`/`dead`, which is what LSB defines for that code.

`getent` reads the `passwd`, `group` or `hosts` database (`database`, a
symbol; `shadow` and `gshadow` are not offered) through `getent -- <database>
<key>`, for one `key` (a name or number) or, with `key = ""`, every entry. It
returns `database`, `key`, `found`, `count` and `entries`, one `{ fields }`
per record with the columns in database order: `passwd` and `group` split on
`:` and keep empty columns, `hosts` splits on whitespace and keeps aliases, and
one name can give several `hosts` entries. A key that is not found (exit 2) is
`found = false`, `count = 0`, `entries = []`. A key with a NUL, a line break or
a leading `-`, a missing `getent`, any other exit code and a malformed record
are errors, never an empty result. NSS may consult remote backends (LDAP,
SSSD, NIS, DNS), so the answer is what NSS returns, not only the local files.

### `linux_systemd`, `linux_openrc`, `linux_runit` and `linux_sysvinit`

One package per init system, each with a `service` resource of the same
shape: `name`, `ensure`, a body (`unit`, `script` or `run`) that is written
only when set, and `state` and `enabled`, both defaulting to `:unmanaged`.
The four behave the same way where their init systems allow it:

- `name` is a plain name. A `/`, whitespace, glob characters, or a leading
  `.` or `-` is an error in both check and apply.
- A missing exec bit on the script is drift and is restored with
  `chmod a+x` (OpenRC, runit and SysV).
- When the body changes and `state = :running`, a running service is
  restarted. systemd, OpenRC and runit also detect a service still running
  from an older file (the file is newer than the service's last start) and
  restart it. SysV has no start time to compare against, so it restarts
  only on the run that rewrote the script.
- `ensure = :absent` stops the service first, removes every trace of its
  enablement, and deletes the file. `state` and `enabled` are ignored.

Differences:

- `linux_systemd` needs systemd running as PID 1. Enablement is the unit
  file state `systemctl is-enabled` prints. Static, indirect, masked and
  transient units already satisfy `:disabled`. Enabling a static unit, or
  disabling a generated or alias unit, is an error. Enabling a masked or
  missing unit is one in apply, and not configured in check. `name` may end in
  `.service`. `:absent` deletes only the `/etc/systemd/system` copy: a
  vendor unit under `/usr/lib` is stopped and disabled but stays.
  `:stopped` and `:absent` also stop a service that is starting, reloading,
  stopping or waiting for an automatic restart. Writing a masked unit is an
  error, and any other link at the unit's path is replaced by a real file.
  `unit` does the same for every unit type. `name` carries the suffix
  (`backup.timer`), the body is `content`, and `masked` (`:masked`,
  `:unmasked`, `:unmanaged`) adds the mask. A mask alone does not stop a
  running service, and a unit with its file in `/etc/systemd/system` cannot be
  masked. A changed mount is unmounted and mounted again, a changed socket
  stops the service it triggers for the restart, and a changed target, slice
  or device is only reloaded.
  `unit_file` writes only the file, of any unit type or drop-in
  (`foo.service.d/x.conf`), takes `ensure`, and skips `daemon_reload` when
  systemd is not running. Its `:absent` first stops and disables the unit
  when no unit of that name is left without the file.
- `linux_openrc` reads `rc-service status` exit codes. A crashed service
  (32) is zapped, then started for `:running` or left stopped for
  `:stopped`. `enabled` manages one `runlevel` (default `default`).
  `:absent` removes the service from every runlevel.
- `linux_runit` links `sv_dir/<name>` into `service_dir`. A wrong link is
  replaced, and a real directory at the link path is an error. `:stopped`
  and `:running` also manage a `down` file, so the state holds across runsv
  restarts and reboots. `:running` needs the service linked. On an unlinked
  service, `:stopped` means the down file alone. `:absent` waits for runsv
  to exit before it deletes the definition.
- `linux_sysvinit` uses update-rc.d (Debian) or chkconfig (RHEL family).
  `:disabled` turns start links into kill links. `:enabled` errors when the
  script's LSB `Default-Start` is empty. `:absent` removes start and kill
  links, even when the script is already gone.
### `linux_accounts`

Local users, groups and per-user sudo rules. 3 resources:

- `user` — `uid`, primary `group` (name or gid), `home`, `shell`, `comment`,
  supplementary `groups`, `expires`, `password_hash` and `locked`, each
  compared only when set and reconciled on an existing user with `usermod`.
  A new `home` is moved there with `usermod -m`, unless the directory already
  exists: then it is adopted as it is and the old home is left in place.
  `create_home = false` creates no home directory and moves none. `system`
  only applies at creation; an existing account on the wrong side of
  `UID_MIN` is an error unless `uid` is set. `:absent` takes `remove_home`
  (`userdel -r`), and ends with an error when the account is deleted but
  `userdel` left the home directory in place. Check that directory before you
  remove it by hand, and keep a shared system directory such as `/usr/sbin`.
  - `groups` lists local groups by name or gid, and they must exist.
    `groups_mode = :additive` (the default) adds the user to them, and
    `:exact` also removes the user from every other supplementary group.
  - `password_hash` takes a crypt(3) hash, or `*` for an account that no
    password opens: write it as `secret("...")`. A plain password is refused.
    The hash goes to `chpasswd -e` on stdin, never on a command line.
  - `locked` locks or unlocks the password and does not stop an SSH key.
    `expires` (`YYYY-MM-DD` or `never`) with a past date closes the account.
    A new hash keeps an existing lock unless `locked = false` is set.
- `group` — `gid` is reconciled with `groupmod -g`, which does not re-own
  files carrying the old gid. `:absent` fails while the group is still a
  user's primary group, so remove the user first with `requires`.
- `sudoers_user` — one rule, `<user> ALL=(ALL:ALL) [NOPASSWD: ]<commands>`,
  in `/etc/sudoers.d/<user>`, owned by root with mode 0440. A dotted user
  (`john.doe`) gets `john^doe`, since sudo skips file names with a dot and
  no account name contains `^`: each user has a file of their own. Earlier
  versions used `john_doe`, also the file of the user `john_doe`. A step for
  `john.doe` finds its rule there by the name in it, and moves it to the new
  file or removes it. A `:present` step for `john_doe` moves that rule to
  `john^doe` before it writes its own, and an `:absent` step for `john_doe`
  leaves it alone. The old file is moved or removed only when it holds that
  one rule, for that user alone, and nothing else but comments and empty
  lines. When it holds more, such as a `Defaults` line, a rule of another user
  or a rule for several users, both check and apply end with an error that
  names the file, and nothing is changed: move everything else to another file
  by hand. A comment that is not UTF-8 hides no rule. A file that cannot be
  read, or that holds a NUL byte, is an error of the same kind.
  The rule is checked with `visudo -cf` under a name sudo ignores and only
  then renamed into place, so an invalid rule never goes live. `user` may be
  `%group`.

Only `/etc/passwd` and `/etc/group` are read: an LDAP or SSSD account of the
same name is not treated as local. Names are letters, digits, `_`, `.` and
`-`, not starting with `-` or `.`; `home` and `shell` are absolute paths;
`commands` is one non-empty line.

`user` and `group` run the tools of shadow-utils. Alpine has no `useradd`,
`usermod` or `groupadd`: a step that has to change something there fails with
exit 127 until the apk package `shadow` is installed, for example by a
`linux_apk.package` step that the `user` step `requires`. Only a step that
changes nothing but the `password_hash` of an existing user works without it,
because Alpine has `chpasswd -e`.

### `linux_ssh`

Keys, known hosts and ssh/sshd configuration. 4 resources:

- `authorized_key` — one key in a user's `~/.ssh/authorized_keys`. Lines match
  on key type and blob, so a line for the same key with other options or
  another comment is rewritten (`:present`) or removed (`:absent`). check also
  requires what sshd's StrictModes requires: `.ssh` 700 and the file 600, both
  owned by the user. A user that does not exist yet is reported as not
  configured by check and is an error in apply. A symlink at `authorized_keys`
  is an error, never read through or replaced, and so is one at `.ssh` when
  `:present`.
- `known_host` — one `known_hosts` entry, with `ensure`. `name` makes the
  step rotate keys of the same type and marker for one host and port.
  A bare `name` takes its port from the first matching host in `key`.
  With `:absent` and no `key`, a bare name removes only port 22 entries.
  Use `[host]:2222` to select port 2222 explicitly. The
  default file is in the passwd home of the user config-weave runs as, not
  `$HOME`. In a home, `.ssh` and the file belong to the home's owner. A
  symlink at the file is an error, never read through or replaced, and so is
  one at `.ssh` in a home when `:present`.
- `ssh_config_setting` — one `/etc/ssh/ssh_config.d` drop-in per key and
  `host` pattern.
- `sshd_config_setting` — one `/etc/ssh/sshd_config.d` drop-in per key. When
  sshd is installed, apply runs `sshd -t` and puts the old drop-in back if
  sshd rejects the new one. check compares the effective value from
  `sshd -T`, so a key set earlier by another file is an error, not a false
  converge. `reload = true` reloads a running sshd; otherwise the running
  daemon keeps its old settings until it is restarted.

Any other symlink on the way to `authorized_keys` or `known_hosts` that
belongs neither to root nor to the account config-weave runs as is followed
only when it leads to a directory of the link's own owner. Otherwise it is an
error.

Drop-ins are named `10-config-weave-…` so they sort ahead of
`50-cloud-init.conf` and other distribution drop-ins: ssh and sshd keep the
first value they read. Files left by older versions under the
`50-config-weave-…` name are removed when the step next applies. Both
drop-in resources need the distribution's `Include …/*.d/*.conf` line in
the main config, which Debian, Ubuntu and Fedora ship. Option keys are
letters and digits only, and line breaks in any value are rejected.

### `linux_certs`

The system trust store of Debian, Ubuntu, RHEL, Fedora, SUSE, Arch and
Alpine, and keys and certificates made on the host. 4 resources:

- `ca_certificate` — one CA certificate, given as PEM in `content`, that the
  system trusts, with `ensure`. It writes `<name>.crt` to the distribution's
  directory for local certificates and runs the distribution's own tool
  (`update-ca-certificates` or `update-ca-trust`). check also looks for the
  certificate in the generated bundle. A new `content` under the same `name`
  replaces the old certificate, which is then no longer trusted. `:absent`
  removes `<name>.crt`; a copy that the distribution ships stays trusted.
  When the file is gone already but the directory changed after the bundle was
  generated, `:absent` updates the store too, because the certificate can still
  be trusted. With `content` it does so only when the bundle has that
  certificate.
  `content` holds exactly one certificate, and a damaged one is an error.
  When the tool fails or leaves the certificate out, the old file is put back
  and the step fails.
- `private_key` — an unencrypted RSA, ECDSA or Ed25519 key, mode 0600 unless
  `mode` says otherwise, with `ensure`. A new key has its owner, group and mode
  before it gets its name. A key of another type or size is an error, unless
  `allow_replace = true` lets a new key take its place.
- `csr` — a certificate request for a key, with subject, `dns_names`,
  `ip_addresses`, usages and `ca`, with `ensure`. A changed key or parameter
  makes a new request.
- `certificate` — a certificate for a request, self-signed (`private_key`) or
  signed by a CA whose key is on the host (`ca_certificate` and
  `ca_private_key`), with `ensure`. It is replaced when it expires within
  `renew_before` (30 days by default), when the request or the issuer changes,
  or when its signature does not verify. An expired CA certificate is
  reported as not configured by check, because an earlier step can renew it,
  and is an error in apply. A new certificate ends no later than its CA: it gets
  fewer days than `valid_days` when the CA ends before that, and it is an
  error when it would then expire within `renew_before`. Give the CA a longer
  `renew_before` than the certificates it signs. Rounding the remaining
  lifetime down to whole days can make a certificate due before its CA.

`csr` and `certificate` replace only an empty file or one of their own kind,
in PEM or DER. A PEM private key marker or extra bytes in a DER file cause
an error. Keep keys in separate files. OpenSSL can read a PEM certificate
or request with an appended DER key, so replacing the file can erase that key.

The last three run `openssl` (1.1.1 or later), which must be installed. They
take no passphrase, so every key they read must be unencrypted. A CA signs
every name that a request asks for: keep the request file writable by trusted
users only. A request for a CA certificate can only be self-signed. A service
must be reloaded to use a new certificate.

For `ca_certificate`, the `ca-certificates` package must be installed, for
example by a package step that the `ca_certificate` step `requires`. Debian and
Alpine do not check that the certificate is a CA certificate; the other
distributions leave out one that is not, which is an error. A program that is
already running keeps the trust store it loaded until it is restarted.

### `linux_network`

Hosts entries and firewall rules. 7 resources:

- `hosts_entry` — exactly one `/etc/hosts` line for an address, mapping it
  to exactly the given names in order. Lines match on their first field, so
  spacing and trailing comments do not matter; a line with old names is
  rewritten in place and extra lines for the address are dropped.
  `:absent` removes every line for the address. The file is rewritten in
  place because container runtimes bind-mount it.
- `firewalld_rule` — one service, port, source or rich rule in a zone.
  firewalld must be running (`firewall-cmd` needs the daemon even for
  `--permanent`). While it is not, or while the zone or service is not defined,
  check reports not configured and apply fails. `permanent = true`, the
  default, manages both the running firewall and the saved configuration;
  `false` manages the running firewall only, which a reload resets.
- `ufw_rule` — a ufw rule for a port spec (`22/tcp`, `6000:6007/tcp`) or an
  application profile (`OpenSSH`, `WWW Full`), optionally from a source.
  IPv4 prefixes `/1` through `/32` in `from` match the network when adding
  or removing a rule. For example, `192.0.2.193/25` matches `192.0.2.128/25`
  and `192.0.2.5/32` matches `192.0.2.5`. IPv4 `/0` is unsupported.
  Use `any` for all sources. IPv6 sources are matched as written, so
  specify a single IPv6 host without `/128`.
  `action` is `:allow`, `:deny`, `:reject` or `:limit`. Presence is read
  from `ufw show added`, so it works while ufw is inactive; enabling ufw is
  not managed.
- `nftables_table`, `nftables_chain`, `nftables_rule` — the running nftables
  ruleset, which a reboot empties unless an `nftables_saved` step follows.
  `family`, `type`, `hook` and `policy` are symbols. A chain is compared on
  its type, hook, priority and policy (from `nft -j`): a policy change is
  made in place, and any other change recreates the chain, which drops its
  rules, so rule steps for the chain should `require` the chain step. Rules
  compare as text, ignoring whitespace and counter and quota state, so write
  them as `nft list chain` prints them. When nft stores a rule in another
  form (`tcp dport ssh` becomes `tcp dport 22`), apply removes the copy it
  added and fails, naming the form to use.
- `nftables_saved` — saves the running ruleset to the file that
  `nftables.service` loads (read from the unit: `/etc/nftables.conf` on
  Debian, Ubuntu and Arch, `/etc/sysconfig/nftables.conf` on Fedora and
  RHEL) and enables the service, so the rules come back after a reboot. Let
  one step per play `require` every other nftables step. It saves the whole
  ruleset, replaces what the file held, and is not for a host where
  firewalld, ufw or Docker manages rules. The service is not started and the
  running rules are not touched. `ensure = :absent` disables the service and
  leaves the file. Needs systemd.

### `linux_storage`

Brings a data disk into use. Mounts and fstab entries stay with
`linux_system.fstab_mount`:

```wcl
step "data-partition" {
  description = "One partition on the data disk"
  resource = "linux_storage.partition"
  properties { disk = "/dev/disk/by-id/scsi-0DATA" number = 1 name = "data" }
}

step "data-filesystem" {
  description = "Format it"
  resource = "linux_storage.filesystem"
  requires = ["data-partition"]
  properties { device = "/dev/disk/by-partlabel/data" file_system = :xfs label = "data" }
}

step "data-mount" {
  description = "Mount it now and at boot"
  resource = "linux_system.fstab_mount"
  requires = ["data-filesystem"]
  properties { spec = "LABEL=data" mountpoint = "/srv/data" fstype = "xfs" mount = true }
}
```

- `partition` — one partition, found by its `number` on `disk`. A blank disk
  gets a partition table first (`partition_style`, `:gpt` or `:mbr`; on MBR
  only primary partitions). A new partition takes the first free space that
  holds `size`, or the largest free space without one, and never touches the
  others, so it also works beside mounted partitions. `type` and `name` are
  changed in place. Another `size` means making the partition again: it is
  not grown or shrunk with its data, but it keeps its type and name when the
  step sets none.
- `filesystem` — `:ext4`, `:xfs`, `:btrfs` or `:vfat` on `device`. `label` is
  changed in place, also while mounted (not on vfat, and on xfs not to a
  label with a space). `mkfs_options` count only when the device is
  formatted. `:absent` wipes every signature.
- `lvm_volume_group` — the group `name` with `devices` (partitions or whole
  disks) as physical volumes. A listed device that is not in the group is
  added, and a physical volume whose device got larger grows with it. One that
  is not listed stays: nothing is ever taken out of a group. `:absent` leaves
  the devices blank and is refused while the group holds logical volumes.
- `lvm_logical_volume` — the volume `name` in `volume_group`, active at
  `/dev/<volume_group>/<name>`. `size` is rounded up to whole extents; without
  one a new volume takes all free space. A larger `size` grows the volume and
  its ext2, ext3, ext4, xfs or btrfs file system, mounted or not
  (`grow_filesystem = false` leaves the file system alone). A smaller one is
  refused unless `allow_shrink = true`: then the file system gets smaller
  first (ext only while not mounted, xfs never), and the step fails when its
  data does not fit. `:absent` needs `allow_reformat = true`, and is refused
  while the volume is in use or has snapshots.
- `swap_file` — a file of `size` at `path`, owned by root with mode 0600 and
  active. Another `size` makes it again, and a write that fails leaves the old
  swap active: the new file is written first, and without room for both the
  old one is resized. It writes no fstab entry: add `linux_system.fstab_mount`
  with `spec` = the path, `mountpoint = "none"` and `fstype = "swap"`.

The safety rules are fixed. A disk, partition or file that holds data is
refused, by `check` too, unless the step sets `allow_reformat = true`; that
covers every change above that destroys data, and `ensure = :absent` (a swap
file and a volume group without logical volumes are not data). A new partition
table on a disk that holds partitions with other numbers also needs
`allow_clear_other_partitions = true`, and the error names them. A device that is mounted, active swap, or held by LVM, RAID or
dm-crypt is refused whatever the step allows, so the system disk cannot be
cleared. That covers each device of a mounted btrfs and each physical volume
of a volume group with an active logical volume.

"Holds data" means a signature that `wipefs` finds. Data without one, such as
plain dm-crypt, looks blank. Name disks by `/dev/disk/by-id`, because
`/dev/sdb` can be another disk after a reboot.

The tools are util-linux (`sfdisk`, `partx`, `wipefs`, `blkid`; on Debian and
Ubuntu `sfdisk` is in the package `fdisk`), `lvm2` for the two LVM resources
and, per file system, `e2fsprogs`, `xfsprogs`, `btrfs-progs` or `dosfstools`.
A missing one is an error in apply before anything is changed.

`check` reports what an earlier step can still bring or clear away as not
configured, and apply fails on it: a missing tool, disk or device, too little
free space on the disk or in the group, the logical volumes in a group that is
to be removed, and the snapshots of a volume that is to be removed or made
smaller.

### `linux_kde`

KDE Plasma configuration files, edited directly with no KDE tools needed.
1 resource and 2 gatherers:

- `kconfig_entry` — one key in a file under `~/.config`, in `[group]` or
  `[group][subgroup]`. Keys match the way KConfig reads them (split at the
  first `=`, whitespace trimmed), values are escaped the way `kwriteconfig6`
  writes them, and a duplicate key is removed. `value` is required when
  `:present`; `""` writes an empty value. Files and directories it creates
  belong to the owner of `home`, and `home` must already exist. A symlink at
  the file is an error, never read or written through, and so is anything
  else there that is not a regular file. The file is replaced as a whole, so
  another hard link of it keeps the old content. A symlink on a
  directory above it that belongs neither to root nor to the account
  config-weave runs as is followed only when it leads to a directory of the
  link's own owner (a `~/.config` in a dotfiles directory), and is an error
  otherwise. Steps run
  exclusively, so several steps can edit one file.
- `kde_paths` — the home, `~/.config` and `~/.local/share` paths, and
  whether `kreadconfig6`, `kwriteconfig6` and `plasma-apply-colorscheme` are
  on `PATH`.
- `kde_version` — `plasma_major` from `plasmashell --version`, and the
  KConfig tool generation on `PATH` (`kconfig_tools_major`,
  `has_legacy_kconfig_tools` when only the 5 tools exist).

Without `home`, both use the passwd home of the account config-weave runs
as. A running Plasma session can write its own settings back over an edit:
apply while the user is logged out, or reload the component afterwards (for
example `qdbus org.kde.KWin /KWin reconfigure`) or log in again.

### `linux_python`

Python distributions managed with pip. 1 resource:

- `pip_package` — one distribution, with `name`, an exact `version` (empty
  for any version) and `ensure`. With `virtualenv` (an absolute path to a
  venv) pip runs as `<virtualenv>/bin/python -m pip`; otherwise
  `executable` (default `pip3`, a name on `PATH` or an absolute path) is
  the pip. Setting both is an error. check reads installed metadata with
  `pip list`: it installs nothing and contacts no index. Names match after
  PEP 503 normalization, and plain release numbers ignore trailing zeros
  (`1.0` equals `1.0.0`). Install uses pip's own index settings and
  installs dependencies. `:absent` needs no version and uninstalls only
  this distribution, so its dependencies stay.

`name` is a distribution name only: a URL, path, specifier, extra or pip option
is rejected, and `version` takes no ranges. Values reach pip through the
environment, after `--`. A missing executable or venv is reported as not
configured by check and is an error in apply. A directory that is no venv, a
venv without pip, a pip error, and a PEP 668 `externally-managed-environment`
refusal are errors: the resource never adds `--break-system-packages`, `--user`
or an index option, and never creates a venv. Use a venv for system Pythons
that are externally managed. Steps share the lock group `"pip"`.
### `git`

Global and system git configuration, and git checkouts. Every config
resource shells out to `git config`, so git must be installed on the
target (`checkout` needs it too); `home` needs
git 2.30 or later.

- Section resources (`user`, `core`, `init`, `commit`, `push`, `pull`,
  `fetch`, `merge`, `rebase`, `diff`, `status`, `log`, `color`) declare one
  param per config variable, with no defaults. An omitted param, or an
  empty string, leaves that key alone, so these resources cannot remove a
  key. A key is converged when it holds exactly one value equal to the
  desired one. Bool and int params are compared the way git reads them
  (`yes`, `on`, `1` and a bare `key` line all count as `true`; `1k` counts
  as `1024`). String and symbol params fold only `yes`/`on`/`no`/`off`,
  never digits, because keys such as `merge.log` treat `1` as a count.
- `alias`, `safe_directory` and `config_entry` take `ensure`.
  `config_entry` reaches any variable the typed resources do not, and is
  the way to remove a key. With `ensure = :absent` and a `value`, it
  removes only that occurrence of a multi-valued key. A malformed key is an
  error, not a no-op. Values are compared exactly, folding only the
  true/false word spellings, and are never logged; git takes them only on
  its command line, so a secret such as an `http.extraHeader` token is
  briefly visible in the process list while git runs.
- `scope` is `:global` (the default) or `:system`. `home` points global
  scope at `<home>/.gitconfig` and is ignored under `:system`. Except on
  Windows, a symlink at the global config file, or on the way to it, that
  belongs neither to root nor to the account config-weave runs as is followed
  only when it leads to a directory of the link's own owner (a `.gitconfig`
  in a dotfiles directory), and is an error otherwise.

`checkout` manages a working tree rather than config. It runs the git CLI
through bash on Linux, takes no `scope` or `home`, and changes no git
config. Params: `dest` (absolute path), `repo` (required when present),
`ref` (empty for the remote's default branch), `depth` (0 for full
history), `force` and `ensure`.

- Converged means `dest` is the top of a git work tree, its `remote.origin.url`
  equals `repo` exactly, and HEAD matches `ref`. With `force = true`, tracked
  files must also be clean. Check uses a full commit ID directly. For branch
  and tag names it asks the remote with `git ls-remote` and writes
  nothing, so a branch that moved on the remote is drift. An unreachable
  remote, or a ref the remote does not have, is an error, not drift. A git that
  is not installed is not configured in check and an error in apply.
- `ref` is a branch, a tag, `refs/heads/<name>`, `refs/tags/<name>`, or a
  full commit id (40 or 64 hex digits; abbreviated ids are not accepted).
  A branch is checked out as a local branch of the same name, and a tag or
  commit as a detached HEAD. A name that is both a branch and a tag on the
  remote is an error.
- A missing `dest` or an empty directory is cloned into. The clone is made
  in a scratch directory beside `dest` (`.<name>.cw-clone`) and moved into
  place only when it is complete. `depth` applies to that clone only and
  never shrinks or deepens an existing checkout. Git ignores `--depth` for a
  plain local path, so use a `file://` URL for a shallow local clone.
- The resource never changes a checkout of another origin, a non-empty
  directory that is not a checkout, or a symlink, also with `force = true`.
  Without `force`, local changes to tracked files block an update, and a
  local branch with commits the remote lacks is not reset. Local changes on
  a checkout that is already at the target are left alone. With `force`,
  tracked changes are discarded and the branch is reset. Untracked files
  are never deleted by an update.
- `ensure = :absent` needs no `repo` or `ref`. It deletes `dest` and
  everything in it only when `dest` is the top of a git work tree with its
  own `.git` directory. It refuses `/`, top-level directories, symlinks and
  any other directory, also with `force = true`. With `repo` set, it removes
  only a checkout of that origin. A checkout with local changes, untracked
  files, ignored files (such as `.env` or build output), stashes or commits
  that were never pushed is removed only with `force = true`. The check for
  pushed commits does not ask the remote: each local branch must be
  contained in the remote-tracking branches of the checkout, and a detached
  HEAD in those, in a tag or in the commit that was fetched last. A commit
  that only a local tag holds is not noticed. The source repository is never
  touched.
- All inputs reach git through environment variables, never through shell
  text. `repo` and `ref` may not start with `-`, `ref` allows only the
  characters of a plain ref name, and `repo` may not use the `ext::` or
  `fd::` transport. Credentials do not belong in `repo`: a password, or any
  user part on an http(s) URL, is rejected, and messages show the user part
  of a URL as `***`. Authenticate with an ssh key or a credential helper.
  Git runs with `GIT_TERMINAL_PROMPT=0`, so a missing credential fails
  instead of waiting for input. Submodules are not handled.

### `subversion`

`checkout` manages a Subversion working copy with the svn client through
bash on Linux. The target needs `svn` and `svnversion` (Debian: the
`subversion` package); the resource never installs them. Params: `dest`
(absolute path), `repo` (required when present), `revision` (`""` for HEAD,
or a positive number) and `ensure`. There is no `force`, no credential
param and no way to pass other svn options.

- Converged means `dest` is the root of a working copy whose URL equals the
  repository's canonical form of `repo`, and every path in it is at the
  wanted revision with no switched path. The whole working copy is read
  with `svnversion`, so mixed revisions are drift even when the root is at
  the wanted revision. `""` asks the repository for HEAD on every check, so
  a new commit is drift; a number stays pinned, also when it is lower than
  the working copy's revision. Check writes nothing.
- A missing `dest` is checked out in a scratch directory beside it
  (`.<name>.cw-checkout`) and moved into place when complete; its parent is
  created. An existing working copy is updated, up or down, only when it
  has the same URL and no local edits, unversioned, switched or locked
  paths. A symlink, a file, an empty directory, any other directory and a
  working copy of another URL are refused, never overwritten. Local edits
  on a working copy already at the wanted revision are left alone.
- `ensure = :absent` needs only `dest`, and a missing `dest` is already
  absent. It deletes `dest` only when it is the root of a working copy with
  no local edits, unversioned or ignored files, switched or locked paths,
  and no other working copy inside it. It refuses `/`, top-level
  directories, symlinks and unrelated trees. With `repo` set, it removes
  only a working copy of that URL. The repository is never touched.
- An unreadable repository, a revision it does not have, a URL that is not a
  directory, and an auth or network failure are errors, never drift. A missing
  svn is reported as not configured by check and is an error in apply. Every
  svn call has `--non-interactive` (no prompt and no automatic certificate
  trust) and `--ignore-externals`: externals are not checked out or updated.
- Inputs reach svn through environment variables, never through shell
  text. `repo` must be a `file://`, `http://`, `https://`, `svn://` or
  `svn+ssh://` URL without a password and without a user part on http(s).
  `dest` and `repo` may not contain `@` (svn reads it as a peg revision),
  except in an `svn+ssh://` user name.

### `windows_powershell`

PowerShell itself, as convergent resources — installing it, and every setting
it reads. 26 resources and 6 gatherers. Shared helpers (choosing and running a
PowerShell, quoting, validation, profile blocks, `powershell.config.json`, the
policy keys) live in `pkgs/windows_powershell/lib/`.

- `pwsh_installed` — install or remove PowerShell 7 by `:msi`, `:winget` or
  `:zip` on Windows and `:repo` or `:tarball` on Linux. The archive methods
  extract into a root named for the full version by default
  (`/opt/microsoft/powershell/7.5.4`), mark it as theirs, and refuse to
  overwrite or delete a root the MSI or a distro package owns — which is what
  makes them the only side-by-side-capable ones. With `:tarball`, a nonempty
  `symlink` points to `pwsh` in the install root. With `:present`, an existing
  path must be a symbolic link or apply fails before downloading or changing
  anything. When the version matches, the resource repairs a missing,
  dangling or misdirected link without downloading the archive.
  `:repo` pins the package to
  `version`. `:msi` with `ensure = :absent` removes only the requested
  channel, by product code from the Uninstall key. The MSI method carries the
  documented properties (`add_path`, `enable_remoting`, `register_manifest`,
  the two context-menu items, Microsoft Update) and reports `RebootRequired`
  on msiexec 3010. `version` is a [version range](#version-ranges): an
  exact release installs directly, and any other range installs the newest
  release inside it, listed from the release tags of PowerShell's git
  repository (`~7.4` is the newest 7.4 patch); the archive methods then need
  an explicit `install_root`. With `:msi`, `:winget` and `:repo` an exact
  version must be a release of `channel`: a pre-release on `:stable` or
  `:lts`, or a stable release on `:preview`, is an error that names the right
  channel, also with `url`. `:zip` and `:tarball` install any exact version
  into their own root on every channel, and `ensure = :absent` ignores the
  version. A range picks only releases of `channel`. On
  `:preview` these are the pre-releases (`-preview.N` and `-rc.N`), so the
  range must name one: `>=7.6.0-preview.2` can, `^7` cannot. On `:stable` and
  `:lts` they are the other releases, but `:zip` and `:tarball` also take a
  pre-release that the range names. A range without a release of the channel
  is an error that names the range and the channel. With `:msi` and `:winget`
  a range installs the newest release inside it that offers an MSI, looked up
  on github.com. When a newer release in the range has no MSI, the log of the
  install names that release and `:zip`. A range in which no release has an
  MSI is an error that names `:zip`. An installed build in the range is kept,
  without a lookup.
  `version = "latest"` tracks the channel's current
  release, read from PowerShell's `tools/metadata.json` on
  raw.githubusercontent.com (or `latest_url`) by check and apply alike: an older build is drift, and a
  failed lookup is an error that names the URL. A newer installed build is
  never downgraded. With `:msi` and `:winget` on the stable channel,
  `"latest"` is the newest stable release that offers an MSI, looked up on
  github.com: 7.7.0 and 7.7.1 have none. When a newer release has no MSI, the
  step is still converged and the log names that release and `:zip`. `:zip`
  follows the newest stable release. An exact version without an MSI is an
  error with `:msi` and `:winget` that names the version and `:zip`, and so is
  `"latest"` on the `:lts` and `:preview` channels when their release has no
  MSI. The archive methods need an
  explicit `install_root` with `"latest"`. `:winget` runs the newest
  `winget.exe` under `WindowsApps`, so it works as SYSTEM, and asks for the
  MSI installer at machine scope so the build lands in the MSI's root.
- `psremoting` and `session_configuration` — the WinRM endpoints. Which
  endpoint `Enable-PSRemoting` registers depends on the PowerShell that runs
  it, so `edition` is what picks between `microsoft.powershell` and
  `PowerShell.7` rather than a name the caller has to know. While WinRM is
  stopped, `psremoting` with `ensure = :absent` reads and disables the
  endpoints in the registry, so they stay disabled when the service starts,
  and leaves the service as it is.
  `session_configuration` compares every setting on an existing endpoint —
  access mode, startup script, size limit, PSVersion, session type and the
  `.pssc` content — and re-registers one that drifted. PowerShell 7
  endpoints take no `psversion` or `session_type`.
- `config_setting`, `module_path`, `experimental_feature`, `win_compat` and
  `log_setting` — `powershell.config.json`. `config_setting` is the generic
  escape hatch: a dotted key path, or `literal_key` for a module-qualified
  key such as `Microsoft.PowerShell:ExecutionPolicy`. All take a `path`
  override, which is what lets them run on a machine with no PowerShell 7
  installed at all. `log_setting` writes the all-users file only (the only
  one PowerShell reads for logging), with `LogChannels` and `LogKeywords` as
  the comma-separated strings PowerShell parses. A `:current_user` file is
  in a user's tree, so a symlink at it, or a symlink or directory junction
  on a directory between the home and it, is an error in check and apply,
  never read or written through.
- `execution_policy`, `script_block_logging`, `module_logging`,
  `transcription`, `protected_event_logging` and
  `console_session_configuration` — what `Set-ExecutionPolicy` writes and
  the PowerShell Group Policy settings, driven through the `registry` host
  module. `edition` picks the policy key: Windows PowerShell 5.1 reads
  `…\Policies\Microsoft\Windows\PowerShell`, PowerShell 7 reads
  `…\Policies\Microsoft\PowerShellCore`. Two exceptions: PowerShell 7 keeps
  the `:local_machine` and `:current_user` execution policies in
  `powershell.config.json`, and protected event logging is one key under
  `…\Policies\Microsoft\Windows\EventLog` for both editions. The console
  session configuration policy exists for PowerShell 7 only. Every switch
  takes `ensure`, and a policy never written already satisfies `:absent`.
- `profile`, `profile_snippet`, `psreadline_option`,
  `psreadline_key_handler`, `default_parameter_values` and
  `preference_variable` — the profiles. PSReadLine options,
  `$PSDefaultParameterValues` and the preference variables are session state
  that no file stores, so each owns a marked block of a profile script
  (`# BEGIN config-weave: <name>`) and leaves every other line alone. A
  `BEGIN` with no `END` is an error rather than a truncated profile, CRLF
  files keep CRLF, and a profile Windows PowerShell 5.1 loads gets a UTF-8
  BOM (5.1 reads a BOM-less script as ANSI). With `home` empty, the
  current-user profiles are those of the account config-weave runs as —
  usually SYSTEM or root. A current-user profile is in a user's tree, so a
  symlink at it, or a symlink or directory junction on a directory between
  the home and it, is an error in check and apply, never read, written or
  deleted through; replace a dotfiles-style link with a regular file. The
  all-users profiles and an explicit `path` are not checked.
  `psreadline_option` carries the whole documented
  `Set-PSReadLineOption` surface, each option defaulting to `:unmanaged`,
  `-1` or `""`.
- `repository`, `module`, `module_from_path`, `script_resource`,
  `modules_updated` and `help_updated` — the package-manager shape.
  PowerShell has two generations of these cmdlets, so `provider` defaults to
  `:auto` and prefers PSResourceGet when it can be imported, falling back to
  the PowerShellGet v2 a stock Windows Server ships. The `version` of
  `module` and `script_resource` is what `Install-PSResource -Version`
  takes, not the npm syntax above: an exact version, a NuGet range
  (`[1.0.0, 3.0.0)`) or a wildcard (`2.*`). An installed version outside the
  range is drift. PowerShellGet v2 cannot install a range, so there the step
  fails when no installed version satisfies it. `trust_repository` is
  off by default, so an untrusted repository fails rather than being
  trusted silently. `module_from_path` is the manual install: a directory,
  zip or nupkg, local or fetched, copied into the `<Name>/<Version>/` layout
  `Get-Module -ListAvailable` needs, compared by content, and refused when the
  manifest contradicts the version folder. With `:current_user`, a symlink
  or junction between the home and the module directory is an error. The
  update windows keep a stamp
  per edition, scope and module set (on Windows in the registry, under
  `SOFTWARE\config-weave\update-stamps` in HKLM, or in HKCU for a run that is
  not elevated). If every module fails to update, `help_updated` fails
  without recording a timestamp.

Module detection uses `Get-Module -ListAvailable` rather than the provider's
own inventory — `Get-InstalledPSResource` and `Get-InstalledModule` only know
about resources those cmdlets installed, so a hand-copied module would read as
missing and be reinstalled on every run — filtered to the scope's own module
directory, the only place install and uninstall act.

A PowerShell that is not installed is a fact (run 1 checks every step before
the install step has applied); a PowerShell that is installed but whose query
fails is an error in every resource and gatherer, never "absent".

### `windows_iis`

Every aspect of an IIS web site, as convergent resources — 70 of them:

- `feature` — the IIS role services, named as symbols (`:web_server`,
  `:asp_net45`, `:windows_auth`, …) rather than raw `Web-*` strings.
- `app_pool` plus `app_pool_recycling` / `_failure` / `_cpu` /
  `_environment_variable` — the pool, its identity and process model, and
  each of its sub-elements as its own resource.
- `site`, `binding`, `application`, `virtual_directory`, `site_limits`,
  `site_logging`, `failed_request_tracing`(`_rule`).
- Security: the four authentication schemes plus the two certificate-mapping
  ones, `authorization_rule`, `ssl_settings`, `ip_restriction`(`_settings`),
  `dynamic_ip_restriction`, `request_filtering`(`_rule`).
- Content and pipeline: `default_document`, `directory_browse`,
  `http_errors`/`http_error`, `http_redirect`, `response_header`, `mime_map`,
  `static_content_cache`, `url_compression`/`http_compression`/
  `compression_scheme`/`compression_mime_type`, `output_cache`(`_profile`),
  `handler`, `handler_access`, `module`, `global_module`, `isapi_filter`,
  `isapi_cgi_restriction`(`_settings`), `fastcgi_application`, `cgi`,
  `websocket`, `server_runtime`, `application_initialization`, `asp`.
- TLS: `certificate`, `self_signed_certificate`, `central_certificate_store`.
- URL Rewrite: `rewrite_module` (installs the separate MSI — or winget or
  Chocolatey), `rewrite_rule`, `rewrite_outbound_rule`,
  `rewrite_pre_condition`, `rewrite_map`(`_entry`),
  `rewrite_allowed_server_variable`.
- Escape hatches: `section_delegation`, `config_property` and
  `config_collection_element` reach whatever the typed resources do not.

Everything is written to `applicationHost.config` under a `<location>` by
default, which is what reaches the `system.webServer/security/*` sections
IIS locks against `web.config`; resources that can legally be delegated take
a `store` param to opt into `web.config` instead. Optional attributes have
**no default** — an omitted param means "leave this setting alone", which is
the only way a bool or int can say so.

Behaviour worth knowing before writing a playbook:

- **Existing objects are reconciled, not just created.** Every attribute a
  step names is compared and set in place on an object that already exists.
  Collection entries (handlers, rewrite rules, tracing rules) keep their
  position, since IIS evaluates them in order. The few exceptions are named
  in the param docs: `certificate.exportable` is applied at import only, and
  `self_signed_certificate.valid_days` sets the lifetime of a new
  certificate, while `renew_before` decides when an existing one is
  replaced.
- **Names are matched the way IIS matches them** — case-insensitively — and
  looked up exactly. A site or pool name is never a wildcard pattern, and a
  collection key that differs only in case updates the existing entry.
- **Removal is `ensure = :absent`** everywhere, including
  `config_property`, which deletes an attribute at one level so the
  inherited value applies again. Removing an https `binding` (or the
  `site` that owns it) also deletes its HTTP.sys certificate binding unless
  another https binding uses the same endpoint. `global_module` refuses
  to unregister a module that a `<modules>` entry still names, and
  `application` refuses to remove a site's root application.
- **An unreadable configuration is an error, not "absent".** When IIS cannot
  parse a `web.config` or `applicationHost.config`, a step for a `binding`, a
  rewrite or tracing rule, or any other collection entry fails with the
  message of IIS, also with `ensure = :absent`. A site or directory that does
  not exist, or a section whose module is not installed, does count as
  absent. So does an element of a site whose physical directory does not
  exist, unless `applicationHost.config` holds it for that site: IIS cannot
  remove it there until the directory is back, so that is an error.
  This fallback reads only the local `applicationHost.config`, even when IIS
  uses shared configuration.
- **TLS settings of a `binding` are left alone unless named.** `ssl_flags`
  says only how the certificate is found. `disable_http2`,
  `disable_ocsp_stapling`, `disable_quic`, `disable_tls13`,
  `disable_legacy_tls` and `negotiate_client_certificate` each own one
  setting. The resource checks IIS configuration and, when available, the
  HTTP.sys flags. IIS can store these settings without a certificate binding, but
  they take effect only when HTTP.sys has one for the endpoint. HTTPS bindings
  without SNI on the same IP address and port share one HTTP.sys entry.
  Give their steps the same certificate and TLS settings.
- **Secrets stay off the command line.** Passwords (app pool,
  anonymous authentication, virtual directory, PFX import, central
  certificate store) reach PowerShell through the environment and are
  masked in the log. Write-only passwords are compared where IIS hands them
  back decrypted; the central certificate store keeps a salted hash of what
  it last wrote, in a registry key that only SYSTEM and Administrators can
  read, until the store is disabled.
- **Certificates.** `binding` checks both the configured certificate hash
  and the HTTP.sys binding. `self_signed_certificate` only ever matches
  self-signed certificates (issuer equal to subject) and, when it replaces
  one — renewal, or changed `dns_names` or `key_length` — moves every https
  binding on the old thumbprint to the new certificate before deleting the
  old one. `certificate` does not count an expired certificate when it is
  identified by `subject`: it imports the PFX beside it, and fails when that
  has expired too. `renew_before` (default `0s`) imports a newer PFX before
  expiry. During that window an unreadable PFX makes `check` fail even if
  the stored certificate is still valid. The resource refuses to remove by
  subject when more than one certificate matches, expired ones included,
  and checks a `sha256` when given.
- **URL Rewrite conditions** are `"input|pattern"` strings with an optional
  last field of flags: `"{REQUEST_FILENAME}||isFile,negate"`. The pattern
  runs to the flags field, so a regex alternation keeps its `|`.
  `rewrite_rule.server_variables` takes `"NAME|value"` strings; each name
  must be allowed with `rewrite_allowed_server_variable` first.
  `rewrite_module` installs only an MSI that matches `sha256` or carries a
  valid Microsoft signature, and refuses plain http without `sha256`.

Shells out to PowerShell's `WebAdministration` module, so the target needs
the IIS management scripting tools: `feature` with `:scripting_tools`
(`include_management_tools = true` on `:web_server` brings only IIS
Manager). The shared script
code lives in the package's `lib/`: `common.jrh` (helpers and the PowerShell
prelude), `section.jrh` and `collection.jrh` (the read-compare-write behind
most resources) and `rewrite.jrh`.

### `windows_registry`

Registry values and keys:

- `value` — a value with its kind and data, or `ensure = :absent`. Every
  kind Windows programs commonly write is covered: `:sz`, `:expand_sz`,
  `:dword`, `:qword`, `:multi_sz` (strings in `data_list`) and `:binary` (hex
  text in `data`, or byte ints in `data_list`). The kind is compared as well
  as the data, so a `REG_SZ` where `:expand_sz` is wanted is drift. Numbers
  are decimal, and a negative number is the signed spelling of the same bits
  (`"-1"` is `0xFFFFFFFF` as a DWORD). `name = ""` or `"(Default)"` is the
  key's default value.
- `key` — a key, optionally with an `owner` and explicit Allow rules in
  `permissions`, or `ensure = :absent`, which deletes the whole subtree.
  Accounts are compared as SIDs and rights as bit masks, so the composite
  rules Windows merges (`ReadKey, WriteKey`) still match. The default
  `permissions_mode = :additive` only adds rules. `:exact` also removes
  explicit rules that are not listed. `:absent` refuses hive roots,
  anything one level below a hive (`HKLM\Software`, `HKCU\Software`), and
  well-known system keys.

Both resources take any hive spelling (`HKLM`, `hklm`, `HKEY_LOCAL_MACHINE`)
and a `view`. `:native` is the 64-bit registry the agent sees, with no
`WOW6432Node` redirection. `:wow64_32` is what a 32-bit program sees.
`HKCU` is the hive of the account the agent runs as, which under the usual
SYSTEM service is SYSTEM's own hive. To reach a particular user, write to
`HKU\<sid>`.

Values and keys go through the host `registry` module. The host `acl` module
reads and sets a key's owner and permissions.

### `windows_environment`

Environment variables, for the machine or for one user:

- `variable`: a variable with its `value`, or `ensure = :absent`. By default
  (`kind = :auto`) a value with a `%NAME%` reference is stored as
  `REG_EXPAND_SZ` and any other as `REG_SZ`. PATH is refused, because one
  step would replace the entries of everything else.
- `path_entry`: one directory in PATH, or `ensure = :absent`. Both modes
  reject a path made up of slashes or backslashes alone. A new entry goes
  at the end. If PATH ends in `;`, the new entry goes directly after it,
  filling the final empty entry. Other entries keep their text and order.
  Matching ignores case, leading and trailing spaces, quotes and trailing
  backslashes, and treats `/` and `\` alike.
  `%NAME%` references are compared as written, not expanded.

`scope = :machine` is the default. `scope = :user` is the account
config-weave runs as, or the one in `user` (a name or a SID). That account's
registry hive must be loaded, so the user must be signed in or run a service.
Otherwise the step fails.

After a change, both resources send `WM_SETTINGCHANGE`, so Explorer and other
programs that listen for it start new programs with the new variables. The
message stays inside the session config-weave runs in. When config-weave runs
as a SYSTEM service, signed-in users see the change after they sign in again.
Services can need a reboot. config-weave keeps its own environment too, so
name a new program by its full path in a later step of the same run.

### `windows_files`

Files, directories, links and NTFS permissions, the Windows counterpart of
`linux_files`:

- `file` — exact `content`, or a `url` download kept at `path`: it goes to
  `<path>.config-weave-download`, is checked against `size` and `sha256`,
  retried when it fails or comes up short (`retries`, default 3), and only
  then renamed into place (or swapped in with `ReplaceFile` over an existing
  file, which keeps its NTFS permissions). An interrupted download never
  leaves a file that `check` accepts, and `size` alone checks a
  multi-gigabyte ISO without hashing it on every run. `template` renders a
  Tera template. Both take `line_endings` (`:preserve`,
  `:crlf`, `:lf`). Text is written as UTF-8 without a BOM, in place, so the
  file keeps its own permissions. A file that is not valid UTF-8 (UTF-16
  from Notepad or Windows PowerShell's `Out-File`) is drift and is
  rewritten.
- `directory` — a directory and its parents, or a recursive delete. The
  delete refuses drive and share roots, `Windows`, `Program Files`,
  `ProgramData`, `Users` and user profile roots, the directories the
  environment names, and links.
- `symlink` — a symbolic link (`kind = :symbolic`) or a junction
  (`:junction`), or `ensure = :absent`. Dangling links are handled. A real
  file or directory at the link's path is never replaced.
- `permissions` — `owner`, Allow rules in `acl`, Deny rules in `deny`, and
  `inheritance`. Accounts are compared as SIDs, so unqualified and localised
  names work, and rights are compared as bit masks over the explicit rules.
  On a directory, a rule counts only when it reaches the folder, its
  subfolders and its files. `acl_mode = :exact` removes the explicit rules
  that are not listed. With `inheritance = false`, the inherited rules are
  copied by default (`inherited_rules = :copy`). `:remove` drops them
  instead, and can lock out SYSTEM and Administrators. The owner and the
  DACL are written separately, so a path owned by TrustedInstaller can still
  have its rules changed.
- `path_info` and `paths_matching` gatherers — a path's type, size,
  attributes, owner, link target and optional SHA-256, and a wildcard
  listing.
- `iso_mount` — mounts an ISO (`Mount-DiskImage`) at an optional
  `drive_letter`, moving a mount at another letter there; `ensure = :absent`
  dismounts it. A mount does not survive a reboot, which the next run
  reports as drift.
- `iso_extract` — copies an ISO's contents to `destination` with
  `robocopy /MIR`, clearing the read-only flag optical media carries, then
  writes `<destination>\.config-weave-iso` recording the image's path, size
  and modification time. A copy that stopped part way, or a different image,
  is drift. An image it mounted itself is always dismounted; one that was
  already mounted is left alone. `destination` is mirrored, so the
  directory `:absent` refuses to delete are refused here too.
- `xml_value` — sets one element's text or an attribute (`xpath`, `value`,
  `attribute`, `namespaces`), creates missing elements with `create = true`,
  changes every match with `all = true`, or removes nodes with
  `ensure = :absent`. The file keeps its encoding, BOM, line endings,
  comments and declaration, and is swapped in with `ReplaceFile`.
  `restart_service` restarts a running service only when the file changed;
  a restart that fails is retried by the next run.

### `windows_storage`

- `volume` — brings a data disk into use: online and writable, initialised
  (`partition_style`, `:gpt` or `:mbr`), one partition of the whole disk at
  `drive_letter`, formatted `:ntfs` or `:refs` with `label` and
  `allocation_unit_size`. `disk` selects it: `"raw"` for the only blank
  disk, a disk number, or a serial number or UniqueId (stable across
  reboots; vmlab and VHD disks have only a UniqueId). A changed label is
  fixed in place, and a selected disk whose only volume matches is moved
  back to `drive_letter`.

The safety rules are fixed: the boot and system disks are never touched,
`disk = "raw"` fails unless exactly one blank disk is attached, and a disk
that is not blank is only wiped with `allow_reformat = true`. That covers a
changed file system, cluster size or partition style, and `ensure = :absent`,
which clears the disk back to RAW.

Wiping always clears the whole disk. When it holds another data partition
than the volume at `drive_letter`, `check` and `apply` fail, name the other
partitions and change nothing, unless `allow_clear_other_partitions = true`
is set as well. A partition without a drive letter or of an unknown type
counts. EFI system, Microsoft Reserved and Recovery partitions do not, nor
does the MBR extended partition that only contains others. When no volume is
at `drive_letter`, every data partition on the selected disk counts, also when
there is only one. A step that changes the letter and the format of a volume
at the same time therefore needs both parameters. A matching volume that is
only moved to `drive_letter` needs neither.

### `windows_share`

`share` manages an SMB share: its `path`, `description`, `encrypt_data`,
`caching_mode`, `folder_enumeration_mode`, `concurrent_user_limit`, and its
access list in `full_access`, `change_access` and `read_access`. The three
lists together are the share's whole access list. A grant to any other
account is revoked and Deny entries are removed. Accounts are matched by
SID. With all three lists empty, access is left unmanaged.

An existing share is reconciled in place, so open sessions and unmanaged
settings survive. Only a changed `path` recreates the share, and that
happens after every account has been resolved and the directory has been
created. `ensure = :absent` removes the share and leaves its directory. It
refuses administrative shares such as `ADMIN$`. A failed query is an error,
not an absent share. With the Server service disabled, a share that Windows
still has stored is an error too, since it comes back with the service, and
a share that is not stored counts as absent.

### `windows_updates`

Windows Update itself, and the Group Policy values that steer it. 4 resources:

- `updated` — the package-manager shape. `check` reports `reboot_required`
  while an installed update waits for a restart, skips the search while the
  last fully drained run for the same `query` and `source` is younger than
  `max_age`, and otherwise searches. `apply` installs through a one-shot
  scheduled task running as SYSTEM, because the Windows Update Agent refuses
  downloads and installs to network logon sessions (SSH, WinRM). It accepts
  EULAs, skips updates that would ask for user input, loops up to five passes
  as later updates become applicable, and logs each update's result code and
  HRESULT. While another installation runs, such as an automatic update,
  Windows refuses the install: `apply` tries again every 30 seconds, for up to
  30 minutes, and then fails. It returns `reboot_required` when an install
  needs a restart, and when Windows refuses an install because it wants a
  restart first, so a playbook loops apply, reboot, apply until nothing is
  pending. The default
  `query` is `IsInstalled=0 and IsHidden=0 and Type='Software'` (no drivers);
  `source` picks `:default` (WSUS when policy names one),
  `:windows_update` or `:microsoft_update`. An install that runs has no
  timeout. The task's
  script and log are in `C:\Program Files\config-weave\windows-updates`,
  which only SYSTEM and Administrators can open. The time of the last drained
  run is in the registry, under `HKLM\SOFTWARE\config-weave\update-stamps`.
- `policy` — the Configure Automatic Updates values (`NoAutoUpdate`,
  `AUOptions` including option 7, the install schedule, reboot behaviour,
  detection frequency).
- `wsus` — the WSUS server, status server, target group and `UseWUServer`.
- `deferral` — Windows Update for Business deferrals, release channel
  (`BranchReadinessLevel`) and active hours (at most 18 hours). Microsoft
  documents these for client editions; Windows Server takes no feature
  updates through Windows Update.

Every enumerated policy param has an `:unmanaged` member and every numeric
one takes `-1`. A managed value missing from the registry is drift, so a
wanted `0` is written. `ensure = :absent` on `policy`, `wsus` or `deferral`
deletes every value that resource manages, returning it to "Not configured".

### `windows_sysprep`

One resource, `unattend_file`, which writes the `unattend.xml` answer file
sysprep picks up (by default `C:\Windows\System32\Sysprep\unattend.xml`).
It never runs sysprep: generalizing an image ends the machine's life as a
configured system, and belongs in an image build, not a convergence step.

The structured params build an `oobeSystem` pass (OOBE screens, the
Administrator password, AutoLogon, FirstLogonCommands, locales, time zone);
`content` writes verbatim XML instead. Passwords are hidden the way Windows
SIM hides them (base64 of UTF-16LE, `PlainText=false`), which is obfuscation
rather than encryption, so the file is also restricted to SYSTEM and
Administrators on Windows and mode 0600 elsewhere. Pass passwords with
`secret()`. `architecture` defaults to the machine running the step; set it
when generating a file for an image of another architecture.
### `windows_service`

One `service` resource covers a Windows service's whole SCM registration:
existence (`ensure`), the executable and its `arguments`, `display_name`,
`description`, the account (`user`, `password`, `password_revision`), the
startup type and the running state. Every field is reconciled on an existing
service, not only at creation. An empty string or `:unmanaged` leaves that
field alone, so the resource can stop the Print Spooler without restating its
binary or account.

- The service is matched by its exact name, never by display name or
  wildcard.
- `path` is the bare executable and is always registered quoted, which closes
  the unquoted-service-path hole. Arguments go in `arguments`.
- `user` is compared by SID, so `LocalSystem` and `NT AUTHORITY\SYSTEM`, or
  `.\svc` and `HOST\svc`, are the same account. Any account other than the
  built-in and `NT SERVICE\…` ones is granted `SeServiceLogonRight`, which
  neither `New-Service` nor `Win32_Service.Change` does.
- Passwords reach PowerShell through the environment, never a command line.
  The SCM cannot report a password back, so it is pushed when the service is
  created, when `user` changes, or when `password_revision` changes. Bump
  the revision whenever the password changes.
- `startup` includes `:automatic_delayed`. `:automatic` does not match a
  delayed-start service: applying it clears the delay.
- Start, stop and resume wait for the target state, up to `timeout` (60s).
  Pending states are waited out, and a paused service is resumed. A service
  whose `path` or account changed while it should be `:running` is restarted
  so the change takes effect.
- `ensure = :absent` stops the service and waits before deleting it. A
  service that is already marked for deletion and stopped counts as absent,
  because the SCM removes it when its last handle closes.

**Migrating from the old `path`:** `path` used to hold the executable and
its arguments in one unquoted string. Split it:
`path = "C:\\svc\\app.exe"` and `arguments = "-k foo"`. A `path` that does
not exist and contains ` -` or ` /` is rejected with that hint.

### `windows_task`

Scheduled tasks and the folders that hold them:

- `task`: a task with its `triggers`, `actions`, account, conditions and
  settings, or `ensure = :absent`, which stops the running instances first.
- `folder`: a folder with its parents, or `ensure = :absent`. A folder that
  still holds tasks or folders is not removed. `task` creates the folder it
  needs.

`triggers` and `actions` are lists of maps, and each replaces the whole list
of the task:

```
step "backup" {
  resource = "windows_task.task"
  properties {
    name = "Backup"
    folder = "\\Contoso"
    user = "CONTOSO\\svc-backup"
    password = secret("...")
    password_revision = "1"
    actions = [{ path: "C:\\Program Files\\Backup\\backup.exe", arguments: "--full" }]
    triggers = [
      { type: "daily", at: "02:00", random_delay: "15min" },
      { type: "event", log: "System", query: "*[System[(EventID=1074)]]" }
    ]
    time_limit = 2h
  }
}
```

- The trigger types are `once`, `daily`, `weekly`, `monthly`, `startup`,
  `logon` and `event`. The docs of the param list the keys of each. A
  duration inside a map is a string (`"15min"`), because WCL has no units
  there.
- A param that is left out keeps what the task has. So a step with only
  `enabled = false` disables a task of Windows or of an installer.
- `user` is compared by SID. A new task runs as SYSTEM when it is empty.
  `logon_type` is `:password`, `:s4u` or `:interactive` for an ordinary
  account. The first two grant the account `SeBatchLogonRight`, which it needs
  to start the task.
- The password reaches PowerShell through the environment, never a command
  line or a log. Windows cannot report it back, so bump `password_revision`
  whenever it changes. Windows also needs the password for every other change
  of the task except `enabled`, so keep it in the step. That holds for `:s4u`
  too, although Windows does not store the password then.
- The arguments of an action are readable to administrators and stored as
  text. Put no password in them.

### `windows_features`

Three resources, one per Windows mechanism for optional components:

- `windows_optional_feature`: DISM optional features. Enabling also enables
  the features it depends on (`-All`). Disabling leaves those dependencies
  enabled and keeps the payload on disk.
- `windows_capability`: Features on Demand. Adding one usually pulls its
  payload from Windows Update, which can take many minutes. Windows reports
  an unknown capability name as `NotPresent`, so a typo with
  `ensure = :absent` reads as converged.
- `windows_server_feature`: ServerManager roles and features. It needs
  Windows Server; on client Windows, use `windows_optional_feature`.
  `include_management_tools` works in both directions: it installs any
  missing tools, and it removes them with the feature. The tool list is
  whatever ServerManager's `-IncludeManagementTools` adds.

Every name must match exactly one component. Wildcards are rejected, and a
name that matches nothing is an error. The DISM resources take `source` and
`limit_access` for payloads that are not in the component store, such as
`NetFx3` on an offline Server. `windows_server_feature` takes `source`.

A change that needs a reboot to finish reports `reboot_required`. The apply
that made the change reports it, and so does every later check until the
reboot. A pending change is therefore never mistaken for converged, and it
is not redone on every run.

### `windows_installers`

- `msi_package` installs, upgrades or removes an MSI identified by its
  ProductCode. `version` is a [version range](#version-ranges) the
  installed `DisplayVersion` (or the value `version_value` names) must
  satisfy. Before msiexec runs, the package's own ProductCode and
  ProductVersion are checked against `product_id` and `version`.
  - When the same ProductCode is installed outside the range, the package
    is applied as a minor upgrade (`REINSTALL=ALL REINSTALLMODE=vomus`).
  - A major upgrade changes the ProductCode, so a new major version needs a
    new `product_id`.
  - `alt_product_id` (formerly `package_code`) is a second GUID to look for
    under the Uninstall key. `ensure = :absent` removes whichever GUID it
    finds.
  - Failures quote the error lines from msiexec's verbose log. It is under
    `C:\Program Files\config-weave\installers\logs`, which only SYSTEM and
    Administrators can read, and it is kept only when msiexec fails.
  - `properties` are visible on the msiexec command line, and msiexec writes
    them to that log. Avoid secrets there. A package that takes one should
    list the property in `MsiHiddenProperties`, which keeps the value out of
    the log but not off the command line.
- `exe_installer` runs an EXE installer. It detects the installation by
  `install_path`, `install_reg` or both. `version` is a
  [version range](#version-ranges) matched against `DisplayVersion` under
  `install_reg`, or the value `version_value` names, so `version` requires
  `install_reg`. Outside the range the installer at `path` runs, and must
  leave a version inside it. The Visual C++ runtime, for example, records
  its version as `Version` under its own key:

  ```wcl
  step "vc_runtime_x64" {
    resource = "windows_installers.exe_installer"
    properties {
      path          = "https://aka.ms/vs/17/release/vc_redist.x64.exe"
      args          = "/install /quiet /norestart"
      install_reg   = "HKLM\\SOFTWARE\\Microsoft\\VisualStudio\\14.0\\VC\\Runtimes\\x64"
      version_value = "Version"     # v14.38.33130.00
      version       = ">=14.38"
    }
  }
  ```

  Removal runs the first of these that is set:
  1. `uninstall_path` with `uninstall_args`.
  2. The `QuietUninstallString` or `UninstallString` under the
     `install_reg` key. An `MsiExec /I{…}` entry is made a silent `/X`.
  3. The installer itself, with `uninstall_args`.

  After the installer exits, the resource waits up to two minutes for the
  install markers to appear or disappear, because many uninstallers return
  before they finish.

Both resources treat exit code 0 as success and 3010 and 1641 as
reboot-required. Two list params extend that, on both resources:

- `success_codes`: more codes that mean success, for installers that
  report "nothing to do" with their own code: 1638 (another version is
  already installed, from MSI and the Visual C++ redistributables), 1001
  (`VSIXInstaller`), 0x8A15002B (winget).
- `reboot_codes`: more codes that mean reboot-required.

```wcl
properties {
  path          = "https://aka.ms/vs/17/release/vc_redist.x64.exe"
  args          = "/install /quiet /norestart"
  success_codes = [1638]
}
```

Windows exit codes are 32-bit, so a code may be written unsigned
(`2316632107`), signed (`-1978335189`) or as a hex literal (`0x8A15002B`);
the installer's code matches in any form. A code in both lists is a
validation error, and so is a built-in in the other list (3010 or 1641 in
`success_codes`, 0 in `reboot_codes`), because it would silently reclassify
the built-in. Listing a code is safe: the re-check after `apply` still has
to pass, so an installer that exits 1638 without converging the host still
fails the step. A code in neither list fails the step; for `exe_installer`
the message ends with `; log: <path>` when `args` names a log file (`/log`,
`-log`, or an msiexec `/l*v`-style switch), and for `msi_package` with the
verbose log msiexec always writes. The lists also apply to the uninstaller
for `ensure = :absent`.

Both resources take a local path or an `http://` or `https://` URL, plus an
optional `sha256` that is checked before anything runs. Downloaded files
are kept under `C:\Program Files\config-weave\installers`, one directory per
URL. Windows Installer needs an MSI's original file again for repair and
minor upgrades, so it must not stay in a temp directory. `args` of
`exe_installer` are visible on the installer's command line, so avoid
secrets there.

`windows_updates`, `visual_studio` and `vsix` keep the files they run in the
same place, each in its own directory. Only administrators can write under
`C:\Program Files\config-weave`. A run that is not elevated uses
`%LOCALAPPDATA%\config-weave` instead.

`msi_package` warns about old logs for products already in the requested
state. On install, upgrade or removal, it deletes old logs for `product_id`
and `alt_product_id` and warns if it cannot. Windows Installer still uses
the original MSI download path as its source.

**Migrating:** rename `package_code` to `alt_product_id`. `exe_installer`
no longer runs `path` with `args` to uninstall. It now uses `uninstall_path`
or the registered uninstall command, or `path` with `uninstall_args`.

### `windows_packages`

Chocolatey, Scoop and winget, one set of resources per manager.
`chocolatey_updated` and `winget_cache_updated` keep the time of their last
run in the registry, under `SOFTWARE\config-weave\update-stamps` in HKLM, or
in HKCU for a run that is not elevated.

- Chocolatey: `chocolatey_package` (with a `version` range),
  `chocolatey_source` (URL and `enabled`), `chocolatey_updated` and the
  `chocolatey_packages` gatherer. A package installed outside the
  [range](#version-ranges) is moved with `choco upgrade --version
  --allow-downgrade`, so the hold works in both directions: to the exact
  version given, or else to the newest that `choco search --exact
  --all-versions` lists inside the range. Chocolatey 1.x and 2.x are both supported: 1.x gets
  `--local-only` on every listing.
- Scoop: `scoop_package` (accepts `bucket/app`), `scoop_bucket` (compares
  the clone's origin with `url`), `scoop_cache_updated` and the
  `scoop_packages` gatherer. Scoop is per-user, so everything happens under
  the scoop root (`SCOOP`, else `~\scoop`) of the account config-weave runs
  as. The refresh stamp is kept there too. For SYSTEM that root is under
  `System32`, where scoop's shim executables cannot start, so the resources
  put scoop's own git first on `PATH` (every bucket operation needs git).
  Apps installed for SYSTEM still have broken shims, so prefer Chocolatey
  or winget there.
- winget: `winget_installed`, `winget_package`, `winget_source` (URL and
  `type`), `winget_cache_updated` and the `winget_packages` gatherer.
  - `winget_installed` makes winget usable as SYSTEM. It installs the Visual
    C++ 2015-2022 runtime when it is missing (winget.exe run outside its
    package, as SYSTEM runs it, exits 0xC0000135 without it), provisions App
    Installer for every user when winget is missing, cannot start, is below
    `version` or is not provisioned, and writes a marked
    `C:\Windows\System32\winget.cmd` shim (`system_shim`). `method =
    :release` provisions the latest `microsoft/winget-cli` msixbundle and its
    dependencies (about 320 MB, size- and sha256-checked, retried);
    `:gallery` uses `Microsoft.WinGet.Client` and
    `Repair-WinGetPackageManager`, which needs PowerShell 7 and refuses
    `-AllUsers` as SYSTEM; `:auto` takes `:gallery` only where it can work
    and falls back to `:release`. `ensure = :absent` removes App Installer
    and the shim, and leaves the runtime. Windows marks App Installer
    `NonRemovable` wherever it is present (Server 2025 as shipped, Server
    2022 once provisioned), and there `:absent` is an error that changes
    nothing; `system_shim = false` drops just the shim.
  - `winget_package` holds a `version` [range](#version-ranges), or tracks
    the newest with `ensure = :latest` (`winget list --upgrade-available`).
    An installed package outside the range is reinstalled with `winget
    install --version --force`: at the exact version given, or else at the
    newest that `winget show --versions` lists inside the range. It
    takes `scope` (`:user`, `:machine`, compared through `winget list
    --scope`) and `installer_type` (`--installer-type`, e.g. `:wix` for the
    MSI build of `Microsoft.PowerShell`). `installer_type` and `source` pick
    how a package is installed and are not compared, because winget does
    not report either for an installed package. Exit code 0x8A150109
    reports `RebootRequired`, and 0x8A15002B (no applicable upgrade) is
    success.
  - Detection uses the `Microsoft.WinGet.Client` module if Windows
    PowerShell can load it, else `winget export`. The `winget list` table is
    never parsed, because its headers are localized and its columns are
    truncated; only its exit code is read.
  - Every winget resource and the gatherer run the newest `winget.exe`
    under `WindowsApps`, and use `PATH` only when there is none, so they need
    neither the shim nor an App Execution Alias. Put `winget_installed`
    first on a server.

Every source and bucket resource takes `ensure`. Names compare
case-insensitively, as the managers compare them. Every script forces UTF-8
output, so a non-ASCII package name cannot blank a listing. Chocolatey and
Scoop are found on `PATH` first and then in their default locations, so a
manager installed earlier in the same run is usable at once. A missing
manager makes a removal converged, makes a gatherer return the empty shape,
and makes an install fail with a clear error.

`concurrency = "exclusive"` serialises steps of one resource type only. Two
steps for the same manager but of different types, such as a source and a
package, can run at once. Chain them with `requires` when one depends on
the other.

### `windows_account`

Local and Active Directory users and groups:

- `local_user`, `local_group` and `local_group_member`: the SAM. Membership
  is compared by SID, read through ADSI, so a group holding an orphaned SID
  still works. A bare member name means the local account of that name only;
  write domain accounts and built-in principals qualified (`CORP\alice`,
  `NT AUTHORITY\NETWORK SERVICE`).
- `local_user` expiry: `password_never_expires` (true or false) and
  `account_never_expires` (true only) are managed only when set, so a
  playbook that names neither sees no drift. Use both on a service account,
  whose password would otherwise expire after the maximum password age (42
  days on a stock Server). `account_never_expires = false` is an error,
  because it would need an expiry date, which the resource does not take.
  With `ensure = :absent` both are ignored. `password_never_expires` is read
  from the SAM's DONT_EXPIRE_PASSWD flag, not from `PasswordExpires`: an
  account whose password was never set shows no `PasswordExpires` date
  whatever the flag says.
- `ad_user`, `ad_group` and `ad_group_member`: the directory, through the
  `ActiveDirectory` PowerShell module (RSAT-AD-PowerShell, present on every
  DC). `server` picks the DC or domain. `ou_path` is reconciled: an object
  outside it is moved. A group scope change between Global and DomainLocal
  steps through Universal. A member is resolved to one DN, which is both
  what check searches the group for and what apply writes.

Passwords reach PowerShell only through environment variables, so they are
never on a command line or in an error message; write them as
`secret("...")`. Password drift is detected by a logon attempt with the
wanted password and fixed by re-setting it, so there is no "force" flag. Each
check of a drifted password counts as one failed logon toward the account
lockout threshold.

### `windows_domain`

Domain controllers and domain membership:

- `domain_controller`: promotes and demotes. `mode` decides between creating
  a forest and joining an existing domain. The default `:auto` joins when a
  credential is given and creates a forest only when no DC answers and the
  name does not resolve, so a DNS hiccup cannot build a second forest of the
  same name. `ensure = :absent` only demotes a DC of `domain_name`.
- `domain_member`: joins (FQDN or NetBIOS name), renames to `new_name`,
  moves the computer account into `ou_path`, and leaves with
  `ensure = :absent`. SYSTEM and domain accounts read the computer's OU as
  themselves. A local administrator cannot read the directory, so with
  `ou_path` it needs `credential_user` on every run, not only to join.
- `workgroup_member`: puts the machine in a workgroup, leaving its domain if
  it has one. The resource rejects underscores in workgroup names.
- `membership` gatherer: domain or workgroup, role, NetBIOS name, and the
  FSMO roles a DC holds (read over LDAP from the DC itself; `fsmo_known` is
  false when they could not be read).

Promotion needs the `AD-Domain-Services` feature with its management tools
installed first. Joining a domain, or promoting into one, needs the
machine's DNS pointed at a DC of it. Every change that needs a reboot
returns `RebootRequired`, and the step keeps reporting it until the machine
has rebooted. The `ad_matrix` scenario drives the whole lifecycle across
four VMs.

### `windows_network`

- `static_ip`: one manual IPv4 or IPv6 address per step, so several steps
  can share an interface. Only what differs is changed. `gateway` makes the
  interface's default routes exactly that one, and `exclusive` removes other
  manual addresses. Removing the last manual IPv4 address also removes its
  static routes and turns DHCP back on.
- `dns_servers`: the interface's static DNS servers, read from the registry
  rather than the effective list, so DHCP-assigned servers never count. An
  empty list removes them.
- `firewall_rule`: direction, action, protocol, profile, program, service,
  interface, local and remote ports and addresses, display name, group and
  enabled state, all compared the way Windows stores them. When an existing
  rule has a limit (profile, program, service, interface, port or address)
  that the step does not name, the step fails, names the limit and its
  value, and changes nothing. Write the value to keep the limit, or `any` to
  remove it (`profile = :any`). A step that manages a built-in Windows rule
  must therefore name its program and service, and each other limit it has.
  On a new rule a filter left out means any. Only `:tcp` and `:udp` have
  ports: a port with another protocol is an error that changes nothing.
- `firewall_profile`: enabled state, default inbound and outbound action, and
  logging of the Domain, Private and Public profiles. Settings left out are
  not managed.

Names and interface aliases holding wildcard characters (`*?[]`) are
refused, because the cmdlets would expand them to other rules or adapters.

When changing a rule with a port limit to a protocol without ports, clear
that limit with `local_port = "any"` or `remote_port = "any"`. Removal
with `ensure = :absent` still deletes the rule.

### `windows_defender`

- `realtime_protection`: compared against the engine's effective state
  (`Get-MpComputerStatus`). Passive mode, a Group Policy value and Tamper
  Protection are reported as errors that name the cause.
- `exclusion`: path, extension, process and IP address exclusions.
- `preference`: any single `Set-MpPreference` setting. The value is
  converted to the setting's own type and compared in it: enums by name or
  number, times of day, numbers, booleans and lists.

Every resource needs Microsoft Defender Antivirus installed with its
`WinDefend` service running. When another antivirus product has taken over,
they fail with an error that says so. Just after boot, while the service is
running but Defender does not answer yet, they wait up to two minutes for it.

### `visual_studio`

- `instance` installs one Visual Studio 2017 to 2026 instance (Community,
  Professional, Enterprise, Build Tools or the test agent) and keeps its
  `workloads` and `components` installed. `version` is a major (`17`) or a
  vswhere range (`[16.0,17.0)`). `check` compares the listed ids with the
  packages vswhere reports for the instance, so it knows exactly which are
  missing.
  - Missing ids are added with the bootstrapper's `modify --add`. With
    `exact = true`, ids that were selected for the instance (its
    `state.json`) but are no longer listed are removed with `--remove`.
    Dependencies of listed items are never selected, so they stay.
  - Every installer operation goes through the bootstrapper
    (`https://aka.ms/vs/<major>/release/vs_<product>.exe`, `stable` for 18,
    or `bootstrapper`) with `--wait`. A download is retried three times
    and must carry a valid Authenticode signature before it runs. It is kept
    under `C:\Program Files\config-weave\visual_studio`, where only
    administrators can write.
  - Exit 3010 or 1641 is reported as reboot required. Any other failure
    names the exit code's meaning, the newest `dd_setup_*.log` (for SYSTEM
    under `C:\Windows\SystemTemp`) and the lines of its `_errors` log.
  - A running Visual Studio installer is waited for (up to 30 minutes)
    rather than fought with.
  - `product_key` goes in a response file (`--in`) that only SYSTEM and
    Administrators can read, never on a command line.
  - `ensure = :absent` uninstalls the instance.
- `instances` gatherer: every instance with its version, path, channel,
  installed workloads and selected ids.

**Not changed in place.** An instance on another channel than
`channel_url` is reported as an error (moving channels can change the
version line; use `setup.exe modifySettings`). `product_key` and
`include_recommended` apply when the installer runs; neither can be read
back from an instance.

Tests: four grouped VM tests install Build Tools 2022 with its MSBuild
workload, add a component, trim it again with `exact`, and uninstall. One
more installs it on Windows Server 2022.

### `vsix`

`extension` installs or removes one extension:

- `host = :visual_studio`: into every Visual Studio 2017 to 2026 instance
  that `vs_version` and `vs_products` select (Build Tools takes no
  extensions, so it never matches), with `VSIXInstaller.exe /quiet
  [/admin] /instanceIds:<id>`. Exit 1001 (already installed) is success.
  `check` looks for an `extension.vsixmanifest` whose Identity is `id`
  (and whose version satisfies the `version` [range](#version-ranges))
  under the instance's `Common7\IDE\Extensions` and
  `CommonExtensions` (`scope = :machine`) or the running account's
  `%LOCALAPPDATA%\Microsoft\VisualStudio\<major>.0_<instanceId>`
  (`scope = :user`; for SYSTEM also its `SysWOW64` twin, where the 32-bit
  VSIXInstaller's installs land). `source` is a path, a URL or a
  Marketplace item name (fetched at the exact `version`, or at the newest
  version the gallery lists inside the range, or at its newest version when
  `version` is empty) and kept under `C:\Program Files\config-weave\vsix`,
  where only administrators can write; the package must carry `id`, at a version inside the
  range, before it is installed. Nothing runs while that instance's `devenv.exe` is open. A
  per-user uninstall only marks the directory for deletion at the next
  `devenv` start, so the resource deletes what VSIXInstaller left behind.
- `remove_parts` installs a copy of the package without some parts. The
  copy is made with `System.IO.Packaging`: signatures are removed, the
  parts deleted, their manifest `Location` dropped and `manifest.json`'s
  hashes brought up to date. Use it when a nested dependency is older than
  the copy already installed, which VSIXInstaller otherwise refuses.
- `host = :vscode`: through the `code` CLI (VS Code, Insiders or VSCodium,
  found in the usual install directories or set with `code`), compared on
  `--list-extensions --show-versions`. A Marketplace install with a range
  installs `id@<newest matching>`; pre-release versions are skipped. With `user`, the CLI gets
  `--extensions-dir` and `--user-data-dir` under that user's profile, so
  a run as SYSTEM installs for the user, not for SYSTEM.

This package does not depend on `visual_studio`; it carries its own
vswhere code. Run `visual_studio.instance` first (with `requires`) when
both are in one play.

Tests: Visual Studio Community 2022 with only the core editor, test
packages built in setup (plain, per-user, and a nested-dependency pair
in the shape of the SSAS/SSRS project extensions) plus one Marketplace
extension, and the portable VS Code zip with a local package for another
user and one pinned Marketplace extension. Visual Studio 2022 only takes
VSIX v3 packages (with `manifest.json` and `catalog.json`), so the test
packages carry both. The VS Code installs also run on Windows Server 2022.

### `mssql`

Install and configure Microsoft SQL Server on **Windows** (silent `setup.exe`)
and **Linux** (the Microsoft repository plus `mssql-conf`), then converge
T-SQL-driven settings through `sqlcmd`. Every resource compares every param it
takes on an object that already exists and fixes the difference, and every
resource that creates something takes `ensure = :absent`.

- `instance`: install, reconcile or uninstall an instance, with `sqlcmd`
  (`install_tools`: go-sqlcmd on Windows, mssql-tools18 on Linux). Windows
  setup reads a generated `ConfigurationFile.ini` that only SYSTEM and
  Administrators can read, so `sa_password` never reaches a command line.
  A `setup_path` or `tools_msi_url` download, and the default go-sqlcmd MSI,
  must match `setup_sha256` or `tools_sha256`; without one it must carry a
  valid Microsoft signature. Nothing runs before that check.
  On Windows each component in `features` is detected under its own
  `Instance Names` key (`SQL` for the engine, `OLAP` for Analysis Services,
  `RS` for the Reporting Services feature of 2016 and older), and a component
  missing from an existing instance is installed on its own, as is an engine
  sub-feature that is added to `features` later (`REPLICATION`, `FULLTEXT`,
  `DQ`, `POLYBASE`, `ADVANCEDANALYTICS`). A sub-feature that
  setup did not record although it succeeded is an error, and setup does not
  run for it again while its record stays the same. A requested sub-feature, or
  the engine, that setup recorded as not completely installed (a value other
  than 1) is an error too, and setup does not start for it: the error names
  the recorded value and gives the `setup.exe` command that uninstalls it, and
  the next run installs it again. `POLYBASE` on SQL Server 2022 can only be
  installed by an administrator account: setup fails for SYSTEM, so adding it
  to an existing engine is refused then before setup starts. A new instance
  with it is refused too when the machine is in no domain and the product
  version of `setup.exe` is 16.0. The engine restarts after `POLYBASE` is added to it.
  When that run ends in an error because setup did not record another feature,
  the next run restarts it. A machine can have it on one instance only. An
  existing engine without `sqlcmd` gets it before anything is compared. Analysis Services takes `as_server_mode`, `as_collation`, `as_sysadmin_accounts`
  and `as_data_dir`/`as_log_dir`/`as_temp_dir`/`as_backup_dir`; an AS-only
  install gets no engine options. Linux derives the repository from
  `/etc/os-release` and sets the collation at `mssql-conf setup`. On an
  existing instance it reconciles security mode, TCP, default directories,
  sysadmin accounts and the sa password (Windows engine), the AS collation,
  log/temp/backup directories (in `msmdsrv.ini`, with a service restart) and
  server administrators (through AMO), and the edition and sa password
  (Linux).
- `analysis_services_setting`: one Analysis Services server property, named
  as SSMS shows it (`ThreadPool\Process\MaxThreads`). It edits that element
  of the instance's `msmdsrv.ini` in place, keeping the rest of the file's
  bytes, and restarts the AS service only when the value changed or an
  earlier restart failed.
- `reporting_services`: install, upgrade or uninstall SSRS 2017+ or Power BI
  Report Server from its standalone installer, with its edition and version
  compared on an installed server. `version` is a
  [version range](#version-ranges): `15.0` is any 15.0.x (SSRS 2019).
- `reporting_services_config`: what Report Server Configuration Manager
  does, through the report server's WMI provider: service account, catalogue
  database (created if missing, never dropped), the account's rights,
  database connection, web service and portal virtual directories and URLs,
  and initialisation. Covers SSRS 2016 to 2022 and Power BI Report Server.
- `mds_database`, `mds_web_application` (SQL Server 2019 and older): a
  Master Data Services database and its IIS web application, created the way
  MDS Configuration Manager creates them. MDS has no command line, so both
  call the internal classes of `Microsoft.MasterDataServices.Configuration.dll`
  through reflection, kept in `lib/mds.jrh`. A newer MDS is refused with an
  error rather than guessed at. The web application needs the IIS role
  services Microsoft lists for MDS (it names any that are missing) and a
  Windows user as the pool identity.
- `server_setting`: any `sp_configure` value. It compares the configured value,
  so a restart-only option converges and warns until SQL Server restarts.
- `login`: SQL or Windows logins with password (compared with `PWDCOMPARE`),
  enabled state, default database and language, password policy and server
  roles.
- `database`: recovery model, collation (`ALTER DATABASE … COLLATE`), owner
  and compatibility level.
- `database_user`: login mapping (repairs orphaned users), default schema and
  roles.
- `server_role`, `database_role`: a user-defined role with its owner and
  members. Members that are not listed stay. `ensure = :absent` takes the
  members out and drops the role.
- `permission`: `GRANT`, `GRANT ... WITH GRANT OPTION` or `DENY` for a login,
  user or role on the server, a database, a schema or an object, chosen with
  `scope`. It compares the entry on that securable itself, not rights from a
  role or a wider scope. `ensure = :absent` revokes a grant and a deny alike,
  whoever made them. A grant option that the principal used is taken away only
  with `cascade = true`, because SQL Server revokes what it granted too.
  Permissions on single columns are not compared, but SQL Server drops them
  when the same permission is granted on the whole table.
- `database_cdc`, `cdc_table`: Change Data Capture at the database and table
  level.
- `tcp`: the TCP/IP protocol and static port (registry on Windows,
  `mssql-conf` on Linux), then an engine restart that brings SQL Server Agent,
  and any other running service that depends on the engine, back. One that
  does not start then is started by the next run, or that run fails with an
  error; the restarts of `instance` and `availability_group` do the same.
- `replication_distributor`, `replication_publisher`: a local distributor
  (retried until this server is registered as its publisher) and publishing
  databases.
- `database_mail`: a Database Mail profile and SMTP account.
- `agent_job`: a single-step Agent job with an optional managed schedule.
- `availability_group`: enable HADR (waiting for the restart) and create a
  single-replica availability group, `CLUSTER_TYPE = NONE` by default. Linux
  endpoints need `endpoint_certificate`.
- `instance_info` gatherer: version, edition, collation and HADR state.

Every T-SQL resource takes `server`, `instance`, `sql_user`, `sql_password` and
`trust_server_certificate`. Omit `sql_user` to use integrated (Windows)
authentication. `sql_password` reaches `sqlcmd` through `SQLCMDPASSWORD`, and
batches go in on stdin, so neither appears on a command line.
The package disables `sqlcmd` variable substitution with `-x` so SQL Server
receives literal `$(...)` text in login passwords and Agent job commands.
Every T-SQL resource needs `sqlcmd`, so run `instance` first or install the
tools yourself.

`trust_server_certificate = true` accepts the server certificate without
validating it (`sqlcmd -C`), and `false` validates it over an encrypted
connection (`sqlcmd -N`). When it is omitted, the certificate is trusted only
if `server` names this machine: empty, `(local)`, `localhost`, a loopback
address or the machine's own host name (on Windows also with its domain).
`reporting_services_config` applies this to `database_server`.
`mds_database` and `mds_web_application` take the param too, for the queries
they run through `sqlcmd`.

The password policy applies to existing SQL logins too. It can reject a new
or changed password but leaves an unchanged password in place. To retain
the earlier defaults, set `check_policy = false` for the login and
`trust_server_certificate = true` for connections to a remote server.

**Not changed in place.** These differences are reported as errors, never
ignored:

- a server collation (needs the system databases rebuilt);
- an Analysis Services server mode (fixed by setup) or data directory
  (moving it would orphan the databases under the old one);
- a Reporting Services install folder;
- an MDS database's collation or system administrator;
- a Windows edition (needs `setup.exe /ACTION=EditionUpgrade` with a key);
- a Linux major version (a one-way upgrade);
- a login's authentication type, unless `recreate_on_auth_change` is set;
- a CDC capture instance's options, unless `recreate_on_change` is set;
- an availability group's cluster type;
- the distribution database of a configured publisher.

A restart that fails in `instance`, `tcp` or `analysis_services_setting` is
done again by the next run, although the setting is right by then: a mark
(under `HKLM\SOFTWARE\config-weave\mssql\restart`, or
`/var/lib/config-weave/mssql/restart` on Linux) names the service until it has
restarted. A restart by hand counts too, and `restart = false` leaves no mark.

Shared features (`IS`, `MDS`, …) in `features`, the parts of the code `SQL`
and engine codes not named above are installed only with their component, and
are not compared on an existing instance. With `config_file` no engine
sub-feature is compared, and neither a sub-feature nor the engine is checked
for being not completely installed. Database Mail cannot read back an
SMTP password, so bump `password_revision` to push a new one.

Tests: eight container tests (`config_converges`, `reconcile`, `permissions`,
`replication`, `replication_absent`, `availability_group`, `server_certificate`,
`server_certificate_go_sqlcmd`) run against the official 2022 image, and two
(`linux_restart_fails`, `linux_restart_retried`) with a stand-in `mssql-conf`
and `systemctl`. Three Ubuntu 24.04 VM tests cover the Linux install, a missing
`sqlcmd` and removal. `win_tools_added` covers a missing `sqlcmd` on Windows
(`win_tools_added_server2022` on Windows Server 2022), and the
`analysis_services_setting` Windows VM test edits two seeded `msmdsrv.ini`
files and compares them byte for byte. The `win_install` vmlab
scenario covers the Windows install, instance reconcile, TCP restart and
availability group; `win_bi` covers Analysis Services, Reporting Services and
Master Data Services on SQL Server 2019 (about 28 minutes, 1.5 GB of media);
`win_reconcile` covers failed restarts, added features and a missing `sqlcmd`
on an existing engine; `win_polybase` covers `POLYBASE` on SQL Server 2022,
its refusal for SYSTEM, and a feature or an engine that is not completely
installed. Two scenarios need no SQL Server media:
`win_restart_retry` covers failed restarts, an Agent left stopped, a feature
that setup did not record or not as completely installed, and `POLYBASE`, with
stand-ins for the services, `sqlcmd` and setup, and `win_download_checks` what
`instance` runs from a URL.

## Development

```sh
just ci::check          # validate all packages and the harness playbook
just validate           # run validation directly
just test               # everything: container tests, VM tests and scenarios
just test linux_files   # one package
just test mssql:config_converges   # one test
just docs
```

Run the [convergence tests](AGENTS.md#test-resource-changes) for each
resource you add or change.

Every test runs in a disposable vmlab instance and requires KVM. For a
**container** test declaring `image`, vmlab boots the OCI image in a
micro-VM. A test declaring `template` provisions a full **VM** for tests
that need a real init system, their own kernel, a reboot or a Windows guest.
An unfiltered `just test` runs both kinds plus the scenarios, so
it needs vmlab with the `x86_64/alpine-3.23`, `x86_64/debian-13`,
`x86_64/fedora-44`, `x86_64/ubuntu-24.04`, `x86_64/windows-server-2025` and
`x86_64/windows-server-2022` templates. Filter to a package or `package:test`
while iterating — the container tests need no template at all. That is why `just test` sits outside
`ci::check`: it is KVM-bound and slow, so convergence stays a deliberate human
action and the merge bar does not claim to prove it.

The Windows tests run on Windows Server 2025. `mssql`, `visual_studio`, `vsix`
and each `windows_*` package also have at least one small test on Windows
Server 2022, with `2022` in its name. No test runs on a Windows client or on an
older server.

A Windows test also needs a Windows build of config-weave to copy into the
guest. config-weave finds the installed release exe at
`~/.local/share/config-weave/bin/config-weave-windows-x86_64.exe` on its own,
so `just test windows_network` needs no extra setup once that file is in
place. Without it, a Windows test fails with "no windows test binary was
found".

## Package managers

### `linux_packages`

`linux_packages` has one gatherer, `package_manager`. It returns `manager`, a
symbol naming the host's package manager, and `known`, false when nothing was
found. Use it to choose between the per-manager packages: `linux_apt`,
`linux_dnf`, `linux_zypper`, `linux_pacman`, `linux_apk` and `linux_flatpak`.
It manages nothing itself.

Detection checks the files each manager installs and takes the first match,
in this order:

1. `:rpm_ostree`, when `/run/ostree-booted` exists. Fedora Atomic and CoreOS
   ship dnf5 too, so this comes before the dnf family.
2. The system managers: `:apt`, `:dnf5`, `:dnf`, `:microdnf`, `:yum`,
   `:tdnf`, `:zypper`, `:pacman`, `:apk`, `:xbps`, `:emerge`, `:eopkg`,
   `:swupd`, `:urpmi`, `:slackpkg`, `:opkg`.
3. The ecosystem managers, only when no system manager was found: `:flatpak`,
   `:snap`, then `:nix` (`/nix/store` and a `nix-env` in a profile) and `:guix`
   (`/gnu/store` and a `guix` in a profile).
4. `:unknown`.

A Debian host with flatpak installed is `:apt`. Several symbols (`:snap`,
`:nix`, `:xbps` and others) have no package in this library behind them.

### `linux_apt`, `linux_dnf` and `linux_zypper`

The three rpm and deb managers share a shape: `package`, `cache_updated`,
`repository`, a signing key resource and a hold or lock.

- `package` installs, pins an exact version, or removes. `version` is an
  exact pin, never a range: a value that starts with `^`, `~`, `>`, `<` or
  `=`, or holds `||`, a space or a `*` wildcard, or is or ends in an `x`
  part, is refused with an error saying distro packages take no ranges. A
  `~` or `-` inside a version (`1.0~rc1-1`) is an ordinary pin. A pin below the
  installed version is installed as a downgrade (`--allow-downgrades`,
  `downgrade`, `--oldpackage`); a pin installs once and does not stop
  upgrades, which is what the hold or lock is for. `:absent` refuses to
  remove a package that other installed packages depend on, since every
  manager would silently take them too, unless `remove_dependents = true`.
  A held or locked package is an error to change. On dnf and zypper, `name`
  may also be a capability or file path, and `version` matches `VERSION`,
  `VERSION-RELEASE` or `EPOCH:VERSION-RELEASE` on any installed instance.
  apt treats a removed package whose conffiles remain (`rc`) as absent.
  On apt, `:present` also accepts a name that an installed package provides
  (`awk`, `mail-transport-agent`) when no package index offers a real package
  of that name and `version` is empty. An empty index also satisfies that
  condition, so run `cache_updated` first. `:absent` looks only for a package of
  that exact name, as `apt-get remove` does; `remove_providers = true` also
  removes every installed package that provides it.
- `cache_updated` refreshes when its own stamp is older than `max_age`, or
  when the manager's sources changed since (`/etc/apt/sources.list*`,
  `keyrings` and `trusted.gpg.d`; `/etc/yum.repos.d`; `/etc/zypp/repos.d`).
  apt treats a failed fetch as an error and leaves the stamp unchanged
  even when apt-get exits successfully. dnf forces the refresh past
  `metadata_expire`. zypper treats a repository that fails to refresh as an error.
- `repository` — apt writes `<name>.list` or, with `format = :deb822`,
  `<name>.sources`; dnf writes a `.repo` file; zypper manages a repository
  by alias with `url`, `name`, `enabled`, `autorefresh` and `gpgcheck`. A
  login goes into zypper's `username` and `password`, which are kept in
  `/etc/zypp/credentials.d/config-weave-<alias>` (mode 0600); a password in
  `url` is refused. With `username` set, `url` must also omit any fragment
  (`#...`), user name or `credentials=` query parameter.
- apt `signing_key` writes an armored `.asc` for `signed-by`; `dearmor =
  true` (default false, needs gpg) also keeps a binary `.gpg` current.
  dnf and zypper `gpg_key` import a key into the rpm database and check it
  there as well as its `/etc/pki/rpm-gpg/<name>.asc` copy; zypper's can
  fetch the key once from a `url`. No gpg is needed. When `content` changes,
  the keys of the old file are removed from the rpm database, so a rotated
  key is no longer trusted. To remove a key that no file holds any more, use
  `ensure = :absent` with that key as `content`.
- apt `hold` (`apt-mark`), dnf `hold` (versionlock: needs dnf5-plugins,
  python3-dnf-plugin-versionlock or yum-plugin-versionlock) and zypper
  `lock` (`addlock`) match names exactly. On apt, a name with the native
  architecture (`bash:amd64`) is the same hold as the name without it.
- apt `debconf_selection` pre-seeds an answer, compares its type, passes
  values through the environment (safe for `:password`), and with
  `:absent` unregisters the question.
- zypper: exit codes 100-103 are success and 102 reports `RebootRequired`;
  `gpg_auto_import_keys` opts in to `--gpg-auto-import-keys`.

apt waits up to five minutes for the dpkg lock and zypper for the zypp
lock. Resources that take the manager's lock also share a lock group, so
their steps never run at the same time, whatever their resource type:
apt's `package`, `cache_updated`, `hold` and `debconf_selection` (`"dpkg"`);
dnf's `package`, `cache_updated`, `gpg_key` and `hold` (`"rpmdb"`); every
zypper resource (`"zypp"`).

### `linux_apk`

- `package` matches `name` exactly against `/etc/apk/world`, so a pin or
  constraint (`tree=2.1.1-r0`, `xz>=5`) or a tag (`tree@testing`) is
  compared as written, and a package installed only as a dependency is added
  to world. `:absent` fails, with apk's output, when other installed
  packages need the package, unless `remove_dependents = true` (`apk del -r`).
- `cache_updated` runs `apk update` when its own stamp is older than
  `max_age`, or when `/etc/apk/repositories`, `repositories.d` or `keys`
  changed since.
- `repository` manages one whole line of `/etc/apk/repositories`, including
  any `@tag`; commented lines do not count.
- `signing_key` writes `/etc/apk/keys/<name>.rsa.pub` from `content`, or from
  a `url` checked against `sha256`.

Every apk call waits up to five minutes for apk's database lock, and
`package` and `cache_updated` share the lock group `"apk-db"`.

### `linux_pacman`

- `package` accepts a package, a name an installed package provides, or a
  group. It installs with `pacman -S --needed` and never syncs, so run
  `cache_updated` first. `:absent` fails when other packages depend on the
  package.
- `cache_updated` runs `pacman -Sy` when its stamp is older than `max_age`,
  or when `pacman.conf` or `pacman.d` changed since.
- `aur_package` builds with yay or paru (`helper = :auto`, `:yay`, `:paru`)
  as `user`, through `sudo -H` from that user's home. The helper must be on
  the user's PATH, and the user needs passwordless sudo. Removal is plain
  `pacman -R` and needs neither. `aur_cache_updated` is the helper's `-Sy`:
  neither helper caches AUR metadata.
- `repository` owns a `[name]` section of `pacman.conf`: `servers` and
  `siglevel`.
- `key` adds a key from `content` or a keyserver and locally signs it. It
  needs an initialised keyring (`pacman-key --init`): without one, check
  reports not configured and apply fails.
- `hold` manages `IgnorePkg` entries in `[options]`.

pacman has no lock wait, so every pacman call first waits up to five minutes
for `db.lck` to go. `package`, `cache_updated`, `aur_package`,
`aur_cache_updated` and `key` share the lock group `"pacman-db"`;
`repository` and `hold`, which both rewrite `pacman.conf`, share
`"pacman-conf"`.

### `linux_flatpak`

Every resource works on one installation: `installation = :system` (the
default) or `:user`, which is root's, since config-weave runs as root.

- `package` installs an app (`kind = :app`) or a runtime (`kind = :runtime`)
  from `remote`. It also checks which remote the installed copy came from,
  and reinstalls from `remote` when it differs.
- `remote` adds the remote, re-enables a disabled one (Fedora ships flathub
  disabled), and reconciles `url` and `gpg_verify`. A `.flatpakrepo`
  descriptor URL is only read when the remote is added. `:absent` fails
  while anything installed came from the remote.
- `updated` runs `flatpak update`, which upgrades every installed app and
  runtime in the installation. This is not a metadata refresh: running apps
  keep their old version until restarted.

All three share the lock group `"flatpak"`, since flatpak takes one lock per
installation.

### Ordering

A lock group stops two steps that contend for the manager's lock running at
once, but it does not order them. Order them with `requires`, for example a
repository and its key before `cache_updated`, and `cache_updated` before
`package`.
