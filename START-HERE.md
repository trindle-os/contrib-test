# Build Trindle's code without knowing how to code

Your own AI assistant (Claude Code, Codex or another) writes the code. You choose the job and try the result.

1. **Pick a job** from the [issues labelled `ready`](../../issues?q=is%3Aopen+label%3Aready). `good first task` is a good place to begin.
2. **Claim it:** comment `/claim` on the issue.
3. **Do the job.** Say this to your assistant, with your job's number in place of 123:

   ```text
   Fork https://github.com/trindle-os/trindle and get my copy onto this computer. Read its AGENTS.md and check first that this computer runs Trindle; if not, help me get Trindle on a spare computer or in a virtual machine. Then read issue #123. Do that job on a new branch and nothing else. Ask me if anything is unclear.
   ```

4. **Check it.** Open a **new chat** in the same folder, so that the AI does not mark its own work:

   ```text
   Read CHECK.md and check the work on this branch for issue #123. Change nothing. Tell me in plain words if it is ready.
   ```

   Not ready? Give the list to the first chat, then check again in a new one. Ready? Try it yourself, then send it. Changes to the ring, the bar and window handling are tried by the maintainer for now.
5. **Send it:**

   ```text
   Open a pull request to trindle-os/trindle for issue #123, with the check's result in it.
   ```

   It is checked and reviewed, and the maintainer says yes or no.

You need a GitHub account, an AI assistant, a computer with Trindle on it, and to sign the [contributor agreement](CONTRIBUTING.md#contributor-agreement) once. Not every change is taken.

Best: a spare computer with [Trindle installed](https://trindle.org/install.html) on it. An old one will do, though building takes longer. Installing replaces everything on the disk you choose, unless you install beside what is there, so copy off anything you want to keep first.

No spare one? Your assistant checks this computer, and helps you set up a virtual machine if it needs one. We have not tested that way yet, so [tell us how it goes](../../issues/new/choose).

**AI slop is not accepted.** That means work nobody tried, code that does not do what the job asks, made-up test results, or changes nobody asked for. It is closed. Three closed in 30 days pauses your account here for 30 days, and a second pause is for good.

Trindle is a Linux desktop written in Rust, with its own toolkit and its own window manager. The rest of this page is the whole set of rules; your assistant reads the same ones.

## 1. Find a task

Each [`ready` issue](../../issues?q=is%3Aopen+label%3Aready) says what to do, which files it touches and exactly what done looks like.

## 2. Claim it

Comment `/claim` on the issue. A bot assigns it to you and labels it `taken`; nobody else can claim it after that. If someone claimed it first, the bot says so.

- You hold **one task at a time**, or **two once trusted**.
- `high priority` tasks are for **trusted** contributors.
- Changed your mind? Comment `/unclaim` and it goes back to `ready`.

## 3. Keep it moving

A task counts as active while you comment on it, open a pull request that links it, or push commits to that pull request.

- After **5 days** with none of those, the bot posts a reminder.
- After **7 days**, the task is freed for someone else, with a note saying why.
- While your pull request is labelled as waiting for the maintainer, the clock stops: the wait is on the maintainer, not you.

## 4. Build, test, send

Follow [docs/how-trindle-is-built.md](docs/how-trindle-is-built.md). Before opening a pull request, both of these must pass on your machine:

```bash
cargo test --release --locked
cargo clippy --release --locked -- -D warnings
```

The first build takes a while. If something fails in code your change does not touch, check it fails on an unchanged `main` too, then say so in the pull request rather than fixing it.

Then open the pull request and put `Fixes #123` (your task's number) in its description. The checks run again on GitHub, and CodeRabbit reviews the change. Answer its review in the pull request.

When every check passes and nothing serious is left in the review, the pull request is labelled as waiting for the maintainer. The maintainer then says yes or no. A change to the files that check or review pull requests (`.github/`, `.coderabbit.yaml`, `AGENTS.md`, `tools/contrib/` and the like) is never labelled; the maintainer reads it by hand. A yes is a squash merge: one commit on main, credited to you.

First pull request? Sign the contributor agreement when the bot asks. See [CONTRIBUTING.md](CONTRIBUTING.md).

## What closes a pull request

The bot closes a pull request, with a note saying why, when:

- it links no task,
- the task it links is not claimed by you,
- its checks are still failing **3 days** after it was opened.

The maintainer closes AI slop, as described above, and it counts the same. An honest try that falls short is not slop: it is closed with a kind note and does not count.

## Trusted and blocked

- **Trusted:** after **3 merged pull requests**, automatically. Trusted contributors hold two tasks and may take `high priority` ones.
- **Blocked:** each closing above counts against you. **3 within 30 days** pauses your pull requests and claims for **30 days**; the bot closes or refuses them meanwhile. A **second** pause is permanent.

## Other ways to help

Building Trindle needs only a GitHub account. Problems and ideas can go to either place: open an [issue here](../../issues/new/choose), or, with no GitHub account, use [trindle.buildmorphic.com/report](https://trindle.buildmorphic.com/report), the **Report a problem** button in Trindle or the [community](https://trindle-community.buildmorphic.com). Neither can be claimed until the maintainer makes it a task. Translations are welcome on the community.

## Security problems

Never in an issue. See [SECURITY.md](SECURITY.md).
