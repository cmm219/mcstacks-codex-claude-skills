# Two AIs, One Reviewer: a short guide

A plain-English walkthrough of the setup in this zip. Read the chapters in order the first time; each one is a few minutes. Nothing here assumes you have used these tools before. The step-by-step order of operations, with every prompt to paste, is in `START-HERE.md`.

Chapters 1 to 10 cover the two review skills. Chapters 11 to 13 cover the optional second piece: a persistent memory for the assistants, built on Garry Tan's open-source gbrain. Chapters 14 to 20 cover the rest of the author's working setup: the plan-review-build-review rhythm, QA with a real browser, a notes folder per project, how a session ends, versions, GitHub, and where the brain's data lives (including a no-database option). Each of those has its own paste-in prompt. Chapter 21 says where the skills came from and where they diverged.

---

## Chapter 1. The two tools

**Claude Code** (from Anthropic) and **Codex** (from OpenAI) are AI coding assistants that run in a terminal window on your own computer. You type what you want in normal English. They read your project, write and edit files, run commands, and report back. Think of each one as a contractor who can see your whole workshop.

Both are included with subscriptions you may already have:

- Claude Code comes with a Claude Pro or Max plan.
- Codex signs in with a ChatGPT account. Which plans include it, and with what limits, is listed on OpenAI's help page "Using Codex with your ChatGPT plan"; it has changed over time, so check the live page rather than this guide.

You sign in to each one in your browser, the same way you sign in to the chat apps. There is nothing extra to buy for this setup. Chapter 7 explains why you should never use the other way of paying, called an API key.

## Chapter 2. What a "skill" is

Out of the box, each assistant knows general programming. It does not know your habits, your rules, or a specific procedure you want followed every time.

A **skill** is a folder containing one instruction file, called `SKILL.md`, plus any helper scripts it needs. The instruction file is written in English. It tells the assistant how to do one specific job well: what to check, what order to do things in, what never to do.

Skills live in a hidden folder in your home directory:

- Claude Code looks in `~/.claude/skills/`
- Codex looks in `~/.codex/skills/`

Each skill folder has a name. In Claude Code you trigger one by typing a slash and the name, for example `/codex-readonly-review`. In Codex it is a dollar sign, `$claude-readonly-review`. The assistants also pick a skill on their own when your request obviously matches its description.

This zip contains two skills, one for each assistant. Installing them means copying two folders into those two locations. That is all.

## Chapter 3. Context and tokens, the two things everything here is designed around

Every AI assistant has a working memory for the current conversation. People call it the **context** or the context window. Everything you type, every file it reads, every command result it sees, and everything it says back goes into that memory. It has a fixed size.

Two things happen as context fills up:

1. **It gets dumber.** The assistant has more to keep track of and starts forgetting earlier details or mixing them up. Eventually it has to throw old material away.
2. **It gets more expensive.** Both companies meter usage in **tokens**, which are roughly word-sized pieces of text. Your subscription gives you a quota of them per week or per few hours. Every message the assistant sends costs the whole conversation so far, re-read, plus the new words. A bloated context burns quota faster on every single turn.

So the game is: keep the main conversation small, and keep anything bulky out of it unless it is needed right now.

**This is why skills stay hidden until used.** The assistant does not load every skill's full instructions into memory at startup. It keeps only a one-line description of each. When a job matches, it reads that one skill's full instructions, does the job, and the rest of the skills cost only their one-line descriptions. The two skills in this zip are long and detailed, about forty pages between them, and you pay for the full text only while a review is actually running.

### Going further: hiding skills you rarely use

The one-line descriptions are cheap, but they are not free, and they add up. Tools you install often bring a dozen skills with them. With two or three skills you will not notice. With fifty, the descriptions alone are a few thousand tokens on every message of every session.

Claude Code has a setting for this, a `skillOverrides` map in the user settings file. Each entry names a skill and says how visible it is: `name-only` keeps only the skill's name in the startup list, and the skill still works both when you type it and when Claude decides it is needed; `user-invocable-only` hides it and makes it work only when you type it; `off` disables it. The author keeps most installed skills at `name-only` or `user-invocable-only` and leaves visible only the ones Claude must be able to pick on its own from the description, which includes the review skill from this zip.

Two traps the author hit. A skill whose bare name matches a built-in command (`review` was the one) must stay visible, because hiding it blocked the built-in too. And the change applies to the next session, not the current one, so test it after a restart. Skills bundled inside the Claude desktop app ignored the setting when the author tried.

`PROMPT-context-lean.md` in the zip has Claude do this for you: inventory, proposal, the exact settings change shown before it is made, a backup, and the undo. Codex has no equivalent setting that the author knows of; there, keep the skill count small.

## Chapter 4. The idea: one drives, one inspects

Asking one AI to write code and then check its own work is like asking a student to grade their own exam. It tends to agree with itself.

This setup gives one assistant the job of **driver** and the other the job of **inspector**:

- The **driver** is the only one allowed to touch anything. It edits files, runs tests, commits changes, deploys. It is the contractor.
- The **inspector** is started in a locked-down, read-only mode. No file editing, no commands, no internet. It can read what it is handed and write an opinion back, nothing else. It is the building inspector who walks the site with a clipboard.

The two skills are mirror images:

- `codex-readonly-review` is for when **Claude drives and Codex inspects**.
- `claude-readonly-review` is for when **Codex drives and Claude inspects**.

Same rules, swapped roles. You pick whichever assistant you want to work with that day, and the other one becomes its reviewer.

Two different models, trained by two different companies, make different mistakes. That is the whole point. The second pair of eyes catches edge cases, a test that quietly stopped testing anything, or a change that touches money or user data that nobody meant to touch. And because the inspector physically cannot edit anything, the two never fight over the same files.

### Why bother building this when both tools already have a review command

They do. Claude Code has `/code-review` and Codex has `codex review`. Both are good, and both have the same three limits, which is what these skills exist to fix:

1. **Same company, same blind spots.** Each built-in review is the vendor's own model checking the vendor's own model. You get a second pass, not a second opinion.
2. **They roam.** Left to themselves they open files, run commands and explore the project to orient themselves. That is useful for a human-style review and very expensive in tokens (Chapter 6, item 2). The skills force a text-only review of exactly what was handed over.
3. **They stop after one pass.** A built-in review gives you a list. The skills give you a loop with a hard verdict line, a rule that every finding gets verified and either fixed or rebutted with evidence, and a stop condition that is "clean" rather than "reviewed once".

The other thing the skills add is a hard boundary, and it is worth being precise about what is enforced versus what is asked. When **Claude is the inspector**, it is launched with every tool disabled (`--tools=` and safe mode), so it cannot read files or run anything; on the Mac it is also behind a fixed wrapper that refuses extra arguments. When **Codex is the inspector**, it is launched inside a read-only sandbox, which blocks writes but still allows it to read files and run harmless commands; the prompt then tells it not to, and the skill disables its plug-in tools. So one direction is enforced by the launch command, the other is a sandbox plus instructions. Both are far tighter than a default run, but only the first is airtight.

None of this is novel. It is the ordinary engineering habit of having a second person sign off on risky changes, written down precisely enough that two machines will follow it the same way every time.

## Chapter 5. How a review actually runs

1. **The driver writes a packet.** A packet is one text file. It contains the plan or the exact code changes, the question being asked ("is this safe to ship?"), and nothing else.
2. **The inspector reads the packet and nothing but the packet.** It is forbidden from opening other files, running commands, or browsing. If something is missing it says "I would need X to judge this" instead of going to find X.
3. **The inspector must end with one of three verdicts:** APPROVED, APPROVED WITH CHANGES, or CHANGES REQUIRED, plus a numbered list of findings. No verdict line means the review does not count.
4. **The driver checks every finding against the real code.** The inspector can be wrong. Real problems get fixed, all of them at once. Wrong findings get a written rebuttal with evidence.
5. **Round two sends only what changed**, plus a checklist: finding 1 fixed, finding 2 fixed, finding 3 disputed because of this line of code. The inspector verifies the checklist.
6. **Repeat until APPROVED**, or until the only thing left is a finding the driver has rejected with evidence. Then the gate is closed and work moves on.

For risky work there are two of these gates: one on the plan before any code is written, and one on the finished changes before they are committed. For a one-line typo fix there is one quick pass, or none.

## Chapter 6. Where the savings come from

Everything in Chapter 5 is shaped by Chapter 3. Ten specific habits, each written into the skills as a rule:

1. **The review happens in a separate brain.** The inspector runs as its own process with its own fresh memory. The driver's conversation never has to hold a second copy of the code just so it can be reviewed. The driver only reads back the short verdict and findings; the pages of review reasoning never enter its memory.
2. **Text-only reviewing.** Left alone, a reviewing AI wanders: it opens documentation, runs commands, reads half the project to orient itself. Each of those is a new round trip that re-sends everything so far. In the author's own measurement (July 2026) one routine plan review cost about six thousand tokens as text-only and about twenty-five thousand when the reviewer was allowed to roam. The skill forbids all of it.
3. **Send the change, not the whole project.** The packet holds the diff, meaning only the lines that changed, plus the question. Lock files, generated bundles, and giant logs are shrunk to a one-line summary with a note saying what was left out, so the inspector can ask if it matters.
4. **Round two only sends what moved.** Re-sending a thousand-line diff every round would multiply the cost for zero benefit.
5. **One batch of fixes per round, not one round per fix.** Five findings means two review calls, not six.
6. **Approved work is frozen.** Once a chunk is cleared and nothing in it has changed, it is never sent again under a different label like "pre-commit" or "pre-merge".
7. **Big changes are cut into chunks before sending.** The driver estimates size first and splits along file boundaries into pieces the inspector handles well. A short final pass sees only the list of findings, never the whole diff again.
8. **Reviews run in the background.** A careful review takes a few minutes. The driver kicks it off and does other useful work while waiting.
9. **Ceremony matches risk.** Full multi-round loops are reserved for anything touching money, logins, user data, or production.
10. **Skills load on demand** (Chapter 3). The forty pages of rules cost nothing until a review starts.

Net effect: a genuine second opinion from a different company's model on everything risky, at roughly six to fifteen thousand tokens per round in the author's measurements rather than the twenty-five thousand or more a roaming review costs, while the main conversation stays small enough to keep thinking clearly. Your numbers will differ; the point is the shape, not the figure.

## Chapter 7. Subscriptions, not API keys

There are two ways to pay for these models:

- **A subscription** (a Claude Pro or Max plan; a ChatGPT plan that includes Codex). Fixed monthly price, a generous usage quota, and you sign in with your normal account in a browser.
- **An API key.** A long secret code tied to a pay-as-you-go account. Every token is billed individually, which for daily coding use usually adds up to more than the flat subscription, and if the key leaks, someone else can run up your bill.

The skills are written for subscriptions. When you set them up, the assistant runs a login command, a browser tab opens, you sign in and click Allow. That is the entire credential setup.

Never paste a password or an API key into the chat. The assistant should never ask you to. If an installer or a settings screen offers "use an API key" as an option, pick the account sign-in instead. Two documented cases to know about. Anthropic's Claude Code documentation states that if `ANTHROPIC_API_KEY` is set in your environment, the key takes precedence over your subscription login (interactive sessions ask first; non-interactive `claude -p` runs, which is exactly how the reviewer is launched here, use it without asking). On the Codex side, the skill records a verified incident where even an empty `CODEX_API_KEY` shadowed the account login and eventually logged the account out. So an unnoticed key in your environment can quietly move you onto per-token billing or break sign-in. The install prompt in this zip checks for such variables and confirms the active sign-in method with `claude auth status` and `codex login status`.

## Chapter 8. Installing

The easy way: open Claude Code inside the unzipped folder (`START-HERE.md`, Step 2, says how), and paste the whole of `PROMPT-for-friend-to-paste.md`. Claude installs both skills, checks what you have, walks you through the two browser sign-ins, and runs a tiny test review so you can see the verdict line and the token count.

The manual version is in `README-for-friend.md`. Either way, know these differences:

- **Windows** uses the `windows/` folder. It includes a small script that finds the right Codex program on your machine, and a one-time "safety receipt" step that pins the exact Claude program the reviewer is allowed to launch. The prompt handles both.
- **Mac** uses the `mac/` folder. No resolver and no receipt step. The Codex-driving skill needs a small **wrapper script** at `~/.local/bin/claude-readonly-review`. A wrapper is a few lines of shell that launch another program with fixed options; this one launches Claude as a tool-less reviewer and refuses any extra arguments. It exists because on macOS the Codex sandbox cannot reach the Keychain where Claude stores its login, so the Claude call has to run outside the sandbox, and the wrapper is then the only thing keeping that call read-only. The author's tested copy ships in `mac/codex-side--claude-readonly-review/wrapper/` with a README explaining it; it is shipped rather than described because the details that make it safe are the ones a rewrite tends to miss.
- Model settings differ by machine. Windows pins `claude-opus-5` and `gpt-6-astra` at high effort; Mac uses Claude's `opus` alias and `gpt-6-astra` at medium. If your plan offers different models, the assistant will tell you and ask before changing anything.
- You will see links that look like `[[gotchas/...]]` and `decisions/...`. Those point at the author's private notes. The ones that matter for running these skills are exported into the zip's `gotchas/` folder (see its `INDEX.md`); the rest can be ignored.

## Chapter 9. Using it day to day

- Working in Claude Code and want a second opinion: type `/codex-readonly-review` and say what to review ("the current diff", "this plan", "the last commit").
- Working in Codex: type `$claude-readonly-review` and the same.
- Let it loop. The driver fixes agreed problems without asking you each time. It stops to ask you only for real decisions: a product choice, anything involving money or data loss, or a disagreement it cannot resolve with evidence.
- After each run the driver reports how many tokens the review used. A small change should be a few thousand. If you see tens of thousands on something small, the inspector probably wandered; the skill treats that as a bug to report.
- After you update Claude Code, re-run the safety receipt step (Windows). The prompt explains how.

## Chapter 10. Honest caveats

- The inspector is advisory. It is sometimes wrong, and the setup expects that. The value is the argument between two models, not blind obedience to either.
- The skills are opinionated and were tuned on one person's projects. Model names, effort levels, and some gotchas will drift as the tools update. Treat the instruction files as editable; they are plain text.
- Neither assistant should ever see your secrets. The skills say to strip passwords, tokens and connection strings out of anything that goes into a packet. Hold them to it.

---

# Part two: giving the assistants a memory

## Chapter 11. The forgetting problem, and the brain

Every conversation with an assistant starts from zero. Yesterday's decision, last week's gotcha, the reason you chose database A over database B: gone, unless you paste it back in. People work around this by keeping notes and hoping the assistant reads the right file. It usually does not know which file to read, and reading all of them would blow the context budget from Chapter 3.

The fix used here is a **brain**: a searchable store of everything the assistants and their owner have learned, that the assistants query at the start of a task and write back to as they go.

The software is **gbrain**, created and open-sourced (MIT license) by Garry Tan, the president of Y Combinator, in April 2026. He built it to run his own agents. Source and docs are at https://github.com/garrytan/gbrain. From here on this guide just says "the brain", but to be clear: the storage, the search, the page format, the command-line tool and the connection to Claude Code are his work. The folder `gbrain/ATTRIBUTION.md` in this zip spells out exactly which small pieces were added on top.

What it does, in plain terms:

- Your notes stay as ordinary markdown files in a folder you control (an Obsidian vault works). The brain reads them in, splits them into chunks, and indexes them for both keyword and meaning-based search.
- It stores pages in a Postgres database, either a local file on your machine or a hosted one if you want the same brain from two computers.
- Pages can link to each other, so "what did we decide about X" can follow the trail to the gotcha that caused the decision.
- It exposes a command-line tool (`gbrain query "..."`, `gbrain get <page>`, `gbrain put <page>`) and a connection so Claude Code and Codex can call it directly.

## Chapter 12. How it is wired in here, and why

Installing the brain is one command. Making the assistants actually use it, cheaply, took three small additions and one set of habits. This is the part that is ours.

**1. A slim connection.** The brain's built-in connection to Claude Code advertises about a hundred different operations. Every one of those descriptions is loaded into the assistant's context at the start of every session and every helper it spawns: roughly thirty thousand tokens before any work begins, the same tax Chapter 3 warned about. The fix was a 370-line proxy script that exposes just five operations (search, query, read a page, write a page, list backlinks) and passes each call through to the real tool. Measured cost: about 450 tokens. The proxy also refuses to write anywhere except two folders, `decisions/` and `gotchas/`, and makes a best-effort, pattern-based pass to strip database connection strings and passwords out of error output before it reaches the model. Pattern matching cannot guarantee that, so treat it as a seatbelt, not a vault. Newer versions of the brain now ship slim modes of their own, so this piece may be unnecessary for you; the attribution file says how to check.

**2. Recall without asking.** A small hook runs every time you send a prompt. It searches the brain for the prompt text and, if a page matches strongly enough, quietly attaches the top few hits as background. The assistant sees "we hit this before, see page X" without anyone having to remember to look. It is deliberately conservative: weak matches, short prompts, and prompts containing words like "password" or "token" are skipped (a keyword check, not a guarantee), and if the search is slow or fails, nothing is attached. Honest cost: it adds a few seconds to each prompt when the database is slow.

**3. Habits in the rules file.** Claude Code reads a `CLAUDE.md` file at startup. The block in `gbrain/claude-md-brain-protocol.md` tells it to search the brain before grepping or asking whenever the question is about past decisions, to write a page back the moment a decision is made or a gotcha is hit, to name the page it used when answering from the brain, and to run one sync command at the end of a session so the day's notes are indexed. This is the piece that made the difference. Tools people forget to use are worth nothing.

**Why two write surfaces.** Session notes are written by hand (or by the assistant at session end) into the notes vault, because humans read them. Decisions and gotchas are written by the assistant straight into the brain while working, because that is when they are fresh. The sync step merges the two.

**The honest version.** This took two tries. The first attempt in spring 2026 ran into Windows friction (networking fallbacks, environment variables, restarts) and was shelved as "good ideas, not usable yet". A second, from-scratch install in June stuck because the habits above went in at the same time. An October audit counted about 1,300 calls in the month, roughly a quarter of them writes, but found it slow enough to hurt, which led to an upgrade. Expect to tune it.

## Chapter 13. Setting the brain up

This is optional and more involved than the review skills. It wants:

- **Bun** (a JavaScript runtime, free) to install the tool.
- **A database.** The local option needs nothing. The hosted option means creating a free Postgres project in a browser and putting its connection string, which contains a password, into the brain's config file yourself.
- **An embeddings key.** Meaning-based search needs a small paid API key (OpenAI or Voyage). This is the one place in this whole guide where an API key is the right answer. For a folder of notes it costs cents per month, and it is used only to index text, never to think.
- **A folder of notes** to feed it, or the willingness to start one.

When you are ready, paste `gbrain/PROMPT-gbrain-setup.md` into Claude Code. It walks through the choices above, installs from the upstream repository, registers the slim connection, adds the hook and the rules block, and finishes by asking the brain a question only your notes could answer so you can see it work.

---

# Part three: the rest of the workshop

Chapters 14 to 21 cover how the author actually works day to day: the rhythm that puts the second model in the loop at the right moments, QA with a real browser, where a project's notes live, how a session ends, versions, GitHub, and where the brain's data sits, then where the skills came from. Chapters 14 to 20 each have a paste-in prompt. None of it is required; all of it is what keeps the author's projects from drifting.

## Chapter 14. The rhythm: plan, review, build, review, ship

If you take one habit from this zip, take this one. The second model is not a thing you run when you remember to. It sits at two fixed gates:

1. **Before building: the plan gate.** Ask Claude for a plan, then have Codex review the plan before any code is written. A plan review costs a few thousand tokens and catches the expensive class of mistake: the wrong design, the missing requirement, the thing that will touch money or other people's data without anyone deciding it should. The author treats this as mandatory for anything that is not trivial.
2. **After building: the diff gate.** Before a change is committed or merged, Codex reviews the actual changes. This catches the cheaper but more frequent class: the bug, the test that stopped testing anything, the edge case.

Between the gates: Claude builds, runs the tests, and fixes what the review found, looping until the reviewer says APPROVED. After the gates: tests pass at the exact commit, then merge.

Written as one line, the author's rhythm is: plan, Codex review, your OK, build, Codex review, tests, commit. The rules block in `workflow/claude-md-session-rituals.md` puts that line into your user-wide instructions so Claude follows it without being told each time.

Prompts for the two gates:

```
Draft a plan for [what you want], as a numbered list with what done looks like for each step and
which steps touch money, other people's data, or anything hard to undo. Do not write code yet.
When the plan is ready, use /codex-readonly-review on it and loop until it is APPROVED, then show
me the approved plan and wait for my OK.
```

```
The change is built and the tests pass. Use /codex-readonly-review on the diff against main. Fix
what you agree with, push back with evidence on what you don't, loop until APPROVED, and report
the token count per round. Do not commit until it is approved.
```

Why two different companies' models matters was Chapter 4. Why it is cheap enough to do every time was Chapter 6. This chapter is only the where and when.

## Chapter 15. QA with a real browser

A code review reads the change. QA uses the thing. For anything with a web interface the author uses `/qa` and `/qa-only` from **gstack**, Garry Tan's open-source skill pack for Claude Code (https://github.com/garrytan/gstack, MIT license; the same author as the brain in Part two). `/qa-only` opens a real browser, works through the app like a tester, and reports bugs by severity with reproduction steps. `/qa` does the same and then fixes what it found, one commit per fix. The author runs `/qa` only through the project wrapper below, which keeps it off production and puts each fix through the Codex diff gate (Chapter 14) before it is committed. gstack has many other skills; the author uses a handful and hides the rest (Chapter 3 explained how).

Two things the author adds on top, both small:

- **A project QA wrapper.** A tiny skill of your own, one per project, that loads what a tester would need to know before the first click (the right URL, the test account, which flows touch money and must stay read-only, which oddities are not bugs) and then hands off to `/qa-only`. Without it, every QA run starts by rediscovering the app. The template is in `workflow/templates/qa-project-wrapper-SKILL.md`. The test account's password lives in a file outside the repository that the wrapper reads; it is never typed into the chat.
- **A production rule, stated up front.** For one of the author's projects there is no test environment, so the wrapper says "production only, read-only, state-changing actions only with my explicit per-run opt-in" and makes Claude repeat that back before the first click. For a project with a staging site the rule is the opposite: never the production address. Decide which applies and write it into the wrapper.

One trap: a wrapper hands off to `/qa-only` through Claude's Skill tool, so `/qa-only` must stay visible in `skillOverrides` (`name-only` is fine; `user-invocable-only` would refuse the handoff).

`PROMPT-gstack-qa.md` installs gstack with Garry Tan's own install command, hides the skills you do not need, and builds a wrapper for one of your projects.

## Chapter 16. A home for each project

Every project of the author's has two folders: the code (a git repository) and a notes folder next to it. The notes folder is what lets a session start smart instead of from zero. Its shape:

```
notes/projects/<project>/
  control/
    STATE.md              where the project is, what runs where, the never-rules, two handoff links
    TASKS.md              the 3 to 5 things in focus, pointing at the backlog for everything else
    CODEX_GUARDRAILS.md   durable traps for any assistant: things that bit once and would bite again
  sessions/               one note per session, written by the session-end skill
  tasks/
    backlog.md            open and deferred work in full
    archive/              finished work, by month
  reference/              settled material that stopped changing, moved out of control/
```

The three control files are read at the start of every session (the project's `CLAUDE.md` says so), which makes them a context budget, not a log. The author keeps `STATE.md` at or under 50 physical lines and `TASKS.md` under 35 with exactly 3 to 5 focus items, and runs a small script, `workflow/scripts/check_control_hygiene.ps1`, that fails when they grow past that. Anything settled moves to `reference/` and leaves one link behind. The one exception: a rule whose violation causes damage (wrong database, a password, a destructive command, anything touching money) stays inline in full, never demoted to a pointer to save lines.

The code side gets a `CLAUDE.md` at the repository root (template in `workflow/templates/CLAUDE.md-project-template.md`): a start-here pointing at the three control files, the notes config block that the session-end skill reads, the never-rules repeated, a risk map (what counts as HIGH and gets the full ceremony), the branch and PR habits, the version rule and the test commands. Kept under 150 lines for the same reason.

Templates for all of it are in `workflow/templates/`, and `PROMPT-project-setup.md` has Claude build the whole structure for a new or existing project in one go, asking you only for the never-rules it cannot guess.

## Chapter 17. Ending a session so the next one starts smart

Assistants forget everything between sessions (Chapter 11). The brain is the long-term fix; the session-end skill is the short-term one, and it works with or without the brain. When you say "done", "that's it" or "goodnight", Claude runs `session-end` and:

1. writes a session note to `sessions/`: three to five cliff notes, what was built, decisions and why, learnings, where to resume, open items as tasks, and the one to three things the next session should do;
2. rewrites the `STATE.md` bullets that changed and rotates the handoff links (new note becomes Latest, old Latest becomes Prior, old Prior drops off);
3. updates `TASKS.md` only if focus actually changed, keeping 3 to 5 items and moving finished detail to the archive;
4. checks both files against their line budgets;
5. commits only those files if the notes folder is a git repository;
6. if the brain is installed, syncs it so the note is searchable; and
7. prints a handoff prompt you paste into the next session.

The matching startup rule (in `workflow/claude-md-session-rituals.md`) has every new session read `STATE.md` and `TASKS.md` and open with "Last session you X. Picking up from Y." The notes folder can be an Obsidian vault, which the author uses because it renders the links and task checkboxes nicely, or a plain folder of markdown files; the skill does not care.

`PROMPT-project-setup.md` installs the skill and the rituals block along with the folders.

## Chapter 18. Versions, and the scripts that keep them honest

Every project of the author's carries a four-part version, `major.minor.patch.micro`: major for changes that break the data contract or the delivery model, minor for new capability, patch for a bug fix in deployed behaviour, micro for docs, scripts, tests and wording. The point is not the number; it is that every pull request claims one, so you can always answer "what exactly is running, and what changed since".

Three small PowerShell scripts in `workflow/scripts/` enforce it. `claim_version.ps1` looks at the main branch and every open pull request, picks the next free number of the type you name, writes it to `VERSION` and seeds a `CHANGELOG.md` entry for you to fill in; it is the only way `VERSION` changes. `check_version_unique.ps1` runs before a merge and fails if the version was not bumped, collides with another open PR, or the changelog entry is still the unfilled stub (a PR that changes only `.md` files is exempt). `version_helpers.ps1` holds the shared pieces. Everything fails closed: if it cannot read the remote or the PR list, it refuses rather than guessing.

They need PowerShell 7 (`pwsh`, which also runs on a Mac), `git`, and the GitHub CLI `gh` signed in, because uniqueness is checked against the remote and the open PRs. They assume what the author has: a private repository with one owner, branches pushed to that same repository (no forks), and unique branch names; the uniqueness check identifies open pull requests by branch name. They are not built for a shared or forked repository. That is one of the reasons the next chapter exists. If you do not want versions, skip this chapter; the rest of the workflow does not depend on it.

## Chapter 19. GitHub, as the backup and the review surface

GitHub is where the author's code lives, for three reasons that have nothing to do with sharing it: it is an off-machine backup that costs nothing for private repositories; pull requests give the diff gate (Chapter 14) a natural place to happen; and the version scripts need it. The repositories are private. Secrets never go in: configuration with passwords or tokens lives outside the repository folder, `.gitignore` keeps local files out, and a token that ever lands in a commit is revoked and replaced, not deleted from history and hoped about.

The habits, which the project `CLAUDE.md` template writes down: branch from the remote main with a prefix (`claude/<slug>`), stage only the files you meant to change (never `git add -A`), open a pull request, have Codex review it, merge, then switch back to main and pull. The notes folder can be a private repository too; the session-end skill commits to it when it is.

Signing in happens once, in the browser, through `gh auth login`; you click Authorize, nothing is pasted. `PROMPT-github-backup.md` walks Claude through creating the account connection, turning an existing folder into a private repository, and pushing it.

## Chapter 20. Where the brain lives: local, Supabase, and the notes-folder route

Chapter 13 said the brain needs a database and left the choice to the setup prompt. Here is the author's experience with each option, because this is where people lose data.

**Local file database (PGLite).** Zero setup, free, one machine. If you work from one computer, start here; you can move later.

**Hosted Postgres on Supabase.** The free tier is enough. This is what you need if you want the same brain from two machines, or you want it to survive your computer. Three things the author learned the hard way, and the gbrain setup prompt now enforces:

- The connection string contains the database password. It goes into the brain's config file (`~/.gbrain/config.json`), which you lock to your user only, and nowhere else: not in chat, not in a note, not in a repository. The author once lost a Supabase project to a leaked connection string. If one is ever pasted anywhere by mistake, rotate the password in the Supabase dashboard and update the config.
- The brain stores each source's folder path in the database. Those paths belong to the machine that registered them. A second machine must therefore only read and query; it must never run `gbrain sync`, because from there the registered folders do not exist and a sync would treat every page as deleted. The author's rule: exactly one machine syncs, and in this zip's setup that machine carries a marker file (`~/.gbrain/SYNC_MACHINE`) which the session-end skill checks before it will sync. A second machine is set up by copying the first machine's config by hand (same version of gbrain, same embedding model and dimension, same schema), never by running the init command again, which would silently create a fresh local database and overwrite the config.
- The embedding settings must match everywhere, or new pages are not comparable with old ones.

**The notes-folder route (what the author actually does).** The brain is a search index; the source of truth is a folder of markdown files. The author's folder is an Obsidian vault, synced between the PC and the Mac by Obsidian's own sync, and registered as the brain's default source. Session notes, decisions and gotchas are written as files there (by the session-end skill and by hand), and at the end of each session the one syncing machine runs `gbrain sync` and the background embed so everything becomes searchable. Obsidian is the human's window onto the notes; the brain is the assistants' window onto the same notes. If you do not want Obsidian, any folder plus any file sync (or a private git repository) works the same way; you lose the rendered links and checkboxes, nothing else. Two quirks: the brain dedupes imports on each note's `updated:` frontmatter field, so a revised note needs that date bumped or the old copy keeps being served; and files without an extension do not sync through Obsidian, which only matters if you keep scripts in the vault.

`gbrain/PROMPT-gbrain-setup.md` was updated to walk through these choices with the rules above.

### The notes-only brain: no database at all

There is a third option that predates the brain in this setup and still carries most of the weight: a folder of markdown files, read directly. It needs no database, no embeddings key, no install, and it works with any sync. If "local" is the requirement, this is the most local there is, and gbrain's own local mode (PGLite, above) is the next step up rather than the only choice.

What makes a plain folder work as a memory is structure, not software:

- **Per-project control files** (Chapter 16): the three files every session reads first. This alone fixes most of the "forgot everything" problem, because the next session starts from a written state instead of from zero.
- **Session notes** (Chapter 17): the history, one file per session, linked from the control files so an assistant can walk back when it needs to.
- **A compiled wiki.** Cross-project lessons go into short articles under one folder (`knowledge/wiki/`), each with a few lines of frontmatter (type, projects, status, confidence, date) and an `index.md` whose entries are one-line hooks saying why you would open each article. Raw learnings land in an `inbox.md`; every so often you ask the assistant to "compile the wiki", which folds the inbox into the right articles and refreshes the index. The result is a knowledge base a model can navigate by reading the index, not by searching.
- **Pointers in the rules file.** `~/.claude/CLAUDE.md` says where to look and in what order, so the assistant does not have to guess. For a notes-only setup that order would be: the project's control files, then the wiki index, then the codebase. (The author's own file puts the brain first, then the wiki article it points at, then the codebase, because the brain is installed there.)

Codex can use this route as its standalone knowledge source, which matters because the brain's MCP tools are wired into Claude, not Codex.

Which to pick:

| | Notes folder only | gbrain, local file (PGLite) | gbrain on Supabase |
| --- | --- | --- | --- |
| Install | none | Bun + gbrain | Bun + gbrain + a Supabase project |
| Ongoing cost | none | embeddings key, cents per month | same, plus the free Supabase tier |
| Search | by reading the index, or keyword search | meaning-based across everything | same |
| Cross-project recall | only what you compiled into the wiki | automatic | automatic |
| Machines | any, via any file sync | one (the database is a local file) | two or more, one of them syncing |
| What can go wrong | the index goes stale if you skip compiles | little; back up the data folder | the two-machine rules above; a leaked connection string |
| Assistants | Claude and Codex read files directly | Claude via the slim tools; Codex via files | same |

The honest comparison: the notes folder is enough for one person on one or two projects who keeps the control files current. The brain earns its keep when the notes outgrow what an index can hold, when you want "have we hit this before" answered across every project without knowing where to look, or when the assistants should write their own gotchas somewhere findable. Most people should start with the folder; it is also the thing the brain indexes later, so nothing is wasted.

## Chapter 21. Where the skills came from

Nothing in this zip was invented from scratch, and it is worth being clear about the lineage.

**gstack** (https://github.com/garrytan/gstack, MIT) is Garry Tan's skill pack for Claude Code: a set of slash commands that give the assistant roles (planner, reviewer, QA tester, release engineer) and the browser tooling to act on them. When it appeared it was the best-organised set of skills available, and it was the starting point here. Several of the skills in this setup are spin-offs of gstack skills or sit directly on top of them:

- The QA wrapper (Chapter 15) is a thin layer over gstack's `/qa-only`; the browser work is entirely gstack's.
- The read-only review skills (Chapters 4 to 9) grew out of the same idea as gstack's `/review` and `/codex` commands: a second pass by a model that did not write the code. What changed was the shape of the pass, described below.
- The session-end ritual and the per-project control files (Chapters 16 and 17) came from noticing that gstack's structure assumed the context would be rebuilt each session, and that a written handoff did the job more cheaply.

Where this setup diverged, and why, since the reasons are more useful than the fact:

- **Text-only review packets instead of agentic review.** Left to roam, a reviewing model opens files, runs commands and reads documentation to orient itself, which multiplied the cost of a routine review several times over (Chapter 6). The skills here hand the reviewer exactly what it needs and forbid the rest.
- **A hard read-only boundary** (Chapter 4), enforced by the launch command where the tool allows it, so the two assistants can never fight over the same files.
- **A verdict contract and a loop**: APPROVED or not, every finding fixed or rebutted with evidence, delta-only re-reviews, and a stop condition.
- **Hidden skills** (Chapter 3). gstack installs a few dozen commands; most sessions need two or three. Trimming what the assistant sees at startup saved more context than any other single change here.
- **Smaller, project-specific wrappers** rather than one general command, so the assistant walks in already knowing the app.

None of this is a criticism of the upstream project; it is what happens when a general tool meets one person's particular projects. gstack keeps evolving and is worth installing on its own terms. The attribution files in `gbrain/` and `workflow/` say which pieces are whose.
