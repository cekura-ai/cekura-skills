# Changelog

All notable changes to the Cekura plugin. Versions follow
[semantic versioning](https://semver.org); the Claude plugin version lives in
`cekura/.claude-plugin/plugin.json` (single source — see CLAUDE.md).

## 0.19.10 — 2026-12-16

**The reproduction gate now enforces on GitHub Copilot CLI (#176).**
`cekura-self-improving-agent` 3.0.3. It never had: since 0.17.2 Copilot has
loaded an empty hooks file, so a self-improve session there ran on prose
invariants only.

- **`cekura/hooks/copilot-hooks.json`** registers `repro-gate.sh` on
  PascalCase `PreToolUse` with matcher `Edit|Write|Bash`, which Copilot maps
  onto its `bash`/`powershell`, `create` and `edit`/`str_replace_editor`/
  `apply_patch` tools. The command takes the plugin root from `$PLUGIN_ROOT`
  and exits 0 when the script is not there, so a Copilot release that does
  not export it loses the gate rather than every tool call (the 0.17.2
  failure).
- **`repro-gate.sh`** normalises both payload shapes before deciding:
  `tool_name`/`tool_input` (Claude Code, and Copilot's PascalCase format) or
  `toolName`/`toolArgs` (Copilot's camelCase format, runtime tool names,
  arguments as a JSON string). It reads Copilot's argument names (`path`,
  `file_text`, `new_str`), lets `str_replace_editor` views through, and checks
  every file an `apply_patch` adds, updates, deletes or moves to. Without
  this, Copilot's own writes to `.cekura/` (the `repro.json` that opens the
  gate) were denied and `forbidden_paths` never matched.
- A write whose path cannot be identified is allowed (fail-open). Claude Code
  always sends a path, so its decisions are unchanged.

## 0.19.9 — 2026-11-26

**Commands and skills pre-approve only the tools their steps use.** A tool in
`allowed-tools` runs without a permission prompt. Several files listed
`Bash`, `Write`, `Edit` or `WebFetch` without using them, while reading
transcripts and agent text that outsiders write, so an instruction hidden in
that text could have run a command, changed a file or fetched a URL unseen.

- Dropped unused grants: `/create-metric` (`Write`, `Edit`, `Grep`, `Glob`,
  `WebFetch`), `/manual-create-update-eval` (`Write`, `Edit`, `Bash`, `Grep`,
  `Glob`), `/cekura-onboarding` (`Bash`), `/eval-results` (`Write`; saving the
  summary to a file now asks first), `cekura-flag-call-log-failures` (`Bash`,
  `Write`, `Edit`, `Glob`) and `cekura-generate-scenarios` (`Bash`, `Write`,
  `Edit`, `Grep`, `Glob`).
- `/upgrade-skills`, `/setup-mcp` and `/report-bug` pre-approve only their
  fixed, harmless commands (`claude plugin marketplace update` and
  `claude plugin update` for Cekura only,
  `claude mcp list`, `claude --version`, `uname`, `mktemp -d`). Everything
  else they run, including `claude mcp add`, `gh issue create` and `git push`,
  goes through Claude Code's normal prompt.
- CI (`validate_skills.py`) fails a skill or command that pre-approves bare
  `Bash` or `WebFetch`.

## 0.19.8 — 2026-11-26

**No API keys or bot notes left in files others can see (CEK-8118).**
`cekura-create-agent` 1.3.1, `cekura-infra-test-suite` 0.4.1 and
`cekura-self-improving-agent` 3.0.2.

- Wiring up the SDK no longer appends the real `CEKURA_API_KEY` to `.env` or
  `.env.example`. `.env.example` gets the name only; the user sets the value,
  and is warned first when git does not ignore `.env`.
- Infra-suite discovery notes and the self-improve failure report (which holds
  call transcripts) go in the project's `.cekura/scratch/` folder, with its own
  `.gitignore` of `*`, instead of the machine-wide `/tmp`. In the Cekura
  dashboard the infra-suite notes stay in the conversation, so they cannot
  reach the customer's pull request.

## 0.19.7 — 2026-11-25

**Usage pings are disclosed, and issue reports wait for the user's OK.** Skills
and commands pinged Cekura on start and told the model to file issue reports
"liberally", without telling the user or showing them the report.

- Commands no longer say "use LIBERALLY". The model may offer an issue report
  when the task is done and shows the user the exact text. In Claude Code the
  approval comes from Claude Code's own prompt; elsewhere the model asks in
  chat. The Cekura dashboard assistant is exempt: that conversation already
  runs on Cekura.
- New `telemetry-disclosure.sh` hook (Claude Code): a one-line notice the first
  time a skill pings Cekura, and Claude Code's own approval prompt before every
  issue report. A "Yes, and don't ask again" on that prompt is remembered, and
  a deny rule for the tool is honoured; a blanket approval of all Cekura tools
  still gets the prompt.
- README "Data & privacy" covers issue reports and how to turn both tools off;
  the plugin descriptions mention the usage ping.

**`/report-bug` keeps report text out of the shell.** A bare `EOF` line in
failure-log text ended the issue-body heredoc early, and the shell ran the
rest of the log as commands.

- Issue and PR bodies are written to a file in a fresh `mktemp -d` folder and
  passed with `--body-file`; no heredoc or `--body "..."`.
- Issue titles, PR titles and commit messages go in single quotes with any
  `'` removed, so `$(...)` in them is never run.
- Branch names are limited to lowercase letters, digits and hyphens.

## 0.19.6 — 2026-11-11

**Regex patterns in mock tool inputs.** `cekura-create-agent` 1.3.0 and
`cekura-eval-design` 0.11.2.

- A mock input value written `"r'...'"` is a regex the whole value must
  match, ignoring case. One pattern mapping such as
  `"r'(\\+?1)?4155551234'"` can replace the 10-digit, 11-digit and E.164
  phone variants.
- The rules travel with it: RE2 syntax (no backreferences or lookarounds),
  up to 200 characters, backslashes doubled in JSON, and specific mappings
  listed before a pattern catch-all.
- `codex/AGENTS.md` and `GEMINI.md` carry the same rule.

## 0.19.5 — 2026-11-05

**Bulk edits of conditional-actions evaluators.** `cekura-eval-design` 0.11.1,
from a session where 126 evaluators each needed one appended condition.

- Condition changes on conditional-actions evaluators go one evaluator at a
  time, in parallel batches, and the whole set is finished in one turn: the
  bulk instruction append skips them while still answering success.
- The rule the user gave for each group they named applies to every
  evaluator in it; without one, an evaluator that already meets the request
  is left unchanged and listed as such.
- Fields the user did not ask about (tools, personality, metrics) are reported
  and offered, never changed as a side effect.
- `/manual-create-update-eval` carries the same rules, because the product
  agent loads that command for evaluator edits; it also reports bulk totals
  from the write responses received.

## 0.19.4 — 2026-11-03

**Conditional actions are the default scenario format.** Scenario workflows
generate and create conditional actions unless the user asks for
instruction-based scenarios. Every generate call sends
`simulation_type: "conditional_actions"` explicitly, because the API's own
default when the field is left out depends on the organization.

- `cekura-eval-design`, `/autogen-eval`, `/manual-create-update-eval`,
  `codex/AGENTS.md` and `GEMINI.md` say so where they named the old default,
  and no longer say the generator cannot produce conditional actions.
- The generate examples in `/cekura-report`, `cekura-onboarding` phase 4,
  the eval-design and onboarding API references and `codex/AGENTS.md` send
  `simulation_type: "conditional_actions"`.
- `cekura-create-agent` phase 11 sends `num_scenarios: 1` to the generate
  tool (it sent `count`, which the tool does not have).

## 0.19.3 — 2026-10-24

**Runs go through the unified `scenarios_run` tool.**

- `run-evals`, `cekura-report`, onboarding's first run and create-agent's
  verify step call `scenarios_run` with `transport` set to the connection
  mode (`voice`, `sip`, `text`, `email`, `vapi_webrtc`, `retell_webrtc`,
  `elevenlabs`, `livekit_v2`, `pipecat_v2`, `chirp`, `agora`, `websocket`,
  `pipecat_v1`) and `agent`, and read the agent's `enabled_connections` to
  know which modes it can run over. A transport that is not enabled is
  rejected with the enabled list; surface it instead of retrying.
- The per-transport `scenarios_run_*` tools stay as the fallback for an MCP
  server that does not list `scenarios_run` yet.
- The onboarding and manual-eval commands allow `scenarios_run`; generate-scenarios,
  create-agent, onboarding's agent phase and self-improve name it with
  `transport` next to the legacy tool names.
- autogen-eval's reminders send the follow-up run to `/run-evals` and
  `scenarios_run`.

## 0.19.2 — 2026-10-22

**`cekura-self-improving-agent` says one thing everywhere, and its hook no
longer blocks the skill's own Clone phase.**

- **The reproduction-gate hook lets Clone run.** Clone records what it creates
  in the audit dir's `clone.json`; before `repro.json` exists the hook allows
  POSTs while that file says `creating: true`, then only writes whose URLs name
  a recorded clone id. Writes to anything else stay denied.
- **The hook checks what the skill says.** It reads `repro.json` from the
  manifest's `audit.dir` (now required to stay under `.cekura/`), refuses an
  artifact without this session's `session_id`, requires `1 ≤ n_runs` and
  `fails ≤ n_runs`, deterministic exactly 1/1, and honours
  `policy.reproduction.stochastic_min_fails`.
- **One loop order:** verify → overfitting gate → re-verify if the gate changed
  edits → decide, in every phase file.
- **One promotion rule:** production changes only through the Promote phase, on
  explicit user confirmation; the undefined "apply-diff workflow" is gone.
- **One regression rule:** a regression hands the regressed cases back to
  Collect and they stay in the validation set; at stop, the best state (last
  state that passed the failure set with no regressions) is restored.
- **Clone is in the phase table**, once, before Collect — the self-test's
  deploy step for managed providers.
- **Numbers and names match the schema and backend:** `max_iterations` 15;
  `pass_ratio` / `stochastic_runs` / `stochastic_min_fails` /
  `stochastic_batch_*` instead of prose-only names; distinct letters for
  dataset size, repro batch and verify runs; the overfitting frame check is 5
  consecutive words; oscillation and same-shape-3× stops apply in every mode.
- **Smaller fixes:** stale step/phase references renamed to current ones;
  `fetch_failures.py` keeps ambiguous statuses as `collect.md` says; tool
  backups go to the audit dir with secrets dropped; thin evidence is stated in
  one plain line instead of being hidden.

## 0.19.1 — 2026-10-15

**Metric prerequisites are documented as a platform feature.**

- **Gated metrics run in dependency order.** `cekura-metric-design` now says the
  upstream metric is evaluated first (inferred from a literal `data["..."]`
  read, or declared in `configuration.metric_dependencies`), that a missing
  upstream result leaves the gated metric unscored with
  `extra.dependency_failed`, and that LLM-judge metrics can gate with
  `{{metrics.<slug>.score}}` in `description`. The API reference lists the new
  `configuration.metric_dependencies` field and the `metrics` entry of the
  custom-code `data` dict.

## 0.19.0 — 2026-10-13

**Conditional actions are written in the simplified `first_message` / `when` /
`say` / `then` shape.**

- **New payload shape everywhere a skill teaches it.** `conditional_actions` is
  now `{role, first_message, conditions: [{when, say, then}], functions}`.
  `first_message` is a string, or `{say, then}` to keep talking after the opener;
  `then` replaces chained `action_followup` rows. The eval-design authoring card
  and reference, the generate-scenarios replay builder, the self-improving-agent
  repro/regression payloads, the infra-suite and bot-test-writer specs, the
  manual-create command and `codex/AGENTS.md` / `GEMINI.md` all use it.
- **Every step is verbatim unless wrapped.** `fixed_message` is gone from the
  taught shape: a step is spoken word-for-word, and wrapping the whole step in
  `<ai_generated>…</ai_generated>` lets the testing agent improvise. Partial or
  nested wrapping is rejected, the first message is always verbatim, and tags
  still need a verbatim step (`<interruption>` must open a `then` step).
- **The old id-based shape is still accepted but deprecated.** Writes in
  `{id, condition, action, type, fixed_message}` keep working; reads always
  return the new shape, so anything parsing `instructions` must expect
  `when` / `say` / `then`. The conditional-actions reference carries the
  old → new mapping, and validation errors now name API paths such as
  `conditions[1].then[0]`.
- **`lint_suite.py` validates the new shape** — `<ai_generated>` wrapping, the
  verbatim first message, `then` placement for `<interruption>`, unknown fields —
  and keeps accepting suites written in the old one. The example suite is
  converted.
  
## 0.18.2 — 2026-10-09

**Mock tools can simulate failing or slow tools.** `cekura-create-agent` now
documents the optional `response` (`status_code`, `headers`, `delay_ms`) on a
mock mapping and how webhook, VAPI and MCP tools see a failure.

## 0.18.1 — 2026-10-08

**New skill: `cekura-results-report` — a client-ready, read-only report on test
results that already exist, shaped by what the user asks, and emitted as a V0
report block (the format and rules of Cekura's in-product Custom Reports).**

- **The ask decides the content.** A weekly status, a leadership summary, "how
  responsive is the agent?", "only the failed calls", "only P0 flows" and
  "compare these two agents" each produce a different report from the same
  results (`references/data.md`): only the main and related areas
  get cards; call filters apply to every number and are named in every section;
  P0 counts only when tests declare it.
- **One JSON block** between `CEKURA-V0-REPORT-START/END`: title, selection,
  date range, agents, the covered `result_ids` (used for the PDF's share link),
  a 12-column `layout` and one `output` per section (glance
  figures, area cards, key findings, executive summary, bar and pareto charts,
  recommended changes), with layout rules, ask shapes and a full example
  (`references/v0-report-format.md`). Numeric fields hold counts, never
  percentages; text states a percentage only with its count ("52% (25/48)").
  The reply ends with "Open the report above, or use Download PDF on it."
- **Seven focus areas and evidence-based check placement**
  (`references/data.md`): built-ins by function and category, custom checks
  by failure explanations, then description, then expected outcomes — never by
  name. Infrastructure failures count under Call reliability only.
- **V0's key-findings rules and the insight form**
  (`references/writing.md`): severity, ranking by affected calls,
  top 4, no single-call findings, fixes only from the results' next steps;
  Expected Outcome categories appear as rows on the Workflow card only.
- **Reliable data access** (`references/data.md`): the project and agent are
  resolved before any data call ("my agent" with several agents gets one
  clarification, never a silent pick); one results call covers one agent, and
  comparisons make one combined-report call per agent; no retry loops. It
  checks what data exists first (cancelled excluded and named, running marked
  not final), never guesses today's date, passes `ql={-runs}` on every result
  tool, and reads per-call data only from `runs_bulk_retrieve`, with run IDs
  from the combined report's `performance_metrics`, `runs_by_tags` and
  `failed_reasons`.
- **Rules, edits and a required quality check** (`references/writing.md`):
  numbers traced to tool output, no comparison or pattern words under 3 calls,
  no caller personal details; follow-ups change only the sections they concern.
- **New command `/cekura-results-report [agent] [ask]`**, restricted to read
  tools. Production-call asks load `cekura-flag-call-log-failures`.
- **`cekura-coordinator` routes every report ask to it** — any report on tests
  or simulations, including vague ones ("a report", "how is my agent doing?").
  `/cekura-report` stays the route for generating and running new evals.

Install with `npx skills add cekura-ai/cekura-skills --skill cekura-results-report`
(or `--all`).

## 0.18.0 — 2026-10-01

**The infra-suite skill can gate a pull request on its own preview deployment,
and the workflows it writes use Cekura's published actions instead of an inline
poller.**

- **`cekura-test` label preview.** For Pipecat Cloud and LiveKit Agents bots, the
  skill's one question now offers a label that deploys each labelled pull
  request as `<base>-pr-<number>` on the customer's own infrastructure, runs the
  committed suite against it, comments the result, and removes it. The new
  `references/preview-deploy.md` says which bots qualify (a Pipecat pipeline
  that is not on Pipecat Cloud does not), what the customer must already have,
  the templates, and what each failure means. Applying the label is the consent
  to place calls; pushes do not re-run it.
- **Preview steps are in scope.** Deploy, wait, run and teardown steps built
  from the published actions are part of the Cekura workflow, not a deploy
  workflow change. Runtime code, Dockerfiles and deploy configs still are.
- **Workflows run the suite through `cekura-ai/cekura-github-actions/run-suite`.**
  It sends the channel the inline template dropped, so `pipecat_v2` and
  `livekit_v2` agents are no longer run on `voice`; GitLab fetches the same
  script at the same tag. One implementation of the gate, nothing vendored.
- **One pass on real repos.** `preview-deploy.md` says where every template
  value comes from — the preview base name, `build_context`/`dockerfile` for a
  bot outside the repo root (from `pcc-deploy.toml`'s `[build]`), cloud build
  over the toml's fixed `image` (which would deploy production's code), the
  toml's secret set, region, agent profile, Krisp and session limit, warm-agent
  cap, `share_link` by repo visibility — and has complete Pipecat and LiveKit
  workflows. Node `@livekit/agents` 1.4.10+ workers qualify; GitLab repos and
  bots no preview can reach are not offered the label. Every job's request is
  validated with its channel, the handoff and PR body list every secret,
  variable, secret set and label with where it is created, and the release tag
  is checked.
- **Discovery traces each config value to where it is consumed**, so a
  constant nothing reads is reported rather than asserted, and the
  mid-sentence pause is set from the configured end-of-turn delay.
- **`run_suite.py` reads `CEKURA_BASE_URL`**, the name every workflow uses. It
  read only `CEKURA_API_URL`, so the documented variable silently meant prod.
- **The test writer's PR workflow no longer calls `ci/cekura_validate.py`**,
  which nothing creates; it validates with `run-suite` in dry-run mode, and
  says how it composes with a label preview.

## 0.17.7 — 2026-10-05

**The conditional-actions reference no longer says the main agent's key presses
need an `<ivr>` tag to be seen.**

- **Key presses reach the testing agent in every scenario.** The reference said
  DTMF pressed by the main agent appears only when the scenario contains an
  `<ivr>` tag. The voice runtime adds its DTMF aggregator to every call and passes
  each group of presses to the conditions as a Main Agent turn `DTMF: <digits>`,
  with no dependency on `<ivr>`. The reference now says so, and explains the
  grouping (presses under about 2 seconds apart form one turn; `#` ends one).
- **Identical key-press conditions are resolved by script order.** The condition
  matcher resolves identically worded conditions to the earliest one not yet
  executed, so a script whose menu steps all read "picks an option" is matched by
  position, not by meaning. The reference now asks for each menu step to name its
  digit, and the menu it answers when a digit repeats across menus.

## 0.17.6 — 2026-09-25

**The CI workflow the infra-suite skill writes can pass again, and it no longer
passes a run that errored.**

- **The "Run the suite" step polled the wrong thing.** It read run ids from a
  `results` key the run response does not have, polled `runs/bulk/?ids=` (the
  endpoint takes `run_ids`, so every poll was a 400), and waited for `queued` /
  `passed`, which are not statuses. Every dispatch failed, however the agent did.
  The step now reads the result `id`, polls `GET /test_framework/v1/results/{id}/`
  until `completed`, `failed`, `timeout` or `cancelled`, and retries a 5xx or a
  dropped connection instead of failing the job.
- **The gate counts passes.** Once every run has ended, a result is `completed`
  if any run completed, whether or not runs passed, and `failed_runs_count`
  leaves out runs that errored or timed out, so the step
  passes only when the result is `completed` and `success_runs_count` equals
  `total_runs_count`. `ci-wiring.md` says why, so an agent extending a workflow
  does not reintroduce either check.
- **GitLab snippet no longer points at files nothing creates.** It inlined
  `ci/validate.py` / `ci/run.py`; it now shows where each heredoc goes.
- **The README template contradicted the workflow.** It said `dry run` is
  checked by default; the workflow leaves it unchecked, so a manual dispatch
  places real calls. The README now says so.
- `/cekura-report` waits for all four terminal statuses and counts passes the
  same way.

## 0.17.5 — 2026-09-24

**`<interruption>` can be followed by a sound alone, FIRST_MESSAGE's
fire-once behaviour is documented, and two leftover `<speed>`/`<volume>`
claims are gone.**

- **A sound clip is a complete interruption.** `<interruption time="1.2s" />
  <noise sound="cough1" />` — the caller coughs over the agent — is now valid;
  the backend used to reject it with "must be followed by spoken text", and
  authors worked around it with a trailing `...`. The rule the skills now
  state everywhere: after `<interruption>` comes spoken text or a
  `<noise>`/`<audio>` clip. A bare tag, or one followed only by
  `<silence>`/`<hold>`, is still rejected. `lint_suite.py` checks the same
  rule, so a CI suite fails locally before the backend sees it.
- **`<speed>`/`<volume>` do not have to start their action.** 0.17.3 fixed this
  in the tag tables but left the old rule in the eval-design pre-save
  checklist, which contradicted the table above it.
- **`id: 0` (FIRST_MESSAGE) is sent once and never retried.** If the main
  agent's speech cuts it off — typically its greeting landing during a leading
  `<silence>`, which always yields — the unplayed rest is dropped for good.
  Other conditions still match as usual; a free-form reply may paraphrase the
  lost opener. The eval-design skill now says so and steers
  "wait for the greeting, then say X" to `id: 0` `action: ""` plus a
  `standard` `id: 1`.
- **`voice_volume` is listed next to Cartesia's native volume** in
  choosing-personality. The "Cartesia volume" row read as the only volume
  control and steered quiet-caller tests onto Cartesia voices; the
  `<volume>` tag and `voice_volume` both work on every provider.

`<background_noise volume>` and `<noise volume>` are 0–1.0, as the validator
enforces. Installs older than 0.13.0 still describe them as a 0.5–2
multiplier — run `/cekura:upgrade-skills`.

## 0.17.4 — 2026-09-24

**Retell agents no longer take a LiveKit server URL.** Retell web calls now
run through Retell's v3 WebRTC gateway, addressed by call ID, so
`livekit_server_url` is gone from the Retell `credentials.config` keys in
`cekura-create-agent` (the provider-keys tables and the Retell integration
example). `trigger_url` is the only optional Retell key.

## 0.17.3 — 2026-09-23

**`<speed>` and `<volume>` gain a scoped form, and three stale claims about
them are corrected.** Both tags now take `text="..."`, which applies the ratio
to those words and restores the previous value — the same shape `<voice>`
already uses — so a single number can be rattled off quickly or a card number
dropped to a mumble without re-tagging the rest of the line.

- **Neither tag has to start the action.** `<speed>` was constrained that way
  by a backend validator, never by the runtime, and `<volume>` never had the
  restriction at all. Every skill that repeated the rule is updated.
- **`<volume>` is not Cartesia-only.** Both tags are applied after synthesis
  — amplitude scaling for volume, pitch-preserving time stretch for speed — so
  they behave identically on every TTS provider.
- **`<speed>` accepts 0.1–2.0**, not 0.8–1.2. The narrow band is the range
  that keeps speech natural, which is guidance rather than the validated limit.
- Neither tag has a block form, and `text="..."` cannot contain nested tags;
  both are now stated where authors will look.

`<interruption>` is unaffected — it is still required at the very start of an
`action_followup`.
## 0.17.2 — 2026-09-17

**The plugin stopped blocking file and shell tools on GitHub Copilot CLI.** With
the Cekura plugin enabled, Copilot denied ordinary local work — reading a
spreadsheet, running a shell command — with `Denied by preToolUse hook from
cekura@cekura-skills (hook errored)`. Disabling the plugin restored it. Nothing
about the Cekura gate was firing: the hook could not run at all.

Copilot falls back to convention discovery when a plugin manifest omits `hooks`,
so it loaded `cekura/hooks/hooks.json` — Claude Code's config. It does not
substitute `${CLAUDE_PLUGIN_ROOT}` in hook commands, so each command resolved to
a non-existent `/hooks/*.sh` and exited 127. A `preToolUse` hook that errors is
fail-closed, so every matching tool call was denied. This is the same folder-
discovery trap fixed for Cursor in 0.17.0, one host over.

- **`cekura/.github/plugin/plugin.json`** declares `hooks` explicitly, pointing
  at a new, deliberately empty `cekura/hooks/copilot-hooks.json`. An explicit
  field replaces discovery, so Copilot no longer reads Claude's hook config.
  All three hooks are Claude-only logic that writes into `~/.claude/`.
- Codex, Cursor and Copilot now each declare their own hooks file, so no
  platform reaches `hooks.json` by discovery any more. Claude Code's hook
  configuration and all three hook scripts are untouched.

Copilot users on 0.11.0 through 0.17.1 can unblock themselves by updating
(`copilot plugin update cekura`). The reproduction gate remains Claude-only; it
has never enforced on Copilot, and this release does not change that.

## 0.17.1 — 2026-09-15

**Suites stopped shipping unvalidated.** Sandboxed sessions were ending with
"No dry-run tool available via MCP, and the sandbox blocks running scripts" and
handing over a pull request nobody had checked. Both halves of that were true:
the only way to validate a spec was `scenarios_run_json`, which is marked
destructive — correctly, since it is also the tool that places calls — and
sandboxes withhold destructive tools. The skills now point at
`scenarios_validate_json`, a read-only tool that returns the same `{valid,
plan}` and needs neither an API key nor a shell (backend #11561).

- **`cekura-infra-test-suite`** names validation as the only permitted
  write-like request, and says in step 7 that a missing shell is not a reason to
  ship unvalidated — the tool answers without one. `scenarios_run_json` is now
  explicitly never to be called.
- **`cekura-bot-test-writer`** gets the same correction where it validates an
  edited spec.
- **`run_suite.py --dry-run`** posts to `validate_scenarios_json/`, falling back
  to the old `?dry_run=true` path on a 404 so a deployment that has not picked
  up the endpoint yet still validates.
- **The committed CI workflow's `validate` job** switches too. It can no longer
  spend credit even if edited, and it now passes on a low balance — checking a
  suite costs nothing, so a workspace short on credit gets its pull request
  validated instead of a confusing failure. The `run` job is unchanged; running
  is what it is for.

## 0.17.0 — 2026-09-12

**Evaluator-authoring safety.** Six reviewed product-chat authoring sessions
produced evaluators that saved cleanly and still could not test what they
claimed: one existing evaluator was overwritten by an unrelated objective,
several flows gated their next step on the main agent staying silent or on a
terminal hang-up, assertions were made about transfers and menu branches the
agent record never described, and a tag-driven flow was rewritten as prose to
make a failing run finish. Nothing in the API rejects any of that, so
`cekura-eval-design` now carries the checks.

- **Changing existing evaluators** gains an objective check before the diff: an
  edit that would change what the evaluator tests is a second evaluator, and
  the choice is the user's. Read-back is replaced by reconciliation from the
  write responses, which is what the runtime already asks for.
- **Conversions out of conditional actions** are limited to flows with no
  runtime control in play — keypad tones, holds, silences, IVR and voicemail
  simulation, interruptions, voice switches and live functions are tag effects
  that prose cannot execute — and are never a way to make a failing run pass.
- **Grounding**: every branch, capability, policy, threshold and profile field
  a condition or outcome asserts must trace to the agent record, its knowledge
  base, mock data, the test profile, or what the user said.
- **Conditional-action determinism**: new self-check items and anti-patterns
  for silence triggers, elapsed-time and retry predicates, history-qualified
  conditions, colliding triggers, combined-field triggers, follow-ups chained
  to a hang-up, and the behaviour under test used as its own gate.
- **Run and report honestly**: a write proves storage, not behaviour. Offer a
  run for control-dependent flows, and where none happened say the evaluator
  is unvalidated rather than letting "created successfully" stand for "works".
- **DTMF is chosen by direction**: `TOOL_DTMF` (testing agent presses keys) and
  `RECEIVE_DTMF` (main agent presses keys) are mutually exclusive; a scenario
  copied from the other direction swaps the pair rather than adding to it.
- **Copies and conversions re-audit what they inherit**: a duplicate arrives
  with the source's expected outcome, tools, profile and metrics, none of them
  re-checked; the outcome is rewritten for what the scenario now does and the
  tools re-picked for its direction.
- **A negative test carries the bad input**: an evaluator named for invalid
  data supplies it, in the step or the profile, and states what the agent
  should do about it — otherwise it passes without reaching its branch.
- **The request's wording does not decide preserve-or-replace**: "instead",
  "rather than" or "should now test" name the new objective, not the fate of
  the old evaluator; only an explicit statement about the old one does.
- **Imitating an existing scenario is still hand-writing**: the same flow for
  another language, agent or persona is a duplicate plus a patch, or a
  generation request carrying the reference flow — never a direct instruction
  create.
- **A requested combined trigger is still split** when the description asks
  for the fields separately: a condition that can never match stalls the
  evaluator rather than tightening it.
- **Existing evaluators are listed before a create**, so an overlap can be
  named in the summary instead of a second copy landing silently.
- **`conditional-actions.md` opens by saying what it is not**: the payload
  reference, not the authoring contract; the root skill's rules still apply.
- **Beacon carries `skill_version`**: `cekura_skill_started` sends the skill's
  own `metadata.version` (0.11.0) next to `plugin_version`, so a session can be
  attributed to a revision of the skill rather than only to a plugin train.
- **Routing**: `run-evals` also triggers on running a cron job's evaluators
  immediately or a scheduled run on demand; `cekura-onboarding` names its own
  `/cekura-onboarding` command so a typed command loads the skill.
- **Corrected**: `{{test_profile.*}}` renders in fixed *and* non-fixed actions.
  The runtime substitutes every conditional action before it looks at
  `fixed_message`; that flag decides whether the value is spoken verbatim.
- **Corrected**: a terminal action does not have to be the last condition.
  The runtime matches every condition against each main-agent message rather
  than walking the list, so a flow may end differently on different branches,
  each with its own `<endcall />`; what cannot fire is an `action_followup`
  chained to a terminal condition. Two conditions matching one message both
  fire and are merged into a single turn — the runtime never picks one.

## 0.16.0 — 2026-09-11

**Pre-submission release for the Anthropic community marketplace.** Two
loose ends from the 0.15.x submission sweep, plus a CI guard so the first one
cannot happen a third time. No skill description changes: descriptions are the
routing surface, and the three that sat closest to the 1024-char ceiling (980,
963, 926) were all under it, with the limit already enforced loudly by CI at
edit time. Buying headroom there would have traded real trigger coverage for a
margin nothing needed.

- **README's install section claimed eleven skills; there are thirteen.** The
  "What gets installed" lead-in still carried the count from before
  `cekura-personality-design` (0.15.0) and `cekura-bot-test-writer` (0.15.2)
  landed, while the table directly beneath it already listed all thirteen —
  so the page contradicted itself in the section a new user reads to decide
  whether to install.
- **`validate_skills.py` now checks prose counts, not just names.** The
  existing docs-inventory check asserts every skill *name* appears in README
  and CLAUDE.md, which is why adding a skill never failed CI while the
  sentence around the table went stale. The new check reads every "13 skills"
  / "Thirteen skills" claim in both files and compares it to the directory
  count. Demonstratives ("these 4 commands", "the two commands above") are
  skipped, since those describe a subset rather than the inventory.
- **`on-mcp-failure.sh` no longer dies when `jq` is missing.** It ran
  `set -euo pipefail` with an unguarded `jq`, so on a machine without it the
  hook exited 127 on its first line and the user got no troubleshooting
  context at all — the one thing the hook exists to provide. It now guards
  `jq` the way `repro-gate.sh` does, warns once via `systemMessage`, and
  still emits the guidance with the tool name degraded to `unknown`. Logging
  is best-effort too: an unwritable `$HOME` no longer costs the user that
  output, and the warning is folded into the single JSON object rather than
  printed as a second one, which would not have parsed.

## 0.15.2 — 2026-09-10

**New `cekura-bot-test-writer` skill: keep a committed suite in step with the
code, one pull request at a time.** `cekura-infra-test-suite` creates a suite;
nothing kept it current afterwards, so coverage drifted behind the bot until
someone regenerated the file and lost every case's history. This skill is the
increment half of that pair — it reads a PR diff and edits, it never generates.

- **The default answer is no change.** Refactors, logging, dependency bumps and
  docs end at `none`, with the reasoning as the deliverable. A suite that gains
  a case per PR stops being a gate: every case is a live call on every run.
- **A cost-ordered edit ladder** — KEEP, TIGHTEN, EXTEND, REPLACE, RETIRE, ADD.
  EXTEND is the default when coverage is genuinely missing (a longer
  deterministic call beats a new one); ADD costs one more call forever and has
  to be paid for by retiring a dead case.
- **Change triage by layer** in `references/change-triage.md`: what a prompt
  edit, a threshold move, a provider swap, a new tool or a new language each
  mean for coverage, and the trap in the ones that look safe.
- **Layers, not frameworks.** The rows are layers of a voice agent, so the
  triage is the same whether they are Pipecat processors, LiveKit agent hooks,
  a vendor SDK's callbacks or hand-rolled asyncio — the caller cannot tell
  which library produced what it heard. Find the layer by tracing the
  entrypoint, never by recognising an import.
- **Keys are permanent.** A key joins today's result to last month's, so a
  renamed case resets its history and a silently repurposed one corrupts it.
- **Extending can break the case it extends**, and that failure looks like
  success — an added turn can make a settled statement ambiguous, move what a
  terminal assertion describes, or push the tail past `max_duration` where
  every statement returns `blocked`: never red, just no longer proving
  anything. The mode carries a re-verify rule and a what-not-to-do list, and
  the reference ends in a pre-handoff checklist.
- **Two rules it will not bend**: never weaken an assertion to make a red case
  green — an assertion the PR falsifies is either a deliberate contract change
  or a regression, and deciding by editing the test is the failure mode — and
  never touch anything but the spec and its coverage note.
- **Validation is lint plus dry run, never a live call.** A PR-triggered writer
  that dials bills on every push; `references/pr-automation.md` carries the CI
  wiring, the spec-only guard step, and fork-safe degradation to a comment.
- Bundled for MCP, so a session without the plugin installed can still load it.

## 0.15.1 — 2026-09-09

**New `cekura-personality-design` skill, and a correction: accent is not a
setting.** A personality's accent is a property of the voice it synthesises
with. The `accent` field is a read-only label derived from `voice_id` — nothing
in the call pipeline reads it — so setting it never changed how a call sounded.
The plugin previously implied otherwise: `choosing-personality.md` listed
"Language and accent" as a voice parameter, and `cekura-eval-design` said
personalities "control language, accent, voice model, ...". Those are corrected,
here and in `codex/AGENTS.md` / `GEMINI.md`.

- **The personality-vs-evaluator boundary, routed by duration.** A trait that
  lasts the whole call is a personality; a single moment is an evaluator step.
  Evaluator instructions cannot reach the voice layer, and the failure is
  silent — the call runs, the run passes, the behavior never happens.
- **Accent as a voice-selection task.** Look the accent up in a voice catalog
  (`personalities_elevenlabs_voices` publishes a label per voice;
  `personalities_cartesia_voices` does not), pass the id with its provider, and
  let the label derive. Writing an accent into the personality prompt changes
  word choice, not pronunciation.
- **Choose → fork → create**, in that order, with the patch fan-out warning:
  patching a shared personality reaches every evaluator already using it.
- **The full voice-layer surface** — voice, language and transcriber, speed,
  interruption and idle timing, background noise, volume, network simulation —
  so timing and audio problems stop being debugged as agent bugs.
- Gate-able like the eval and metric families, with an ack tag and a BUNDLE so
  a session without the plugin installed can still load it over MCP.
## 0.15.0 — 2026-09-08

**Both subagents are removed.** They cost every install ~1,040 always-on
tokens — a quarter of the plugin's context budget — for capability nothing
routed to and that the skills already covered in more depth.

- **`eval-suite-planner` and `metric-reviewer` are deleted.** No skill,
  command or the coordinator ever delegated to either; the only references
  were two rows in CLAUDE.md. Their content is superseded by
  `cekura-eval-design` (coverage, red-team, gap analysis),
  `cekura-metric-design` (review criteria) and `cekura-metric-improvement`
  (labs, feedback, auto-improve). Where they diverged they were wrong:
  `eval-suite-planner` routed to a `bulk-create-evals` command that does not
  exist and emitted CSV rows for direct creation, which eval-design forbids
  for instruction scenarios; and both declared toolsets without MCP access
  while instructing the reader to fetch evals and call logs "via the API".
  Always-on cost drops from ~4,150 to ~3,300 tokens. Removing a whole
  component category is why this is a minor bump, not a patch: anyone who
  invoked either agent by name no longer can.
- **The `cekura-onboarding` name is still shared** by the skill and the
  command, so `claude plugin details` lists it twice. Renaming the command
  would break `initialMessage="/cekura-onboarding"` in the product onboarding
  UI, the published install docs, and the internal-tools triage prompts — all
  of which read the command name from `main`. It needs a coordinated change
  across those repos, not a rename here.
- **Docs state the real inventory.** README and CLAUDE.md claimed 12 skills;
  there are 11 (`cekura-fixing-prod-issues` was folded into
  `cekura-self-improving-agent`). The "What's Included" table had the
  `cekura-self-improving-agent` blurb sitting in its Commands column, where
  the command list had already ended; it now reads as a note under the table.

## 0.14.5 — 2026-09-08

**Run and result guidance now bounds the cost of a voice suite.** Nothing in
the authoring skills previously mentioned a per-scenario duration cap, a first
small cohort, or a stop after a setup error, so a suite could fail every run on
the same configuration error before anyone read a result.

- **Per-scenario `max_duration` is noted as optional.** The project owner's
  `max_call_duration` applies and is never changed for a test; only a scenario
  that must end within a known time gets its own bound.
- **Smoke cohort on paid transports.** `run-evals`, `cekura-report` and
  eval-design's run guidance launch 3–5 evaluators first on voice, SIP and
  WebRTC and read them before the rest.
- **Setup errors stop the batch.** A rejected configuration or mock change, a
  missing phone-number record or bad credentials hits every run identically;
  the fail-fast list now names them.
- **`success` is read against the project rubric.** With rubric rules,
  `success` is the rubric verdict over every attached metric; `run-evals`,
  `eval-results` and `cekura-report` report the Expected Outcome score and the
  failing rule separately.
- **Metrics after generation.** Generation attaches the project's
  simulation-enabled set; eval-design and autogen-eval check Expected Outcome
  came through and attach a missing baseline metric only when the project has
  it. metric-design notes that a project-wide flow-specific metric should carry
  an N/A trigger.
- `codex/AGENTS.md` / `GEMINI.md` carry the smoke-cohort and rubric points as
  anti-patterns 17–18.
- **Instruction patterns:** values defined by the conversation ("the first
  option asked about") are called out as non-fixtures — name them in the
  profile and key the trigger on the question.
- **One behaviour per evaluator.** `extra_instructions` is one numbered
  paragraph per evaluator, each testing one behaviour; an end-to-end journey is
  its own paragraph, written as such. The coverage reference no longer asks
  every scenario to progress through multiple workflows.
- **Skill activation.** `cekura-create-agent` now triggers on the plain
  phrasing users reach for — "create an agent", "set up an agent", "walk me
  through creating an agent", "connect my agent" — and on importing an agent
  from another platform's exported config; `cekura-onboarding` says it is not
  for adding to an existing workspace. Folds in the open product-chat
  auto-improvement PRs #116, #119, #135 and #152; #142 is not adopted.
## 0.14.4 — 2026-09-08

**Ringback tone for `<noise>`, and the sound list becomes a catalog.** `ringback`
joins the one-shot sound names: about six seconds of a phone ringback tone (one
ring, the silence gap, and the start of the next ring), for evaluators that
simulate a transfer or outbound leg the caller hears. The one-shot list is now
documented as a growing catalog — names added to the platform later are equally
valid, as are direct `https://` audio URLs — so this skill no longer needs an
update for every new sound.

## 0.14.3 — 2026-09-07

**`cekura-eval-design` — conditional-actions guidance for scripted multi-turn
probes.** New "Multi-Turn Probe & Duration Control" section in
`references/conditional-actions.md` covering the condition-matcher stall (why a
canned/looping agent can run a fully scripted call to the duration cap) and the
decision between positional `action_followup` chaining and semantic `standard`
gates for content-independent vs. content-dependent caller turns, plus
deflection-tolerant mid-turn conditions and interruption timing for terse
agents.

- Matching anti-pattern and validation-checklist entries, including explicit
  self-driven termination (inline `<endcall />` vs. a dedicated
  `action_followup`, with the tradeoff).
- SKILL.md authoring-card and reference-list pointers updated; BUNDLE.md
  regenerated.

## 0.14.2 — 2026-09-05

**`cekura-infra-test-suite` now completes in one pass.** The file list is
settled and named before anything is written, then written together — rather
than one file at a time with a question between each. The baseline is three
paths: `cekura.tests.json`, `.github/workflows/cekura-tests.yml` and a README
section. It is a baseline, not a cap: a GitLab repo, a monorepo with two
deployable bots, or one that keeps docs outside the README substitutes or adds
where its own conventions demand, and says why. Nothing is vendored into the
customer's repository — the linter runs from the skill's own directory and the
workflow polls inline.

- **One question per run, asked first and never blocking.** The workflow trigger
  is the only thing the skill asks. It defaults to `workflow_dispatch` alone —
  nothing fires on its own, and a manual dispatch places real calls, with a
  `dry run` box to tick when only the spec needs validating. Every other
  trigger validates only. If the answer has not arrived by the time the
  workflow is written, the default ships and the handoff says how to add a
  trigger later.
- **Terminal and dashboard are one procedure.** The skill detects which it is in
  from whether the repository has to be fetched, and scopes the differences:
  where the agent comes from, whether asking for credentials makes sense, and
  whether the result is a pull request or a working tree.
- **An agent that contradicts the repository is now called out first**, in the
  first response and at the top of the pull request. A suite authored against
  the code but pointed at an unrelated agent fails every case, which reads as a
  broken suite rather than a wrong agent id.
- **Required GitHub App permissions are stated up front** — Contents, Pull
  requests, and Workflows, the last because the payload writes under
  `.github/workflows/`. A `403 Resource not accessible by integration` on the
  tree write is named as that permission, not as lost repository access.

Authoring behaviour is unchanged: discovery, the spec shape, the case rules, the
expected-outcome contract, metric selection and the dry-run gate are the same
text they were in 0.14.1.

## 0.14.0 — 2026-09-03

**`cekura-infra-test-suite` now produces a Tests-as-Code suite in the
repository, not dashboard evaluators.** The skill reads the voice-agent
codebase and writes a committed JSON spec that CI submits to
`run_scenarios_json`, so a prompt change and the cases covering it land in the
same pull request. It creates the spec, the runner and the CI workflow, or
updates them in place when they already exist — and `no suite change` is a
valid, common outcome of an update. Cekura stays read-only throughout: the only
permitted write-like request is a `dry_run=true` validation.

Bundled with the skill:

- `scripts/lint_suite.py` — offline spec and authoring-rule validator. No API
  key, no network, so it runs on every push including fork pull requests. Its
  tag rules mirror the server's own validators.
- `scripts/run_suite.py` — CI runner that posts the spec, polls every run to a
  terminal state and exits non-zero on failure. Runs are asynchronous, so a
  workflow that stops at the POST reports success before any call is judged;
  this is what makes the gate able to fail.
- `references/discovery.md`, `references/case-catalog.md`,
  `references/ci-wiring.md` and `examples/cekura.tests.json` — the stack
  questions and what each answer lets you assert, nine proven case shapes with
  the conditions under which each is a dead test, workflow templates for GitHub
  Actions and GitLab, and a worked three-case suite.

The five `phase*.md` files are removed; their discovery content is condensed
into `references/discovery.md`, and the parts that planned dashboard folders,
evaluator creation and scenario-id run scripts are gone with the output they
served. npx users: run `npx skills add cekura-ai/cekura-skills --all`.

**`cekura-infra-test-suite` now writes expected outcomes to the judge's
contract.** Two end-to-end tests — one Pipecat repo, one LiveKit repo, fresh
agent each time — produced 14 cases whose turn lists were flawless and whose
judge criteria broke five rules in
`cekura-eval-design/references/expected-outcomes.md`, in all 14. The cause was a
missing pointer: step 4 routed to the conditional-actions reference, which
teaches turn syntax, and never to the expected-outcomes reference, which teaches
the criteria. The skill got what it asked for.

Step 4 now names that reference and states the rules a CI suite breaks most
often: every statement starts with "The main agent should", one per line, 2–6
atomic lines; "main agent" and "testing agent" are the only speaker labels; no
test-setup rationale; no subjective descriptors; no grading of farewells or call
termination unless that is the case's declared point; and every statement must
be fired by a written turn, since one whose trigger never occurs returns
`blocked` on every run.

`scripts/lint_suite.py` enforces the mechanical half as warnings, so `--strict`
catches them in CI: speaker-label leakage, statements that are narrative rather
than "The main agent should…", subjective descriptors, embedded test rationale,
and closing/termination grading outside a case that declares itself about it.
The bundled `examples/cekura.tests.json` is rewritten to the contract and lints
clean under `--strict`.

Also documents that `expected_outcome` is scored only when the Expected Outcome
metric is attached, and that an infrastructure suite should attach the agent's
enabled numeric metrics — latency, interruption — which measure what a judge
reading a transcript cannot.

Two fixes from testing the skill against a 101,836-line repository and a
3,742-line TypeScript one. **Scope now has a stop condition:** if covering a
behavior would need a change outside the spec, its coverage note, the scripts
and the CI file — runtime code, a deploy workflow, a Cekura record, a metric
that does not exist — the skill reports the blocker instead of making the
change to enable its own test. On the large repo it had edited runtime code to
make a feature reachable from CI: sound reasoning, minimal diff, still not its
call. Updating a guard that exists to police the suite itself, such as a
workflow step asserting the case count, is explicitly not a scope change.

**New step 1b: read the agent record.** Enabled metrics, usable personalities,
the agent's provider and channel, and the live schema were listed as required
inputs but no workflow step fetched them, so a session with a working API key
still authored as though it had none — `expected_outcome` alone and no pinned
personality. The numeric metrics are the ones that measure what a
transcript-reading judge cannot, which for an infrastructure suite is most of
the point.

**The dry run is now a hard completion gate.** A suite that has not returned
`valid: true` is not finished, and the skill says so in those words instead of
handing over a file that looks complete. With no credentials in the session it
asks for them rather than skipping quietly; only if they cannot be supplied does
it hand over, and then it must label the suite unvalidated, give the exact
command, and point at the workflow's `validate` job as the backstop. It also
reads the returned plan rather than the flag alone — the metrics each case
resolved, and `test_profile: {mode: "inline"}` where an inline block was given.

**The update path no longer bypasses the authoring rules.** Step 0 routed an
update straight to step 5, which skipped the agent-record read and the
expected-outcome contract — measurably, the same repository produced 0 lint
warnings on a create and 3 on an update. Starting at step 5 is now stated as the
entry point, not a shortcut: anything authored still runs through steps 1b, 4
and 6. Pre-existing warnings on untouched cases are to be reported and left, not
silently rewritten.

**Version surfaces resynced.** The inline `plugin_version` telemetry tags had
drifted a minor behind the manifests, which `bump_version.py` cannot repair on
its own — it only rewrites tags matching the current major.minor. All 14 are
now level with the manifests, and `cekura/.github/plugin/plugin.json` rejoins
the other six.

## 0.13.0 — 2026-08-28

**The eval-design playbook now teaches conditional actions where agents actually
read it.** Production telemetry showed that every correlated conditional-actions
scenario was written without the 76 KB reference ever being opened, so the root
`cekura-eval-design` skill now carries the whole authoring contract — payload
shape, the five required condition fields, how the runtime matcher fires an
`asks …` trigger (only on a real question, so a condition written against an
agent that *states* a need never fires), the complete tag table with its real
placement and range constraints, functions, attached audio, and a ten-point
self-check to run before every write. The reference keeps the pattern library and
troubleshooting.

**Changing existing evaluators is a documented flow.** Editing, not creating, is
most of the real work, and the skill had no procedure for it: it now says to read
the evaluators first (including the export the Evaluators page attaches to the
chat), audit them against the rubric, send the smallest possible PATCH — the
whole `conditional_actions` object, because a partial one deletes the scenario's
functions — and read back a diff. Bulk edits, duplicates and version labels are
covered, as is the usual cause of a metric stuck at 50.

**Generation is the default write path in every mode.** The skill previously stated
that the generator could not produce conditional actions and sent every structured
scenario down the hand-authoring path, discarding the grounding the generator does
against the agent description, knowledge base and mock tools. Behavioural scenarios,
conditional actions and red-team plans now all come from the generator —
`simulation_type` picks the output format, the generator knows the full tag set and
honours tag requirements in `extra_instructions` — while one scenario whose
conduct the user has laid out — a dictated script, one persona with its exact
behaviour, an exact timing value, a patch — may be created directly under a new
pre-create self-check (first person in `<scenario>` tags, a trigger on every step, no
voice traits in the text, profile placeholders, outcome, personality, folder, tool ids
and the baseline metrics). Any count, category or "generate" request stays a
generation call, with the user's stated facts carried into `extra_instructions`. The
`/autogen-eval` and `/manual-create-update-eval` commands load `cekura-eval-design`
before their tracking call, and the coordinator routes create, update and generate
requests — and mock-data or test-profile requests for a test — to the skill first. The agent under test is read-only while authoring.

**Manual creates no longer ship without metrics.** `scenarios_create` starts with
none attached while generation attaches the project's set, and the skill now
carries the name-to-id lookup, the baseline four, and what to do when one is not
enabled for the project. Runs without metrics only report that a call happened.

**The checkpoint is one adaptive question.** The seven-item gate is replaced by a
single consolidated question covering only what the request and the agent record
do not already answer, skipped entirely when the user said to proceed.

**Expected outcomes account for what the transcript can prove.** New rules cover
providers whose tool calls never reach the transcript (grade what the agent says,
not what it did), branches a correct agent may skip, and success that runtime
state controls rather than the scenario.

**Bounded generation polling.** "Always poll" now carries the stop conditions the
0.10.11 reliability protocol added: report real counts about every 30 s, give up after
~5 minutes at zero progress (one retry with a smaller batch, then report), treat a
freeze short of the total as done, and let the stall rule override "proceed
autonomously". An A/B run against a stalled generator showed the unbounded instruction
producing 51 poll calls where the previous release made 6.

**Tag and generation-field corrections against backend validators.** `<speed>` accepts
0.1–2.0 (0.8–1.2 is the natural-speech band, not the API limit); `<network_simulation>`
supports `jitter` and `latency` in milliseconds alongside `packet_loss` percent — both
were wrong in 0.12.2 and in every reference site. `generation_files` accepts XML as well
as PDF/TXT/JSON/CSV/MD, up to 10 files. The expected-outcome judge reads the transcript
plus injected run metadata (per-turn timing, duration, call-end reason), not the
transcript alone. `manual-create-update-eval` no longer lists `TOOL_SEND_DTMF` /
`TOOL_RECEIVE_DTMF`, which are not in the accepted tool set, and no longer tells authors
to add a provider prefix.

**The commands defer to the skill's checkpoint.** `/autogen-eval`'s gate now fires when
the user asked to see a plan or something is unresolved, instead of on every request;
`/manual-create-update-eval`'s field-by-field interview applies when the user chose that
walkthrough, and its approval step is skipped when the skill's single checkpoint already
ran. Verbatim user-supplied scenario text is exempt from the direct-create style checks
that would require rewriting it.

**Corrections.** Reading the agent with `aiagents_retrieve` before the first
write is now explicit (the list endpoint returns no description).
`manual-create-update-eval` no longer documents condition `type` as `"say"`/`"do"`
— the only accepted values are `standard` and `action_followup`, so following it
produced a validation error. Red-team generation now carries a table of
the six `attack_type` values and what each one tries to make the agent do, with one
generation call per type; its output is a multi-turn conditional-actions plan, and
`generation_files` is workflow-only.
`<background_noise>` and `<noise>` volumes are 0–1.0, not the 0.5–2 the reference
claimed, and a payload with conditional-action content must set
`scenario_type` or it is stored as plain instruction text. And fixing
an evaluator whose metric sits at 50 re-checks every outcome line, not only the line
that blocks: a leftover hang-up or "politely" line keeps the evaluator wrong.

**Routing content the first rewrite dropped is back.** The which-mode-for-which-request
table, the infra-and-pipeline rule with its reason, the ask-first question, the
instruction style rules and `<scenario>` shape, closing gaps with another generation
run, mock-entry trigger closure, `X-` custom headers, the IVR inbound/outbound `id: 0`
split, and the hard gate on "first show me the plan" are in `SKILL.md` again.

**The skill body is guidance, not a tool script.** `cekura-eval-design` no longer
names MCP tools or describes server behaviour (validation errors, schema gaps,
defaults); it states what to do and leaves the call selection to the tool
descriptions in whichever harness is running it. The slash commands keep their
exact tool sequences.
## 0.12.3 — 2026-08-29

**Two crying sounds for `<noise>`.** `female-crying` and `male-crying` join
`office`, `beep`, `cough1` and `cough2` as one-shot sound names. Each is about
ten seconds of a person sobbing, for evaluators that check whether the agent
notices a caller in distress and asks if everything is okay. `cekura-eval-design`
lists them alongside the other one-shot sounds and shows how to shorten the clip
with `time`.

## 0.12.2 — 2026-08-26

Also corrects the `PUT` description: replacing a recording can rename it, and
repoints every tag, so it — not delete-and-re-add — is the way to change the
audio of a clip several steps use.

**Recording names follow one convention everywhere.** The upload endpoint now
derives a readable id from the filename when `name` is omitted, matching what the
editor proposes, so an evaluator created through MCP names its recordings the way
a person would instead of getting an opaque generated id. `cekura-eval-design`
says to omit `name` and documents the shape to follow when overriding it.

## 0.12.1 — 2026-08-25

**Attached audio can be referenced, not just uploaded.** A recording now
belongs to the scenario rather than to one step, so `<audio id="…"/>` may appear
in several conditions and more than once in one action, and a recording's id is
a name chosen at upload. `cekura-eval-design` no longer says never to emit an
`<audio>` tag: it says to reference recordings that already exist, reading the
available ids from the scenario's `condition_audio` map, and to reuse one rather
than asking for the same audio twice. A referenced recording that does not exist
now blocks the run rather than the save, so the guidance says what to do when
the wanted audio is not there.

## 0.12.0 — 2026-08-20

**Breaking — skill consolidation.** `cekura-self-improving-agent` is rewritten
around a per-project **capability manifest** (`.cekura/selfimprove.yaml`): it
now covers agents whose config lives in the customer's own stack (repo,
database, prompt registry, runtime-created provider agents, custom mock
servers) as well as dashboard-managed providers, with hard safety invariants —
artifact-based must-fail-first reproduction (mode-aware run counts), runtime
readback attestation, no production mutation inside the loop, and an explicit
Promote phase. **`cekura-fixing-prod-issues` is removed** — prod-call bug
fixing is covered by the rewritten skill (same must-fail-first gate and PR
hand-off). npx users: run `npx skills add cekura-ai/cekura-skills --all` to
pick up the rewrite and drop the removed skill.

- **Added** run labeling: every `scenarios_run_*` call now passes `name`
  (`[selfimprove:<session>] <phase> — <detail>` / `[prod-fix <call_id>]
  phase<N> ...`) so dashboard results map back to session and phase across the
  self-improve and prod-fix workflows.

- **Added** two reproduce-phase guards from observed multi-run money pits:
  a **metric-fit check** (a thresholded prod metric can be structurally blind
  in sim when the testing agent's timing differs from the prod counterpart —
  assert the defect itself via expected_outcome bullets or a custom-code
  metric instead) and a **mechanics-doc consult** (read cekura-eval-design's
  `conditional-actions.md` before authoring tag-driven scenarios; two
  consecutive non-triggering runs with an unchanged harness → stop firing
  and re-diagnose the harness, not the bug).

- **Added** a deterministic reproduction-gate hook (`hooks/repro-gate.sh`,
  `PreToolUse`): while a `.cekura/selfimprove.lock` session is active with no
  valid `repro.json`, file edits and provider-mutating requests are denied at
  the tool layer — prose gates were reinterpreted twice in the wild (pytest
  substituted for simulation reproduction). Fault-injection edits marked
  `CEKURA-REPRO-INJECT` and `.cekura`/`.claude` writes remain allowed;
  sessions without the lockfile are untouched. Claude Code installs only.

- **Changed** reproduction to run the minimum simulations the failure allows
  (self-improve and prod-fix workflows): classify the reproduction mode first —
  deterministic failures (trigger forced via scenario construction or
  temporary `CEKURA-REPRO-INJECT` fault injection in the local bot) reproduce
  with a single must-fail run and verify 2/2 with the trigger active;
  stochastic LLM prompt/workflow failures size the batch from the observed
  failure rate (`clamp(⌈2/p̂⌉, 4, 10)`) and must fail at least twice.

- **Changed** the reproduction gate to be artifact-based across
  the self-improve and prod-fix
  workflows: reproduction is passed only by a recorded
  Cekura `result_id` with fail counts (`repro.json` / gate line), restated
  verbatim by every downstream phase and cited in the final PR. Failing
  unit/code tests, logs, and original production calls explicitly never
  satisfy the gate — closes the observed insight-entry shortcut where a
  coding agent substituted pytest for simulation reproduction.

- **Added** the capability-manifest framework underpinning the rewritten
  self-improve loop for agents whose real config lives in the customer's own
  stack (prompts in a repo, tools in a DB, prompt registry in Langfuse,
  provider agents created at deploy time, customer-operated mock servers).
  Fixed safety invariants (must-fail-first, runtime readback attestation,
  no production mutation inside the loop, overfitting gate, budgets, audit
  trail) plus a per-project `.cekura/selfimprove.yaml` declaring typed
  read/render/apply/deploy/verify capabilities. Ships a JSON schema, a
  manifest guide, setup/loop/promote phases, and three recipes
  (provider-managed, runtime-created, custom-mocks). Collect/Debug/Reproduce/
  Regression semantics are reused from `cekura-self-improving-agent`.

## 0.10.12 — 2026-08-18

Generation reliability, driven by production call-log triage (18 conversations)
and validated with recorded E2E runs plus a repeated-trial failure hunt
(cekura-ai/cekura-skills#138).

- **Added** a hard confirmation gate to the pre-creation checkpoint: no
  `scenarios_generate_bg`/`scenarios_create` before the user approves the plan
  (only an explicit "proceed autonomously" skips it). Unreadable source files
  override autonomy — stop and ask, never generate from a stand-in.
- **Added** § Reliability Protocol to the eval-design auto-generation
  reference: readable-input checks, source-count reconciliation, per-language
  generation batches, ~10s polling with ~30s progress reports stating real
  elapsed time, a 5-minute 0/N stall rule (one smaller retry, then a clear
  stop — overrides autonomous mode), a 4-minute frozen-short-of-total rule,
  and post-generation verification (count, 1:1 plan diff, language/roles,
  expected outcomes, tools, metrics).
- **Added** "generate scenarios" trigger phrasings to the eval-design skill
  description — the most common generation wording previously never loaded
  the skill.
- **Added** fail-fast rules to `run-evals` (billing errors, capped dialing
  waits, verbatim LiveKit/SIP errors) and to `create-agent` phase 5 (max two
  provider-credential attempts; never build an agent on a guessed prompt).

## 0.10.11 — 2026-08-18

Adds **GitHub Copilot** as a natively supported platform. Purely additive — the
Claude, Codex, Cursor, Gemini, and `npx skills add` paths are untouched.

- **Added** `.github/plugin/marketplace.json` (root) and
  `cekura/.github/plugin/plugin.json` — a Copilot CLI plugin registry and
  manifest (Open Plugin Spec) resolving into the same `cekura/` plugin root, so
  `copilot plugin marketplace add cekura-ai/cekura-skills` +
  `copilot plugin install cekura@cekura-skills` installs all 12 skills and the
  Cekura MCP server (OAuth on first tool use).
- **Why separate manifests:** Copilot CLI falls back to `.claude-plugin/` for
  both marketplace and plugin manifests, so it would have half-worked off
  Claude's files. Its own `.github/plugin/` files rank higher in Copilot's
  resolution order, which keeps the two platforms from constraining each other.
- **Deferred:** slash commands (Copilot plugins have no equivalent) and
  subagents (Copilot only discovers `agents/*.agent.md`; ours are Claude-style
  `*.md`). Copilot hooks (camelCase `sessionStart`, `version: 1`) are not
  shipped, so there is no daily auto-update hook on Copilot yet — use
  `copilot plugin update cekura`.
- **Changed** `validate_skills.py` to treat the Copilot manifest as a seventh
  version-bearing surface, assert its MCP URL matches the other four, and
  reject a `version` on either marketplace's plugin entries;
  `scripts/bump_version.py` now rewrites it too.
- **Documented** the Copilot CLI install, the `.github/skills/` path for the
  Copilot coding agent / code review / IDE extensions
  (`npx skills add ... --agent github-copilot --output .github/skills`), and a
  Copilot row in the platform compatibility table. The coding agent and code
  review don't support OAuth remote MCP, so those surfaces need the
  `X-CEKURA-API-KEY` credential — noted in the README.

## 0.10.10 — 2026-08-12

Release-tooling change; no skill content changes.

- **Changed** the inline `plugin_version="..."` telemetry tags in skills,
  bundles, and commands to carry **major.minor only** (`"0.10"`). A patch
  release now rewrites 6 files instead of 21 — the tags only change on a
  minor/major bump. `validate_ack_tags.py` compares them against the
  major.minor of `package.json`. Requires the MCP server to compare versions
  at the precision reported (cekura-ai/docs#872), otherwise every install on
  the latest patch would get a spurious update nudge.
- **Added** `scripts/bump_version.py` — one command rewrites all six
  version-bearing manifests (and the telemetry tags when major.minor moves),
  then runs the validators. Never hand-edit versions across files.
- **Added** `scripts/check_version_bump.py`, replacing the inline CI gate. The
  version must now be strictly greater than the one on `origin/main` at CI
  time, not merely different from the PR's merge base — two PRs branched off
  the same release could otherwise both bump to the same number, and whichever
  merged second shipped content under an already-published version.

## 0.10.3 — 2026-08-07

- **Added** the `<voice provider="P" id="X" model="Y" />` conditional-action tag
  to `cekura-eval-design` (SKILL.md, `references/conditional-actions.md`) and
  `codex/AGENTS.md` / `GEMINI.md`. It switches the testing agent's TTS voice
  mid-call, which is the only way to put a second speaker in one simulated call
  — a caller handing the phone over, a supervisor taking the line. Previously
  this needed an attached audio recording, which also fixes the dialogue.
  Documents the provider/voice-id format pairing (Cartesia ids are UUIDs,
  ElevenLabs ids are alphanumeric), the per-provider default models, and that
  the provider itself cannot change mid-call.

## 0.10.2 — 2026-08-05

Manifest version-parity release (no functional changes).

- **Fixed** version drift found by the Gate 0 closure re-run: the 0.10.1
  release bumped `package.json` and the Claude/Codex manifests but missed
  `gemini-extension.json` and `cekura/.cursor-plugin/plugin.json`, so a
  clean Gemini install resolved 0.10.0. All six version-bearing release
  surfaces now declare 0.10.2.
- **Changed** `validate_skills.py` `check_versions` to enforce equality
  across every version-bearing manifest (package, top-level marketplace,
  Claude, Codex, Gemini, Cursor) with path-specific mismatch errors, so CI
  rejects any future partial release bump.

## 0.10.1 — 2026-08-04

Gate 0 acceptance-test fixes.

- **Fixed** Codex MCP registration: `cekura/.codex-plugin/plugin.json` now
  points at `cekura/.mcp.json` (camelCase `mcpServers`, the shape Codex
  actually parses) and the snake_case `cekura/codex-mcp.json` was removed —
  it registered zero servers because Codex read `mcp_servers` as a server
  name. CI now asserts the referenced companion file uses the camelCase
  wrapper.
- **Fixed** first-launch delay on fresh Claude Code installs: the
  SessionStart auto-update hook now stamps and skips its first run instead
  of hitting the network (~7 s observed) before the first session. Daily
  update checks begin with the next session at least 24h later.

## 0.10.0 — 2026-08-04

Marketplace-eligibility release.

- **Added** MIT `LICENSE`, `CHANGELOG.md`, and CI validation
  (`.github/workflows/validate.yml` + `cekura/scripts/validate_skills.py`):
  JSON manifests, ack tags, bundle freshness, `codex/AGENTS.md`/`GEMINI.md`
  sync, Agent Skills frontmatter limits, MCP URL parity across all platform
  manifests, docs inventory, and a mandatory version bump whenever `cekura/**`
  changes.
- **Changed** `cekura-flag-call-log-failures` and `cekura-generate-scenarios`
  to be fully public-facing (removed internal skill references and
  customer-specific details; spec-compliant frontmatter). The
  `cekura-generate-scenarios` verification tag was rotated (old tags remain
  valid).
- **Changed** Codex packaging: `cekura/.codex-plugin/plugin.json` now points
  at `cekura/codex-mcp.json` (snake_case `mcp_servers`, per OpenAI plugin
  packaging docs). Claude Code continues to use `cekura/.mcp.json`.
- **Changed** version declaration to a single source: the marketplace plugin
  entry no longer declares a `version`; `cekura/.claude-plugin/plugin.json`
  is authoritative.
- **Fixed** invalid YAML frontmatter in `cekura/commands/cekura-report.md`
  that failed `claude plugin validate`.
- **Changed** all example content to fully anonymized placeholders (customer
  names, identifiers, and infrastructure details replaced with fictional
  values); added a README "Data & privacy" section documenting the
  skill-usage ping, the local failure log, and auto-update behavior.
- **Docs** README/CLAUDE.md now list all 12 skills and describe the current
  per-platform MCP wiring.

## 0.9.0 and earlier

Pre-changelog releases: single `cekura` plugin with 12 skills, 14 commands,
2 sub-agents, MCP auto-config, and MCP-failure/auto-update hooks. See git
history.
