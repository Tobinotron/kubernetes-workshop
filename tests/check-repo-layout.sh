#!/usr/bin/env bash
# Checks the repo layout: the public part (what students clone) contains no instructor
# material, every relative Markdown link resolves, and the handouts work for both ways
# of learning (workshop access file / your own kind cluster). Needs no cluster.
#   bash tests/check-repo-layout.sh
set -u
. "$(dirname "$0")/lib.sh"
cd "$REPO"

HANDOUTS=(labs/lab[1-5]-*.md)

# Relative link targets of a Markdown file, one per line (anchors and URLs dropped).
links() {
  grep -oE '\]\([^)]+\)' "$1" | sed -E 's/^\]\(//; s/\)$//; s/#.*$//' \
    | grep -vE '^(https?:|mailto:|$)' || true
}

# Prints each broken link as "file -> target"; exit status 1 if any.
broken_links() {
  local bad=0 f t
  for f in "$@"; do
    while IFS= read -r t; do
      [ -n "$t" ] || continue
      if [ ! -e "$(dirname "$f")/$t" ]; then echo "$f -> $t"; bad=1; fi
    done < <(links "$f")
  done
  return $bad
}

# Prints each link that points into instructor/; exit status 1 if any.
links_into_instructor() {
  local bad=0 f t
  for f in "$@"; do
    while IFS= read -r t; do
      case "$(cd "$(dirname "$f")" && pwd)/$t" in
        "$REPO/instructor"/*|"$REPO/instructor") echo "$f -> $t"; bad=1 ;;
      esac
    done < <(links "$f")
  done
  return $bad
}

# Lines inside fenced code blocks that would break in zsh: a "#" comment.
code_comments() {
  awk 'FNR==1{inb=0} /^```/{inb=!inb; next} inb && (/^[[:space:]]*#/ || / # /){print FILENAME": "$0}' "$@"
}

has_code_comments() {
  local out; out="$(code_comments "$@")"
  [ -n "$out" ] && { printf '%s\n' "$out"; return 0; }
  return 1
}

PUBLIC_MD=()
while IFS= read -r f; do PUBLIC_MD+=("$f"); done < <(
  find . -name '*.md' -not -path './instructor/*' -not -path './.superpowers/*' \
    -not -path './.git/*' -not -path './node_modules/*' | sed 's|^\./||' | sort)

section "instructor material is not in the public tree"
expect_no     "no guides/"                 test -e guides
expect_no     "no docs/"                   test -e docs
expect_no     "no instructor notes"        compgen -G 'labs/instructor-notes-*'
expect_no     "no workshop plan"           compgen -G 'Kubernetes_Workshop_Plan*'
expect_yes    ".gitignore has instructor/" grep -qx 'instructor/' .gitignore
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  expect_no   "nothing private tracked"    sh -c 'git ls-files | grep -qE "^(instructor|access|backups)/"'
fi

section "files students and agents need"
expect_yes    "cheat sheet in labs/"       test -s labs/cheat-sheet.md
expect_yes    "AGENTS.md"                  test -s AGENTS.md
expect_yes    "CLAUDE.md imports it"       grep -qx '@AGENTS.md' CLAUDE.md
expect_yes    "five handouts"              test ${#HANDOUTS[@]} -eq 5
expect_yes    "workshop setup page"        test -s labs/lab0-setup.md
expect_yes    "Lab 1 links the setup"      grep -q '](lab0-setup.md)' labs/lab1-deploy-and-reconcile.md
expect_yes    "README links the setup"     grep -q '](labs/lab0-setup.md)' README.md
expect_yes    "incident handout"           test -s labs/incident-challenge.md
expect_yes    "README links the incident"  grep -q '](labs/incident-challenge.md)' README.md
expect_yes    "Lab 6 homework handout"     test -s labs/lab6-cicd-homework.md
expect_yes    "README links Lab 6"         grep -q '](labs/lab6-cicd-homework.md)' README.md
expect_no     "no workflows in public"     test -e .github/workflows
expect_yes    "AGENTS: Lab 6 rule"         grep -q 'lab6-cicd-homework' AGENTS.md
expect_yes    "Lab 6: Python versions"     grep -q 'Python 3.10 to 3.13' labs/lab6-cicd-homework.md
expect_yes    "Lab 6: NS set in workflow"  grep -q 'NS: team-01' labs/lab6-cicd-homework.md
expect_no     "Lab 6: no Lab 2 spoiler"    grep -q 'Compare Lab 2' labs/lab6-cicd-homework.md

section "links"
expect_yes    "public links resolve"       broken_links "${PUBLIC_MD[@]}"
expect_yes    "no links into instructor/"  links_into_instructor "${PUBLIC_MD[@]}"
if [ -d instructor ]; then
  INSTR_MD=()
  while IFS= read -r f; do INSTR_MD+=("$f"); done < <(
    find instructor -name '*.md' -not -path 'instructor/archive/*' | sort)
  expect_yes  "instructor links resolve"   broken_links "${INSTR_MD[@]}"
fi

section "handouts work for both ways of learning"
expect_no     "no repo-path placeholder"   grep -l '<path-to-the-workshop-repo>' "${HANDOUTS[@]}"
expect_no     "no # in handout commands"   has_code_comments "${HANDOUTS[@]}" labs/lab0-setup.md labs/lab6-cicd-homework.md labs/incident-challenge.md
for f in "${HANDOUTS[@]}"; do
  expect_yes  "self-study: ${f#labs/}"     grep -q 'On your own' "$f"
done
expect_yes    "Lab 5: back to admin"       grep -q 'unset KUBECONFIG' labs/lab5-network-and-permissions.md

# Public files (not instructor/, not this check itself) matching a pattern.
public_grep() {
  grep -rIlE --exclude-dir=instructor --exclude-dir=.superpowers --exclude-dir=access \
    --exclude-dir=backups --exclude-dir=.git --exclude=check-repo-layout.sh "$@" .
}

# README code blocks that run a destructive command together with other commands.
risky_blocks() {
  awk '/^```/{ if (inb) { if (risky && n > 1) print "README.md block ending line " NR; inb=0 }
                else { inb=1; n=0; risky=0 }; next }
       inb && NF { n++; if (/kind-down\.sh|--revoke/) risky=1 }' README.md | grep .
}

section "no spoilers or weaknesses in public files"
expect_no     "no incident fault names"    public_grep -i 'Pod remains Pending|has no backends|never becomes ready|connections time out|incident challenge repair|incident challenge "'
# The exact fault details live only in the instructor's private copy; check them when it's there.
if [ -f instructor/incident/spoiler-patterns.txt ]; then
  expect_no   "no fault details (private)" public_grep -i -f instructor/incident/spoiler-patterns.txt
fi
expect_no     "no token-persistence hint"  public_grep -i 'valid token'
expect_no     "v3 not called faulty"       grep -rqi 'faulty' k8s/
expect_no     "demo files don't answer"    grep -qiE "real isolation|anyway" k8s/lab5/demo/deployer.yaml k8s/lab5/demo/secret-reader-deployment.yaml
expect_no     "Lab 3 boxes: predict first" grep -qE 'RemoteDisconnected|EXIT 137|NODE <none>' labs/lab3-resources-and-autoscaling.md
expect_no     "README: risky cmds alone"   risky_blocks
expect_yes    "AGENTS: instructor's copy"  grep -q "instructor's copy" AGENTS.md
expect_yes    "AGENTS: tests aren't hints" grep -q 'Don.t quote `tests/`' AGENTS.md

done_ok
