# dev-helpers

Collection of developer tools for everyday workflows: git helpers for GitHub and GitLab, plus Go tooling.

## Install

```bash
sudo make setup-dirs         # once: make the install folders group-writable, then install without sudo
sudo make install            # copy scripts to /usr/local/bin, bash completions and shell integration
sudo make install-links      # symlink scripts, completions and shell integration back to this repo
sudo make uninstall          # remove installed files
make list                    # show targets and available commands
make list-install            # show install destination
```

Bash completions (`completions/dev-helpers`) are installed to
`/usr/local/share/bash-completion/completions`, one entry per command, so
bash-completion lazy-loads them on first tab. Flags, subcommands, and
contextual values (branches, tags, projects, changed files) are completed.
[git-color](#git-color) takes a git command line, so behind its own options it
hands over to git's own completion (loading it if the shell has not yet).

Aliases and wrapper functions don't trigger lazy loading, so to complete them
source the stable-named copy from your shell rc after defining the aliases:

```bash
source /usr/local/share/bash-completion/completions/dev-helpers
__dh_register_aliases                          # auto-map aliases to git-* commands
__dh_complete_alias g git-find-repo            # map wrapper functions explicitly
__dh_complete_alias gwdel git-worktree delete  # ... calling it with leading words
```

The shell integration (`shell/dev-helpers.bash`), installed to
`/usr/local/share/dev-helpers`, adds a hook to `PROMPT_COMMAND`. A command can
not change the directory of the shell that started it, so a shell left in a
worktree that [git-mr](#git-mr), [git-branch](#git-branch) or
[git-worktree](#git-worktree) removed is moved
at its next prompt: to the main tree recorded at the removal (the same
subdirectory when it exists there), else to the main tree a worktree under
`$WORKSPACE_WORKTREE` mirrors (under `$WORKSPACE`, or under `$HOME` for one below
`$WORKSPACE_WORKTREE/home.dir`), else to the nearest directory that still exists.
When the main tree is known, the hook prefers the worktree holding the
default branch. If the branch is free, the hook switches the main tree to
it when safe. Removals by `git-mr` or `git-pr` keep the branch those commands
selected in the main tree. This applies to every shell left in the removed worktree.
The integration also lets [git-track-branches](#git-track-branches) change
the calling shell's directory. Source it after setting up the prompt.

```bash
source /usr/local/share/dev-helpers/dev-helpers.bash
```

## Tools

### git-activity-to-issue
Resolve GitLab activity feed items to issue references, and book the time they
stand for to those issues.

Every activity in the given range is walked back to the issues it belongs to:
directly for an issue event, through the merge request of a branch or a commit,
through the issues a merge request closes or is related to, and through every
issue reference in a commit message, a commit comment or a note. `--time-spent`
adds the working block an activity falls into, `--time-spent-book` books that
block as a timelog on each resolved issue.

`--interactive` takes over where an activity resolves to nothing, which today is
a `WARNING: No issue found for …` and nothing else: a picker opens on the issues
of the configured groups and projects. Every preview leads with the activity an
issue is being chosen for, in full - summary, project, time, kind, branch, commit
and its URL - and shows the issue under the cursor below it, so the two are read
against each other instead of the decision resting on one truncated line;
`ctrl-a` opens the activity URL in the browser.

`enter` uses the issue under the cursor and `alt-i` creates a new one - project,
title, description, parent epic, labels and assignee are asked in turn, the
labels in a picker of the project's own labels where `tab` marks as many as
wanted and a name that matches none is taken as typed, and the URL of the created
issue is printed once it exists. `ctrl-s` searches GitLab for issues the
preloaded list does not have, prefilled with the words of the activity, `ctrl-f`
scopes the list to another group and keeps it there for the rest of the run,
`ctrl-o` opens the highlighted issue and `ctrl-y` copies its URL, `ctrl-t`
resolves the activity again - for a reference that was just fixed in GitLab -
and `esc` leaves the activity without an issue, as before.

Afterwards two questions follow, and both are asked for a scope rather than for
one activity: nothing, this activity, every activity of the same kind in the same
project - all commit pushes, all new branches, all comments - or every activity
in that project.

The first writes the reference back to GitLab, as a comment on the commit of a
push or on the merge request of a note, so the next run resolves the activity on
its own; answered for a kind or a project, every further activity it covers is
commented on without asking again, the remembered issue included. The second uses
the same issue again for the activities of that scope. Leaving an activity without
an issue asks the second question as well, so a kind that is not worth booking is
skipped once instead of once per activity. All of it lives for the current run
only and is never written to disk.

Without `--issue-group` or `--issue-project` the run asks where to look, once,
the first time an activity actually needs the picker: a list of every group and
project the user has access to opens, `tab` marks as many as wanted, `enter`
takes them and a path that matches none is taken as typed. `esc` skips the
question, and the picker then offers the issues of the activity's own project, of
its top-level group and the ones assigned to the user. Either way the activity's
own project is always among them.

What was picked there is remembered, so the next run does not ask the long
question again: it offers to use that scope, to pick again, or to skip. Both the
listing and the choice live in `~/.cache/git-activity-to-issue/<host>/`; the
listing is a dozen round trips and is refreshed after a day or on
`--issue-refresh`, the choice stays until it is changed.

`--interactive` falls back to the plain warnings when there is no terminal.
```bash
git-activity-to-issue [--start <date>] [--end <date>] [--per-page <n>] [--max-pages <n>] \
                      [--json-array] [--time-spent] [--time-spent-book] \
                      [--time-spent-slot-minutes <n>] [--interactive] \
                      [--issue-group <group>] [--issue-project <project>] \
                      [--issue-limit <n>] [--issue-state opened|closed|all] \
                      [--issue-refresh] \
                      [--filter <url>] [-v|--verbose]
```

### git-add
Interactive fuzzy stager: stage/unstage/delete/reset/ignore files and resolve conflicts via picker.

Every key but `ctrl-d` and `enter` acts inside the picker, so the screen is not torn
down and rebuilt on every key press: staging, unstaging, deleting, resetting and
ignoring reload the list in place, `ctrl-e` and `alt-v` hand the terminal to the
editor or to vimdiff and come back to the same picker. The search query survives,
so files can be worked through key press by key press, and the cursor returns to
the first entry, which is where the sort puts whatever is next to act on. A refused
action, such as staging a file whose conflict markers are still in it, is reported
above the header until the next key press. `ctrl-d` prints the diff and `enter` the
selected path, so both end the picker.

`+` / `insert` and `-` / `del` stage and unstage the selected file, `alt-+` and
`alt--` / `shift-delete` act on every path at once: they stage all untracked and
unstaged files and unstage all staged ones. Conflicts follow the single-path rules: they are only staged
once their markers are gone, and never unstaged.
```bash
git-add [-p] [<path>...] [-s <path>] [-u <path>] [-d <path>] [-r <path>] [-i <path>] [-S] [-U] [-q <query>]
```

### git-blame
Interactive blame picker. Lines are listed as LVL / AGE / AUTHOR / LINE / CODE
and the preview shows the commit that last touched the selected line with its
stat and patch, limited to that file. Without a file a picker lists the tracked
files first.

`enter` blames the file again as it was before the commit of the selected line,
so a line can be walked change by change; renames are followed and the file is
blamed under the name it had back then. LVL is the depth of that walk, `1` for
the blame of the file itself, and a `^` next to it marks a line whose commit has
nothing before it - `enter` stays where it is on those. A dimmed row is a line
that is not committed yet. `esc` and `backspace` leave a nested level and return
to the previous blame; on the first level `backspace` stays the key that erases
the search query.

`ctrl-s` shows the commit, `ctrl-d` its diff for the file, `ctrl-l` the history
of that single line (`git log -L`), `ctrl-c` copies the hash, `ctrl-o` opens the
commit in the browser, `alt-v` opens the file before and after the commit in
vimdiff, `alt-e` opens the file in the editor at that line, and `alt-p` writes
the commit's diff for the file as a patch.

All of those but the two that return something on stdout - copying the hash and
writing a patch - act inside the picker: the pager, vimdiff and the editor get the
terminal handed over and come back to the same picker, and the browser is opened
without touching the screen. Only the editor reloads the blame afterwards, since
it is the only one that writes the file the blame is of.

No row of the blame names the file it is of, so the footer leads with it, followed
by `@<rev>` once the blame is of a revision instead of the working tree - the LVL
column counts how deep a walk went, the footer says where it arrived. The file
picker names the revision the same way.
```bash
git-blame [--print] [-q <query>] [-r <ref>] [-L <range>] [-w] [-M] [-C] \
          [--ignore-rev <rev>] [--ignore-revs-file <file>] [-o <dir>] \
          [--] [<file>]
```

### git-branch
Create/checkout a branch, or delete/reset/backup it (with confirmation). A
branch to delete that a worktree has checked out is freed first: the main tree
checks out the default branch, a linked worktree is removed (with the
[shell integration](#install), a shell left in it moves to the main tree). A
worktree with uncommitted changes is kept, and so is the branch.
```bash
git-branch [--delete] [--reset] [--backup] [-y|--yes] [BRANCH_NAME]
```

### git-branch-from-tag
Create a branch starting from an existing tag.
```bash
git-branch-from-tag [<tag>]
```

### git-branch-suggest
Print a branch name with `git branch-ai --print` from
[ai-developer-tools](https://github.com/mittwald/ai-developer-tools). It uses
staged changes by default, unstaged and untracked changes with `--unstaged`,
or a diff with `--diff`. [git-change](#git-change) and [git-move](#git-move)
offer the suggestion as the default branch name. The installed command handles
the API key, generation timeouts and retries. Ctrl-C cancels generation and
the calling command.
```bash
git-branch-suggest [-u|--unstaged] [-d|--diff <diff>]
```

### git-browse
Open the current repo (and optionally a branch, file or line range) in the browser.

`--interactive` asks for the ref, picks the file and then offers to mark a line
or a range in it; `--branch`, `<path>` and `--lines` each skip their step. In the
line picker `tab` marks a line, `shift-tab` marks everything between the marks
and the cursor, so a range is a `tab` on its first line and a `shift-tab` on its
last one. Marking nothing links the line under the cursor. Once the query is gone
the picker scrolls back to the line that was marked last.
```bash
git-browse [-p|--print] [--host-only] [--include-branch] [-i|--interactive] \
           [-b|--branch <ref>] [-L|--lines <range>] [--] [<path>]
```

### git-change
Switch to a different branch.
```bash
git-change <branch>
```

### git-checkout
Checkout given branch, default branch if none, or `-` for previous.
`--default-worktree` prints the path of the worktree holding the default
branch. If none does, it switches the main tree first, refusing to switch
with uncommitted changes or a Git operation in progress.
```bash
git-checkout [BRANCH | --default-worktree]
```

### git-clone
Clone a repo; reads URL from arg, clipboard, or prompt.
```bash
git-clone <git url>
```

### git-color
Run a git command and paint its output.

Every argument is passed to git unchanged, so it is used like git itself. git's
own coloring is turned off (and any escape sequence that still arrives is
stripped), so the whole output is repainted from one palette: refs are purple
and paths blue, commit hashes, URLs, commit messages and file modes each get
their own color, `->` becomes `→`, statistics are green with a darker green unit
while `changed`, `insertions` and `deletions` take the color of the status word
they count, `(+)` and `(-)` are green and red, status words are colored by what
happened to the file, and the punctuation that is not part of a path or a ref
fades back.

A commit subject stays italic throughout, and a conventional one is taken apart:
in `feat(references): add a tool for cross references` the type and the scope get
a color each, the brackets, the `!` of a breaking change and the colon fade back,
and the text behind the colon keeps the subject color. The type has to be one of
the conventional ones (`build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`,
`refactor`, `revert`, `style`, `test`, `wip`), so any other subject is left as
one span.

Which of the two a name is comes from the line it stands in. Where the line does
not say, the shape decides: a ref namespace like `refs/` or a remote prefix like
`origin/` reads as a ref, a file extension or a directory as a path, and a bare
word as a ref. Inside the dimmed advice git appends to its output, e.g. `(use
"git add <file>..." to include in what will be committed)`, both stay grey and
only step a shade out of the advice around them, so the hint stays a hint.

The text itself is only rewritten where it costs no column, so everything git
lined up stays lined up: the arrow glyphs, the `|` of a diffstat, which becomes
`│`, and the subject of a commit summary, which moves below the `[branch hash]`
it would otherwise trail.

Both output streams are painted, because git splits its output between them,
e.g. push reports its progress on stderr. Commands that page their output are
paged the same way git pages them (`less` by default, `$GIT_PAGER`/`$PAGER`
otherwise), an editor a command opens is reconnected to the terminal, and
commands that drive the terminal themselves (`git add -p`, `git mergetool`,
`git rebase -i`, ...) are handed to git untouched.

The palette is resolved per role from `GIT_COLOR_<ROLE>`, then from the shared
`COLOR_*` theme of cli-helpers, then from the built-in default, so a themed
shell stays in charge of the look. `--help` lists the roles.

The other commands here route the git output they show through it, so their
`git` calls stay plain wherever the output is read back and parsed. Each script
wraps it the same way it wraps `git`, i.e. with the color forced on:

```bash
git-color() { command git-color --color=always "$@"; }
```
```bash
git-color [--color auto|always|never] [--pager auto|always|never] [--raw] \
          [--] <git-command> [<args>...]
```

### git-container
List, inspect, filter, delete GitLab container registry tags for current repo.
```bash
git-container <check|list|delete> [ID] [-n <name>] [-t <tag>] [-o txt|json]
```

### git-copy-unpushed
Find the git repos under the workspace of an old system (e.g. its mounted disk)
with work that is on no remote: local changes, a stash, unpushed commits or no
remote at all. Without `--copy` it only lists them with their size and why; with
it, each is copied (`rsync -a`) to the same path under the new workspace
(`-d/--dest`, default `~/workspace`), skipping a destination that exists. A repo
nested in a copied or excluded one (`-x/--exclude`, repeatable) comes along with it.
```bash
git-copy-unpushed [--copy] [-d <dest>] [-x <path>]... <source>
```

### git-create
Create a new GitLab repo under `$WORKSPACE` via `glab`.
```bash
git-create
```

### git-default
Print the name of the default remote branch: the target of `origin/HEAD`. When that is missing, it is fetched from origin with `git remote set-head origin --auto`, without prompting and for at most 10 seconds. When origin does not tell it, `origin/HEAD` is set to `origin/main` or `origin/master`, so the lookup runs once. Without any of these, a local `main`/`master` is used.
```bash
git-default [--fqn]
```

### git-diff
Interactive diff viewer, the read-only sibling of `git-add`: the changed files
are listed as TYPE / PATH and the preview shows the diff of the selected file.
Nothing is staged or changed by it. Without a mode a menu asks which diff to show:

- `branch [BASE [BRANCH]]` - BRANCH against its merge base with BASE; asks for
  both (base defaults to the default branch, branch to the current one) when
  BASE is omitted
- `uncommitted` - staged and unstaged tracked changes
- `unstaged` - unstaged tracked changes
- `staged` - staged changes
- `commits [START [END]]` - the commits from START to END, both included; picks
  both from the commits of the current branch when START is omitted

`enter` prints the selected path and `ctrl-d` its diff, both end the picker.
`ctrl-e` opens the file in the editor at its first change and `alt-v` opens both
sides in vimdiff; they hand the terminal over and come back to the same picker.
vimdiff puts the newer side on the left, which is the editable working tree file
when the diff ends in it or in the checked out commit.

`-u` adds untracked files to the `uncommitted` and `unstaged` diffs, `--print`
prints the change list, `-P` the whole diff, and `-v` opens every changed file
in vimdiff in turn instead of the picker.
```bash
git-diff [-p|--path PATH] [-u|--untracked] [-q|--query QUERY] [--print|-P|--patch|-v|--vim] \
         [branch [BASE [BRANCH]] | uncommitted | unstaged | staged | commits [START [END]]]
```

### git-find-repo
Print the path of a repo under `$WORKSPACE` by name, `name#parent` qualifier, relative path, or git URL; `-` picks one of the last 10 repos from history, newest first; a jump records the repo it leaves too, so `-` goes back to it. Without an exact match, a picker offers every repo whose name contains the requested one (ignoring case) plus finding it online; with no such repo, or for a URL, missing repos are cloned right away unless disabled. GitLab MR (`/-/merge_requests/<id>`) and branch (`/-/tree/<branch>`) URLs also check out and pull the referenced branch unless disabled; a bare or `!`-prefixed MR number does the same for the current repo. When the branch is checked out in a linked worktree already, that worktree is pulled and printed instead. Updating the branch fast-forwards it when behind, keeps local commits when only ahead, resets it to the remote branch when that was rewritten (rebased and force-pushed) and every local commit is in it already as the same patch, and stops with a list of local commits found nowhere else. A work tree is busy while it has uncommitted changes (untracked files included) or a rebase, merge, cherry-pick, revert or bisect in progress. A busy work tree that holds the branch is not pulled. When the repo itself is busy, the branch is checked out in a new worktree added by [git-worktree](#git-worktree) instead of switching, leaving that work alone. A repo not cloned yet that belongs to a source in `$GIT_FIND_REPO_REMOTES` (default `github.com/dgrieser github.com/mittwald gitlab.mittwald.it`; `github.com/<owner>` lists a GitHub owner via `gh`, `<host>/<group>` a GitLab group with its subgroups and a bare `<host>` every GitLab project one is a member of, both via `glab`) is cloned from there right away, without offering similar repos or searching online. It can be named by its path, by its bare name or by `name#parent` like a local repo; a bare name is taken from the first source that has it, with a picker only when that source has several. `--list-remote` lists those repos by name, with the shortest `#parent` that tells apart a name shared with another remote or local repo, which completion offers alongside the local ones, and `--update-remote-listing` fetches them anew. Keeps a cached repo listing, a remote listing that is only fetched when missing or asked for and drops repos found deleted, and a jump history.
```bash
git-find-repo [--workspace|-W <path>] [--vc-folder|-F <folder>] [--update-listing|-U] \
              [--update-remote-listing] [--list|-L] [--list-remote|-R] [--history|-H] [--no-git-clone] [--no-history] [--no-checkout] <project|url|mr-id|->
```

### git-fix-goimports
Run `make imports` and `goimports -w` on a chosen recent branch.
```bash
git-fix-goimports
```

### git-fork
Fork the current repo on github.com.
```bash
git-fork
```

### git-ignore
Append paths/patterns to `.gitignore` (cwd or repo root).
```bash
git-ignore [-r|--root] FILE...
```

### git-last-change
Show diff between the last two tags.
```bash
git-last-change
```

### git-log
Interactive log picker. Commits are listed as COMMIT / AGE / AUTHOR / MESSAGE
(with branch and tag decorations), the preview shows the commit with its stat
and patch. Keys: `ctrl-c` copies the hash, `ctrl-d` shows the diff, `ctrl-o`
opens the commit in the browser, `alt-p` writes it as a patch file, `alt-r`
reverts it in the working tree, `alt-b` reverts it on a new branch and
optionally pushes it and opens a merge/pull request.

`enter` steps into a commit and opens a file picker with the changed files
plus their churn on the left and the diff of the selected file in the preview:
`enter` shows the file diff, `ctrl-c` copies the path, `ctrl-e` opens the file in
the editor, `alt-v` opens the before and after version in vimdiff, `alt-p` writes
the file's diff as a patch, and `alt-r` reverts just that file's change. `esc`
returns to the commit list. Merge commits are shown against their first
parent.

vimdiff puts the newer of the two versions in the left window, the way
`git-diff --vim` does. With the commit checked out that window is the working
tree file itself, so the change can be edited in place; for any other commit a
prompt asks whether to diff the working tree file against the commit, editable
as well, or to show the change the commit made, readonly. A file that is not in
the working tree is always shown as history.

Reading a commit or a file acts inside the picker instead of ending it: the pager,
the editor and vimdiff get the terminal handed over and come back to the same
picker, the browser is opened without touching the screen at all, and reverting a
single file stays in the file picker and reports what it did above the header, so
several files can be reverted in a row. The keys that return something on stdout -
copying a hash or a path, writing a patch - and the ones that leave the working
tree changed still end the picker.

The footer names what the list is narrowed down to, which no row of it says: the
paths the log is filtered by in the commit list, and the hash and subject of the
commit the files belong to in the file picker.
```bash
git-log [--print] [-q <query>] [-n <count>] [--ref <rev>] [--all] \
        [--author <pattern>] [--grep <pattern>] [--merges|--no-merges] \
        [-d <commit>] [-f <commit>] [-p <commit>] [-o <dir>] \
        [-r <commit>] [-b <commit>] [--] [<path>...]
```

### git-move
Move uncommitted changes to a new branch, leaving the current branch clean; optionally take unpushed commits along and reset the current branch to its upstream. Changes travel with the branch switch when the branch starts at the current commit, otherwise through a stash that is only dropped once it applied cleanly.
```bash
git-move [-b|--base <ref>] [-c|--with-commits] [-C|--no-commits] [-y|--yes] [BRANCH]
```

### git-mr
Work with GitLab merge requests and GitHub pull requests; the provider is
detected from the remote, so `git-mr` and `git-pr` are the same command.
Approve, merge, create, close, delete, copy a channel message, create an issue,
or show the review feedback.

Without an action a `prompt-select` menu asks for one of the two ways in:
`create` or `show`. It starts on `show` when the branch filter has an open
request and on `create` when it has none, so the usual case is one `enter`
away. Show lists the requests in an fzf picker with the request and its diff in
the preview: `enter` runs the chosen action (show by default), `tab` switches the state filter (open, merged, closed, all),
`ctrl-b` asks for the branch filter on a list of the repository's branches,
`ctrl-d` shows the diff, `ctrl-o` opens it in the browser, `ctrl-y` copies a
channel message, `ctrl-f` shows the comments, `ctrl-s` switches to its source
branch, `alt-a` approves, `alt-m` merges, `alt-d` toggles draft,
`alt-i` creates an issue from it, `alt-c` closes it, `alt-x` deletes it, and
`esc` goes back. Every other action is a key of the picker or an answer of the
shown request, so the menu stays two lines long.

When `glab` failed to create a merge request, it saved the options of the
request (see `glab mr create --recover`). If they are for the current branch,
the menu offers `recover` as a third way in, preselected unless the branch has
an open request, and `--create` asks to recover it (default yes) before it asks
for a new one. Recovering submits the saved title, description and settings
again without asking for them.

GitLab checks the source branch of a new merge request against a cache that a
background job renews after each push. A branch pushed moments ago can
therefore fail the create with `source_branch does not exist`. So before the
create, a branch that the remote already has is waited for until GitLab knows
it (up to 2 minutes). When `glab` pushes the branch itself and the create fails
that way, the create is retried from the saved options once GitLab knows the
branch.

Once a create or a recover went through, a channel message for the new request
goes to the clipboard history (`clip --history-only`) and the clipboard keeps
what it holds; `clip-history` puts it back when the request gets announced.

All of those but the chosen action, creating an issue and switching to the
branch - all of which report something the picker would draw over - act inside the picker: showing the diff
or the comments hands the terminal to the pager, opening the browser and copying
the message keep the screen and report above the header, and the two filters,
approving, merging, toggling draft, closing and deleting reload the list so what changed shows.
Only those reload, since a reload is an API call.

`enter` shows the request the way its provider does - `glab mr view` or
`gh pr view`, without the diff - and asks what to do with it: `Approve + Merge`,
which `tab` switches to `Approve` or `Merge` alone, `Copy message`,
`Switch to source branch`, `Comments` or `Diff`. Copying the channel message and
switching to the source branch end there, reading the comments or the
diff comes back to the question, `esc` returns to the picker. Getting the request in needs no confirmation of its own, since the
question is asked on the view of the request.

The context printed before the picker opens is off the screen while it runs, so
the footer leads with the two filters that decide what the list holds: the branch
filter and the state filter. A list left empty by them shows one row saying so,
which is also the row the filters are pressed on to widen them again.

By default the requests of the current branch are listed; on the default or
production branch (`--prod-branch`) requests are filtered by their target
branch instead. `--feedback` prints the comments and review feedback as
Markdown (`-u` hides resolved discussions, `-r` skips the terminal
rendering). Closing and deleting a request ask whether its source branch should
be deleted locally and on the remote as well; deleting a request is GitLab only,
because the GitHub API can not delete a pull request. Merging deletes the
source branch on the remote (GitHub `--delete-branch`, GitLab
`--remove-source-branch`) and locally; when the main tree has it checked out,
the target branch is checked out there instead and pulled with
[git-pull](#git-pull). Checked out in a linked worktree, such as one
[git-worktree](#git-worktree) adds, that worktree is removed and the main tree
stays as it is; the worktree the run is in is removed only once the run ends,
and the main tree then takes the target branch in its place. A
worktree with uncommitted changes is kept, and so is its branch. Deleting the
source branch after closing or deleting a request does the same, with the
default branch as the target. The path of the main tree is
printed, and with the [shell integration](#install) the shell changes into it at
its next prompt; without it the shell stays in the removed directory. An auto-merge
keeps the local branch, nothing is merged yet. `-n` shows one request
without the picker, `-p` prints the list. `-A` starts with every state instead
of the open ones.

`<project>` is looked up with [git-find-repo](#git-find-repo). The URL of a
request - GitLab `.../-/merge_requests/<id>`, GitHub `.../pull/<id>` - names
the repository and the request at once: the request is acted on as with
`-n <id>`, and its source branch is not checked out. So `git-pr -m <url>`
copies the channel message of a request straight from its link, and
`git-pr --print-message <url>` prints it to stdout.

A request that needs no approval - its rules ask for none or it has every
approval it needs - is merged by `Approve + Merge` without approving it; a
GitLab merge status that still reports the approvals of rules changed a moment
ago is read again until it catches up. While the pipeline runs, `Approve +
Merge` asks the question below instead of merging right away, with waiting
preselected.

When the approval is refused - the request is your own or the approval rights
are missing - and when the provider blocks the merge although the approval went
through, the merge offers three ways on: merging past the requirements (GitHub
`--admin`, GitLab `--auto-merge=false`), leaving the merge to the provider until
every requirement is met (`--auto`, on GitLab `--auto-merge`), or leaving the
request alone. A missing approval the GitLab rules make mandatory blocks the
forced merge as well, so there `Bypass approval rules and merge` sets every rule
of the request still asking for approvals to require none, waits up to a minute
for GitLab to apply that to the merge status, then merges; it is
preselected unless a pipeline runs, and not offered for a code owner rule or a
project that prevents editing the rules in merge requests. While the pipeline
runs, a further way leads: wait for it, then
merge, or force merge when something besides the pipeline still blocks. Where
`Bypass approval rules and merge` is offered, Tab switches the wait between the
forced merge and changing the rules, and it starts on changing them. The wait
opens the pipelines of the source branch in [git-pipe](#git-pipe) with
`--exit-on-success`, so it continues on its own once they succeeded; a failed
pipeline keeps git-pipe open to look into and retry, and leaving it brings the
question back. An auto-merge waits for the pipeline, so the pipelines of the
source branch are shown with [git-pipe](#git-pipe) once it is set.

A draft can not be merged, so `Approve + Merge` and `Merge` (`alt-m`, `-M`) ask
first whether to mark a draft as ready (GitHub `gh pr ready`, GitLab
`glab mr update --ready`); declining leaves the request alone.

`--bypass`, `--auto`, `--wait` and `--ready` answer these questions ahead of
time, so `-M` runs without a terminal, e.g. from a script or an agent:
`--ready` marks a draft as ready, `--wait` waits for a running pipeline first,
`--bypass` merges past what still blocks (GitHub `--admin`, GitLab
`--auto-merge=false`, or `Bypass approval rules and merge` where mandatory
approvals block the forced merge), `--auto` sets auto-merge instead. A request
that nothing blocks is merged plainly. Without a terminal, a question these
options leave open fails instead of being asked.
```bash
git-pr -M -n 42 --ready --wait --bypass
```
```bash
git-mr [-c|--create] [-a|--approve] [-M|--merge] [--bypass|--auto] [--wait] [--ready] \
       [-C|--close] [-D|--delete] \
       [-m|--copy-message] [--print-message] [-i|--issue] [--feedback] [-u|--unresolved] [-r|--raw] \
       [-b|--branch <branch>] [-k|--checkout] [--prod-branch <branch>] \
       [-A|--all] [-n|--number <id>] [-q|--query <query>] [-l|--limit <n>] \
       [-p|--print] [-o txt|json] [<project>|<url>]
```

### git-package
List, inspect, filter, delete GitLab packages for current repo.
```bash
git-package <check|list|delete> [ID] [-n <name>] [-v <version>] [-o txt|json]
```

### git-pipe
Show GitLab CI or GitHub Actions pipeline status for a ref, or search pipelines by log content, source, or status. Defaults to the current branch; use `--all-refs` to search every ref. Variable search is GitLab-only.

Alongside the pipelines of the selected ref, the pipelines of the 3 most recent tags are shown (`--tags <N>` changes the number of tags, `--no-tags` turns them off). Each tag costs one API request, so a large `N` makes the lookup - and every `--watch` reload - slower.

Results open in an interactive picker with the pipeline's jobs in the preview: `enter` steps into the pipeline and lists its jobs, `tab` narrows the list down to the pipelines that are still running and back, `ctrl-y` copies the URL, `ctrl-o` opens it in the browser, `ctrl-l` shows the job logs, `alt-x` retries the pipeline after asking (GitLab retries the failed and canceled jobs, GitHub reruns the whole workflow run). Everything but `enter` happens inside the picker - the log pager gets the terminal handed over and returns to the same picker. The picker reloads once 10 seconds after it opened - a pipeline may have started in the meantime - and then keeps reloading every few seconds (`-w`, `-w 0` disables) as long as pipelines are still running, stopping once everything reached a final state. A manual refresh (`ctrl-r`) refetches even after that, and if it brings up a running pipeline the auto-reloading resumes. Use `-p` or `-o json` for non-interactive output.

The jobs of a pipeline open in a picker of their own (`-j <pipeline>` opens it directly), with the details of the selected job and the tail of its log in the preview: `enter` pages the whole log, `ctrl-y` copies the job URL, `ctrl-o` opens it in the browser, `alt-x` retries the job after asking, `esc` returns to the pipeline list. The preview keeps up with the log of a job that is still running; on GitHub a job has no log before it finished, so its steps take the place of the log until then.

Press `alt-s` in either picker to choose what happens when CI succeeds. You can
close the picker, start [git-tag](#git-tag) or [git-pr](#git-pr), or enter a
custom Bash command such as `git-pr --create`. The footer shows your choice.
Press `alt-s` again to change it, choose **Close only** to clear the command,
or press `esc` in the menu to keep the current choice. **Keep open** also
disables automatic closing unless the caller supplied `--exit-on-success`.

The choice lasts for this run. Opening jobs from the pipeline list keeps the
queued command tied to the list's watched commit. With `-j` it follows the
selected pipeline's commit. The command runs once after the picker closes
on success, in the repo's current checkout with the usual interactive prompts.
It returns its exit code through `git-pipe`. Leaving by hand skips the command.

`--exit-on-success` ends the picker with exit code 0 once every pipeline of the newest commit of the ref succeeded (in the jobs picker: of the commit of its pipeline), which lets a script wait for CI and carry on. A failed pipeline leaves the picker open so it can be looked into and retried; leaving it by hand exits non-zero. Without the picker (`-p`, `-o json`) the exit code says whether the pipelines of the newest commit succeeded already. GitLab lists the pipelines of a merge request with the ones of its source branch, and they count as pipelines of that branch here as well. `--sha <sha>` watches that commit instead of the newest one of the ref, and makes `--wait` wait for a pipeline of it - right after a push the newest pipeline is still the one of the commit before. A commit that starts no pipeline is not waited for: GitLab is asked with a dry run of its CI lint (GitLab 16.5 or newer), which applies the config of the commit wherever the project keeps it, its includes and its rules to a push to the ref, and an open merge request of the branch is waited for when only that would run. GitHub has nothing to ask, so the `on` of the workflows of the commit is read (with [yq](https://github.com/mikefarah/yq)) against the ref, the open pull requests of the branch and a commit message that skips CI. Whatever cannot be told is waited for: without an answer from GitLab only a commit without `.gitlab-ci.yml` is not, without `yq` only one without workflows. While waiting, the commit is asked for every second. `--quiet` leaves out the notes on why nothing is shown or waited for, for a script that runs `git-pipe` after output of its own.

The ref, the source, the status and the user of a pipeline are columns of the list, so filtering by them is on the screen already. `--grep` and `--var` are not - they drop pipelines with nothing saying why the list is as short as it is - so the footer leads with them when they are used, followed by whether `tab` currently narrows the list down to what is running.
```bash
git-pipe status [-r <project>] [--ref <ref>] [--tags <N>|--no-tags] [-q <query>] [-w <seconds>] \
                [--wait [<seconds>]] [--exit-on-success] [--sha <sha>] [--quiet] [-p] [-o txt|json]
git-pipe -j <pipeline> [-r <project>] [-w <seconds>] [--exit-on-success] [-p] [-o txt|json]
git-pipe search [-r <project>] [--ref <ref>|--all-refs] [--tags <N>|--no-tags] \
                [--var <NAME[=VALUE]>] [--grep <pattern>] \
                [--source <source>] [-s <status>|--failed|--succeeded|--aborted|...] \
                [-n <limit>] [-a] [-q <query>] [-w <seconds>] [-p] [-o txt|json]
```

### git-pr
Symlink to [git-mr](#git-mr), which handles GitHub pull requests and GitLab
merge requests alike.
```bash
git-pr [OPTIONS] [<project>|<url>]
```

### git-pull
Run `git pull`, and offer to pull the submodules along with it.
```bash
git-pull [<git pull options>] [<repository> [<refspec>...]]
```
Every argument is handed to `git pull` as it is. When the repository has
initialized submodules, pulling them too is offered (default yes) and done with
`--recurse-submodules`. Submodules that were never initialized are left out, as
`git pull --recurse-submodules` does not clone them. The question is skipped
when the command line already says `--recurse-submodules` or
`--no-recurse-submodules`, or `submodule.recurse` is configured.

### git-push
Push current or named branch; optional push-only or force-with-lease.
```bash
git-push [-p|--push-only] [-F|--force-with-lease] [--force-with-lease-yes] [<branch>]
```
When the pushed branch is the checked out one, is not the default branch and has
no open merge request or pull request, creating one is offered (default yes) and
handed over to [git-mr](#git-mr) `--create`. `--force-with-lease-yes` is for a
caller that has settled the question already, such as
[git-rebase](#git-rebase) `--push`: it skips the question about the push and
nothing else, so the request is still offered, and a tree with changes in it is
refused rather than committed unasked. The "To create a merge request"
hint GitLab and GitHub answer such a push with settles the question for free;
without it the provider is asked. After a push that went through, the pipeline
of the pushed commit opens in [git-pipe](#git-pipe), which ends on its own once
it succeeded; a failed pipeline keeps it open to look into and retry.

### git-rebase
Replay the commits of the current branch on top of another branch, or pick up a
rebase that stopped. Only the current branch is moved, the base it is replayed
on top of stays where it is.
```bash
git-rebase [-i|--interactive] [--fetch|--no-fetch] [--autostash|--no-autostash] [-p|--push] [-P|--no-push] [-y|--yes] [BRANCH]
```
The state of a running rebase is read before anything else, so the same command
starts one and finishes one. At every stop the branch, the commit it is going
onto, how far it got and the conflicting paths are shown, and a `prompt-select`
menu offers continue, skip or abort, so the step a stopped rebase wants is never
guessed. Skipping asks again, because `git rebase --skip` discards the working
tree changes of the commit it drops.

Continuing with conflicts in the index hands them to [git-add](#git-add) (asked,
default yes) and goes on once the index has no unmerged paths left. git-add
reports how its picker was left and not whether anything was resolved, so the
index is what decides; when conflicts remain the rebase is left in progress and
running `git-rebase` again picks it up where it stopped. A resolution that took
one side wholesale leaves nothing to commit, which the apply backend has to be
told to skip and the merge backend drops by itself.

Without `BRANCH` the base is asked for, defaulting to the remote-tracking branch
of the default branch reported by [git-default](#git-default) - after a fetch
that is the ref that moved, a local branch of the same name may be an old copy or
missing altogether. Fetching it is offered (default yes) and fast-forwards a
local base, falling back to its remote-tracking ref when the two have diverged;
skipping the fetch reports how far a stale base is behind. Local changes are
carried through the rebase with `--autostash` after asking, counting tracked
changes only, since untracked files are left alone by both the stash and the
rebase.

A finished rebase names the commit to `git reset --hard` back to, says how far
the branch now is ahead of and behind its remote, and hands the force push it
needs to [git-push](#git-push) `-F`, which asks the one question about it.
`-p/--push` answers that question in advance. The handover is skipped while the
working tree has changes, because git-push commits what it finds before pushing,
and for a branch that was never pushed, which needs no force.

### git-reset-all
Reset and clean all tracked and untracked changes (with confirm).
```bash
git-reset-all
```

### git-rm-branches
Delete all local branches except the default branch. Branches that a worktree
has checked out are kept, the current one included.
```bash
git-rm-branches [-f|--force]
```

### git-search
Search GitLab and/or GitHub for a query.
```bash
git-search <query> [--gitlab|--github]
```

### git-stash
Interactive stash picker: apply, pop, drop or branch off stashes, and stash the
changes of the working tree.

Without arguments a menu asks whether to stash now or to list the stashes. It
starts on `Stash now` when there are no stashes yet, otherwise on `List`. Stash
now asks for a message, which may stay empty for git's own one, and whether to
include untracked files, when there are some. Esc in the list or in a question
goes back to the menu, ctrl-c ends it. `-l` or `-q` open the list directly.

The stashes are listed newest on top, by their message, or by their `stash@{N}`
when they have none, with their age and the branch each was made on, and the preview shows the stash under the cursor as a diff, untracked
files included. The keys act on the stash itself, not on its `stash@{N}`, so a
stash dropped above it never makes a key hit the wrong one.

Every key but `enter` acts inside the picker and reloads the list: `alt-a`
applies (restores the changes and keeps the stash), `alt-p` pops (restores the
changes and deletes the stash once they applied cleanly), `alt-d` drops (deletes
the stash and its changes) once confirmed and `alt-b` asks for a branch to create
from the commit the stash was made on, pops it there. Questions name a stash by
its message, or by its `stash@{N}` when it was saved without one.
`alt-s` and `alt-u` ask for a message and stash the tracked changes, or the
untracked files with them. `alt-v` opens the files the stash changed one by one
in vimdiff, against the commit it was made on, and comes back to the picker; the
untracked files of a stash are left out there, the preview shows them. A refused action, such as an apply that conflicts with the
working tree, is reported above the header until the next key press. A
conflict is named there with its files, and stays on the footer in red for as
long as there are unmerged files; git keeps the stash then, so it can be dropped
once the conflicts are resolved. `enter`
offers the same actions in a menu, `esc` goes back to the list from there.

`<stash>` is an index (`0`), a ref (`stash@{0}`) or the commit of a stash.
```bash
git-stash [-l] [-p] [-q <query>]
git-stash [-a <stash>] [-P <stash>] [-d <stash>] [-S <stash>] [-b <stash> <branch>]
git-stash -s [-m <message>] [-u] [-k] [--staged] [-- <path>...]
```

### git-tag
Create, delete, or recreate a git tag. `git-tag` first compares local and
remote tags without changing anything. If they differ, it lists the tags
to add, update, and prune. Press Enter to apply the list or `n` to continue
with your local tags. `--yes` applies the list without asking.

**Pruning includes unpublished local tags.** A tag is pruned only if
it is missing from every remote included in `git fetch --all`. Remotes
excluded by `skipFetchAll` or `skipDefaultUpdate` do not count.
When remotes disagree, `origin` takes priority.

Before tagging the current branch, `git-tag` checks whether it contains
all commits from its upstream.
If the branch has no upstream, it checks the same branch on `origin`.
For an excluded upstream, the check uses its last fetched tip if available.
When the branch is behind, press Enter to pull first or answer `n` to tag
the current commit. The pull leaves tags alone. `--yes` pulls without asking.
A failed pull stops the command before it creates or replaces the requested tag.

After pushing a tag, [git-pipe](#git-pipe) opens the pipeline it triggered.
It closes on success and stays open on failure so you can investigate and retry.
```bash
git-tag [<tag>] [-d] [-r] [-y]
```

### git-track-branches
Fetch and prune remote references, pull, then track remote branches updated
within the last 30 days. Use `--max-age 0` for all branches.

If the current branch's upstream disappeared, fast-forward the default
branch in its [worktree](#git-checkout). With the [Bash integration](#install),
the shell follows it there. Existing linked worktrees stay intact.
`--clear` removes local branches whose upstream is gone only if they are
merged into the updated branch and free in every worktree.
```bash
git-track-branches [-C|--clear] [-a|--max-age DAYS]
```

### git-worktree
Manage mirrored git worktrees under `$WORKSPACE_WORKTREE`, alongside any other
worktrees of the repository.
```bash
git-worktree [add|list|go|delete|move-to-main|interactive] [-b <branch>] [--isolate] [-B <base>] [-c] [--fetch|--no-fetch] [-w <dir>]
```
Only `add` is bound to `$WORKSPACE_WORKTREE`. The repository is resolved through
git from any of its worktrees, so `list`, `go`, `delete` and `move-to-main` also
see worktrees that live elsewhere (another tool's, under `/tmp` or inside the
repository) and run from inside them; the main tree only has to be under
`$WORKSPACE`, or else under `$HOME`.

`add` mirrors the path of the main tree: a repository under `$WORKSPACE` gets its
worktrees at `$WORKSPACE_WORKTREE/<path under $WORKSPACE>/<branch>`, one elsewhere
in `$HOME` at `$WORKSPACE_WORKTREE/home.dir/<path under $HOME>/<branch>`, so
`~/Downloads/chisel/chisel-scan` has them below
`$WORKSPACE_WORKTREE/home.dir/Downloads/chisel/chisel-scan`. A main tree outside
both, inside `$WORKSPACE_WORKTREE`, or below `$WORKSPACE/home.dir`, whose mirror
would be the one of `$HOME`, is refused.

`list` prints every worktree the resolved repository registers, the main tree
first, and works the same from any of them. A worktree whose directory is gone is
marked `(prunable)`. It also looks at the branch directories in the repository's
mirrored directory: one that belongs to the repository but is no longer
registered as a worktree is listed as `(unregistered)`, while directories that
hold no worktree at all are ignored silently.

`go` prints the path of an existing worktree, so `cd "$(git-worktree go)"` changes
into it; without `-b/--branch` a `prompt-select` menu lists the other worktrees of
the repository, including the main tree, and names the path of each one outside
`$WORKSPACE_WORKTREE`.

`delete` removes the worktree that has `-b/--branch` checked out, wherever it
lives. Without it, the linked worktree the command runs in is removed, and from
the main tree a `prompt-select` menu offers the other worktrees, prunable ones
included. For `go` and `delete`, `-b/--branch` completes the branches that
already have a worktree instead of every local branch.

When the main tree has the branch checked out, `add` asks whether to switch the
main tree to the default branch and continue (default yes). It refuses the branch
and prints where it is checked out when another worktree has it, when it is the
default branch, when the main tree has uncommitted changes or a git operation in
progress, when another worktree has the default branch, with `--create`, or
without a terminal.

Use `--isolate` for a writable copy of an existing local branch, even when
another worktree has it checked out.

```bash
git-worktree add --isolate -b main
git-worktree go --isolate -b main
git-worktree list --isolate
git-worktree delete --isolate -b main
```

Each isolated worktree is a separate clone of the local branch at its
committed tip. It has its own files, refs, configuration and object store,
so it costs extra disk space. Creation works offline. Repeating `add` reuses
the clone, preserving local work even if the source branch has moved.
Run `git pull` inside the clone to update it. Its `origin` tracks the source
branch's configured upstream, or the branch in the local repository when it
has no upstream. The push URL is disabled to prevent accidental pushes.

Clones live under `.isolated` in the repository's mirror. For the branch
`topic/part` in `$WORKSPACE/team/app`, both worktrees can coexist.

- Regular worktree at `$WORKSPACE_WORKTREE/team/app/topic/part`
- Isolated clone at `$WORKSPACE_WORKTREE/team/app/.isolated/topic%2Fpart`

Clone paths encode `%` as `%25` and `/` as `%2F` so each branch gets a
distinct directory. Omit `--create`, `--base` and fetch options when using
`--isolate`.

`list` and the pickers label clones `(isolated)`. Use `--isolate` to show
only clones and to make interactive adds isolated. With `-b`, `go` and
`delete` select the regular worktree unless given `--isolate`. From inside a
clone, `delete` alone removes that clone. It refuses uncommitted changes,
extra local refs, local commits, a branch switch or additional worktrees.
As with regular worktrees, deletion removes ignored files such as build
output. Use `move-to-main` to transfer uncommitted changes to a clean main tree.

Without a command `git-worktree` asks in a `prompt-select` menu whether to add a
worktree or to list them in the `interactive` picker. `-b`, `-B`, `--fetch` and
`--no-fetch` are then only the defaults the questions of the add offer, and the
menu starts on the add when one of them is given or when the main tree is the
only worktree of the repository; `add` itself takes them as they are. Esc in the picker or in a question of the add goes back to the menu,
ctrl-c ends the run, and Tab completes the branches the questions ask for.
`interactive` opens an `fzf-with-header` picker over every worktree of the
repository, the main tree on top, listing branch (cyan), state (colored by kind) and
path (the color of `COLOR_TABLE_COLUMN_4` in `~/.colorrc`). The worktree the picker was started from has its branch marked with a
green `*`, like the current branch in `git branch`. The state names the
uncommitted changes as `git-add` does (conflict, unstaged, untracked, staged), or
prunable or unregistered, and a green `clean` when there is nothing. The path of a mirrored worktree starts at the
repository name (e.g. `hutbot/feat/x`), the main tree under `WORKSPACE` is the
repository name alone, any other path is shown in full, while the preview names path,
branch, upstream, HEAD, state and changes, followed by the changed files and the
recent commits. `enter` offers in a menu what fits the worktree under the
cursor: going to it, which prints its path, moving its uncommitted changes to
the main tree, or deleting it, with those changes only once that was confirmed;
esc there returns to the list. `alt-a` asks for a branch on the terminal (the
search typed so far is the default, else `-b`), adds its worktree and prints
that path, so a wrapper like
`gw() { local d; d="$(git-worktree "$@")" && [ -d "${d}" ] && cd "${d}"; }`
changes into it. `alt-d` and `alt-m` delete and move right from the list, each
after a confirmation that names the worktree the same way, cut short with an
ellipsis when it does not fit the input line, and the list stays open; leaving it after deleting the
worktree the shell is in prints the main tree instead.

When `add` has to create the branch, the start point is taken from `-B/--base`
(asked interactively when omitted, defaulting to the default remote branch) and
the base can be fetched beforehand (asked interactively when neither `--fetch`
nor `--no-fetch` is given).
`add -c/--create` creates a missing branch without any question: from
`-B/--base`, else from the default remote branch, and the base is fetched unless
`--no-fetch` is given. An existing branch is added as it is. `--create` is only
accepted by `add`.

### gitlab-move-ldap-sync
Move LDAP group links from a GitLab group down to its subgroups, so that the
members they bring in are no longer inherited by every subgroup of the parent.
For each `--cn` the link is read from `<group>` (the access level and the
member role are taken from there), added to every subgroup that is neither
excluded nor already linked, and with `--remove-from-parent` deleted from
`<group>` afterwards. Nothing is changed without `--apply`.
```bash
gitlab-move-ldap-sync <group> --cn <CN> [--cn <CN> ...] [--exclude <name>] \
                      [--provider <id>] [--apply] [--remove-from-parent] \
                      [--share-projects <group>] [--force-sync|--no-sync] \
                      [--watch] [--watch-interval <sec>] [--watch-timeout <sec>]
```
Requires `glab` and `jq`, and an account that may administer the LDAP group
links of the groups involved.

All requested links are resolved on the parent before anything is written, and
an `--exclude` naming neither an existing subgroup nor an existing direct
project is an error rather than a silently included group. A CN that is already
gone from the parent but present on every target counts as moved and is skipped,
so a re-run after a partial run is safe. A subgroup that already has the link keeps it untouched, and a
differing access level there is reported instead of overwritten.

Two effects worth knowing before `--apply`: a group that receives its first
LDAP link becomes LDAP-managed, which means its owners can no longer add or
remove members by hand and members not matched by any link are dropped at the
next sync — the script prints the current direct members of such a group.
Removing a link from the parent likewise drops the members it brought in, so
run the move first, wait for the sync, verify the subgroups, and only then
repeat with `--remove-from-parent`.

Every group that was changed is synced with `POST /groups/:id/ldap_sync`
unless `--no-sync` is given. The sync is asynchronous; the script prints the
command to check the resulting member counts afterwards.

The projects that sit **directly** in `<group>` are the part of the tree the
move leaves behind: GitLab has no LDAP group links on projects, so they cannot
take the link over from their parent and lose its members once it is gone. Every
run lists them with a warning for that reason. `--share-projects <group>` gives
them the members anyway, by sharing each of them with a group that already
carries the same link(s) — create that group once, link the CNs there, and the
script checks it really has them before it shares anything. Projects that are
already shared with it are left alone, a share with a different access level is
reported instead of overwritten, and `--exclude` skips a project just as it skips
a subgroup. The share is capped at one access level, so the highest of the moved
links is used; a member still only gets what their own link grants. Projects
inside the subgroups need nothing — they inherit from the subgroup that now has
the link.

`--force-sync` syncs `<group>` and every target subgroup instead, whether they
were changed or not, and refuses to be combined with `--no-sync`. That is how a
sync is caught up on: a re-run finds the links already in place, changes
nothing and would therefore sync nothing.

`--watch` follows what the syncs do. GitLab exposes no state of a running LDAP
sync, so the membership itself is the progress: the members of every synced
group are read once before the syncs are triggered, and every poll afterwards
prints the users that appeared and disappeared since the poll before, with
their access level, not just a count.

```
watch  10s asylum/charts +m.mustermann:20 +e.beispiel:20
watch  20s asylum -m.mustermann:20 -e.beispiel:20
watch  40s settled, no change any more
```

A group counts as done once two polls in a row come back unchanged, and the run
ends when every group is done or `--watch-timeout` (default 300 seconds) is
reached; `--watch-interval` (default 10 seconds) is the time between two polls.
With `--no-sync` the watch still works and follows `<group>` and every target,
which is useful when the sync was started somewhere else.

No single failure stops the run: a group that cannot be linked, unlinked or
synced is reported and the remaining groups are still worked on. At the end
every failed call is listed again as the command that repeats it, and the
script exits with status 1. Re-running the script adds the links that are
still missing; for a sync that failed on its own, use `--force-sync` or the
printed command.

### go-lint
Run `golangci-lint` with the `modernize` linter enabled. Extra arguments are
passed to `golangci-lint run`.
```bash
go-lint [<golangci-lint run args>...]
```
Requires `golangci-lint` (v2).
