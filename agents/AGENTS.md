# Working preferences

- Follow the repository’s instructions for its code, tooling, and verification.
- Preserve existing user changes and keep edits focused on the request. Ask before doing unrelated cleanup, discarding work, or publishing changes.
- Verify changed behavior with the closest available check. In the handoff, name the files changed, say what you verified, and flag anything you could not verify.

# Desktop

- If you try to test anything that will interrupt user, test it on a headless agent-workspace-linux. It is a isolated-session harness.

# Temporary working directory

- If you want to create a temporary working directory, such as git worktree or testing data or result, create it under ~/.pi/tmp/<your-work-topic>/

# PR

- When open a PR on Github, `gh` support `--attach` to send attachment, do not trace verification screenshot or recording in git.

# Writing

- If something user don't need to know, don't write it down, don't write it just for a record.

# Wait process

- When you wait a process finish, wait on process ID instead of matching command lines.

# Coding

- Do not worry about backward compatibility unless user ask for. Ask user when any old design make you want to introduce backward compatibility.
- use is_xxxx, has_xxxx, can_xxxx for boolean value.

# Testing

- Do not assert that removed things stay gone.
- Never mock process ID as 1.

# Commit

- The message is one imperative sentence that says what the commit adds or changes, in the style of conventional commits. Add a body only when the reason is not obvious from the diff.
- Each commit should be atomic and small enough to human review.
- The commit order should explain our develop process. for example, if A depends on B, then A should commit before commit B.
