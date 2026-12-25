#!/bin/bash
# Run with bash tests/git-tag-pull.bash. Fetch, pull and tag use local repositories.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp" GIT_CONFIG_NOSYSTEM=1 PATH="$tmp/bin:$root:$PATH"
mkdir "$tmp/bin"

# Record pushes without publishing anything. Skip package, container and CI calls.
cat > "$tmp/bin/git-color" <<'EOF'
#!/bin/bash
[[ $1 = --color=always ]] && shift
echo "$*" >> "$HOME/commands"
[[ $1 = push ]] && exit 0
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
git clone -q "$tmp/remote" "$tmp/local"
cd "$tmp/local"
git config pull.ff only
base="$(git rev-parse HEAD)"
next="$(git rev-parse origin/next)"
git -C "$tmp/remote" update-ref refs/heads/base "$base"
git -C "$tmp/remote" update-ref refs/heads/main "$next"

# The initial fetch must notice the remote update. Declining keeps HEAD.
run_tag old <<<n
grep -Fq 'Pull first? [Y/n]' "$tmp/output"
[[ $(git rev-parse old) = "$base" && $(git rev-parse HEAD) = "$base" ]]

run_tag updated <<<''
[[ $(git rev-parse updated) = "$next" && $(git rev-parse HEAD) = "$next" ]]
run_tag current </dev/null
expect_no_pull
git branch -q --set-upstream-to=origin/base
run_tag ahead </dev/null
expect_no_pull

# A diverged tracking branch needs a pull too. Failure must precede deletion.
git switch -q -c release origin/side
git branch -q --set-upstream-to=origin/main
if run_tag -r old <<<y; then exit 1; fi
grep -qx pull "$tmp/commands"
if grep -Eq '^(tag|push) ' "$tmp/commands"; then exit 1; fi
[[ $(git rev-parse old) = "$base" ]]

# A fixed revision and a deletion have no reason to pull the current branch.
TARGET="$base" run_tag -r old </dev/null
expect_no_pull
run_tag -d old </dev/null
expect_no_pull

git switch -q -c deploy "$base"
git branch -q --set-upstream-to=origin/main
run_tag --yes auto </dev/null
if grep -q 'Pull first?' "$tmp/output"; then exit 1; fi
[[ $(git rev-parse auto) = "$next" ]]

# With no upstream configured, pull the matching branch explicitly.
git switch -q -c next "$base"
run_tag fallback <<<y
grep -qx 'pull origin refs/heads/next' "$tmp/commands"
[[ $(git rev-parse fallback) = "$next" ]]
echo "git-tag pull tests passed"
