# Independent re-check of `explore-map-model-time-12-19-26.md` (run 12-20-26)

Scope: the same 28 complete dae build runs (12-13-26 to 12-19-26), 11 sessions, 2.8 GB of raw JSONL under `~/.claude/projects/` (main files plus `subagents/agent-*.jsonl`). Everything below was recomputed from the raw transcripts with new code (appendix). I read only the checked file's method section and selection rule before computing; its result numbers were read afterwards. Read-only. Nothing left the machine. User-away and waiting-on-the-user time is not reported.

Every number is MEASURED unless marked ESTIMATED.

## 0. Verdict

| Item | Verdict | Checked file | This re-check |
|---|---|---|---|
| a. Agent counts, agent output tokens | AGREE | 183 / 400 / 487; 17,979,040 | 183 / 400 / 487; 17,979,040 |
| b. Request-in-flight time | AGREE | 36.2 h sub-agents, 4.9 h main | 36.21 h, 4.92 h |
| c. Builder model time, Bash time | AGREE | 11.0 h, 35.7 h | 11.03 h, 35.70 h |
| c. Builder gaps over 60 s | DIFFER (definition) | 400 gaps, 75.1 h | 260 gaps, 63.2 h without double counting; 396 / 74.7 h with the file's definition |
| c. What the gaps are | DIFFER (conclusion) | "waiting on children, tests, being resumed" | 41% usage-limit stall, 25% background shell, 22% dormant after hand-back, 11% child agent |
| d. Steps per agent run | AGREE | 40/111, 5/13, 5/14, 50/132, 100/253 | 40/111, 5/13, 5/14, 50/132, 99.5/253 |
| e. First request size, coder share | AGREE | 69K / 61K / 61K / 64K; coder 71% | 69.4K / 61.2K / 61.4K / 64.4K; coder 70.5% |
| f. Output mix | AGREE | 22.2% / 74.9% / 2.9% | 22.2% / 74.9% / 2.9% |
| f. Write/Edit by path | AGREE on tests, contracts, exit reports; DIFFER on product code | product 18.7% | product 15.5% + scratch files 3.3% |
| g. Cache creation share and split | AGREE | 5.5%; first 39.7%; idle 26.2% | 5.51%; first 39.7%; idle 27.1% |

No number in a–g was COULD NOT RECOMPUTE. One side figure was not reproduced exactly (§4.3).

## 1. Selection

- Run windows: `runs.json` rows with `fin` set and a `cache2/<sid>.jsonl` file. n = 28 runs in 11 sessions.
- Agent selected when it has at least one assistant or tool-result line, and its launch time falls in `[t0−1, end+1]` of a run in its session. Launch time is the timestamp of the `Agent` tool-call line whose id equals the agent's `meta.toolUseId`; else the agent's first event (517 agents). This is the rule in `timing.py`.
- Result: 1,665 sub-agents. builder 183, coder 400, contract-tester 487, planner 34, documenter 31, general-purpose 521, Explore 8, claude-code-guide 1. 6 of the 183 builders are base-sync lanes.
- Main-thread steps: kept when the first block's timestamp is inside a run window. n = 3,618.
- Dedupe by `uuid` (global across sessions, as in `extract2.py`): 0 duplicate lines found. The checked file says "per session"; the difference has no effect.

## 2. a — counts and output tokens

- builder 183, coder 400, contract-tester 487. MEASURED.
- Sub-agent steps (distinct `message.id`): 24,358. Usage was identical on every line of a message in all 24,358 (0 inconsistent), so counting once is right.
- Sub-agent output tokens: 17,979,040 (builder 5,396,803; contract-tester 4,400,439; planner 3,339,054; coder 2,343,560; general-purpose 1,875,738; documenter 513,740; Explore 105,753; guide 3,953). Main 2,004,138. Total 19,983,178. MEASURED.

## 3. b — time with an API request in flight

### Definition used

For each step (one `message.id`): `in flight = timestamp of the step's last content-block line − timestamp of the api-request line whose id equals the step's requestRef`. Summed over steps. No clipping, no outlier removal.

### Result

| Scope | Steps with a request line | Hours |
|---|---|---|
| Sub-agents (n = 1,665) | 24,347 of 24,358 | 36.21 |
| Main session in run windows (n = 28 windows) | 3,615 of 3,618 | 4.92 |
| All | 27,962 of 27,976 | 41.13 |

By type: builder 11.03 h, planner 7.88, contract-tester 7.53, coder 4.29, general-purpose 4.21, documenter 1.01, Explore 0.25. MEASURED. These are summed across parallel agents, not wall-clock.

### Is the definition sound?

Evidence it is tight:

- A block line's timestamp is the block's end. For a later tool-call block, timestamp difference minus `toolInputStreamMs` is 1 ms median, 7 ms p99 (n = 26,196). For a later thinking block, the same against `thinkingDurationMs` is 2 ms median (n = 365). So no stream time sits between blocks uncounted.
- Decomposition closes: first-output wait (5.84 h measured on the 23,575 steps that start with thinking or a tool call) + sum of `toolInputStreamMs` 22.92 h + sum of `thinkingDurationMs` 10.54 h, with the remainder in text-first steps, gives the 41.13 h.
- The request line is written right after the tool result: result-to-request is 0.03 s median. First-output wait is 0.68 s median, 0.25 s minimum.

Could it under-count?

- Requests with no assistant message: 32 of 39,182 request lines in the 11 sessions (22 of 30,536 in the selected threads). Time from each to the next event sums to 0.05 h. Negligible.
- 14 steps have no request line. At the 2.6 s median that is under a minute.
- The tail from the last block's end to the end of the stream is not logged. It cannot be measured. In the main thread the tool's `call-started` line follows the tool-call block by 0.37 s median (n = 2,188), which bounds the tail for those steps.
- Every assistant line carries a `serverClassifierRequest` id (the auto-mode check). No request line exists for it. If that check costs model time, it is not in the 41.1 h; it would sit in tool run time. Size unknown: NOT MEASURABLE from these fields.
- Waits outside a request (usage-limit stalls, queueing before a retry) are not model time and are correctly excluded.

Could it over-count?

- Any wait between writing the request line and the server starting work (client send, server queue) is inside the span. First-output wait over 10 s occurs on 16 measured steps, 0.09 h. Negligible.

Conclusion: the definition is sound to well under 1%, apart from the unlogged classifier call.

## 4. c — builders (n = 183)

### 4.1 Totals

| Quantity | Hours | n |
|---|---|---|
| Request in flight | 11.03 | 10,542 steps |
| Bash run time (tool-call block end to tool result) | 35.70 | 6,761 calls |
| Bash, each call capped at 300 s | 30.24 | 6,761 |
| First event to last event, summed over builders | 475.6 | 183 |

Sub-agent transcripts have no `call-started` lines, so Bash run time includes any permission or hook time before the command starts.

Of the 35.70 h of Bash: 15.6 h is in 782 commands that look like polling loops (`sleep`, `until`, `while kill/pgrep`; regex, ESTIMATED class), and 7.45 h overlaps a time when one of that builder's child agents was alive.

### 4.2 Gaps over 60 s before a request

Three definitions, all MEASURED:

| Definition | Gaps > 60 s | Hours |
|---|---|---|
| S. Request minus the event immediately before it in time | 0 | 0.00 |
| G. Request minus the last tool result or assistant block before it (notifications skipped). Each wait counted once. | 260 | 63.21 |
| Y. Request minus the last tool result, however many steps lie between | 396 | 74.66 |

- Y reproduces the checked file (400 gaps, 75.1 h; also planner 132 / 119.69 h, contract-tester 52 / 9.30 h, coder 17 / 4.73 h against its 132 / 119.7, 52 / 9.4, 17 / 4.8).
- Y double counts. 1,145 builder steps are an end of turn with no tool call. When a builder wakes, writes one line, and sleeps again, Y measures every later request from the same old tool result. G is the non-overlapping figure.
- Under S the answer is zero. A request always follows a wake-up event (a notification or a message) within 0.2 s. So "the gap between a tool result and the next request" is really the time a builder sits ended-turn waiting to be woken.
- Only 58 of the 260 G gaps (11.55 h) start at a tool result. The other 202 start at an end-of-turn text block.

### 4.3 What the 260 gaps are

Each gap was classified by the event that woke the builder. All 260 were classified by rule; a random sample of 40 (seed 20261219) was read event by event and every rule class matched the reading.

| Class (what ended the wait) | Gaps | Hours | Share of hours | In the sample of 40 |
|---|---|---|---|---|
| Usage-limit stall, resumed by a "limit has reset" message | 5 | 26.21 | 41% | 1 |
| Background shell or Monitor notice (test run, polling monitor); no child agent working | 152 | 15.96 | 25% | 22 |
| Parent message after the builder had already handed back (rework, art approval, record fix) | 35 | 13.80 | 22% | 7 |
| Child agent hand-back or child task notice | 65 | 7.17 | 11% | 9 |
| Background shell notice while a child was working for half the gap or more | 3 | 0.07 | 0% | 1 |

- Excluding the 6 gaps longer than 1 h: 254 gaps, 29.5 h (background shell 16.0, child 7.2, parent message 5.3, limit 1.1).
- Child agents were working during only 1.67 h of all gap time. Builders mostly wait for children inside Bash polling or foreground calls, not in ended-turn gaps (see 4.1).
- Side figure not reproduced exactly: the file's "794 gaps over 60 s, n = 24,960 at or under 60 s" for all agents. My counts are 858 / 25,457 (G) and 1,030 / 25,285 (Y). Median 0.03 s agrees. COULD NOT MATCH the exact rule.

## 5. d — steps per agent run

| Agent | n | Median | p90 | Total steps |
|---|---|---|---|---|
| builder | 183 | 40 | 110.8 | 10,542 |
| coder | 400 | 5 | 13 | 3,092 |
| contract-tester | 487 | 5 | 14 | 3,679 |
| planner | 34 | 50 | 131.7 | 2,261 |
| main (per run window) | 28 | 99.5 | 253.4 | 3,618 |

MEASURED. p90 uses linear interpolation.

## 6. e — first request size

Context of a step = `input_tokens + cache_read_input_tokens + cache_creation_input_tokens`. 7 agents with zero usage on the first step were skipped.

| Agent | n | First request, median tokens | p10 – p90 | Cache read on first request, median | First request × steps ÷ all context (pooled) | Same, per-agent median |
|---|---|---|---|---|---|---|
| builder | 183 | 69,398 | 62K – 80K | 19,019 | 42.8% | 56.3% |
| coder | 396 | 61,245 | 56K – 74K | 14,966 | 70.5% | 82.0% |
| contract-tester | 484 | 61,368 | 57K – 74K | 14,996 | 68.2% | 80.3% |
| planner | 34 | 64,423 | 60K – 76K | 0 | 35.6% | 40.0% |
| general-purpose | 521 | 68,245 | 61K – 81K | 14,485 | 70.4% | 89.8% |

- The coder's fixed start is 70.5% of all context tokens coders read (pooled). For the median coder it is 82%. MEASURED.
- All sub-agents: 1,630M of 3,260M context tokens (50.0%). MEASURED.
- The first request counted alone, once, is 9.0% of coder context.
- "Fixed" here means the whole first request. That includes the task prompt, which I did not separate.

## 7. f — what the output is

Thinking tokens are MEASURED (`output_tokens_details.thinking_tokens`). The rest of each step's output is split between text and tool calls by character count: ESTIMATED.

| Scope | Output tokens | Thinking | Tool-call input | Text |
|---|---|---|---|---|
| Sub-agents (24,358 steps) | 17.98M | 23.3% | 74.5% | 2.2% |
| Main (3,618 steps) | 2.00M | 11.7% | 78.9% | 9.4% |
| All (27,976 steps) | 19.98M | 22.2% | 74.9% | 2.9% |
| builder | 5.40M | 22.9% | 75.6% | 1.4% |
| coder | 2.34M | 17.0% | 82.3% | 0.8% |
| contract-tester | 4.40M | 18.9% | 80.7% | 0.4% |
| planner | 3.34M | 30.0% | 69.9% | 0.1% |

By tool, share of all output: Bash 28.2%, Write 19.8%, Edit 8.5%, SubagentHandback 7.9%, Agent 4.7%, Read 1.6%. As a share of tool-input tokens that is Bash 37.7%, Write 26.4%, Edit 11.3%, matching the file.

Write and Edit output by path, all agents (5.65M tokens, 28.3% of output; ESTIMATED tokens):

| Path class | This re-check | Checked file |
|---|---|---|
| Tests | 41.9% | 41.9% |
| Plans, specs, records, other run artifacts | 19.0% | 16.8% + 1.3% notes |
| Product code | 15.5% | 18.7% |
| Contracts | 10.1% | 10.1% |
| Exit reports | 7.5% | 7.5% |
| Scratch files (`/tmp/`, `/scratchpad/`) | 3.3% | not a class |
| Docs and other markdown | 2.7% | 3.6% |

- The file's "product code" is everything left over, so it holds the scratch files. 15.5 + 3.3 = 18.8.
- Per agent the same effect: coder 91.7% product + 5.6% scratch (file: 97% product). Builder 6.0% product + 5.6% scratch (file: 12% product). Builder contracts 41.4%, exit reports 30.7%, tests 10.1%: agree. Contract-tester 98.8% tests: agrees.
- Tests against product code: 2.7 times with scratch taken out; the file says 2.2 times.

## 8. g — cache

"Idle" = a step that is not the agent's first, whose request starts more than 300 s after the previous step's last block.

| Scope | Context tokens | Cache creation | Share | Of creation: first steps | Of creation: after > 5 min idle |
|---|---|---|---|---|---|
| Sub-agents | 3,260.2M | 213.3M | 6.54% | 42.1% (1,665 steps) | 26.0% (321 steps) |
| Main in windows | 840.7M | 12.8M | 1.52% | 0% (no session start inside a window) | 45.8% (336 steps) |
| All | 4,100.9M | 226.1M | 5.51% | 39.7% | 27.1% (657 steps) |
| builder | 1,710.9M | 52.6M | 3.07% | 20.5% | 43.4% (129 steps) |
| coder | 278.1M | 32.5M | 11.68% | 59.8% | 9.3% (34) |
| contract-tester | 338.3M | 43.1M | 12.73% | 55.4% | 10.4% (47) |
| planner | 429.2M | 36.0M | 8.39% | 5.8% | 65.5% (100) |

- Sub-agent creation is all 5-minute lifetime (213.3M). Main is all 1-hour (12.8M). MEASURED.
- The file counts an idle step only when it is also a cache miss (336 steps, 26.2%). I count every step after more than 5 minutes idle (657 steps, 27.1%). The token shares agree because idle steps that are not misses create little. The difference in step count is almost all main-session steps, which have the 1-hour lifetime.

## 9. Conclusions in the checked file that its numbers do not support

1. **Headline 2: "Builder gaps over 60 s between a tool result and the next request total 75.1 h (400 gaps)."** The figure exists only under a rule that counts the same wait more than once (§4.2). Counted once it is 260 gaps, 63.2 h. Stated literally (a tool result directly followed by a request more than 60 s later) it is 0.
2. **Headline 2 and §7: the gap "is mostly waiting" on children and tests.** Of the 63.2 h, 26.2 h (41%) is 5 usage-limit stalls and 13.8 h (22%) is builders lying dormant after they had already handed back. Waiting on a child or a background test is 23.2 h (37%). The file gives no breakdown, so its wording reads as if all 75 h were child and test waiting.
3. **§7 "Size of that waiting, for reconciliation only" is labelled MEASURED** for planner 119.7 h, contract-tester 9.4 h, coder 4.8 h. The numbers reproduce, but they carry the same double count for agents with end-of-turn steps, and no evidence in the file says what they are.
4. **§5 "Product code 18.7%", "Coders write 97% product code", "Test tokens are 2.2 times product-code tokens".** The product class is a remainder that includes scratch files under `/tmp/`. With those out: 15.5%, 91.7%, and 2.7 times.
5. **§4 "Gaps over 60 s are waiting and are excluded (794 gaps)".** Not reproduced with any rule I tried (§4.3). It does not affect the model-time totals.
6. **Method line "Lines are deduped by uuid per session".** No duplicate uuid exists in these 11 sessions, so no dedupe happened. Harmless.

Supported and reproduced beyond a–g: 27,962 of 27,976 steps have a request line; 32 of 39,182 request lines have no message; tool-input writing time 22.92 h; Sonnet first-output wait does not rise with context (0.74 s at 50–100K, 0.66 s at 100–150K, 0.65 s at 300–500K); builder Bash 30.2 h when capped at 300 s; 1,145 builder steps with no tool call; sub-agent preamble 1,630M of 3,260M.

Not re-checked: the writing-speed fits (R²), the per-agent first-output and thinking columns of the §4 table, the request-blob character breakdown, and all of §8 except the items listed above.

## 10. Blockers

None. No guard or permission check refused an action. No file was written other than this one.

## Appendix — core code

Run as in-memory Python from the shell (`python3 - <<'EOF' … EOF`). Load takes about 11 s.

```python
import json,glob,os,re,datetime,collections,random,bisect
A="/home/icarus64/repos/agentic/.workflows/dae-deep-analysis/.artifacts/"
BASE="/home/icarus64/.claude/projects/"
def T(s): return datetime.datetime.fromisoformat(s.replace('Z','+00:00')).timestamp()
SKIP=('{"type":"data-flow','{"type": "data-flow','{"type":"api-request-blob','{"type": "api-request-blob',
      '{"type":"api-request-shape','{"type": "api-request-shape','{"type":"file-history','{"type": "file-history')
def load():
    runs=json.load(open(A+"runs.json"))
    sel=[r for r in runs if r.get('fin') and os.path.exists(A+"cache2/"+r['sid']+".jsonl")]
    sids={r['sid'] for r in sel}
    sessions=[l.split()[:2] for l in open(A+"sessions.txt") if l.split()[1] in sids]
    seen=set(); TH={}; META={}
    def proc(path,sid,aid):
        ev=TH.setdefault((sid,aid),[])
        with open(path,errors='replace') as fh:
            for l in fh:
                if l.startswith(SKIP): continue
                try:o=json.loads(l)
                except Exception: continue
                t=o.get('type')
                if t not in('assistant','user','api-request','attachment'): continue
                u=o.get('uuid')
                if u:
                    if u in seen: continue
                    seen.add(u)
                ts=o.get('timestamp')
                if not ts: continue
                ts=T(ts)
                if t=='api-request': ev.append(dict(k='Q',t=ts,id=o.get('id')))
                elif t=='assistant':
                    m=o.get('message') or {}; us=m.get('usage') or {}
                    for b in m.get('content') or []:
                        bt=b.get('type')
                        e=dict(k='A',t=ts,mid=m.get('id'),ref=o.get('requestRef'),bt=bt,stop=m.get('stop_reason'),model=m.get('model'),
                            think_ms=o.get('thinkingDurationMs'),tool_ms=o.get('toolInputStreamMs'),
                            us=(us.get('input_tokens') or 0,us.get('cache_read_input_tokens') or 0,us.get('cache_creation_input_tokens') or 0,
                                us.get('output_tokens') or 0,(us.get('output_tokens_details') or {}).get('thinking_tokens') or 0,
                                (us.get('cache_creation') or {}).get('ephemeral_5m_input_tokens') or 0,
                                (us.get('cache_creation') or {}).get('ephemeral_1h_input_tokens') or 0))
                        if bt=='tool_use':
                            inp=b.get('input') or {}
                            e.update(name=b.get('name'),tid=b.get('id'),ilen=len(json.dumps(inp,ensure_ascii=False)),
                                     fp=inp.get('file_path'),cmd=(inp.get('command') or '')[:400])
                        elif bt=='text': e['tlen']=len(b.get('text') or '')
                        ev.append(e)
                elif t=='user':
                    c=(o.get('message') or {}).get('content')
                    if isinstance(c,list) and any(isinstance(b,dict) and b.get('type')=='tool_result' for b in c):
                        for b in c:
                            if b.get('type')=='tool_result': ev.append(dict(k='R',t=ts,id=b.get('tool_use_id')))
                    else:
                        txt=c if isinstance(c,str) else " ".join(b.get('text','') for b in (c or []) if isinstance(b,dict) and b.get('type')=='text')
                        ev.append(dict(k='U',t=ts,txt=txt[:1500]))
                elif t=='attachment':
                    a=o.get('attachment') or {}
                    if a.get('type')=='queued_command': ev.append(dict(k='N',t=ts,txt=str(a.get('prompt'))[:1500]))
    for proj,sid in sessions:
        d=BASE+proj+"/"
        proc(d+sid+".jsonl",sid,None)
        for sf in sorted(glob.glob(d+sid+"/subagents/agent-*.jsonl")):
            aid=os.path.basename(sf)[6:-6]
            try: META[(sid,aid)]=json.load(open(sf[:-6]+".meta.json"))
            except Exception: META[(sid,aid)]={}
            proc(sf,sid,aid)
    return sel,TH,META
def select(sel,TH,META):
    tm={}
    for (sid,aid),ev in TH.items():
        for e in ev:
            if e['k']=='A' and e['bt']=='tool_use': tm[(sid,e['tid'])]=e['t']
    win=collections.defaultdict(list)
    for i,r in enumerate(sel): win[r['sid']].append((r['t0'],r['end'],i))
    AG={}
    for (sid,aid),ev in TH.items():
        if aid is None: continue
        m=META.get((sid,aid)); evs=[e for e in ev if e['k'] in('A','R')]
        if not evs: continue
        launch=tm.get((sid,m.get('toolUseId')),min(e['t'] for e in evs))
        for a,b,i in win[sid]:
            if a-1<=launch<=b+1: AG[(sid,aid)]=dict(type=m.get('agentType'),parent=m.get('parentAgentId')); break
    return AG,win
def steps(ev):
    S=collections.OrderedDict()
    for e in ev:
        if e['k']=='A': S.setdefault(e['mid'],[]).append(e)
    return S
def pct(v,p):
    v=sorted(v); k=(len(v)-1)*p/100; lo=int(k); hi=min(lo+1,len(v)-1); return v[lo]+(v[hi]-v[lo])*(k-lo)
sel,TH,META=load(); AG,win=select(sel,TH,META)
inwin=lambda sid:(lambda t:any(a<=t<=b for a,b,i in win[sid]))

# a. counts and output tokens
print(collections.Counter(a['type'] for a in AG.values()))
print(sum(bl[0]['us'][3] for k in AG for bl in steps(TH[k]).values()))

# b. request in flight
def flight(ev,keep=lambda t:True):
    q={e['id']:e['t'] for e in ev if e['k']=='Q'}; tot=0
    for bl in steps(ev).values():
        ts=[b['t'] for b in bl]
        if keep(min(ts)) and bl[0]['ref'] in q: tot+=max(ts)-q[bl[0]['ref']]
    return tot
print(sum(flight(TH[k]) for k in AG)/3600, sum(flight(TH[(s,None)],inwin(s)) for s in win)/3600)

# c. builder Bash time and gaps
B=[k for k,a in AG.items() if a['type']=='builder']
bash=0
for k in B:
    tu={e['tid']:e for e in TH[k] if e['k']=='A' and e['bt']=='tool_use'}
    bash+=sum(e['t']-tu[e['id']]['t'] for e in TH[k] if e['k']=='R' and e['id'] in tu and tu[e['id']]['name']=='Bash')
def trig_class(trs):
    txt=" || ".join(t['txt'] for t in trs)
    if 'usage limit' in txt.lower() or 'rate limit' in txt.lower(): return 'LIMIT-STALL'
    if 'The coordinator sent a message' in txt: return 'PARENT-MSG'
    if 'agent-message from=' in txt or re.search(r'<task-id>a[0-9a-f]{16}',txt): return 'CHILD-AGENT'
    if re.search(r'<task-id>b[0-9a-z]{8}',txt): return 'BG-SHELL'
    return 'OTHER'
G=[];Y=[]
for k in B:
    ev=sorted([e for e in TH[k] if e['k'] in('Q','A','R','U','N')],key=lambda e:e['t'])
    lastwork=None;li=None;lastR=None
    for i,e in enumerate(ev):
        if e['k']=='Q':
            if lastwork is not None and e['t']-lastwork['t']>60:
                G.append((e['t']-lastwork['t'],trig_class([x for x in ev[li+1:i] if x['k'] in('U','N')])))
            if lastR is not None and e['t']-lastR>60: Y.append(e['t']-lastR)
        if e['k'] in('A','R'): lastwork=e; li=i
        if e['k']=='R': lastR=e['t']
print(bash/3600,len(G),sum(g for g,_ in G)/3600,len(Y),sum(Y)/3600)
h=collections.Counter()
for g,c in G: h[c]+=g
print({c:round(v/3600,2) for c,v in h.items()})
random.seed(20261219); sample=random.sample(G,40)   # then print surrounding events and read them

# d. steps per run
by=collections.defaultdict(list)
for k,a in AG.items(): by[a['type']].append(len(steps(TH[k])))
for t in('builder','coder','contract-tester','planner'): print(t,len(by[t]),pct(by[t],50),pct(by[t],90))
mv=[sum(1 for bl in steps(TH[(s,None)]).values() if a<=min(x['t'] for x in bl)<=b) for s in win for a,b,i in win[s]]
print('main',len(mv),pct(mv,50),pct(mv,90))

# e. first request size and fixed share
for t in('builder','coder','contract-tester','planner'):
    fr=[];fixed=0;tot=0
    for k,a in AG.items():
        if a['type']!=t: continue
        S=sorted(steps(TH[k]).values(),key=lambda bl:min(x['t'] for x in bl))
        ctx=[sum(bl[0]['us'][:3]) for bl in S]
        if not ctx or ctx[0]==0: continue
        fr.append(ctx[0]); fixed+=ctx[0]*len(ctx); tot+=sum(ctx)
    print(t,len(fr),pct(fr,50),fixed/tot)

# f. output mix and Write/Edit by path
def pclass(fp):
    f=(fp or '').lower()
    if '/contracts/' in f: return 'contracts'
    if re.search(r'-exit\.md$',f) or '/.artifacts/reports/' in f: return 'exit reports'
    if '/project-plans/' in f or re.search(r'(plan|spec|story|review|progress-log)[^/]*\.md$',f) or '/.artifacts/' in f: return 'plans/records'
    if re.search(r'(^|/)(tests?|__tests__|e2e|spec)/',f) or re.search(r'(^|/)test_[^/]*$',f) or re.search(r'[._-](test|spec)\.[a-z]+$',f) or re.search(r'_test\.[a-z]+$',f): return 'tests'
    if '/docs/' in f or f.endswith('.md'): return 'docs/other md'
    if f.startswith('/tmp/') or '/scratchpad/' in f: return 'scratch'
    return 'product code'
def comp(ss):
    o=collections.Counter(); we=collections.Counter()
    for bl in ss:
        out=bl[0]['us'][3]; th=min(bl[0]['us'][4],out); rest=out-th; o['thinking']+=th
        ch=[(b,(b.get('tlen') or 0) if b['bt']=='text' else (b.get('ilen') or 0)) for b in bl if b['bt'] in('text','tool_use')]
        tc=sum(x for _,x in ch)
        if tc==0: o['unattributed']+=rest; continue
        for b,x in ch:
            tk=rest*x/tc
            if b['bt']=='text': o['text']+=tk
            else:
                o['tool input']+=tk
                if b['name'] in('Write','Edit','MultiEdit','NotebookEdit'): we[pclass(b.get('fp'))]+=tk
    return o,we
sub=[bl for k in AG for bl in steps(TH[k]).values()]
main=[bl for s in win for bl in steps(TH[(s,None)]).values() if inwin(s)(min(x['t'] for x in bl))]
print(comp(sub+main))

# g. cache
def cache(threads):
    r=collections.Counter()
    for ev,keep in threads:
        q={e['id']:e['t'] for e in ev if e['k']=='Q'}
        S=sorted(steps(ev).values(),key=lambda bl:min(x['t'] for x in bl)); prev_end=None
        for n,bl in enumerate(S):
            u=bl[0]['us']; st=q.get(bl[0]['ref'],min(x['t'] for x in bl))
            if keep(min(x['t'] for x in bl)):
                r['ctx']+=u[0]+u[1]+u[2]; r['cc']+=u[2]; r['cc5']+=u[5]; r['cc1h']+=u[6]
                if n==0: r['cc_first']+=u[2]
                elif prev_end is not None and st-prev_end>300: r['cc_idle']+=u[2]; r['n_idle']+=1
            prev_end=max(x['t'] for x in bl)
    return r
print(cache([(TH[k],lambda t:True) for k in AG]), cache([(TH[(s,None)],inwin(s)) for s in win]))
```
