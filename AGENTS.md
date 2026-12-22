# Private Security: agent instructions

Godot 4.7 (GDScript) isometric top-down CQB squad game. The player recruits, trains and commands operators; an AI plays the missions.

Read these before changing anything:

1. [CLAUDE.md](CLAUDE.md): project rules and conventions. They apply to every agent, not just Claude.
2. [docs/CODEX.md](docs/CODEX.md): your tasks in order, which files are yours, and how to check your work.
3. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): code structure, AI and engine gotchas.
4. [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md): the design.

Rules that matter most:

- Keep routine test batches to 20 runs total or fewer, including variants and maps.

- **Don't commit, branch, stash, reset or check out files.** The user handles git. The working tree holds uncommitted work from several people; leave changes you didn't make alone.
- **Never open a game window without asking first.** The user is often in another fullscreen app. Test with `--headless`.
- Another agent (Claude Code) is working in this same folder. Stay inside the files your task gives you.
