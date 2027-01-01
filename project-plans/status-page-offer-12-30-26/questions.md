# Questions: status-page-offer-12-30-26

The first read-back (one page per session) was not confirmed. Your typed answers of 12-30-26 changed the design. This is the new read-back. The plan is drafted on it.

## Read-back

Here is what I think you asked for. Lines marked "My reading" go past your exact words: check those first.

1. **The status page is its own skill, separate from dae.** dae sees it and uses it only when it is turned on. 12-30-26: "a seperate skill/agent that dae can see/use if its turned on, but it should be somewhat seperate from dae".
   - My reading: any session can also use the skill by hand. Only dae uses it without being told.
2. **There is one page per project, not per session.** It shows the work of all agents in that project, so overlap is easy to spot. 12-30-26: "that way all agents work is visible, and overlap can be easily detected".
   - My reading: the project page stays. It is not deleted when a session ends.
3. **Corrected by the user 12-30-26: not part of this run.** This line used to say Dae Games gets a page per game or lib plus a syllabus. That is a separate idea: "a sylabus and artifact per game/lib, like "interactive docs" i can edit the formulas or sprites or info of the game here, to give to agents". This run builds only the other idea: "a "what are agents currently working on" set of tabs (right now Dae games has 5 agents going) to track current work done".
4. **The page's link is saved in the readme.** 12-30-26: "with linkes saved to the readme".
   - My reading: this is `docs/README.md`, because docs live there and the docs agent may write there. It may not write the readme at the top of the repo.
5. **The page has an overview tab, then one tab per run.** 12-30-26: "a main "overview" tab then / #93 / #85".
   - My reading of the tab name: the PR number once there is one. Before that, the part of the session's name after the "|", such as ToB, RP or BfMH.
   - My reading of what is in a run's tab: the asked / done / open table you chose on 12-23-26.
6. **A run's tab is removed after its PR merges, in the cleanup step.** 12-30-26: "the tab is cleaned up after the run is done" and "merged (as part of clean up step)".
7. **There can be a one-off page for a one-off project or session.** 12-30-26: "there can be a one off version too".
   - My reading: it is made when you ask for it, and deleted in the cleanup step after the merge. You confirm that delete, as you chose on 12-28-26.
8. **You have one place to go for everything.** 12-30-26: "that way i have one place to go for eveything". So the separate page dae makes for each run today goes away wherever the status page is on.
9. **It is a Claude artifact page you can open on your phone.** 12-23-26: "A (so i can see it on mobile)". 12-28-26: "A Claude artifact page".

What I think no longer stands: one page per session, and deleting the page when the session's work is done (now only for one-off pages). The offer card for big sessions is replaced by the Q2 answer.

Confirmed by the user 12-30-26: "Yes, that is what I asked for"

The Q1 answer, given at the same time, corrects line 3 as shown.

## Questions

### Q1. In Dae Games, one page for everything, or a page per game and lib?

Blocking. Status: answered 12-30-26: "you are conflating 2 ideas. there should be a sylabus and artifact per game/lib, like "interactive docs" i can edit the formulas or sprites or info of the game here, to give to agents. the other is a "what are agents currently working on" set of tabs (right now Dae games has 5 agents going) to track current work done."

What this means here: one work page for the whole repo, with an overview tab and a tab per run. The interactive docs idea is not in this run.

You asked for a page per game/lib with a syllabus. You also asked for one place to go, with tabs named ToB, RP and BfMH. On a page only about ToB, a tab named ToB says nothing new.

- **A. A syllabus page plus one page per game or lib (current guess).** The syllabus links them all and shows every run now going. Each game or lib page has its own overview and run tabs. A page is made the first time a run touches that game or lib. A run that touches three of them shows on three pages, and your artifacts list grows.
- **B. One page for the whole repo (recommended).** It has the overview tab, then a tab for every run in any game or lib, such as #93 or ToB. You open one link and overlap between games shows in one place. There are no per-game pages and no syllabus.

### Q2. How is it turned on?

Blocking. Status: answered 12-30-26: "start as undefined, dae asks (sets true/false) then doesnt ask again after set. (option a with conditions or is this what option b is saying?)"

What this means here: the setting starts unset. dae asks at the first run in the project and saves your yes or no. Once it is set, dae never asks again. Where it is saved is Q7.

On 12-29-26 you chose that dae asks only when a session gets big. Your new words say "if its turned on".

- **A. A setting, once per project (current guess) (recommended).** It is off until you turn it on. After that every dae run in that project uses the page, and dae never asks. The big-session question goes away.
- **B. dae asks once per project.** The first time a second run is going in the same project, dae asks, with yes marked recommended. Yes turns the setting on for that project. No means it does not ask again there.
- **C. By installing it.** You add the skill only to the projects that should have a page. dae uses it where it finds it. Each of those projects then holds its own copy, which must be updated by itself.

### Q3. When it is off, what happens to the page dae makes for every run today?

Blocking. Status: answered 12-30-26: "It goes away (current guess) (Recommended)"

dae does not read that page. It was built only for you.

- **A. It goes away (current guess) (recommended).** With the status page off you get no page. The asked / done / open table stays in the run's log file on this machine, which you cannot open on your phone.
- **B. It stays.** With the status page off, each run still makes its own page, as today.

### Q4. Who spots the overlap?

Blocking. Status: answered 12-30-26: "The page marks it, and dae also warns you (current guess) (Recommended)"

Each run would list the parts of the project it is changing.

- **A. The page and dae both (current guess) (recommended).** The overview marks runs that change the same parts. dae also looks when a run has its plan, and tells you before building if another run overlaps.
- **B. Only the page.** The overview marks the overlap, and you notice it when you look.

### Q5. What does the overview tab show?

Blocking. Status: answered 12-30-26: "Live work plus next up, recently done, saved for later (current guess) (Recommended)"

- **A. Only what is live.** Runs going now, what waits on you, open questions, and overlap.
- **B. Everything (current guess) (recommended).** The same, plus next up, recently done, and saved for later, like the page made by hand for the Agentic session. This fits "one place to go for everything", but the page is longer.

### Q6. One PR or pieces?

Blocking. Status: answered 12-30-26: "Pieces, smallest useful first (current guess) (Recommended)"

This is no longer one small PR.

- **A. In pieces, most useful first (current guess) (recommended).** The first PR has the skill, the on switch, one page per repo with the overview and run tabs, the link in the readme, and the tab removal at cleanup. The one-off page comes in its own small PR after it. So do the per-game pages and the syllabus, if you pick A in Q1. The later pieces are saved in the unfinished list until they are built.
- **B. All in one PR.** You get everything at once. The PR is bigger, and nothing is usable until all of it is done.

### Q7. Where is your yes or no saved?

Blocking. Status: answered 12-30-26. First: "were we not saying artifacts? im confused?.." Then, asked again in plainer words: "The repo's shared settings file, through a PR". Replaced later the same day by the user's own design; see Q8.

The answer must work for every run in the project, including the ones already going. The guards refuse a direct edit to the project's settings from a run.

- **A. In the project's private settings on this machine (current guess) (recommended).** A small script in the new skill saves only this one yes or no to `.claude/settings.local.json` in the main folder of the project. It works at once for every run there. It is not shared through git, so another machine asks again. You would be approving this script as the one way to write there, because the guards refuse a normal edit to that file.
- **B. In the project's shared settings, through the run's own PR.** The answer goes into `.claude/settings.json` and travels with the repo. It works only after that PR merges, so other runs ask you again until then. Runs that build nothing, such as docs or analyze runs, cannot save it.
- **C. Wait for the hook rebuild.** The rebuild adds an allowed way to save a setting. The status page cannot be finished until that lands.

### Q8. How should dae remember that you said yes or no to a status page?

Blocking for step 2.1 (the on/off switch). Status: answered 12-30-26, with the user's own design instead of an option: "How about both? A var in claude and claude local this feels like it doesn’t need a whole file just a bar in the Claude and Claude local Settings. Local overrides the push version but if the repost Claude says no to an artifact, then the read me and everything else should reflect that now if local says yes to an artifact, the repo doesn’t need to record it anywhere unless the repo also says yes to an artifact."

Nothing about the page changes here: one artifact page per project, with a tab per run. This is only about dae remembering your yes or no, so it does not ask you again.

Why only build runs? The page is not the reason. The current plan saves your answer in a settings file in the repo, and that file changes only through a pull request. dae's own rules let only build runs change that file. A docs or analyze run may change only its docs or its report. If the answer is saved another way, any run can ask.

- **A. In the repo's settings file, through a pull request (current guess).** Your answer travels with the repo to every machine. Only a build run asks you. Until its pull request merges, other build runs ask too. Other runs do not ask, and have no page until the answer is saved as yes.
- **B. In a private settings file on this machine.** Whichever run comes first asks you, of any type, and it counts at once for all runs. Another machine asks you again. This needs a small script that you approve, because the guards refuse a normal edit to that file.
- **C. The page itself is the yes.** If the project has a page, dae uses it and does not ask. Any run can ask and make the page. A no is not remembered, so each new run asks you again until you say yes.

What the user has said so far, in order: "why only build?" Then: "We explain exactly what it is we are talking about. Are we talking about the artifact creation stuff or what? I thought we had already covered that there would be an artifact per project and things would be saved in tabs of that artifact. What is this question?" Then, after the coordinator decided it without them: "I literally just asked you a fucking question instead of answering it. You made a decision? What the actual fuck"

### Q9. When dae asks about a status page, what should the card offer?

Blocking for step 2.1. Status: answered 12-30-26: "Four: yes or no, for the repo or just here (Recommended)"

You said the yes or no can live in the repo's settings and in this computer's settings. When you answer the card, dae needs to know which one you mean.

- **A. Four choices (current guess) (recommended).** "Yes, for this repo", "Yes, only on this computer", "No, for this repo", "No, only on this computer". A "for this repo" answer is saved on this computer at once, so you are not asked again, and goes into the repo with the pull request.
- **B. Just yes or no, saved on this computer only.** The repo's setting changes only when you tell dae to change it.
- **C. Three choices.** "Yes, for this repo", "Yes, only on this computer", "No". A no is saved on this computer only.

### Q10. You pick "for this repo" in a run that cannot change the repo's settings. What then?

Status: answered 12-30-26: "Make a small second PR (Recommended)"

These runs cannot change the repo's settings: docs, sync and prove runs, a diagnose run where you pick nothing to fix, and a build run that reuses an approved plan. In every option your answer counts on this computer at once.

- **A. dae makes a second, small pull request with only that setting (current guess) (recommended).** It does this right after the run. You merge it like any other.
- **B. dae tells you the repo is not changed yet.** Nothing more happens until you ask for it. Then a small build run does it.
- **C. These runs show only the two "only on this computer" choices.** You set the repo's value in a build run or by asking for it.

### Q11. Should a run that only answers in chat ask you?

Not blocking. Status: answered 12-30-26, typed, about map runs while neither value is set: "Map and analyze should ask if the user wants one the answer should never be recorded for either and the question should be worded in a way that makes it clear it’s “for that map/analyze“" A prove run is not named, so it is asked in Q12.

A run that only looks and answers in chat, such as a map run, is not allowed to save anything outside its own folder. If the value is already set, it follows it.

- **A. It does not ask (current guess) (recommended).** It works with no page. The next run that can save your answer asks.
- **B. It asks, for that run only.** A yes gives that run a tab. The answer is not saved, so the next run asks again.

### Q12. Should a prove run that only answers in chat ask about a status page?

Status: answered 12-30-26: "Yes, the same (Recommended)"

Your answer named map and analyze. A prove run usually makes a pull request and can save your answer on this computer. When you tell it to answer only in chat, it cannot save anything. This is only for when neither value is set.

- **A. It asks, only for that run (current guess) (recommended).** The same as map and analyze. The answer is not saved.
- **B. It does not ask.** It works with no page.

### Q13. You say yes for one map or analyze run, and the project has no page yet. What should dae make?

Status: answered 12-30-26: typed: "a but we  need to have some sort of install step. i want there to be a step where we make sure dae is already on this computer and if not then we need to give a mulitpule choice option for which things to set up for dae (artifacts page, initial docs run, var setup/selections (else use default), but dae requires a lot of vars and other things and i would like for the there to be an init option if this is a first time for a project  to be running dae" The first part picks A. The rest is a new ask, see Q14.

If the project already has a page, the run gets a tab there. A chat run is done once it has answered you. A run with a pull request is done after the merge.

- **A. The project's page, with a tab for this run (current guess) (recommended).** The tab goes away when the run is done. The page stays, empty, and the next run that wants a page uses it.
- **B. A page only for this run.** dae deletes it when the run is done, and you confirm the delete. This brings part of the one-off page, planned for a later pull request, into this one.

### Q14. The first-time setup step for dae: its own pull request, or part of this one?

Status: answered 12-30-26: "Its own PR, right after the status page (Recommended)"

- **Its own pull request.** The status page ships first, and the setup step gets its own plan.
- **Part of this one.** Both ship together, and this pull request gets bigger.

### Q15. When dae shows the four choices, which one is marked recommended?

Status: answered 12-30-26: "Yes, for this repo (Recommended)"

- **Yes, for this repo.**
- **Yes, only on this computer.**
- **No mark at all.**

The yes or no card for one map, analyze or chat-only prove run was not part of this question, so it has no mark.

### Q16. Which readme holds the link to the page?

Status: answered 12-31-26: "Yes, as its own small PR per repo (Recommended)" Before that the user asked back 12-30-26: "can /readme not  be a link to /docs/readme?" This plan puts the page's link in `docs/README.md`.

Yes, it can. In this repo and in the games repo the two readmes hold different text today, so they must be merged into one first.

- **A. Make the top readme a link to `docs/README.md` (current guess).** One text, shown in both places, and the page's link is in it. In this repo the merge can be part of this pull request. The games repo needs its own small docs pull request.
- **B. Keep two readmes, put the link in `docs/README.md`.** Nothing to merge. The first page GitHub shows does not have the link.
- **C. Keep two readmes, put the link in the top one.** GitHub shows it first. Only runs that build something can add it, because the docs agent may not write that file.

### Q17. The small second pull request with only the setting is refused by today's guards. What now?

Status: answered 12-31-26: "Allow the tiny PR later (Recommended)" Before that the user answered "what?", so it was asked again with an example. Before this was checked, the user picked 12-30-26: "Only the setting, no full process (Recommended)"

You wanted a branch with one line, one yes from you, and you merge it. Two things stop that. The guards let nobody write that line without an approved plan. The step that marks a pull request ready also needs a review report and a second yes.

- **A. Wait until the guards allow it (current guess).** The guard change is its own later piece, after the hook rebuild. Until then dae saves your answer on this computer and tells you the repo is not changed yet.
- **B. Use the full process for now.** It works today. The pull request also has plan files in it, and you get the usual approvals.
- **C. No second pull request.** Docs, sync and prove runs offer only "on this computer". You set the repo's value from a build run.

### Q18. What is a run's tab called once its pull request is open?

Status: answered 12-31-26, typed: "it should show the pr number UNLESS i have named a chat using a "|" if i use | than whatever is after it is the chat name"

- **Both.**
- **Only the PR number.**
- **Only the name.**

### Q19. Status page first, or setup first?

Status: answered 01-01-27, typed: "a but i want to make sure setup includes other claude env vars and everything else dae related for a project (set up docs, etc.)" Before that the user asked at the plan gate: "can we not make this process smoother? also what about the whole "install script" for projects that run dae for the first time?"

- **A. Status page first, setup right after.** One script can save six of dae's settings, and the answer saves without a popup. Setup reuses it.
- **B. Setup first, with the page question inside it.** It needs a new plan and some answers first.
- **Keep the plan as it was.**
