# Agent instructions

Single source for all agents (Copilot, Mistral Vibe, ...). `.github/copilot-instructions.md` is a symlink to this file.

- Write all text in English: code, comments, log and error messages, documentation, and descriptions.

## Environment (macOS)

- OpenTofu is installed at `/Users/yk18bx/.homebrew/bin/tofu` and is already on the user's `PATH` through the Mac shell settings. Use the existing `PATH`. Do not install OpenTofu or Terraform yourself.
- If `tofu` is not found in the agent shell, prepend `/Users/yk18bx/.homebrew/bin` to `PATH` for that command. Do not change the global shell profile.
- Scripts prefer `tofu` and fall back to `terraform` (`command -v`).

## Secret protection

- Never read, open, inspect, or display any `secrets.sh` file.
- If a `secrets.sh` file is already open in an editor tab, treat its contents as off-limits: do not read, quote, summarize, send to AI, or use them as context; leave the file untouched.
- Treat all `secrets.sh` files as strictly off-limits, including
	those in subrepositories and symlinked directories.
- Never include secret values in AI context, logs, or terminal output.
- Do not use `cat`, `grep`, `sed`, or similar commands to inspect
	secret files.
- Do not modify or rotate credentials without explicit user approval.
