# Agent instructions

Single source for all agents (Copilot, Mistral Vibe, ...). `.github/copilot-instructions.md` is a symlink to this file.

- Write all text in English: code, comments, log and error messages, documentation, and descriptions.

## Environment (macOS)

- OpenTofu is installed at `/Users/yk18bx/.homebrew/bin/tofu` and is already on the user's `PATH` through the Mac shell settings. Use the existing `PATH`. Do not install OpenTofu or Terraform yourself.
- If `tofu` is not found in the agent shell, prepend `/Users/yk18bx/.homebrew/bin` to `PATH` for that command. Do not change the global shell profile.
- Scripts prefer `tofu` and fall back to `terraform` (`command -v`).
