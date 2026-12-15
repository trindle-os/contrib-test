# Rules for AI helpers working on Trindle

Read [START-HERE.md](START-HERE.md) and [docs/how-trindle-is-built.md](docs/how-trindle-is-built.md) before changing anything. A change that goes against them is closed.

## Build and test

Trindle builds on Debian 13. Install the libraries once:

```bash
sudo apt install cargo rustc rust-clippy pkg-config libpam0g-dev libxkbcommon-dev libpixman-1-dev \
    libseat-dev libinput-dev libudev-dev libgbm-dev libdrm-dev libdisplay-info-dev
```

Then:

```bash
cargo build --release --locked
cargo test --release --locked
cargo clippy --release --locked -- -D warnings
```

## Work on a claimed task only

1. Pick an open issue labelled `ready`. Labelled `high priority` means trusted contributors only.
2. Ask the person to comment exactly `/claim` on it, and wait for the bot to confirm the task is theirs. Never start work on a task that is not theirs.
3. Change only what the task asks. Each change comes with a test that fails without it.
4. Open a pull request only when `cargo test` and `cargo clippy` both pass on this machine.
5. Link the claimed issue in the pull request description with a line like `Fixes #123`. A pull request with no linked task, or a task claimed by someone else, is closed.

## Never

- Add a second language, GTK or Qt.
- Put colours, sizes or on-screen words in the code: they live in `share/style.css`, `share/themes` and `share/lang/en/`.
- Edit translations other than English, or remove a setting.
- Commit secrets, home folder paths or generated files.
