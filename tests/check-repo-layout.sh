#!/usr/bin/env bash
# Checks the repo layout: the public part (what students clone) contains no instructor
# material and no student handout (it is given out in print), every relative Markdown link
# resolves, and the handout in the instructor's copy has no spoilers. Needs no cluster.
#   bash tests/check-repo-layout.sh
set -u
. "$(dirname "$0")/lib.sh"
cd "$REPO"

# The student handout: one document, edited in Word, printed for the workshop. It lives in
# the instructor's private copy, so its checks run only there. The Markdown export has the
# same text as the PDF (command boxes run together), so text checks use it.
DOC=instructor/handout/kubernetes-students
HAVE_DOC=no; [ -s "$DOC.md" ] && HAVE_DOC=yes
FAULT_NAMES='Pod remains Pending|has no backends|never becomes ready|connections time out|incident challenge repair|incident challenge "'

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

# Every part of the course appears in the handout.
handout_has_all_parts() {
  local n missing=0
  for n in 0 1 2 3 4 5 6; do
    grep -q "Kubernetes Workshop · Lab $n" "$DOC.md" || { echo "missing: Lab $n"; missing=1; }
  done
  grep -q '^Incident challenge' "$DOC.md" || { echo "missing: incident challenge"; missing=1; }
  return $missing
}

# The PDF's text matches an extended regex (case-insensitive).
pdf_grep() { pdftotext -layout "$DOC.pdf" - 2>/dev/null | grep -qiE "$@"; }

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
expect_yes    "AGENTS.md"                  test -s AGENTS.md
expect_yes    "CLAUDE.md imports it"       grep -qx '@AGENTS.md' CLAUDE.md
expect_yes    "setup PDF exists"           test -s labs/kubernetes-setup.pdf
expect_yes    "README links setup PDF"     grep -q "](labs/kubernetes-setup.pdf)" README.md
expect_no     "handout not in labs/"       compgen -G 'labs/kubernetes-students.*'
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  expect_no   "handout not tracked"        sh -c 'git ls-files | grep -q "kubernetes-students"'
fi
expect_no     "no links to the handout"    grep -q 'kubernetes-students' README.md AGENTS.md
expect_yes    "README: handout in print"   grep -q 'in print' README.md
expect_yes    "AGENTS: handout in print"   grep -q 'in print, not in this repo' AGENTS.md
expect_no     "no old handout links"       grep -qE 'labs/(lab[0-6]-|cheat-sheet|incident-challenge)' README.md AGENTS.md
expect_no     "no workflows in public"     test -e .github/workflows
expect_yes    "AGENTS: Lab 6 rule"         grep -q '\*\*Lab 6\*\* (the homework' AGENTS.md

section "links"
expect_yes    "public links resolve"       broken_links "${PUBLIC_MD[@]}"
expect_yes    "no links into instructor/"  links_into_instructor "${PUBLIC_MD[@]}"
if [ -d instructor ]; then
  INSTR_MD=()
  while IFS= read -r f; do INSTR_MD+=("$f"); done < <(
    find instructor -name '*.md' -not -path 'instructor/archive/*' | sort)
  expect_yes  "instructor links resolve"   broken_links "${INSTR_MD[@]}"
fi

if [ "$HAVE_DOC" = yes ]; then
  section "the handout (instructor's copy)"
  expect_yes  "student handout (PDF)"      test -s "$DOC.pdf"
  expect_yes  "Word source"                test -s "$DOC.docx"
  expect_yes  "handout has every part"     handout_has_all_parts
  expect_yes  "Lab 6: Python versions"     grep -q 'Python 3.10 to 3.13' "$DOC.md"
  expect_yes  "Lab 6: NS set in workflow"  grep -q 'NS: team-01' "$DOC.md"
  expect_no   "Lab 6: no Lab 2 spoiler"    grep -q 'Compare Lab 2' "$DOC.md"
  expect_no   "no repo-path placeholder"   grep -q '<path-to-the-workshop-repo>' "$DOC.md"
  expect_no   "Lab 3: predict first"       grep -qE 'RemoteDisconnected|EXIT 137|NODE <none>' "$DOC.md"
  expect_no   "handout: no fault names"    grep -qiE "$FAULT_NAMES" "$DOC.md"
  if command -v pdftotext >/dev/null; then
    expect_no "PDF: no fault names"        pdf_grep "$FAULT_NAMES"
  fi
  if [ -f instructor/incident/spoiler-patterns.txt ]; then
    expect_no "handout: no fault details"  grep -qi -f instructor/incident/spoiler-patterns.txt "$DOC.md"
    if command -v pdftotext >/dev/null; then
      expect_no "PDF: no fault details"    sh -c 'pdftotext -layout "$1" - | grep -qi -f "$2"' _ "$DOC.pdf" instructor/incident/spoiler-patterns.txt
    fi
  fi
fi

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
expect_no     "no incident fault names"    public_grep -i "$FAULT_NAMES"
# The exact fault details live only in the instructor's private copy; check them when it's there.
if [ -f instructor/incident/spoiler-patterns.txt ]; then
  expect_no   "no fault details (private)" public_grep -i -f instructor/incident/spoiler-patterns.txt
fi
expect_no     "no token-persistence hint"  public_grep -i 'valid token'
expect_no     "v3 not called faulty"       grep -rqi 'faulty' k8s/
expect_no     "demo files don't answer"    grep -qiE "real isolation|anyway" k8s/lab5/demo/deployer.yaml k8s/lab5/demo/secret-reader-deployment.yaml
expect_no     "README: risky cmds alone"   risky_blocks
expect_yes    "AGENTS: instructor's copy"  grep -q "instructor's copy" AGENTS.md
expect_yes    "AGENTS: tests aren't hints" grep -q 'Don.t quote `tests/`' AGENTS.md

done_ok
