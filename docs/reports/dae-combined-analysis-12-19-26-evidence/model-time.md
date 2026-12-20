# Where agents' model time goes in dae build runs (12-19-26)

Scope: the same 28 complete dae build runs (12-13-26 to 12-19-26) as `run-speed-12-19-26.md`. Run windows and the agent list were taken unchanged from the earlier analysis (`dae-deep-analysis/.artifacts/results.json`, built by `timing.py`). Raw transcripts were re-read for the 11 sessions behind those runs. Read-only. Nothing left the machine.

Every number is marked MEASURED or ESTIMATED. A "step" is one API call (one assistant message id). An "agent run" is one agent transcript. For the main session, one "run" is the main thread inside one build-run window.

## 0. Headline

1. **Model time is much smaller than the earlier report said.** Time with an API request actually in flight is 41.1 h for everything (36.2 h sub-agents, 4.9 h main session). MEASURED. The earlier "233.7 h agent model gaps" and "80% of agent time is model" counted waiting as model time (see §7).
2. **For builders, the gap between a tool result and the next tool call is mostly waiting, not the model.** Builder model time is 11.0 h. Builder gaps over 60 s between a tool result and the next request total 75.1 h (400 gaps). MEASURED.
3. **Where the 41.1 h goes** (MEASURED, except the text split): waiting for the first output 6.8 h (16%), thinking 10.4 h (25%), writing tool-call input 22.9 h (56%), writing plain text 1.1 h (3%).
4. **Model time follows output tokens, not context size.** Time to first output does not grow with context (0.65 to 0.74 s median from 50K to 500K tokens). Writing time is a straight line in output tokens (R² 0.96 to 0.99).
5. **Context re-read is a token cost, not a time cost.** 4.10 billion context tokens were read over 27,976 steps. 94.5% came from cache. A fixed preamble of 61K to 69K tokens is 43% to 71% of everything a sub-agent reads.
6. **What the model writes:** 20.0M output tokens. Thinking 22%, tool-call input 75%, plain text 3%. Bash command text is the largest tool output (38%), ahead of Write (26%) and Edit (11%).

## 1. Method and fields used

- **Selection.** Agents and run windows come from the earlier `results.json`. Main-thread steps are kept when their first block falls inside a run window. Lines are deduped by `uuid` per session, main file first, as in `extract2.py`.
- **Step.** All `assistant` lines sharing one `message.id`. Each content block is its own line with its own `timestamp`.
- **Tokens.** `message.usage.input_tokens`, `cache_read_input_tokens`, `cache_creation_input_tokens`, `output_tokens`, `output_tokens_details.thinking_tokens`, and `cache_creation.ephemeral_5m_input_tokens` / `ephemeral_1h_input_tokens`. Usage is identical on every line of a message, so it is counted once.
- **Request time.** The `api-request` line's `timestamp`, joined to the message through `requestRef` = request `id`. 27,962 of 27,976 steps have it.
- **Block times.** A block's line timestamp is the moment the block finished. For blocks after the first, timestamp difference equals `toolInputStreamMs` to within 1 ms (median, n=23,848), which proves this.
  - (a) Time to first output = first block timestamp − its duration − request timestamp. Duration is `thinkingDurationMs` for a thinking block, `toolInputStreamMs` for a tool call.
  - (b) and (c) Tool-call writing time = sum of `toolInputStreamMs`. The rest of the step is thinking plus text.
- **What is estimated.**
  - Text blocks carry no duration. For the 4,387 steps (16%) that start with text, time to first output is estimated as lead time minus text tokens divided by the model's measured rate (177 tok/s Sonnet, 128 tok/s Opus).
  - Where a step has both thinking and text, their shared time is split by tokens.
  - Thinking tokens are measured. The remaining output tokens are split between text and each tool call by character count. That split is an estimate.
- **Outliers.** No step was dropped from model time. The longest step is 254 s and the longest time to first output is 51 s. 18 steps waited over 10 s for first output (0.10 h in all). 49 steps ran over 120 s (2.11 h in all), all of them long writes.
- **Models.** Builder, coder, contract-tester, documenter and forked skills ran `claude-sonnet-5-5`. Planner and the main session ran `claude-opus-5-5`. All at effort `medium`. MEASURED.
- **Helper scripts.** The write guard refused a helper script in this folder (see Blockers). All measurement ran as in-memory Python from the shell. No cache files exist.

## 2. Q1 — steps and tool calls per agent run (MEASURED)

| Agent | n runs | Steps median / p90 | Steps total | Tool calls median / p90 | Tool calls total | Model time per run median / p90 |
|---|---|---|---|---|---|---|
| builder | 183 | 40 / 111 | 10,542 | 45 / 110 | 11,215 | 155 s / 457 s |
| coder | 400 | 5 / 13 | 3,092 | 9 / 20 | 4,691 | 24 s / 78 s |
| contract-tester | 487 | 5 / 14 | 3,679 | 8 / 21 | 5,245 | 36 s / 123 s |
| planner | 34 | 50 / 132 | 2,261 | 72 / 185 | 3,417 | 611 s / 1,843 s |
| documenter | 31 | 14 / 53 | 762 | 20 / 63 | 940 | 49 s / 270 s |
| forked skills (all) | 500 | 5 / 13 | 3,639 | 5 / 16 | 3,883 | 12 s / 69 s |
| — review-plan | 68 | 11 / 23 | 942 | 14 / 28 | 1,099 | 71 s / 172 s |
| — review-code | 38 | 10 / 30 | 575 | 11 / 33 | 606 | 45 s / 133 s |
| — review-pr | 37 | 6 / 11 | 272 | 7 / 11 | 288 | 25 s / 42 s |
| — push-pr | 265 | 4 / 9 | 1,350 | 4 / 11 | 1,434 | 7 s / 23 s |
| — init-workspace | 90 | 5 / 7 | 481 | 5 / 7 | 423 | 12 s / 16 s |
| main session | 28 | 100 / 253 | 3,618 | 125 / 300 | 4,560 | 452 s / 1,241 s |
| other (Explore, general-purpose) | 30 | 7 / 31 | 383 | 6 / 32 | 484 | 17 s / 141 s |
| **All** | 1,693 | 6 / 38 | 27,976 | 8 / 45 | 34,435 | 28 s / 186 s |

Tool calls per step: 79% of builder steps carry exactly one tool call (8,279 of 10,542). Planner 80%, documenter 88%, coder 72%, contract-tester 72%, main 42%.

## 3. Q2 — tokens per step and context growth (MEASURED)

Per step, median / p90:

| Agent | Steps | Uncached input | Cache read | Cache creation | Output | Context (all three inputs) | Context total |
|---|---|---|---|---|---|---|---|
| builder | 10,542 | 2 / 4 | 143K / 261K | 921 / 5.1K | 226 / 1,056 | 146K / 264K | 1,711M |
| coder | 3,092 | 2 / 2 | 80K / 122K | 2.1K / 44.5K | 326 / 1,776 | 85K / 123K | 278M |
| contract-tester | 3,679 | 2 / 2 | 81K / 120K | 2.8K / 44.7K | 335 / 2,787 | 86K / 124K | 338M |
| planner | 2,261 | 2 / 2 | 162K / 302K | 2.2K / 21.1K | 550 / 3,166 | 174K / 313K | 429M |
| documenter | 762 | 2 / 2 | 138K / 217K | 2.1K / 12.0K | 382 / 1,523 | 142K / 219K | 114M |
| forked skills | 3,639 | 2 / 2 | 82K / 139K | 1.6K / 53.4K | 263 / 1,055 | 86K / 141K | 354M |
| main session | 3,618 | 2 / 4 | 228K / 326K | 1.1K / 3.5K | 365 / 1,233 | 231K / 327K | 841M |
| **All** | 27,976 | 2 / 2 | 120K / 260K | 1.3K / 14.5K | 292 / 1,502 | 124K / 264K | 4,101M |

Output totals: builder 5.40M, contract-tester 4.40M, planner 3.34M, coder 2.34M, main 2.00M, forked skills 1.74M, documenter 0.51M, other 0.25M. Total 19.98M.

Growth over an agent's life (median across agent runs):

| Agent | First step | Last step | Growth per step |
|---|---|---|---|
| builder | 69K | 148K (p90 230K) | 1.9K |
| coder | 61K | 85K | 4.3K |
| contract-tester | 61K | 89K | 5.3K |
| planner | 64K | 217K (p90 334K) | 2.8K |
| documenter | 62K | 109K | 3.4K |
| forked skills | 68K | 84K | 3.5K |
| main session | 191K (already warm) | 272K (p90 346K) | 1.1K |

Builder median context by step number: step 1 69K, steps 2–5 91K, 6–10 103K, 11–20 118K, 21–50 147K, 51–100 200K, 101–200 278K. Past step 200 it drops to 207K, because compaction has run.

**The fixed preamble.** Every sub-agent starts at 61K to 69K tokens before it does anything. That same amount is re-read on every later step. As a share of all context tokens the agent type read (MEASURED): coder 71%, forked skills 71%, contract-tester 68%, builder 43%, documenter 43%, planner 36%.

What the first request holds, median characters per agent (MEASURED from the request blobs, all 1,665 sub-agents):

| Part | builder | coder | contract-tester |
|---|---|---|---|
| Tool definitions + system prompt | 57.9K | 45.1K | 45.3K |
| CLAUDE.md + rules reminder | 68.6K | 67.3K | 67.3K |
| Deferred-tool and skill listing | 42.4K (p90 63.9K) | 42.4K (p90 63.7K) | 42.4K (p90 63.9K) |
| Other reminders | 6.3K | 5.4K | 5.4K |
| The task prompt itself | 2.4K | 1.1K | 1.4K |

A coder's own task is about 1% of its first request.

## 4. Q3 — the gap between a tool result and the next output

The gap has two parts. The first is before the request is sent (the harness). The second is the request itself.

**Before the request (MEASURED).** Tool result to request, for gaps of 60 s or less: median 0.03 s, p90 0.21 s, n=24,960. Gaps over 60 s are waiting and are excluded (794 gaps).

**Inside the request.** Per step, median / p90 seconds, then total hours and share:

| Agent | Step total | (a) First output | (b) Thinking | (c) Writing tool input | (c) Writing text | Total hours |
|---|---|---|---|---|---|---|
| builder | 1.96 / 7.09 | 0.65 / 1.16 — 2.41 h, 22% | 0 / 1.73 — 2.67 h, 24% | 0.83 / 4.04 — 5.83 h, 53% | 0.12 h, 1% | 11.03 |
| coder | 2.94 / 10.29 | 0.72 / 1.91 — 0.88 h, 20% | 0 / 1.73 — 0.88 h, 20% | 1.17 / 7.69 — 2.51 h, 58% | 0.03 h, 1% | 4.29 |
| contract-tester | 3.03 / 15.70 | 0.70 / 1.89 — 1.03 h, 14% | 0 / 3.04 — 1.84 h, 24% | 1.19 / 11.41 — 4.64 h, 62% | 0.03 h, 0% | 7.53 |
| planner | 4.97 / 26.04 | 0.69 / 1.03 — 0.46 h, 6% | 0.77 / 10.09 — 2.69 h, 34% | 1.91 / 14.59 — 4.71 h, 60% | 0.01 h, 0% | 7.88 |
| documenter | 3.15 / 9.02 | 0.71 / 1.63 — 0.20 h, 19% | 0.35 / 1.83 — 0.17 h, 17% | 1.32 / 7.24 — 0.64 h, 63% | 0.00 h | 1.01 |
| forked skills | 2.36 / 7.81 | 0.74 / 1.52 — 0.96 h, 25% | 0 / 3.24 — 1.25 h, 32% | 0.76 / 2.14 — 1.25 h, 32% | 0.43 h, 11% | 3.89 |
| — review-plan | 4.65 / 14.63 | 0.25 h, 14% | 0.86 h, 48% | 0.56 h, 31% | 0.12 h, 7% | 1.79 |
| — review-code | 3.20 / 8.80 | 0.14 h, 19% | 0.29 h, 39% | 0.26 h, 34% | 0.05 h, 7% | 0.75 |
| — push-pr | 1.80 / 3.17 | 0.36 h, 47% | 0.03 h, 4% | 0.23 h, 30% | 0.14 h, 19% | 0.75 |
| main session | 3.32 / 10.34 | 0.65 / 1.06 — 0.75 h, 15% | 0 / 2.17 — 0.74 h, 15% | 1.76 / 7.41 — 3.00 h, 61% | 0.42 h, 9% | 4.92 |
| **All** | 2.56 / 10.53 | 0.67 / 1.36 — 6.76 h, 16% | 0 / 2.49 — 10.39 h, 25% | 1.04 / 6.83 — 22.92 h, 56% | 1.06 h, 3% | 41.13 |

Column (a) is measured for 84% of steps and estimated for the 16% that start with text. Tool-input time is measured. The thinking/text split is measured where a step has only one of them and estimated where it has both.

**What drives each part (MEASURED).**
- Time to first output does not rise with context size. Sonnet median by context: 0.74 s at 50–100K, 0.66 s at 100–150K, 0.65 s at 300–500K. Opus: 0.58 s at 50–100K, 0.71 s at 300–500K.
- It does rise with cache creation. Sonnet median: 0.60 s with none, 0.73 s at 5–10K, 1.44 s at 20–50K, 2.35 s over 100K.
- A regression of time to first output on cache read, cache creation and uncached input explains little (R² 0.13 Sonnet, 0.08 Opus). ESTIMATE.
- Writing speed: Sonnet median 194 tokens/s (p10 148, p90 243), Opus 140 tokens/s (p10 115, p90 165).
- Writing time against output tokens is a straight line: 0.0057 s per token for Sonnet (R² 0.96), 0.0081 s per token for Opus (R² 0.99). ESTIMATE (fit).
- The first step of a sub-agent waits longer for first output: 1.4 to 1.9 s median against 0.7 s on later steps.

## 5. Q4 — what the output is

Thinking tokens are MEASURED. The text and tool splits are ESTIMATED by character share.

| Agent | Output | Thinking | Plain text | Tool-call input |
|---|---|---|---|---|
| builder | 5.40M | 22.9% | 1.4% | 75.6% |
| coder | 2.34M | 17.0% | 0.8% | 82.3% |
| contract-tester | 4.40M | 18.9% | 0.4% | 80.7% |
| planner | 3.34M | 30.0% | 0.1% | 69.9% |
| documenter | 0.51M | 16.0% | 0.3% | 83.8% |
| forked skills | 1.74M | 33.6% | 15.5% | 50.9% |
| — review-plan | 0.86M | 47.6% | 8.9% | 43.5% |
| main session | 2.00M | 11.7% | 9.4% | 78.9% |
| **All** | 19.98M | 22.2% | 2.9% | 74.9% |

Tool-call input by tool, all agents (token share ESTIMATED, call counts and writing hours MEASURED):

| Tool | Share of tool-input tokens | Calls | Hours writing |
|---|---|---|---|
| Bash | 37.7% | 20,841 | 8.6 |
| Write | 26.4% | 1,325 | 5.9 |
| Edit | 11.3% | 3,828 | 2.4 |
| SubagentHandback (final report) | 10.6% | 1,520 | 2.7 |
| Agent (launch prompts) | 6.3% | 1,154 | 1.6 |
| Read | 2.1% | 2,823 | 0.4 |
| SendMessage | 1.4% | 345 | 0.4 |
| Monitor | 1.3% | 1,284 | 0.2 |

By agent, the top tools: builder Bash 35%, Write 28%, Agent 15%, handback 8%. Coder Bash 32%, Write 25%, handback 19%, Edit 18%. Contract-tester Write 42%, Edit 21%, Bash 18%, handback 15%. Planner Bash 44%, Write 30%, Edit 13%, handback 11%. Main Bash 44%, Agent 20%, SendMessage 11%, Skill 11%, AskUserQuestion 9%.

Write and Edit by path, all agents (ESTIMATED tokens, MEASURED call counts):

| What | Tokens | Share | Calls |
|---|---|---|---|
| Test files | 2.37M | 41.9% | 1,768 |
| Product code | 1.06M | 18.7% | 1,646 |
| Plans, specs, review records | 0.95M | 16.8% | 821 |
| Run artifact: contracts | 0.57M | 10.1% | 220 |
| Run artifact: exit reports | 0.42M | 7.5% | 321 |
| Docs and other markdown | 0.20M | 3.6% | 304 |
| Run artifact: notes and other | 0.07M | 1.3% | 73 |

- Path classes: `/.artifacts/` is a run artifact, `/project-plans/` is a plan record, a path with `test`, `spec`, `tests/` or `e2e` is a test, `/docs/` or `.md` is docs, everything else is product.
- Test tokens are 2.2 times product-code tokens.
- For builders, run artifacts are 77% of Write and Edit tokens (contracts 41%, exit reports 31%, notes 5%). Product code is 12% and tests 10%.
- Coders write 97% product code. Contract-testers write 99% test files.

## 6. Q5 — cache behaviour (MEASURED)

- 99.9% of steps pay some cache creation. That is normal. Each step caches the new tail, median 1.3K tokens.
- Of 4,101M context tokens, 94.5% was cache read, 5.5% cache creation (226M) and 0.001% uncached.
- Classes: "first step" is an agent's first request. "Miss" is a later step whose cache read fell below half of the previous step's context. "Shrank" is context dropping below 60% of the previous step, which is compaction.

| Class | Steps | Share of steps | Creation tokens | Share of creation | Median creation per step |
|---|---|---|---|---|---|
| First step (cold start) | 1,693 | 6.1% | 89.8M | 39.7% | 50.7K |
| Normal growing tail | 25,893 | 92.6% | 72.2M | 31.9% | 1.2K |
| Miss after more than 5 min idle | 336 | 1.2% | 59.3M | 26.2% | 160K |
| Compaction | 52 | 0.2% | 4.2M | 1.9% | 89K |
| Miss within 5 min | 2 | 0.0% | 0.5M | 0.2% | 247K |

By agent, share of that agent's creation tokens:

| Agent | Creation as share of context | First step | Idle-over-5-min miss |
|---|---|---|---|
| builder | 3.1% | 20.5% (183 steps) | 42.8% (124 steps, median 168K) |
| coder | 11.7% | 59.8% (400) | 9.3% (34) |
| contract-tester | 12.7% | 55.4% (487) | 10.4% (47) |
| planner | 8.4% | 5.8% (34) | 65.5% (100 steps, median 233K) |
| documenter | 4.5% | 34.0% (31) | 20.3% (7) |
| forked skills | 11.6% | 74.2% (500) | 0.4% (2) |
| main session | 1.5% | 0.6% (28) | 32.5% (20 steps, median 207K) |

- A sub-agent's first step reads only 14K to 19K tokens from cache and creates 46K to 61K. Sibling coders launched by one builder never share more than about 15K.
- The request's only message-level cache marker sits after the task prompt (`cacheControl` path `messages[1].content[3]`). The 67K-character rules block comes before the task prompt and the 42K-character tool listing after it. Reading this as the reason siblings cannot share is an inference, not a measurement.
- All sub-agent cache creation uses the 5-minute lifetime (213.3M tokens). Only the main session uses the 1-hour lifetime (12.8M tokens).
- What came before the 336 idle misses: planner resumed after a handback 96 (22.6M tokens), builder after a Bash result 67 (12.0M), builder after a handback 28 (5.1M), coder after Bash 25, tester after Bash 24, tester after handback 21, builder after Monitor 19, main after AskUserQuestion 11.
- A miss step waits 1.52 s median for first output against 0.67 s overall. In time this is small: about 5 minutes in total. ESTIMATE.

## 7. Check against the earlier report

| Item | Earlier | This analysis | Difference |
|---|---|---|---|
| Agents: builder / coder / contract-tester | 183 / 400 / 487 | 183 / 400 / 487 | none |
| Planner / documenter / forked skills | 34 / 31 / 500 | 34 / 31 / 500 | none |
| Agent output tokens | 17,979,040 (17.98M) | 17,979,040 | none |
| Agent context tokens | 3,260,195,028 ("about 3.2 billion") | 3,260,195,028 | none |
| Agent tool calls | 29,875 | 29,875 | none |
| Agent launches | 1,154 | 1,154 | none |
| Bash calls | 20,498 | 20,841 | +343 |
| Edit / Write / Read calls | 3,854 / 1,321 / 2,841 | 3,828 / 1,325 / 2,823 | −26 / +4 / −18 |
| Agent model time | 233.7 h | 36.2 h | −197.5 h |
| Main-thread model time | 38.4 h | 4.9 h | −33.5 h |

- **Tool-count differences.** The earlier table counted tool results inside the run window from any agent and skipped user-approved calls. This one counts every tool call of the selected agents and of the main thread inside the window.
- **Model-time difference.** The earlier figure measured the gap from the last logged event to the next assistant block. That gap includes waiting on background children, on background tests, and on being resumed. This analysis counts only the span from a request being sent to its last block.
- **Size of that waiting, for reconciliation only.** Gaps over 60 s from a tool result to the next request: builder 400 gaps, 75.1 h. Planner 132 gaps, 119.7 h. Contract-tester 52 gaps, 9.4 h. Coder 17 gaps, 4.8 h. MEASURED.
- **Hidden requests.** 32 of 39,182 `api-request` lines in these sessions have no assistant message. Model time is not hiding there.
- **Builder tool time for scale.** Builder Bash execution is 35.7 h (30.2 h with each call capped at 300 s). Builder model time is 11.0 h. So for a builder, Bash run time is about three times model time. MEASURED.

## 8. Q6 — top 5 places where steps or re-read context look avoidable

Ranked by model time first, then by tokens.

**1. File and script bodies written through Bash.** MEASURED counts, ESTIMATED path share.
- Bash command text is 9.19M characters over 20,841 calls and took 8.6 h to write. That is 38% of all tool-input tokens.
- 1,653 heredoc commands (8% of calls) hold 46% of the characters and took 3.3 h to write.
- Heredocs by purpose: dae script bodies such as `report-verdict.sh` and `progress-log.sh` 308 calls, 0.83 h. Inline Python or Node 438 calls, 0.71 h. Temp and scratch files 235 calls, 0.64 h. Other file writes 182 calls, 0.35 h. Inline Godot scripts 197 calls, 0.32 h. Test files 68 calls, 0.22 h.
- 1,140 commands are over 1,000 characters. They hold 43% of the characters.
- Absolute paths under `/home/` are 19% of all Bash characters (26% for builders). At the measured Bash writing time that is about 1.6 h. ESTIMATE.

**2. One tool call per step.** MEASURED counts, saving ESTIMATED.
- Upper bound: 8,709 steps (31%) are the second or later step in a run of single-call Read, Grep, Glob or non-polling Bash steps. They re-read 1,206M context tokens.
- Lower bound: 995 steps (3.6%) when only clearly read-only calls count (Read, Grep, Glob, `cat`/`ls`/`grep`-style Bash, git read commands). They re-read 134.5M tokens.
- By agent, upper bound: builder 3,023 (28.7%), forked skills 1,720 (47.3%), planner 1,187 (52.5%), coder 892, contract-tester 871, documenter 447 (58.7%), main 341.
- Each avoided step saves about 0.7 s of first-output wait plus the per-call hook time. That is about 0.2 h at the lower bound and 1.7 h at the upper bound. ESTIMATE. Many of these calls depend on the previous result, so the true figure is between the two.

**3. Builder wake-up and wait steps.** MEASURED.
- 1,145 builder steps (11%) are an end of turn with no tool call and a median of 24 output tokens. They re-read 199.1M context tokens and took 0.33 h.
- 1,128 builder steps call `Monitor`. They re-read 186.1M tokens.
- 579 builder Bash calls are polling loops (`sleep`, `until`, `while kill -0`). Their steps re-read 106.7M tokens.
- 1,625 builder steps (15%) write under 100 output tokens. They re-read 284.0M tokens. This set overlaps the three above.
- Main session: 266 steps exist only to call `progress-log.sh` (56.2M tokens re-read).

**4. The fixed preamble on every agent start and every step.** MEASURED tokens, small time.
- 1,665 sub-agent starts each create 46K to 61K tokens of cache. First steps are 89.8M creation tokens, 40% of all cache creation.
- The preamble is then re-read on every step. It is 71% of coder context, 68% of tester context and 43% of builder context. Across sub-agents it is 1,630M of 3,260M context tokens (50%).
- Its two largest parts are the CLAUDE.md and rules reminder (67K to 69K characters) and the deferred-tool and skill listing (42K characters, p90 64K). The task prompt is 1.1K to 2.4K characters.
- Time cost is small: about 1.1 s extra first-output wait on each first step, about 0.5 h in all. ESTIMATE. The cost here is tokens.

**5. Reports and run artifacts written by the model.** MEASURED counts, ESTIMATED tokens.
- `SubagentHandback` final reports: 1,520 calls, 3.77M characters, 2.7 h of writing, 10.6% of tool-input tokens. Median size: contract-tester 2,356 characters, builder 2,162, coder 1,856, planner 3,597.
- Builders write each lane's result twice: 199 exit-report Writes (0.82M characters, median 3,250) and 330 handbacks (0.76M characters).
- Builder contract Writes: 154, median 4,838 characters, 1.16M characters in all.
- Contracts, exit reports and notes are 77% of builder Write and Edit tokens, about 1.05M tokens.

**Checked and found small.**
- Repeated reads of the same file by the same agent: 427 of 2,823 Read calls, 1.78M characters of results. 365 of those had no edit by that agent in between.
- Files read by five or more agents in one run: 391 Read calls, 6.3M characters. Lane contracts were read 193 times (3.26M characters) and `plan.md` 166 times (2.70M characters).
- Launch prompts are short. 1,154 launches, 2.0M characters in all. Median 1,099 characters for a coder, 1,358 for a contract-tester, 2,442 for a builder. Lines repeated from an earlier prompt by the same parent are 2% of builder prompt characters and 10% of main-session prompt characters. The most repeated line is the no-attribution rule (45 + 14 times).
- Cache misses after more than 5 minutes idle: 336 steps, 59.3M creation tokens, about 5 minutes of extra wait in all.

## 9. Limits

- Text-block time and the thinking/text split inside mixed steps are estimates (§1).
- Token shares per tool are estimated from character counts. JSON overhead per tool call is not modelled.
- Thinking content is not stored in the transcripts (only a signature), so nothing can be said about what the thinking was.
- The "avoidable" step counts in §8 item 2 are bounds, not a count of calls that could truly be merged.
- Tool run time (§7) is cumulative across parallel agents and is given only for scale.
