# Architecture Notes

## Optional US VPS relay

When `~/Library/Application Support/Claude VPS Relay/policy.json` exists, the app
adds a colored New York clock (`NY HH:mm`) to the menu bar and schedule row to the dashboard. The
approved window is Monday-Friday 09:00 inclusive to 18:00 exclusive, using
`America/New_York` for daylight saving. Missing relay configuration keeps existing
behavior; malformed configuration is gray and never appears open.

The relay's SSH accounting sync writes usage-only Claude JSONL under its `usage/`
directory and normalized quota windows to `quota-capture.json`. Assistant records
contain only timestamps, hashed session/message IDs, model IDs and token counters;
user records contain only timestamps and hashed IDs for turn counting. No prompts,
responses, source files, original project paths or OAuth credentials are copied.
The existing Claude scanner reads this additional source, retaining local history.
Cache creation totals and split counters are canonicalized by the exporter so a
single write is never counted twice.

In this mode the app reads Claude quota only from the VPS snapshot, disables its
local Claude OAuth refresh and local Claude service-status request, and does not
borrow local credentials as a fallback. Unknown remote quota stays unavailable;
old quota keeps the existing stale marker. The SSH synchronizer can download
accounting and refresh remote quota at any hour. Policy version 2 uses
`outside_hours_mode: warn`: the colored schedule and terminal messages are
reminders only, so outside-hours calls remain available and sessions are not
terminated at 18:00. Existing local model-routing
settings still describe local configuration; remote model choices belong to the
VPS Claude Code session.

Read-only verification: `CodexTokenMeter --print-us-relay`. This reads local
accounting snapshots and never contacts a model or queries credentials.
`--use-claude-menu-quota` replaces an Aiberm menu slot with Claude's five-hour
remaining quota, preserving an existing Codex slot. It changes only local display
preferences; the quota itself continues to come from the VPS snapshot.
`--open-dashboard` opens the installed app's actual popover for manual inspection;
it uses the normal status-button flow and does not substitute demo data.

## Current Assessment

The app is a small native macOS menu bar utility built directly with `swiftc`. Source is split by responsibility under `Sources/CodexTokenMeter`, while `main.swift` remains the only file with top-level command-line and `NSApplication` startup code.

The split is intentionally conservative: code moved by section, with behavior preserved. Future work should use the file map below and avoid changing accounting semantics while working on UI or copy.

## Source Map

- `Sources/CodexTokenMeter/DomainModels.swift`: token usage structs, report rows, account usage snapshots, API cost estimate structs.
- `Sources/CodexTokenMeter/LocalizationSettings.swift`: app language, localized text, currencies, user defaults, launch-at-login, external API cost file, quota warning settings.
- `Sources/CodexTokenMeter/LiveQuotaStatus.swift`: quota view selection, rate window pacing, OpenAI/Codex status-page reader.
- `Sources/CodexTokenMeter/CostEstimation.swift`: weekly reset observations, `QuotaCycleStore` per-reset-cycle usage history (5h and weekly windows, keyed by `resetsAt` with drift tolerance; legacy seeds are rebuilt in file version 2 from observed usage-drop events so ranges are contiguous and mid-cycle promo refreshes survive), historical quota-value estimates, API-equivalent allocation helpers.
- `Sources/CodexTokenMeter/ScannerReaders.swift`: rollout JSONL scanner/cache plus direct, read-only ChatGPT backend readers for live quota, Profile API usage, and reset credits.
- `Sources/CodexTokenMeter/OpenCodeTokenScanner.swift`: read-only scanner for the local OpenCode / OpenChamber SQLite session database. Assistant message rows carry per-message token totals (summed directly, not delta-counted), and subagent sessions are included. Its reports merge into the API partition everywhere that partition is built.
- `Sources/CodexTokenMeter/ClaudeTokenScanner.swift`: Claude Code local JSONL scanner, usage aggregation, and repo-insight adapter.
- `Sources/CodexPetBar/AntigravityActivityReader.swift`: Task Bar's read-only Antigravity / Gemini SQLite conversation reader (`~/.gemini/antigravity{,-ide,-cli}/conversation_summaries.db`), enriched with cached `transcript.jsonl` model/token counters and Markdown-stripped previews. Clicking an Antigravity task activates `/Applications/Antigravity.app`.
- `Sources/CodexPetBar/ClaudeHomeActivityReader.swift`: Task Bar's read-only Claude Desktop Home conversation-list reader. It decompresses Chromium's externalized IndexedDB values locally and extracts only conversation metadata needed for recent-task rows.
- `Sources/CodexPetBar/OpenCodeActivityReader.swift`: Task Bar's read-only OpenCode / OpenChamber SQLite session reader. It uses persisted role/completion data for activity state, adds text previews and message turns, and expires non-pinned stopped sessions after a short diagnostic window.
- `Sources/CodexPetBar/TaskCostEstimator.swift`: Task Bar's per-task API-equivalent cost estimator. It reuses the shared built-in model rates and reads AI Token Meter's existing manual/OpenRouter pricing caches without fetching or writing data.
- `Sources/CodexTokenMeter/BuiltInAPIModelRates.swift`: pure built-in API-equivalent model rates compiled into both AI Token Meter and Task Bar so the two apps do not drift on fallback pricing.
- `Sources/CodexTokenMeter/StorageScanner.swift`: read-only local disk usage scanner for `~/.codex` and `~/.claude`; categorizes files, assigns cleanup risk, buckets 90-day growth by file modification day, and attributes session-log bytes to projects by reading only the head of each session JSONL for its `cwd`. It never deletes anything. `StorageSnapshotCacheStore` persists the last snapshot so the storage page can show cached results instantly while a background rescan runs.
- `Sources/CodexTokenMeter/DashboardViews.swift`: status item popover, rings, bullet quota display, charts, service-status chip.
- `Sources/CodexTokenMeter/DetailsWindow.swift`: details-window controller plus `UsageDetailsView` state, navigation, lifecycle, shared control setup, preferred-height calculation, and event dispatch. Page drawing belongs in the focused files below.
- `Sources/CodexTokenMeter/OverviewDetailsDrawing.swift`: overview metric cards, reset-credit countdown, source/model summaries, and related tooltip drawing.
- `Sources/CodexTokenMeter/InsightsDetailsDrawing.swift` and `InsightsDetailsCopy.swift`: repository-insight list/detail/heatmap/time views and their localized product copy.
- `Sources/CodexTokenMeter/CalendarQuotaDetailsDrawing.swift`: calendar selection details, Profile API fallback presentation, quota-cycle history, and legacy cost helpers still shared by those pages.
- `Sources/CodexTokenMeter/SettingsCostDetailsDrawing.swift`: settings-page sections and retained cost-history/ring drawing helpers.
- `Sources/CodexTokenMeter/ContributionDetailsDrawing.swift`: about page plus the contribution calendar grid, range summaries, and calendar hover details shared by overview/calendar.
- `Sources/CodexTokenMeter/StorageDetailsDrawing.swift` and `StorageDetailsCopy.swift`: read-only storage-page layout, controls, charts, project rows, tooltips, export UI, and localized copy.
- `Sources/CodexTokenMeter/DetailsDrawingPrimitives.swift`: shared AppKit panels, buttons, text alignment, donut paths, and contribution intensity colors.
- `Sources/CodexTokenMeter/ModelDetailsSupport.swift`: model-page filtering, sorting, unknown-label suppression, table-height calculation, and model/pricing coverage metrics. Keep these data transformations separate from AppKit drawing.
- `Sources/CodexTokenMeter/ModelDetailsDrawing.swift`: model-page source rows, full model table, share bar, data-trust panel, and hover tooltip drawing. It extends `UsageDetailsView` and uses only the module-internal drawing primitives and state explicitly exposed by `DetailsWindow.swift`.
- `Sources/CodexTokenMeter/CodexModelRoutingStore.swift`: read/write support for Codex global and trusted-project defaults. It discovers Codex Desktop projects, reads the local model catalog, and updates only top-level `model`, `model_reasoning_effort`, `model_context_window`, `model_auto_compact_token_limit`, and `plan_mode_reasoning_effort` keys while preserving unrelated TOML content. Codex has no separate `plan_mode_model` key: Plan always uses the selected run-strategy model.
- `Sources/CodexTokenMeter/CodexModelRoutingProtection.swift`: optional Token Meter authority state for Codex defaults. When enabled, it persists the model-routing keys selected in Token Meter and runs an app-lifetime config watcher that restores only those keys after an external rewrite, even before the details window is opened; unrelated Codex configuration remains untouched.
- `Sources/CodexTokenMeter/ClaudeModelRoutingStore.swift`: read/write support for Claude Code user defaults and private project overrides. It preserves unrelated JSON settings, updates `model`, `effortLevel`, `autoCompactWindow`, and the early-compaction percentage in `env`, and writes project overrides to `.claude/settings.local.json` so shared repository configuration is not changed. Linked Git worktrees resolve that local file to the main checkout root, matching Claude Code v2.1.211+. For the current Opus alias, global effort is also saved under `modelSettings.claude-opus-5-5` because that model ignores the legacy user-level `effortLevel`; project-local `effortLevel` still applies. The compaction window changes only the auto-compaction calculation; it does not enlarge a model's actual context capacity.
- `Sources/CodexTokenMeter/ModelRoutingDetailsDrawing.swift`: the native global/project default-model page, including search, inherited/overridden filtering, inline model and reasoning controls, and effective inheritance state.
- `Sources/CodexTokenMeter/DiagnosticsDetailsDrawing.swift`: diagnostics-page source health, API file, tool detection, and local log probe rendering. Keeping these read-only probes out of the window orchestrator makes their filesystem work and UI presentation easier to review together.
- `Sources/CodexTokenMeter/CodexConfigWatcher.swift`: debounced directory watcher for global and per-project Codex or Claude routing inputs. It compares target file contents after directory events so atomic config replacement is detected without refreshing for unrelated project-file changes.
- `Sources/CodexTokenMeter/AppDelegate.swift`: timers, background scan queues, live refresh orchestration, settings callbacks.
- `Sources/CodexTokenMeter/FormattingCostHelpers.swift`: number formatting, date helpers, weekly/monthly cost rows.
- `Sources/CodexTokenMeter/CLIHelpers.swift`: CLI argument parsing and dashboard snapshot rendering.
- `Sources/CodexTokenMeter/main.swift`: `--print`, `--print-live`, `--print-profile`, `--print-service-status`, `--render-dashboard`, and app startup.
- `Resources/`: app icon, header logo, status bar template icon.
- `Tools/`: local Swift scripts that generate icon/logo assets.
- `build.sh`: creates the `.app` bundle and compiles all Swift sources under `Sources/CodexTokenMeter`.
- `install.sh`: builds, replaces `/Applications/AI Token Meter.app`, removes the old `/Applications/Codex Token Meter.app` bundle, and launches the renamed app.
- `package_dmg.sh`: builds, ad-hoc signs, and creates a DMG.

## Runtime Data Flow

1. `CodexTokenScanner` scans rollout logs from `AppSettings.logFolderURLs`, including Codex's migrated `.jsonl.zst` histories. `RolloutDataReader` streams all Zstandard frames through an existing local `zstd` executable (Homebrew or `/usr/bin`), retains only accounting/lifecycle records in memory, and never expands or modifies the source files on disk. When both `.jsonl` and `.jsonl.zst` exist at the same logical path, only the plain file is counted. Decoding failures are reported to stderr and never cached as empty successes. The existing parsed-cache schema is unchanged; compressed paths have separate size/mtime-validated entries.
2. It parses `session_meta.model_provider`, `turn_context.model`, and cumulative `token_count` rows. Non-subscription providers (anything other than the known Codex subscription providers) and provider-qualified model IDs such as `anthropic/...` or `google/...` are classified as API-billed usage. Codex reports exclude those events, API reports include them, and All merges the partitions exactly once. Model-name fallbacks exist only for legacy DeepSeek rows that predate provider attribution.
3. `ClaudeTokenScanner` scans Claude Code JSONL logs from `AppSettings.claudeLogFolderURLs`, reads assistant `usage` records, dedupes partial/final assistant snapshots by message ID, and aggregates usage by hour, day, session, model, and repository.
4. `OpenCodeTokenScanner` reads OpenCode / OpenChamber assistant messages from the local SQLite store. Message tokens are per-message counts mapped with Claude-style inclusive input (`input + cache.read + cache.write`). The report merges into the API partition alongside provider-attributed rollout events and the optional external import file.
5. Day/week/month Codex windows can reuse day-level parsed-rollout caches; rolling `24h` windows stay event-based. Claude and OpenCode scans stay file/event based.
6. Task Bar separately reads Claude Desktop's local Home conversation-list cache from the claude.ai IndexedDB blob directory and recent OpenCode sessions from the local SQLite store. The user chooses one Codex home directory, one Claude root directory, and one OpenCode directory in Task Bar's local settings; the readers never write to those sources. Home rows use cached `updated_at` as recent/unread activity and never infer a running state because the persisted list does not expose generation status. OpenCode rows rely only on persisted role and completion state.
   When a row has a recognized model plus detailed input/cache/output counters, its optional Hover cost field shows an API-equivalent USD estimate. Missing counters or unknown prices suppress the row instead of guessing. This is not a subscription charge.
7. `LiveRateLimitReader` reads `https://chatgpt.com/backend-api/wham/usage` directly with the existing local ChatGPT credentials. The response is cached in memory, successful snapshots are persisted, and failures use 1/5/15-minute backoff without launching Codex processes.
8. `ClaudeOAuthUsageRefresher` refreshes Claude quota through the read-only OAuth usage endpoint during the normal live-refresh cycle. The `cedar_ember=1` usage extension can also return Claude Code reset grants; these are held in memory for at most ten minutes and shown only when the response explicitly marks the account eligible and a grant remains valid. Missing or surface-ineligible data is unknown, not zero. The extension is undocumented and requires a recent Claude Code user-agent prefix, so the app identifies itself in the suffix and falls back to the plain usage URL if the extension is rejected. It never calls a reset-consumption endpoint. Overview uses the same expiry/countdown renderer and one-second redraw timer for Codex and Claude reset grants. The All overview places the two platforms side by side, and the overview omits the model-summary card (full model details remain in the Models section). App launch checks only legacy ACL metadata and silently reuses an existing persistent `/usr/bin/security` grant; it never requests Keychain access automatically. A new or revoked grant can be requested only through the explicit `--grant-claude-keychain` command, where choosing **Always Allow** persists Apple's stable system tool in the legacy decrypt ACL instead of authorizing each newly built AI Token Meter CDHash. Before every background read, the app checks the ACL and login-keychain lock state without decrypting the item; missing persistent authorization or a locked keychain silently falls back to statusline/cache data instead of launching a password dialog. Keychain credential reads and rotated-token writes both run through the stable `/usr/bin/security` executable, so app rebuilds do not accumulate obsolete trusted-application entries. Writes use `security -i` over stdin to keep the JSON credential out of process arguments and avoid the 128-byte limit of the direct interactive `-w` prompt. Rotated OAuth credentials are written back to their original shared source so Claude Code and AI Token Meter stay on the same refresh-token version. File-based credentials at `~/.claude/.credentials.json` are atomically written with mode `0600`. `ClaudeStatuslineStore` also captures optional Claude Code statusline `rate_limits` via `--claude-statusline` and exposes them as a local `LiveRateLimit` with `id=claude`.
9. `AccountUsageReader` reads `https://chatgpt.com/backend-api/wham/profiles/me` when Profile API totals are enabled and falls back to its last persisted snapshot when unavailable. Reset-credit details use the corresponding read-only `wham` endpoint and cache.
10. `CodexServiceStatusReader` reads `https://status.openai.com/api/v2/summary.json` for Codex component status.
11. `OpenRouterPricingCatalog` reads the public `https://openrouter.ai/api/v1/models` catalog at most once per day and persists only model identifiers and token rates. `AppDelegate` merges subscription Codex scans, Claude scans, provider-attributed API scans, optional external `api-usage.json`, Profile API totals, live quota limits, service status, and cost reference reports into `DashboardState`. The menu dashboard can seed this state from the last aggregate dashboard cache and last successful live quota cache while fresh scans run.
12. `DashboardView` renders the menu popover; `UsageDetailsView` renders details pages directly with AppKit drawing.

## Accounting Invariants

- Rollout `token_count` counters are cumulative within a rollout. Usage must be calculated as a non-negative delta from the previous counter.
- Claude Code assistant usage records are per-message counts. Do not delta them like Codex cumulative `token_count` rows.
- Claude Code can write partial and final assistant snapshots with the same message ID. Keep the final/largest token snapshot instead of summing duplicates.
- `Usage.total` should be treated as the source total for display and API-equivalent coverage.
- `freshInput = input - cachedInput`, clamped at zero.
- For Claude Code, `cache_read_input_tokens` maps to cached input. `cache_creation_input_tokens` and nested `cache_creation.ephemeral_5m_input_tokens` / `ephemeral_1h_input_tokens` count as input, but API-equivalent cost prices them with cache-write rates.
- Cache percentage is `cachedInput / input * 100`.
- Live quota rings and menu titles show remaining quota, not used quota.
- The learned model-limit ID comes from live rate limits when available, with `AppSettings.fallbackModelLimitID` only as a fallback.
- Profile API totals can provide larger lifetime/day totals, but zero Profile API days should fall back to local rollout data when local usage exists.
- Subscription-value estimates are local heuristics, not official billing.
- Codex and Claude subscription settings are platform-scoped. Each platform keeps its own monthly plan cost, payment currency, display currency, and payment start date; the combined cost view converts those platform plans before summing.
- API-equivalent cost is separate from subscription value and prices recognized model names by fresh input, cached input, and output.
- Unknown or unlabeled models remain unpriced; price coverage must expose the gap rather than silently applying a default model.
- Do not add `reasoning_output_tokens` again to API-equivalent cost unless Codex changes the meaning of `total_tokens`.

## Storage And Cache Files

The app reads user data locally:

```text
~/.codex/sessions
~/.codex/archived_sessions
$CODEX_HOME/sessions
$CODEX_HOME/archived_sessions
~/.claude/projects
~/.local/share/opencode/opencode.db (read-only; OpenCode / OpenChamber)
~/Library/Application Support/Claude/IndexedDB/https_claude.ai_0.indexeddb.blob
~/Library/Application Support/Codex Token Meter/ParsedRollouts
~/Library/Application Support/Codex Token Meter/claude-statusline.json
~/Library/Application Support/Codex Token Meter/api-usage.json
~/Library/Application Support/Codex Token Meter/cost-history.json
~/Library/Application Support/Codex Token Meter/machine-usage-history.json
~/Library/Application Support/Codex Token Meter/dashboard-report-cache.json
~/Library/Application Support/Codex Token Meter/details-snapshot-cache.json
~/Library/Application Support/Codex Token Meter/live-limits-cache.json
~/Library/Application Support/Codex Token Meter/storage-snapshot-cache.json
```

The default-model page reads `~/.codex/config.toml`, `~/.codex/models_cache.json`,
Codex Desktop's local project registry, and Claude Code's `~/.claude/settings.json`.
Codex project overrides are written to each project root's `.codex/config.toml`.
When a saved Codex project is discovered without that file, Token Meter creates
it once with a copy of the current global defaults. Existing files are never
replaced, so explicitly returning a project to inheritance remains stable.
Claude project overrides are written to `.claude/settings.local.json` (at the
main checkout root when the selected path is a linked Git worktree); unrelated
TOML and JSON settings are retained.

The optional **Protect Codex defaults** setting stores a separate Token Meter
baseline in application preferences. Token Meter edits replace that baseline.
External rewrites restore only Token Meter's managed routing keys (`model`,
`model_reasoning_effort`, `model_context_window`,
`model_auto_compact_token_limit`, and `plan_mode_reasoning_effort`); newly
discovered projects start with their own copy of the protected global defaults.
Token Meter marks its own global saves so the protection watcher never treats
them as Codex conversation overrides or mirrors them into an existing project.
Shared workspace roots are normalized to one watched config path, so the same
root appearing in multiple saved Codex projects does not create duplicate watcher
state. An enabled login item is also re-registered once when the app bundle path
changes, preventing macOS from retaining a deleted worktree build as its launch URL.

`storage-snapshot-cache.json` stores the last local disk-usage snapshot, including category roots and per-project paths. Those local paths are the essential content of a disk-usage report, so this cache intentionally keeps them; it must never contain log file contents.

`machine-usage-history.json` stores only aggregate local Codex usage by day, a stable per-installation ID and sampled official quota percentages. It must never contain rollout contents, session paths, prompts, account credentials, or raw Profile API responses. Its export is one ZIP archive containing a JSON report, CSV tables, and an accounting note so multiple machines can be compared without summing account-level quota percentages.

The application support directory intentionally keeps the old `Codex Token Meter` folder name so existing settings, caches, and optional cost files survive the `AI Token Meter` rename. `ParsedRollouts` is a derived cache. `dashboard-report-cache.json` stores aggregate `24h / 7d / 30d` dashboard reports for `All / Codex / Claude`; it must not store raw log content or local session paths. `details-snapshot-cache.json` stores the aggregate details-window snapshot used by overview, calendar, cost, model, and repository-insight pages; it must strip top-session paths and real repository paths before writing. `live-limits-cache.json` stores the last successfully parsed official quota windows so transient network or auth failures do not replace a known quota with a synthetic value. If the parsed-rollout cache schema changes, bump `DiskFileCache.version` and decide whether to support migration from the previous format.

## Development Checks

Run this after every source change:

```bash
./build.sh
```

For parser, cache, model, or cost changes:

```bash
"./build/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --print --window=week --quota=all
"./build/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --print --window=week --quota=claude
"./build/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --print --window=month --quota=codex
```

For Claude Code official rate limits, configure Claude Code statusline to run:

```bash
"/Applications/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --claude-statusline
```

The command reads Claude Code's statusline JSON from stdin and atomically writes `claude-statusline.json` under Application Support.

`claude-statusline.json` has two writers, and `ClaudeCaptureMerge` holds the rules that keep them from fighting:

- Every window records `source` (`oauth` or `statusline`) and its own `captured_at_epoch`.
- Only `source: oauth` windows count as server verification. A statusline write refreshes the file but never proves the numbers are current, so it cannot suppress the next fetch — an open but idle Claude Code session used to do exactly that and pin the displayed quota for as long as it stayed open.
- Within one quota cycle, usage only climbs. A statusline window reporting a lower percentage than the stored one is an idle session replaying an old API response and is rejected; a later `resets_at` means the cycle rolled over, so a lower percentage is accepted.
- `displayTTLSeconds` (10 minutes) governs how long a window stays worth showing. `refreshTTLSeconds` (30 seconds) governs when to query the server again. These are separate on purpose: showing a slightly old number beats blanking the quota, but the refresher must keep pulling so the number never gets that old.

`AppDelegate` runs Claude quota on its own cadence rather than on the Codex live-refresh cycle: 15 seconds while the dashboard popover is open, 120 seconds when it is closed, plus a `ClaudeCaptureFileWatcher` that reflects any statusline write immediately.

For live quota changes:

```bash
"./build/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --print-live
```

For Profile API changes:

```bash
"./build/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --print-profile
```

For service-status changes:

```bash
"./build/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --print-service-status
```

For popover UI changes:

```bash
"./build/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --render-dashboard=/tmp/ai-token-meter-dashboard.png
```

For storage page changes:

```bash
"./build/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --render-details=/tmp/ai-token-meter-storage.png --section=storage
"./build/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --render-details=/tmp/ai-token-meter-storage-claude.png --section=storage --details-source=claude
```

## Refactor Guidance

The first file split has already been done as a behavior-preserving change. Further refactors should be smaller than the initial split and should keep file boundaries aligned with the source map above.

Recommended rules:

1. Keep top-level command-line entrypoints and `NSApplication` startup in `main.swift`.
2. Keep `build.sh` source discovery intact so new Swift files are picked up automatically.
3. Prefer module-internal symbols for cross-file collaborators; avoid `public` unless this becomes a library.
4. Keep parser/cost/accounting changes covered by CLI `--print` checks.
5. Keep UI-only work in view files and verify with `--render-dashboard`.
6. Do not combine large structural refactors with feature work.

## Aiberm provider billing

`AibermBilling.swift` reads the existing Claude Code Aiberm configuration, falling
back to the applied Claude Desktop 3p profile. It only accepts HTTPS
`aiberm.com` / `aiberm.org` and never follows redirects or borrows browser cookies.
The API key is used for read-only `/api/usage/token/`; public `/api/status`
provides the quota-to-USD conversion. Unlimited key quota is not wallet balance.

The independent **API Billing** page shows key lifetime charges and optional
account balance / lifetime request count. Account connection validates a console
system access token and user ID using `/api/user/self` before saving it in macOS
Keychain. Background Keychain reads cannot prompt. Local
`aiberm-billing.json` contains only normalized counters, sampling time, host, and
credential fingerprints (mode 0600). Failed refreshes preserve the last successful
reading; key changes/disconnection invalidate mismatched readings. Neither these
counters nor account-level amounts are added to local token-price estimates.

The app refreshes billing every 60 seconds. **Aiberm account balance** is also an
option for either existing menu-bar number. It shows `$99.98` for an authorized
fresh balance, `~$99.98` for a cached/failed reading, and `A$—` when account balance
is unavailable. The tooltip names Aiberm, the timestamp, and connection/cache state.

Verification:

```sh
swiftc -parse-as-library Sources/CodexTokenMeter/AibermBilling.swift Tests/AibermBillingTests.swift -o /tmp/aiberm-tests
/tmp/aiberm-tests
"./build/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --refresh-aiberm-billing
"./build/AI Token Meter.app/Contents/MacOS/CodexTokenMeter" --render-details=/tmp/aiberm-billing.png --section=billing
```

Rendering uses cached billing only; `--demo-data` is a synthetic authorized-wallet
fixture, never live balance evidence. `--use-aiberm-menu-balance` replaces Claude
menu-bar slots with the wallet metric, preserving any Codex slot. It is an explicit
local preference command, not an automatic migration for other users.
