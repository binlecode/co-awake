#!/bin/bash
# Fixture tests for .githooks/pre-push — real `git push` into throwaway bare repos, no mocks.
# Run from anywhere:  tests/test-pre-push-hook.sh   (exits 0 only if every case passes)
# Also runs inside tests/qa.sh --core (§2d).
#
# Every case pushes with `-c core.hooksPath=<this repo>/.githooks`, so the hook under test is the
# checked-out file. A green case asserts the push exited 0 AND the remote ref moved to the pushed
# commit; a red case asserts the push failed with the hook's own message AND the remote kept its old
# refs (the refusal is proven by the remote, not just by the exit code). Fixture seeding pushes run
# without the hook. User/system git config is shut out so a global hooksPath, signing or push
# default cannot leak in; every repo-local GIT_* variable (GIT_DIR, GIT_OBJECT_DIRECTORY, ...) is unset
# first so no object or ref can be written outside the fixture, and every `git init` uses an empty
# template dir so host templates cannot inject hooks. Any fixture setup step that fails aborts the run.
# Everything lives in one mktemp dir under tmp/, removed on EXIT.
set -u
LOCAL_VARS=$(git rev-parse --local-env-vars) && [ -n "$LOCAL_VARS" ] \
  || { echo "  FAIL git rev-parse --local-env-vars"; exit 1; }
unset $LOCAL_VARS
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR GIT_TEMPLATE_DIR
cd "$(dirname "$0")/.." || { echo "  FAIL cd repo root"; exit 1; }

HOOKS="$PWD/.githooks"
[ -x "$HOOKS/pre-push" ] || { echo "  FAIL $HOOKS/pre-push missing or not executable"; exit 1; }
mkdir -p tmp
T=$(mktemp -d "$PWD/tmp/pre-push-hook.XXXXXX") || { echo "  FAIL mktemp"; exit 1; }
trap 'rm -rf "$T"' EXIT
TMPL="$T/empty-template"; mkdir "$TMPL" || { echo "  FAIL mkdir $TMPL"; exit 1; }

export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export GIT_AUTHOR_NAME=qa GIT_AUTHOR_EMAIL=qa@example.invalid
export GIT_COMMITTER_NAME=qa GIT_COMMITTER_EMAIL=qa@example.invalid

pass=0; fail=0
OUT="$T/push.out"

die(){ echo "  FAIL fixture setup: $*" >&2; exit 1; }
# s <cmd...>: a fixture setup step in the work clone; any failure aborts the whole run.
s(){ git -C "$W" "$@" || die "git $*"; }
ginit(){ git init -q --template="$TMPL" "$@" || die "git init $*"; }

g(){ git -C "$W" "$@"; }
# The SHA a ref holds in a bare repo, or empty.
rref(){ git --git-dir="$1" rev-parse -q --verify "$2" 2>/dev/null; }
# A real push through the hook under test; output kept in $OUT, exit code returned.
hookpush(){ git -C "$W" -c core.hooksPath="$HOOKS" push --no-follow-tags "$@" >"$OUT" 2>&1; }

ok(){ if [ "$2" = 1 ]; then echo "  PASS [$1]"; pass=$((pass+1))
      else echo "  FAIL [$1] $3"; sed 's/^/      | /' "$OUT"; fail=$((fail+1)); fi; }

# green <case> <rc> <bare> <want-main>: push succeeded and remote main moved to <want-main>.
green(){ got=$(rref "$3" refs/heads/main)
  ok "$1" "$([ "$2" = 0 ] && [ "$got" = "$4" ] && echo 1 || echo 0)" "want rc=0 main=$4, got rc=$2 main=$got"; }
# red <case> <rc> <bare> <old-main> <message>: push refused by the hook with <message>, remote main untouched.
red(){ got=$(rref "$3" refs/heads/main)
  ok "$1" "$([ "$2" != 0 ] && [ "$got" = "$4" ] && grep -q '^pre-push: ' "$OUT" && grep -qF "$5" "$OUT" && echo 1 || echo 0)" \
     "want refusal '$5' and main=$4, got rc=$2 main=$got"; }

# fresh <name>: work clone W at BASE (VERSION 1.0.0) and bare remote R (origin) holding main=BASE.
fresh(){ D="$T/$1"; W="$D/work"; R="$D/remote.git"
  ginit --bare "$R"; ginit -b main "$W"
  printf '1.0.0\n' >"$W/VERSION"; printf 'a\n' >"$W/notes"
  s add VERSION notes; s commit -q -m base; BASE=$(s rev-parse HEAD) || die "rev-parse BASE"
  s remote add origin "$R"; s push -q "$R" main:refs/heads/main; }
# bump: commit VERSION 1.1.0 on top; NEW = that commit.
bump(){ printf '1.1.0\n' >"$W/VERSION"; s commit -q -am bump; NEW=$(s rev-parse HEAD) || die "rev-parse NEW"; }

echo "  hook: $HOOKS/pre-push"

# 1. VERSION unchanged -> green
fresh c1; printf 'b\n' >"$W/notes"; s commit -q -am notes; NEW=$(s rev-parse HEAD) || die "rev-parse NEW"
[ "$NEW" != "$BASE" ] || die "case 1 commit did not advance main past BASE"
hookpush origin "$NEW:refs/heads/main"; green "1 unchanged VERSION pushes" $? "$R" "$NEW"

# 2. VERSION bumped, v1.1.0 nowhere -> red
fresh c2; bump
hookpush origin "$NEW:refs/heads/main"; red "2 bump without tag refused" $? "$R" "$BASE" "v1.1.0 is neither in this push nor on"

# 3. VERSION bumped, v1.1.0 in the same push at the same commit -> green
fresh c3; bump; s tag v1.1.0 "$NEW"
hookpush --atomic origin "$NEW:refs/heads/main" refs/tags/v1.1.0:refs/tags/v1.1.0; rc=$?
green "3 bump with tag in same push" $rc "$R" "$NEW"
ok "3 tag landed at the pushed main" "$([ "$(rref "$R" refs/tags/v1.1.0)" = "$NEW" ] && echo 1 || echo 0)" "tag=$(rref "$R" refs/tags/v1.1.0)"

# 4. VERSION bumped, v1.1.0 in the push but on an older commit -> red, tag not pushed either
fresh c4; bump; s tag v1.1.0 "$BASE"
hookpush --atomic origin "$NEW:refs/heads/main" refs/tags/v1.1.0:refs/tags/v1.1.0; rc=$?
red "4 tag on older commit refused" $rc "$R" "$BASE" "v1.1.0 in this push points at $BASE"
ok "4 misplaced tag not on remote" "$([ -z "$(rref "$R" refs/tags/v1.1.0)" ] && echo 1 || echo 0)" "tag=$(rref "$R" refs/tags/v1.1.0)"

# 5. VERSION bumped, annotated v1.1.0 already on the remote at the same commit -> green (peeled ^{})
fresh c5; bump; s tag -a v1.1.0 -m release "$NEW"; s push -q "$R" refs/tags/v1.1.0
hookpush origin "$NEW:refs/heads/main"; green "5 tag already on remote" $? "$R" "$NEW"

# 6. VERSION bumped, v1.1.0 on the remote but deleted in the same push -> red, tag survives
fresh c6; bump; s tag v1.1.0 "$NEW"; s push -q "$R" refs/tags/v1.1.0
hookpush --atomic origin "$NEW:refs/heads/main" :refs/tags/v1.1.0; rc=$?
red "6 tag deleted in same push refused" $rc "$R" "$BASE" "deletes v1.1.0 in the same push"
ok "6 remote tag survives" "$([ "$(rref "$R" refs/tags/v1.1.0)" = "$NEW" ] && echo 1 || echo 0)" "tag=$(rref "$R" refs/tags/v1.1.0)"

# 7. origin fetches from R (has the tag) but pushes to P (lacks it) -> red, P untouched
fresh c7; P="$D/push.git"; ginit --bare "$P"; s push -q "$P" main:refs/heads/main
s config remote.origin.pushurl "$P"; bump; s tag v1.1.0 "$NEW"; s push -q "$R" refs/tags/v1.1.0
hookpush origin "$NEW:refs/heads/main"; red "7 tag only on fetch url refused" $? "$P" "$BASE" "v1.1.0 is neither in this push nor on $P"

# 8. origin fetches from R (lacks the tag) and pushes to P (has it) -> green on P
fresh c8; P="$D/push.git"; ginit --bare "$P"; s push -q "$P" main:refs/heads/main
s config remote.origin.pushurl "$P"; bump; s tag v1.1.0 "$NEW"; s push -q "$P" refs/tags/v1.1.0
hookpush origin "$NEW:refs/heads/main"; green "8 tag on push url passes" $? "$P" "$NEW"

# 9. a local `git replace` makes the bump commit read VERSION 1.0.0 -> still judged as 1.1.0, red
fresh c9; bump
FAKE=$(s commit-tree "$BASE^{tree}" -p "$BASE" -m forged) || die "commit-tree forged"; s replace "$NEW" "$FAKE"
ok "9 fixture: replace hides the bump" "$([ "$(g show "$NEW:VERSION")" = 1.0.0 ] && echo 1 || echo 0)" "VERSION via replace=$(g show "$NEW:VERSION")"
hookpush origin "$NEW:refs/heads/main"; red "9 replace-forged VERSION refused" $? "$R" "$BASE" "VERSION is 1.1.0 on main ($NEW) but v1.1.0 is neither"

echo "  pre-push hook: passes=$pass fails=$fail"
[ "$fail" = 0 ]
