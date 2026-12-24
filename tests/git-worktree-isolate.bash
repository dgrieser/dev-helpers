#!/bin/bash
# Run with bash tests/git-worktree-isolate.bash. All repositories are disposable.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export PATH="$root:$PATH" HOME="$tmp" GIT_CONFIG_NOSYSTEM=1
export WORKSPACE="$tmp/src" WORKSPACE_WORKTREE="$tmp/mirror"
main="$WORKSPACE/team/my project"
mirror="$WORKSPACE_WORKTREE/team/my project"
remote="$WORKSPACE/team/upstream"
mkdir -p "$WORKSPACE/team"

reject() {
    if "$@" >"$tmp/stdout" 2>"$tmp/stderr"; then
        echo "Unexpected success: $*" >&2
        exit 1
    fi
}

# A local upstream with two revisions. Start the source one revision behind.
git init -q --bare -b trunk "$remote"
git -C "$remote" fast-import --quiet <<'DATA'
commit refs/heads/trunk
committer Test <test@example.org> 1000000000 +0000
data 3
one
M 100644 inline sub/file
data 3
one

commit refs/heads/trunk
committer Test <test@example.org> 1000000010 +0000
data 3
two
M 100644 inline sub/file
data 3
two

DATA
git clone -q --no-local --depth=2 -o upstream "$remote" "$main"
cd "$main"
git remote set-url upstream ../upstream
git switch -q -c main HEAD~1
git branch -q --set-upstream-to=upstream/trunk main
old="$(git rev-parse HEAD)"
new="$(git rev-parse upstream/trunk)"
echo dirty > sub/file
echo extra > untracked
iso="$(git-worktree add --isolate -b main)"
[[ "$iso" = "$mirror/.isolated/main" ]]
[[ -d "$iso/.git" && ! -e "$iso/untracked" && $(<"$iso/sub/file") = one ]]
[[ $(git -C "$iso" branch --show-current) = main ]]
[[ $(git -C "$iso" rev-parse HEAD) = "$old" ]]
[[ $(git -C "$iso" rev-parse '@{upstream}') = "$new" ]]
[[ $(git -C "$iso" remote get-url --push origin) = file:///dev/null ]]
[[ ! -e "$iso/.git/objects/info/alternates" ]]
[[ $(git-worktree go -b main) = "$main" ]]
[[ $(git-worktree go --isolate -b main) = "$iso" ]]
[[ $(git-worktree -w "$iso/sub" list) = "$(git-worktree list)" ]]
[[ $(git-worktree list --isolate) = "$iso ${old:0:7} [main] (isolated)" ]]
reject git-worktree delete -b main
reject git-worktree add --isolate -b missing
reject git-worktree add --isolate -b missing -c
reject git-worktree add --isolate -b main --fetch

# Pull from a differently named upstream without touching the source checkout.
git -C "$iso" pull -q
[[ $(git -C "$iso" rev-parse HEAD) = "$new" ]]
[[ $(git rev-parse HEAD) = "$old" && $(<sub/file) = dirty ]]
[[ $(git-worktree add --isolate -b main) = "$iso" ]]
[[ $(git -C "$iso" rev-parse HEAD) = "$new" ]]
# Ignored build output must not block removal of a clean clone.
mkdir -p "$iso/.git/info" "$iso/build"
echo build/ > "$iso/.git/info/exclude"
echo generated > "$iso/build/artifact"
[[ $(git-worktree -w "$iso/sub" delete) = "$main" ]]
[[ ! -e "$iso" && -z $(git-worktree list --isolate) ]]
git restore sub/file
rm untracked

# Repositories elsewhere under HOME use the same layout inside home.dir.
outside="$HOME/team/my project"
git clone -q "$remote" "$outside"
iso="$(git-worktree -w "$outside" add --isolate -b trunk)"
[[ "$iso" = "$WORKSPACE_WORKTREE/home.dir/team/my project/.isolated/trunk" ]]
[[ $(git-worktree -w "$iso" delete) = "$outside" ]]

# A single-branch source may not have a tracking ref for its configured upstream.
git -C "$remote" branch other trunk
git branch uncached "$old"
git config branch.uncached.remote upstream
git config branch.uncached.merge refs/heads/other
iso="$(git-worktree add --isolate -b uncached)"
git -C "$iso" pull -q
[[ $(git -C "$iso" rev-parse HEAD) = "$new" ]]
[[ $(git-worktree delete --isolate -b uncached) = "$main" ]]

# A branch without an upstream pulls from the original local branch.
branch='topic/part'
git branch "$branch" "$old"
iso="$(git-worktree add --isolate -b "$branch")"
git branch -f "$branch" "$new"
[[ $(git -C "$iso" rev-parse HEAD) = "$old" ]]
git -C "$iso" pull -q
[[ $(git -C "$iso" rev-parse HEAD) = "$new" ]]
linked="$(git-worktree add -b "$branch")"
[[ "$linked" = "$mirror/topic/part" && "$iso" = "$mirror/.isolated/topic%2Fpart" ]]
# A literal %2F must stay distinct from an encoded slash.
git branch 'topic%2Fpart' "$old"
literal="$(git-worktree add --isolate -b 'topic%2Fpart')"
[[ "$literal" = "$mirror/.isolated/topic%252Fpart" ]]
[[ $(git-worktree delete --isolate -b 'topic%2Fpart') = "$main" ]]
[[ $(git-worktree -w "$iso" go -b "$branch") = "$linked" ]]
[[ $(git-worktree -w "$linked" go --isolate -b "$branch") = "$iso" ]]
[[ $(git-worktree delete -b "$branch") = "$main" ]]
[[ -d "$iso" && ! -e "$linked" ]]
git branch -D "$branch" >/dev/null
[[ $(git-worktree delete --isolate -b "$branch") = "$main" ]]

# Protect clone-only work, including refs, then move edits explicitly.
git branch local "$old"
iso="$(git-worktree add --isolate -b local)"
git -C "$iso" branch private
reject git-worktree delete --isolate -b local
git -C "$iso" branch -d private >/dev/null
echo staged > "$iso/sub/file"
git -C "$iso" add sub/file
echo unstaged > "$iso/sub/file"
echo loose > "$iso/loose"
reject git-worktree -w "$iso" delete
[[ -z $(git status --porcelain) ]]
[[ $(git-worktree -w "$iso" move-to-main) = "$main" ]]
[[ $(git show :sub/file) = staged && $(<sub/file) = unstaged && $(<loose) = loose ]]
[[ -z $(git -C "$iso" status --porcelain) ]]
[[ $(git-worktree delete --isolate -b local) = "$main" ]]

# A clean tree can still contain a commit outside its original history and
# tracking ref. Import one without updating the configured upstream.
git branch unpublished "$old"
private="$(git-worktree add --isolate -b unpublished)"
git -C "$private" fetch -q "$main" "$new"
git -C "$private" merge -q --ff-only "$new"
reject git-worktree delete --isolate -b unpublished
[[ $(git -C "$private" rev-parse HEAD) = "$new" ]]

# Refuse an unrelated repository occupying the target, even through a symlink.
ln -s "$main" "$iso"
reject git-worktree add --isolate -b local
reject git-worktree delete --isolate -b local
[[ -L "$iso" && -f "$main/loose" ]]
echo "git-worktree isolation tests passed"
