#!/bin/bash
# Run with bash tests/git-worktree-main-switch.bash. All repositories are disposable.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export PATH="$root:$PATH" HOME="$tmp" GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.org
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.org
export WORKSPACE="$tmp/src" WORKSPACE_WORKTREE="$tmp/mirror"
main="$WORKSPACE/app"
mirror="$WORKSPACE_WORKTREE/app"

# Run an add on a pseudo terminal, typing ${1} once the question shows up.
# Prints the exit status; stdout goes to $tmp/stdout, the terminal to $tmp/tty.
add_on_tty() {
    python3 - "$tmp" "$@" <<'PY'
import os, pty, select, sys, time
tmp, keys, *args = sys.argv[1:]
pid, fd = pty.fork()
if pid == 0:
    out = os.open(tmp + "/stdout", os.O_WRONLY | os.O_CREAT | os.O_TRUNC)
    os.dup2(out, 1)
    os.execvp("git-worktree", ["git-worktree", "add", *args])
seen, sent, end = b"", False, time.time() + 30
while time.time() < end:
    if select.select([fd], [], [], 0.5)[0]:
        try:
            data = os.read(fd, 4096)
        except OSError:
            break
        if not data:
            break
        seen += data
    elif not sent and b"continue?" in seen:
        os.write(fd, keys.encode())
        sent = True
else:
    os.kill(pid, 9)
open(tmp + "/tty", "wb").write(seen)
print(os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]))
PY
}

on_branch() { [[ $(git -C "$main" branch --show-current) = "$1" ]]; }

git init -q -b main "$main"
cd "$main"
git commit -q --allow-empty -m one
git switch -q -c feat/x

# Nobody to ask: without a terminal, or with --create.
if setsid -w git-worktree add -b feat/x >/dev/null 2>"$tmp/stderr" </dev/null; then exit 1; fi
grep -q "feat/x is already checked out at $main" "$tmp/stderr"
[[ $(add_on_tty $'\r' -b feat/x -c) = 1 ]]
on_branch feat/x

# Answered no, or the main tree is not clean.
[[ $(add_on_tty $'n\r' -b feat/x) = 1 ]]
grep -q "Switch" "$tmp/tty"
on_branch feat/x
touch loose
[[ $(add_on_tty $'\r' -b feat/x) = 1 ]]
grep -q "uncommitted changes" "$tmp/tty"
on_branch feat/x
rm loose

# The default branch is taken by a linked worktree.
git worktree add -q "$tmp/other" main
[[ $(add_on_tty $'\r' -b feat/x) = 1 ]]
grep -q "main in another worktree" "$tmp/tty"
on_branch feat/x
git worktree remove "$tmp/other"

# A plain enter switches the main tree, and only the path is printed.
[[ $(add_on_tty $'\r' -b feat/x) = 0 ]]
[[ $(<"$tmp/stdout") = "$mirror/feat/x" ]]
on_branch main
[[ $(git -C "$mirror/feat/x" branch --show-current) = feat/x ]]

# The default branch itself stays refused.
[[ $(add_on_tty $'\r' -b main) = 1 ]]
grep -q "main is already checked out at $main" "$tmp/tty"
echo "git-worktree main switch tests passed"
