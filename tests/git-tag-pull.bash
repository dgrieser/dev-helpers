#!/bin/bash
# Run with bash tests/git-tag-pull.bash. Fetch, pull and tag use local repositories.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp" GIT_CONFIG_NOSYSTEM=1 PATH="$tmp/bin:$root:$PATH"
mkdir "$tmp/bin"

# Simulate tag pushes in the fixture, which already has all the commits.
cat > "$tmp/bin/git-color" <<'EOF'
#!/bin/bash
[[ $1 = --color=always ]] && shift
echo "$*" >> "$HOME/commands"
if [[ $1 = fetch && -f $HOME/fail-fetch ]]; then exit 1; fi
if [[ $1 = push ]]; then
    if [[ $2 = --delete ]]; then
        exec git -C "$HOME/remote" update-ref -d "$4"
    fi
    exec git -C "$HOME/remote" update-ref "$3" "$(git rev-parse "$3")"
fi
exec git "$@"
EOF
cat > "$tmp/bin/prompt-complete" <<'EOF'
#!/bin/bash
cat >/dev/null
echo "${TARGET:-HEAD}"
EOF
chmod +x "$tmp/bin/"*
for helper in git-pipe prompt-continue-yes; do ln -s /bin/true "$tmp/bin/$helper"; done
for helper in git-package git-container; do ln -s /bin/false "$tmp/bin/$helper"; done

run_tag() {
    : > "$tmp/commands"
    git-tag "$@" >"$tmp/output" 2>&1
}

expect_no_pull() {
    if grep -q 'Pull first?' "$tmp/output" || grep -q '^pull' "$tmp/commands"; then
        cat "$tmp/output" >&2
        exit 1
    fi
}

git init -q --bare -b main "$tmp/remote"
git -C "$tmp/remote" fast-import --quiet <<'EOF'
commit refs/heads/main
mark :1
committer Test <test@example.org> 1000000000 +0000
data 4
base
commit refs/heads/next
committer Test <test@example.org> 1000000001 +0000
data 4
next
from :1
commit refs/heads/side
committer Test <test@example.org> 1000000002 +0000
data 4
side
from :1
EOF
git -C "$tmp/remote" update-ref refs/heads/base refs/heads/main
git clone -q "$tmp/remote" "$tmp/local"
cd "$tmp/local"
git config pull.ff only
base="$(git rev-parse HEAD)"
next="$(git rev-parse origin/next)"
git -C "$tmp/remote" update-ref refs/heads/main "$next"

# The remote check notices the update without fetching or asking about identical tags.
run_tag old <<<n
grep -Fq 'Pull first? [Y/n]' "$tmp/output"
if grep -q 'Apply these tag changes?' "$tmp/output"; then exit 1; fi
[[ $(git rev-parse old) = "$base" && $(git rev-parse HEAD) = "$base" ]]
[[ $(git rev-parse origin/main) = "$base" && ! -e .git/FETCH_HEAD ]]

# Declining the preview preserves every tag even when we accept the branch pull.
git tag private HEAD
git tag changed HEAD
git -C "$tmp/remote" tag changed main
git -C "$tmp/remote" tag added main
run_tag updated <<<n
grep -Fq 'Apply these tag changes? [Y/n]' "$tmp/output"
grep -Eq 'Add +added ' "$tmp/output"
grep -Eq 'Update +changed ' "$tmp/output"
grep -Eq 'Prune +private ' "$tmp/output"
[[ $(git rev-parse changed) = "$base" && $(git rev-parse private) = "$base" ]]
[[ -z $(git tag -l added) ]]
[[ $(git rev-parse updated) = "$next" && $(git rev-parse HEAD) = "$next" ]]

# A failed download leaves every tag in the preview untouched.
touch "$tmp/fail-fetch"
if run_tag failed <<<y; then exit 1; fi
[[ $(git rev-parse changed) = "$base" && $(git rev-parse private) = "$base" ]]
[[ -z $(git tag -l added failed) ]]
rm "$tmp/fail-fetch"

# Enter applies the whole preview. Matching tags need no confirmation next time.
run_tag current <<<''
[[ $(git rev-parse added) = "$next" && $(git rev-parse changed) = "$next" ]]
[[ -z $(git tag -l private) ]]
expect_no_pull
git branch -q --set-upstream-to=origin/base
run_tag ahead </dev/null
if grep -q 'Apply these tag changes?' "$tmp/output"; then exit 1; fi
expect_no_pull

# A diverged tracking branch needs a pull too. Failure must precede deletion.
git switch -q -c release origin/side
git branch -q --set-upstream-to=origin/main
if run_tag -r old <<<y; then exit 1; fi
grep -q '^pull ' "$tmp/commands"
if grep -Eq '^(tag|push) ' "$tmp/commands"; then exit 1; fi
[[ $(git rev-parse old) = "$base" ]]

# A fixed revision and a deletion have no reason to pull the current branch.
TARGET="$base" run_tag -r old </dev/null
expect_no_pull
run_tag -d old </dev/null
expect_no_pull

git switch -q -c deploy "$base"
git branch -q --set-upstream-to=origin/main
git tag obsolete HEAD
run_tag --yes auto </dev/null
if grep -Eq 'Pull first|Apply these tag changes' "$tmp/output"; then exit 1; fi
[[ -z $(git tag -l obsolete) ]]
[[ $(git rev-parse auto) = "$next" ]]

# With no upstream configured, pull the matching branch explicitly.
git switch -q -c next "$base"
run_tag fallback <<<y
grep -qx 'pull --no-tags --no-prune origin refs/heads/next' "$tmp/commands"
[[ $(git rev-parse fallback) = "$next" ]]

# Fetch a tag outside every branch's history, even in a --no-tags clone.
git config remote.origin.tagOpt --no-tags
blob="$(echo release | git -C "$tmp/remote" hash-object -w --stdin)"
git -C "$tmp/remote" tag v2.0.0 "$blob"
git -C "$tmp/remote" update-ref -d refs/tags/fallback
git tag v9.0.0 HEAD
run_tag synced </dev/null
[[ $(git rev-parse v2.0.0) = "$blob" ]]
[[ -z $(git tag -l fallback v9.0.0) ]]
grep -qx v2.0.0 "$tmp/output"

# Recreating a tag on the remote should update the local copy.
git -C "$tmp/remote" update-ref refs/tags/v2.0.0 "$next"
run_tag moved </dev/null
[[ $(git rev-parse v2.0.0) = "$next" ]]

# A tag can move into or out of a directory with its old name.
git tag release HEAD
git -C "$tmp/remote" tag release/v1 main
git -C "$tmp/remote" tag release/v2 main
run_tag nested <<<y
[[ $(git tag -l 'release*') = $'release/v1\nrelease/v2' ]]
git -C "$tmp/remote" update-ref -d refs/tags/release/v1
git -C "$tmp/remote" update-ref -d refs/tags/release/v2
git -C "$tmp/remote" tag release main
run_tag flat <<<y
[[ $(git tag -l 'release*') = release ]]

# Tags are shared across remotes. Keep each until the last copy disappears.
git init -q --bare "$tmp/other"
git remote add other "$tmp/other"
git -C "$tmp/other" tag v3.0.0 "$(echo other | git -C "$tmp/other" hash-object -w --stdin)"
git -C "$tmp/other" tag v2.0.0 v3.0.0
run_tag both </dev/null
[[ $(git tag -l v2.0.0 v3.0.0) = $'v2.0.0\nv3.0.0' ]]
[[ $(git rev-parse v2.0.0) = "$next" ]]
git -C "$tmp/other" update-ref -d refs/tags/v3.0.0
run_tag remaining </dev/null
[[ $(git tag -l v2.0.0 v3.0.0) = v2.0.0 ]]

# A partial view of the remotes cannot justify deleting local tags.
git tag unpublished HEAD
git remote set-url other "$tmp/missing"
if run_tag failed </dev/null; then exit 1; fi
[[ $(git tag -l unpublished failed) = unpublished ]]

# Respect fetch --all exclusions. With no eligible remotes, leave tags alone.
git config remote.other.skipFetchAll true
run_tag included </dev/null
[[ $(git tag -l included unpublished) = included ]]
git config remote.origin.skipDefaultUpdate true
if run_tag skipped </dev/null; then exit 1; fi
[[ $(git tag -l included skipped) = included ]]

# An excluded upstream can still be ahead in the local tracking ref.
git remote set-url other "$tmp/remote"
git config remote.other.skipFetchAll false
git remote set-url origin "$tmp/missing"
git switch -q -c cached "$base"
git branch -q --set-upstream-to=origin/main
run_tag cached-tag <<<n
grep -Fq 'Pull first? [Y/n]' "$tmp/output"
[[ $(git rev-parse cached-tag) = "$base" ]]
echo "git-tag tests passed"
