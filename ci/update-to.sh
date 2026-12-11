#!/bin/bash
# ci/update-to.sh <version> — rebase the windows branch onto a new upstream
# partclone release, e.g.:  ci/update-to.sh 0.3.48
#
# Run from a Cygwin (or any git) shell inside the repo. After a clean rebase
# and a successful local build/test, push and trigger the release workflow.

set -euo pipefail
VER=${1:?usage: ci/update-to.sh <upstream-version, e.g. 0.3.48>}

git remote get-url upstream >/dev/null 2>&1 || \
	git remote add upstream https://github.com/Thomas-Tsai/partclone.git
git fetch upstream --tags

# Our "* -text" .gitattributes only comes back partway through the rebase, so
# Git for Windows' default autocrlf=true would write CRLF into files checked
# out before then (breaking Cygwin scripts). Set in repo config, not with -c,
# so it also covers `git rebase --continue` after a conflict.
git config core.autocrlf false

# ^{commit} peels upstream's occasionally-odd annotated tag objects.
TAG="refs/tags/$VER^{commit}"

# Workflows upstream added since our base come in with the rebase without a
# conflict to flag them (unlike edits to the ones we delete), and would then
# run in this repo: upstream's tag-check.yml, for one, runs on every tag push.
NEW_WORKFLOWS=$(git diff --no-renames --name-only --diff-filter=A \
	"$(git merge-base HEAD "$TAG")" "$TAG" -- .github/workflows)
warn_new_workflows() {
	[ -n "$NEW_WORKFLOWS" ] || return 0
	echo
	echo "WARNING: upstream added these workflows, which would run in this repo:"
	echo "$NEW_WORKFLOWS" | sed 's/^/  /'
	echo "git rm them in the \"ci: drop inherited upstream workflows\" commit"
	echo "(with git rebase -i and 'edit' if the rebase doesn't stop there)."
}
warn_new_workflows

git rebase "$TAG"

warn_new_workflows
cat <<EOF

Rebased 'windows' onto upstream $VER.
Next steps:
  1. ci/build.sh && ci/test.sh          # local sanity build
  2. git push --force-with-lease origin windows
  3. gh workflow run build-release.yml -f version=$VER -f publish=true
     (or run it from the Actions tab)
EOF
