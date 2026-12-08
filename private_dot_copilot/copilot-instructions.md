# Global instructions

These instructions are shared with Claude Code. Read them at the start of every session, before doing anything else:

1. Read `~/.claude/CLAUDE.md` and follow it as your own global instructions.
2. Read the Claude Code memory index for the current project. The project directory is the git repository root (`git rev-parse --show-toplevel`) if the current directory is inside a git repository, otherwise the current directory itself. The index is at `~/.claude/projects/<project directory with every "/" replaced by "-">/memory/MEMORY.md` (e.g. `/home/ds/source/Firmware` → `-home-ds-source-Firmware`), so a session started in `/home/ds/source/Firmware/rt600` uses the Firmware memories. If the index exists, open any memory file it links to that is relevant to the task, and treat those as project instructions.
