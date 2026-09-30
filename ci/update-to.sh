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
git rebase "refs/tags/$VER^{commit}"

cat <<EOF

Rebased 'windows' onto upstream $VER.
Next steps:
  1. ci/build.sh && ci/test.sh          # local sanity build
  2. git push --force-with-lease origin windows
  3. gh workflow run build-release.yml -f version=$VER -f publish=true
     (or run it from the Actions tab)
EOF
