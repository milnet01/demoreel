#!/usr/bin/env bash
# The whole CI gate for demoreel.
#
# .github/workflows/ci.yml runs this script and nothing else, so a local run and
# a GitHub run cannot drift apart. Add a check here, never in the workflow.
#
# Run it by hand any time: ./ci.sh
#
# ./ci.sh --docs runs the documentation checks only. The pre-push hook selects
# it on a documentation-only push; it is not a skip, and it is not for you to
# pass by hand to get past a red gate.
#
# ./ci.sh --finishing runs only the checks for the finishing commands (edit,
# trim, caption, join, card, motion, poster, thumbnail, sheet), which need no display and take
# seconds. The full gate runs the same checks, from the same function.
# ./ci.sh --finishing fin_s60 runs only the finishing check named fin_s60.
#
# ./ci.sh --step "TITLE" runs one step by its title or a unique part of it.
#
# ./ci.sh --release-chain runs only the checks of tab completion and the release
# chain, against stand-ins and scratch repositories. The full gate runs them too.
#
# ./ci.sh --perf measures what each command costs against docs/perf-baseline.tsv,
# by hand before a release. The gate does not run it.
#
# ./ci.sh --obs-check checks each published OBS target and counts it in the queue.
set -euo pipefail
unset CDPATH
cd "$(dirname "$0")"
# Where this script is, from here: a relative $0 such as demoreel/ci.sh names
# nothing once the line above has moved into its folder.
gate_self=$PWD/${0##*/}
# git exports GIT_DIR to a pre-push hook run from a linked worktree (measured
# 2026-10-31). Left set, every git call below would read that worktree's HEAD
# and index, whichever commit this script was checked out at to be gated.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
# The push hook's timer names a file in ANTS_GATE_STEPS; step_end writes each
# step's seconds and name there, so the hook's history knows our steps by name
# (~/.claude/tools/ci-gate-time.py's header holds the format). Taken out of the
# environment so a ci.sh this one starts writes nothing to it.
gate_steps_file=${ANTS_GATE_STEPS:-}
unset ANTS_GATE_STEPS
# Under this machine's job queue, `quiet-machine queue` shows how many of a
# run's tasks are done. A ci.sh this one starts, or the program missing: nothing.
gate_counts=false gate_total=0 gate_done=0 count_waves=false
if [ -z "${DEMOREEL_GATE_COUNTED:-}" ] && command -v quiet-machine >/dev/null; then gate_counts=true; fi
export DEMOREEL_GATE_COUNTED=1
tasks() { ! $gate_counts || quiet-machine tasks "$1" >/dev/null 2>&1 || true; }
# The total is read from the script, so a new step needs no number changed.
tasks_in() {  # the script's text on stdin -> its steps and finishing checks
    # Printed only where git or ssh-keygen is missing, in place of other steps.
    grep -E '^ *(if sound_|fin_)?step "[^$]' | grep -vc "the release chain's scratch repositories"
}

# Several steps stand a root-owned file or link in for another user's. Run as
# root those are the caller's own, so the guards let them through and a step
# would write over a system file. Nothing runs this as root: GitHub's runner and
# the parity image are ordinary users, and --packages' containers run no ci.sh.
if [ "$(id -u)" -eq 0 ]; then
    echo "ci.sh will not run as root: its steps would write over system files." >&2
    exit 2
fi

# A mode this script does not dispatch on would fall through to the full gate,
# recordings included (DEMO-0369). The list is read from the dispatch lines
# themselves, so a new mode needs no second place.
if [ -n "${1:-}" ]; then
    # shellcheck disable=SC2016  # the pattern matches the text ${1:-}, unexpanded
    mapfile -t modes < <(grep -o '"\${1:-}" = "--[a-z-]*"' "$gate_self" | grep -o -- '--[a-z-]*' | sort -u)
    if ! grep -qxF -- "$1" < <(printf '%s\n' "${modes[@]}"); then
        { echo "ci.sh has no mode \"$1\". Run ./ci.sh alone for the full gate, or one of:"
          printf '  %s\n' "${modes[@]}"; } >&2
        exit 2
    fi
fi
# A broken refusal must fail the probe before it can start another gate.
if [ "${DEMOREEL_MODE_PROBE:-}" = 1 ]; then
    echo "an unknown mode reached the gate" >&2
    exit 1
fi

# Every step below matches demoreel's English messages, so every step runs in
# English whatever the developer's locale (docs/specs/DEMO-0060 § 4.8). A step
# that tests a translation removes this for its own runs, with `env -u LC_ALL`.
export LC_ALL=C
unset LANGUAGE
# Many steps rest on Python's assert, which this would remove.
unset PYTHONOPTIMIZE
# Steps paste these two paths into shell commands and small scripts, so anything
# but plain characters is a false failure, or runs as code.
for gate_path in "${TMPDIR:-/tmp}" "$(command -v ffmpeg || true)"; do
    case $gate_path in
        *[!A-Za-z0-9_./-]*)
            echo "ci.sh needs TMPDIR and ffmpeg's path in plain characters, not: $gate_path" >&2
            exit 2 ;;
    esac
done

# The translation template: every message demoreel can show, extracted from
# the source with ast (DEMO-0060 § 4.8). The first argument of each tr() and
# tr_help() call, the first two of each trn(), every entry of ARGPARSE_MESSAGES,
# and each comment in EXAMPLES and RECORD_EXAMPLES (read with tr_listed). An
# argument that is not a string literal fails: a message the extractor cannot
# see is one no catalog can carry. A message argparse formats again with `%`
# says so in an extracted comment, which the catalog checks read. A
# `# translators:` comment on the lines just above a call is extracted beside
# its message (DEMO-0167); one anywhere else fails, rather than being lost.
pot_text() {
    python3 - <<'POTPY'
import ast, pathlib, re, sys
source = pathlib.Path("demoreel").read_text(encoding="utf-8")
tree = ast.parse(source)
lines = source.splitlines()
found, bad, used = {}, [], set()
def add(line, msgid, plural, formatted, note=None):
    key = (msgid, plural)
    first, was, had = found.get(key, (line, False, None))
    found[key] = (min(first, line), was or formatted, had or note)
def note_above(lineno):
    """The `# translators:` comment directly above line `lineno`, if any."""
    at, block = lineno - 2, []
    while at >= 0 and lines[at].strip().startswith("#"):
        block.insert(0, lines[at].strip().lstrip("#").strip())
        at -= 1
    if block and block[0].startswith("translators:"):
        used.add(at + 2)
        return " ".join(block)
for node in ast.walk(tree):
    names = {t.id for t in getattr(node, "targets", []) if isinstance(t, ast.Name)}
    if isinstance(node, ast.Assign) and names & {"ARGPARSE_MESSAGES", "EXAMPLES",
                                                 "RECORD_EXAMPLES"}:
        for item in node.value.elts:
            item = item.elts[0] if isinstance(item, ast.Tuple) else item
            if not (isinstance(item, ast.Constant) and isinstance(item.value, str)):
                bad.append(item.lineno)
                continue
            add(item.lineno, item.value, None, True)
    if not (isinstance(node, ast.Call) and isinstance(node.func, ast.Name)
            and node.func.id in ("tr", "trn", "tr_help")):
        continue
    wanted = 2 if node.func.id == "trn" else 1
    args = node.args[:wanted]
    if len(args) < wanted or not all(isinstance(a, ast.Constant) and isinstance(a.value, str)
                                     for a in args):
        bad.append(node.lineno)
        continue
    add(node.lineno, args[0].value, args[1].value if wanted == 2 else None,
        node.func.id == "tr_help", note_above(node.lineno))
for line in bad:
    print(f"demoreel line {line}: a translated message must be a string literal, "
          "or no catalog can carry it", file=sys.stderr)
stray = [n + 1 for n, text in enumerate(lines)
         if text.strip().startswith("# translators:") and n + 1 not in used]
for line in stray:
    print(f"demoreel line {line}: a `# translators:` comment must sit directly "
          "above the tr() call it explains", file=sys.stderr)
if bad or stray or not found:
    sys.exit(1)
def q(text):
    text = (text.replace("\\", "\\\\").replace('"', '\\"').replace("\t", "\\t")
            .replace("\n", "\\n"))
    parts = re.findall(r".*?\\n|.+$", text)
    return f'"{text}"' if len(parts) < 2 else '""\n' + "\n".join(f'"{p}"' for p in parts)
out = ["# demoreel's messages: the template every catalog starts from.",
       "# Made by ./ci.sh --pot from the source. Do not edit it by hand.",
       'msgid ""', 'msgstr ""', '"Project-Id-Version: demoreel\\n"', '"MIME-Version: 1.0\\n"',
       '"Content-Type: text/plain; charset=UTF-8\\n"',
       '"Content-Transfer-Encoding: 8bit\\n"', '"Language: \\n"',
       '"Plural-Forms: nplurals=INTEGER; plural=EXPRESSION;\\n"',
       '"X-Demoreel-Review: draft\\n"']
for (msgid, plural), (_, formatted, note) in sorted(found.items(),
                                                    key=lambda kv: kv[1][0]):
    out.append("")
    if note:
        out.append(f"#. {note}")
    if formatted:
        out.append("#. argparse formats this text with %")
    out.append(f"msgid {q(msgid)}")
    if plural is None:
        out.append('msgstr ""')
    else:
        out += [f"msgid_plural {q(plural)}", 'msgstr[0] ""', 'msgstr[1] ""']
print("\n".join(out))
POTPY
}

if [ "${1:-}" = "--pot" ]; then
    mkdir -p po
    trap 'rm -f po/demoreel.pot.tmp' EXIT
    pot_text > po/demoreel.pot.tmp
    mv po/demoreel.pot.tmp po/demoreel.pot
    echo "wrote po/demoreel.pot"
    exit 0
fi

# A temporary copy of demoreel beside a catalog of its own, built from the
# template (DEMO-0060 § 7): every msgstr is its English wrapped in ⟦ ⟧, with
# placeholders and code tokens untouched. A copy, because a catalog committed
# beside the real script would be a shipped language.
# Usage: pseudo_copy DIR CODE [REVIEW] -> DIR/demoreel and DIR/po/CODE.po
pseudo_copy() {
    mkdir -p "$1/po"
    cp demoreel "$1/demoreel"
    python3 - "$1/po/$2.po" "$2" "${3:-draft}" <<'PSEUDOPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
path, code, review = sys.argv[1:]
def q(text):
    return '"' + (text.replace("\\", "\\\\").replace('"', '\\"').replace("\t", "\\t")
                  .replace("\n", "\\n")) + '"'
out = ['msgid ""', 'msgstr ""', q("Content-Type: text/plain; charset=UTF-8\n"),
       q(f"Language: {code}\n"), q("Plural-Forms: nplurals=2; plural=n != 1;\n"),
       q(f"X-Demoreel-Review: {review}\n")]
with open("po/demoreel.pot", encoding="utf-8") as template:
    entries = d.read_po(template.read())
for e in entries:
    if not e["msgid"]:
        continue
    out += ["", f"msgid {q(e['msgid'])}"]
    if e["plural"] is None:
        out.append(f"msgstr {q('⟦' + e['msgid'] + '⟧')}")
    else:
        out += [f"msgid_plural {q(e['plural'])}", f"msgstr[0] {q('⟦' + e['msgid'] + '⟧')}",
                f"msgstr[1] {q('⟦' + e['plural'] + '⟧')}"]
with open(path, "w", encoding="utf-8") as catalog:
    catalog.write("\n".join(out) + "\n")
PSEUDOPY
}
# The environment a translated run gets: the gate's LC_ALL removed, so that
# only what a run is testing can make it English (DEMO-0060 § 7).
PSEUDO_ENV=(env -u LC_ALL -u LC_MESSAGES LANGUAGE=zz LANG=de_DE.UTF-8)

# The catalog checks (DEMO-0060 § 4.8), each over the catalogs it is given:
#   python3 -c "$CATALOG_PY" CHECK TEMPLATE CATALOG...
# CHECK is reads, complete, placeholders, digest or print-digest. Each reads a
# catalog with demoreel's own reader and judges it with demoreel's own rules,
# so the gate and a run cannot disagree about what a catalog may hold.
CATALOG_PY=$(cat <<'CATALOGPY'
import hashlib, importlib.machinery, importlib.util, pathlib, re, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
check, template, *paths = sys.argv[1:]
if check not in ("reads", "complete", "placeholders", "digest", "print-digest"):
    sys.exit(f"no catalog check called {check!r}")
FORMATTED = "#. argparse formats this text with %"
pot = pathlib.Path(template).read_text(encoding="utf-8").split("\n")
# Every message, and whether argparse formats it again with % (§ 4.6).
wanted = {(e["msgid"], e["plural"]): pot[e["line"] - 2] == FORMATTED
          for e in d.read_po("\n".join(pot)) if e["msgid"]}
if len(wanted) < 100:
    sys.exit(f"the template holds only {len(wanted)} messages, so it was not read right")

def digest(entries):
    """§ 4.9: the first 16 hex digits of the SHA-256 of the translations."""
    h = hashlib.sha256()
    for e in sorted((e for e in entries if e["msgid"] and not e["fuzzy"]),
                    key=lambda e: (e["msgid"], e["plural"] or "")):
        h.update(b"\0".join([e["msgid"].encode(), (e["plural"] or "").encode(),
                             *(form.encode() for form in e["forms"])]) + b"\n")
    return h.hexdigest()[:16]

def header(entries):
    head = next((e for e in entries if not e["msgid"]), None)
    fields = {}
    for line in (head["forms"][0] if head else "").splitlines():
        name, colon, value = line.partition(":")
        if colon:
            fields[name.strip().lower()] = value.strip()
    return fields

problems = []
for path in map(pathlib.Path, paths):
    def say(text):
        problems.append(f"{path}: {text}")
    if check == "reads":
        # § 4.3, and the Language: header against the file name -- exactly
        # what a run would refuse. A name that is not a code is never read.
        if not d.CODE_RE.fullmatch(path.stem):
            say("its name is not a language code, so no run ever reads it")
            continue
        try:
            d.load_catalog(path, path.stem)
        except (OSError, d.CatalogError) as exc:
            say(f"a run refuses it ({exc})")
        continue
    try:
        entries = d.read_po(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, d.CatalogError) as exc:
        say(f"it cannot be read ({exc})")
        continue
    fields = header(entries)
    found = {(e["msgid"], e["plural"]): e for e in entries if e["msgid"]}
    if check == "print-digest":
        print(digest(entries))
    elif check == "digest":
        # INV-16: reviewed or confirmed means unchanged since then.
        marked = re.fullmatch(r"(reviewed|confirmed) ([0-9a-f]{16})",
                              fields.get("x-demoreel-review", ""))
        if marked and marked[2] != digest(entries):
            say(f"it is marked {marked[1]} {marked[2]}, but its translations now "
                f"give {digest(entries)}: it was edited after it was {marked[1]}")
    elif check == "complete":
        # INV-5: every message, every form, not fuzzy, not empty.
        nplurals = re.search(r"nplurals\s*=\s*([0-9]+)", fields.get("plural-forms", ""))
        if not nplurals:
            say("it has no Plural-Forms, so its plural messages cannot be counted")
            continue
        for msgid, plural in wanted:
            e, name = found.get((msgid, plural)), repr(msgid[:70])
            if e is None:
                say(f"no entry for {name}")
            elif e["fuzzy"]:
                say(f"{name} is fuzzy")
            elif (len(e["forms"]) != (1 if plural is None else int(nplurals[1]))
                    or not all(e["forms"])):
                say(f"{name} is not translated in every form")
    else:
        # INV-7: a run's own rule for placeholders and %, and the same code
        # tokens as the English. A plural form may match either English form.
        for (msgid, plural), formatted in wanted.items():
            e, name = found.get((msgid, plural)), repr(msgid[:70])
            if e is None or e["fuzzy"]:
                continue
            tokens = [sorted(d.CODE_TOKEN_RE.findall(t)) for t in (msgid, plural or msgid)]
            for form in filter(None, e["forms"]):
                if not d._usable(form, msgid, plural, formatted):
                    say(f"{name}: its placeholders, or its %, are not the English "
                        f"ones: {form!r:.120}")
                if sorted(d.CODE_TOKEN_RE.findall(form)) not in tokens:
                    say(f"{name}: its code tokens are not the English ones: {form!r:.120}")
for line in problems:
    print(line, file=sys.stderr)
sys.exit(1 if problems else 0)
CATALOGPY
)

# Print a catalog's digest, for recording a confirmation (DEMO-0060 § 4.9).
if [ "${1:-}" = "--catalog-digest" ]; then
    [ $# -eq 2 ] || { echo "usage: ./ci.sh --catalog-digest po/<code>.po" >&2; exit 2; }
    case $2 in /*) catalog=$2 ;; *) catalog=$OLDPWD/$2 ;; esac
    exec python3 -c "$CATALOG_PY" print-digest po/demoreel.pot "$catalog"
fi

# ./ci.sh --add-message DRAFTS adds one message's drafts to every catalog
# (DEMO-0214). DRAFTS is a JSON file:
#   {"msgid": "...", "plural": "..." or absent,
#    "drafts": {"af": "...", "ar": ["form 0", ..., "form 5"], ...}}
# one draft per catalog in po/, a list of nplurals forms for a plural. The
# message must already be in the template (./ci.sh --pot). Each catalog is
# built in a scratch directory and checked there with msgfmt -c and the gate's
# own reads and placeholders checks; po/ is written only when every language
# passes, so a failed run is fixed in DRAFTS and run again.
if [ "${1:-}" = "--add-message" ]; then
    [ $# -eq 2 ] || { echo "usage: ./ci.sh --add-message DRAFTS.json" >&2; exit 2; }
    case $2 in /*) drafts=$2 ;; *) drafts=$OLDPWD/$2 ;; esac
    command -v msgfmt >/dev/null || { echo "--add-message needs msgfmt, from gettext" >&2; exit 2; }
    scratch=$(mktemp -d)
    trap 'rm -rf "$scratch"' EXIT
    python3 - "$drafts" "$scratch" <<'ADDPY'
import importlib.machinery, importlib.util, json, pathlib, re, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
drafts_path, scratch = sys.argv[1:]
try:
    given = json.loads(pathlib.Path(drafts_path).read_text(encoding="utf-8"))
    msgid, plural, drafts = given["msgid"], given.get("plural"), given["drafts"]
except (OSError, ValueError, KeyError, TypeError) as exc:
    sys.exit(f"{drafts_path}: not a drafts file ({exc!r})")
def q(text):
    # As pot_text's q: a string holding \n is split after each one.
    text = (text.replace("\\", "\\\\").replace('"', '\\"').replace("\t", "\\t")
            .replace("\n", "\\n"))
    parts = re.findall(r".*?\\n|.+$", text)
    return f'"{text}"' if len(parts) < 2 else '""\n' + "\n".join(f'"{p}"' for p in parts)
pot = pathlib.Path("po/demoreel.pot").read_text(encoding="utf-8").split("\n")
entry = next((e for e in d.read_po("\n".join(pot))
              if (e["msgid"], e["plural"]) == (msgid, plural)), None)
if entry is None:
    sys.exit("the template has no such message: add it to demoreel, then run ./ci.sh --pot")
# The template's own lines for the message: its #. comments, its msgid and
# its msgid_plural, as they stand there.
start = end = entry["line"] - 1
while start > 0 and pot[start - 1].startswith("#."):
    start -= 1
while not pot[end].startswith("msgstr"):
    end += 1
head = pot[start:end]
catalogs = sorted(pathlib.Path("po").glob("*.po"))
codes = {path.stem for path in catalogs}
problems = [f"{code}: there is no draft for it" for code in sorted(codes - set(drafts))]
problems += [f"{code}: there is no po/{code}.po for this draft" for code in sorted(set(drafts) - codes)]
for path in (path for path in catalogs if path.stem in drafts):
    text, draft = path.read_text(encoding="utf-8"), drafts[path.stem]
    entries = d.read_po(text)
    if any((e["msgid"], e["plural"]) == (msgid, plural) for e in entries):
        problems.append(f"{path}: it already has this message")
        continue
    if plural is None:
        if not isinstance(draft, str):
            problems.append(f"{path.stem}: the draft must be one string")
            continue
        tail = [f"msgstr {q(draft)}"]
    else:
        head_fields = next(e for e in entries if not e["msgid"])["forms"][0]
        nplurals = int(re.search(r"nplurals\s*=\s*([0-9]+)", head_fields)[1])
        if not (isinstance(draft, list) and len(draft) == nplurals
                and all(isinstance(form, str) for form in draft)):
            problems.append(f"{path.stem}: the draft must be a list of {nplurals} strings")
            continue
        tail = [f"msgstr[{n}] {q(form)}" for n, form in enumerate(draft)]
    pathlib.Path(scratch, path.name).write_text(
        text.rstrip("\n") + "\n\n" + "\n".join(head + tail) + "\n", encoding="utf-8")
for line in problems:
    print(line, file=sys.stderr)
sys.exit(1 if problems else 0)
ADDPY
    failing=()
    for catalog in "$scratch"/*.po; do
        code=$(basename "$catalog" .po)
        # msgfmt warns that three header fields demoreel never reads are absent.
        if ! out=$(msgfmt -c -o /dev/null "$catalog" 2>&1 \
                   && python3 -c "$CATALOG_PY" reads po/demoreel.pot "$catalog" 2>&1 \
                   && python3 -c "$CATALOG_PY" placeholders po/demoreel.pot "$catalog" 2>&1); then
            failing+=("$code")
            printf '%s\n' "$out" | grep -v "warning: header field '.*' missing in header" \
                | sed "s|$scratch/|po/|g" >&2 || true
        fi
    done
    if [ ${#failing[@]} -gt 0 ]; then
        echo "nothing written: these languages failed: ${failing[*]}" >&2
        exit 1
    fi
    staged=$(mktemp -d po/.catalogs.XXXXXX)
    trap 'rm -rf "$scratch" "$staged"' EXIT
    cp "$scratch"/*.po "$staged/"
    for catalog in "$staged"/*.po; do
        mv "$catalog" "po/${catalog##*/}"
    done
    echo "added the message to every catalog in po/"
    exit 0
fi

# The one definition of what counts as documentation here. The machine-wide
# pre-push hook reads it with `./ci.sh --docs-glob` and does its own matching.
# The GitHub workflow does not: it names its range to
# `./ci.sh --github-mode` below, so the decision has one home as well as
# its value.
DOCS_GLOB='docs/*|*.md|LICENSE|.github/FUNDING.yml'

# The linter version, owned here and installed from here by the workflow. A
# version pinned only in the workflow is a second copy: this script would accept
# whatever ruff happened to be on PATH, so the same commit could lint clean in
# one place and red in the other. That is the drift this file exists to prevent.
RUFF_VERSION='0.17.8'

if [ "${1:-}" = "--docs-glob" ]; then
    printf '%s\n' "$DOCS_GLOB"
    exit 0
fi

# demoreel's version, read from its __version__ line: the one place that line's
# shape is known. packaging/obs/obs-submit.sh asks with --tool-version.
tool_version() {
    local v
    v=$(sed -n 's/^__version__ = "\(.*\)"$/\1/p' demoreel)
    [ -n "$v" ] || { echo "could not read __version__ from demoreel" >&2; return 1; }
    printf '%s\n' "$v"
}

if [ "${1:-}" = "--tool-version" ]; then
    tool_version
    exit
fi

# ./ci.sh --summary LOG reads a gate's saved output and prints only what a
# reader needs: how many steps ran, the slowest, every step that skipped, the
# last line, and, when the gate did not pass, the output of the step that
# failed: each step ending "this check failed" (the finishing checks run them
# all), or else the last `===` header (for a failed Ubuntu re-run, the header
# inside it).
# For a session reading a cc-job or pre-push log: the whole log costs far more
# to read than it says.
if [ "${1:-}" = "--summary" ]; then
    log=${2:?usage: ./ci.sh --summary LOG}
    awk '
        /^=== .* ===$/ { steps++; name = $0; n = 0; passed = /checks passed/ }
        /gate FAILED/ { passed = 0 }
        # The output of the Ubuntu leg follows, with a passing line of its own.
        /^the gate failed on / { broke = $0 }
        { line[++n] = $0 }
        /^this check failed$/ { failed = failed tail_of_step() }
        /^took [0-9.]+s(, beside the others)?: / {
            t = substr($2, 1, length($2) - 1) + 0
            s = $0; sub(/^[^:]*: /, "", s)
            if (/beside/) { pt[++np] = t; pn[np] = s } else { st[++ns] = t; sn[ns] = s }
            next
        }
        tolower($0) ~ /skipped/ && !/^=== / { skips = skips "  " name ": " $0 "\n" }
        NF { last = $0 }
        function tail_of_step(   i, s) {
            if (n > 60) s = "  [" n - 60 " lines of this step left out]\n"
            for (i = (n > 60 ? n - 59 : 1); i <= n; i++) s = s line[i] "\n"
            return s
        }
        function slowest(title, k, t, nm, max,   i, j, b, used, s) {
            for (i = 1; i <= max && i <= k; i++) {
                b = 0
                for (j = 1; j <= k; j++) if (!(j in used) && (!b || t[j] > t[b])) b = j
                used[b] = 1; s = s sprintf("  %7.1fs  %s\n", t[b], nm[b])
            }
            if (s != "") printf "%s\n%s", title, s
        }
        END {
            printf "%d steps; last line: %s\n", steps, last
            slowest("slowest steps:", ns, st, sn, 10)
            slowest("slowest finishing checks (these run side by side):", np, pt, pn, 5)
            if (skips != "") printf "skipped:\n%s", skips
            if (broke != "") print broke
            else if (passed) exit
            if (failed != "") { printf "failed:\n%s", failed; exit }
            print "stopped in:"
            printf "%s", tail_of_step()
        }' "$log"
    exit 0
fi

# write_zcomp writes the zsh driver into $tmp; then offered SHELL LINE prints
# what SHELL's tab completion offers after LINE, one candidate per line.
# The gate's completion step and --option-places both ask the shells so.
write_zcomp() {
    cat > "$tmp/zcomp.zsh" <<'ZCOMP'
# zsh completes only at an interactive prompt, so drive one through zpty and
# wrap compadd to print each candidate. The markers are split in two so that
# the terminal echoing these lines back cannot match them.
zmodload zsh/zpty
zpty z zsh -f -i
zpty -w z "PS1= fpath=($1 \$fpath); autoload -Uz compinit; compinit -u -D"
zpty -w z 'compadd () {
  if [[ ${@[1,(i)(-|--)]} == *-(O|A|D)\ * ]]; then builtin compadd "$@"; return; fi
  typeset -a __hits; builtin compadd -A __hits "$@"
  local h; for h in $__hits; print -r -- "<""HIT>$h"
  builtin compadd -Q -U ""
}'
zpty -w z 'finish () { print "<""DONE>"; zle kill-whole-line; zle -R }
zle -N finish; bindkey "^X" finish'
zpty -n -w z "$2"$'\t'
zpty -n -w z $'\C-X'
while zpty -r z line; do
  [[ $line == *'<DONE>'* ]] && break
  [[ $line == *'<HIT>'* ]] && print -r -- "${${line#*<HIT>}//[$'\r\n']/}"
done
zpty -d z
ZCOMP
}
offered() {  # shell, command line -> the candidates, one per line
    case $1 in
    bash) bash -c 'source completions/demoreel.bash
        read -ra COMP_WORDS <<< "$1"; [[ $1 == *" " ]] && COMP_WORDS+=("")
        COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
        _demoreel 2>/dev/null; printf "%s\n" "${COMPREPLY[@]}"' _ "$2" ;;
    # A caller's $(...) under set -e stops the gate on a failure here, with
    # nothing said unless this says it (DEMO-0278). The limit catches a hang:
    # an answer takes under a second, and 20 seconds was not enough on a
    # machine at load 17 (2026-10-21).
    zsh) local limit=60
        timeout "$limit" zsh "$tmp/zcomp.zsh" "$PWD/completions" "$2" || {
            local rc=$?
            if [ "$rc" -eq 124 ]; then
                echo "zsh's tab completion after \"$2\" did not finish in $limit seconds" >&2
            else
                echo "zsh's tab completion after \"$2\" failed with exit status $rc" >&2
            fi
            return "$rc"; } ;;
    fish)
        # shellcheck disable=SC2016  # $argv belongs to fish, not to us
        fish -c 'source completions/demoreel.fish
        complete -C $argv[1] | cut -f1' "$2" ;;
    esac
}

# ./ci.sh --option-places OPTION [COMMAND...] lists every place an option of
# COMMAND must appear, each present or missing (DEMO-0213): the parser, the
# help text in po/demoreel.pot, demoreel.1, the three completion scripts and
# README. Run it before adding an option, and again after; the gate checks
# most of these too, but only once the work is done. Without COMMAND it takes
# the commands that already accept OPTION. Exits 1 while any place is missing.
if [ "${1:-}" = "--option-places" ]; then
    [ -n "${2:-}" ] || { echo "usage: ./ci.sh --option-places OPTION [COMMAND...]" >&2
                         exit 2; }
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    write_zcomp
    export tmp
    export -f offered
    python3 - "${@:2}" <<'PLACESPY'
import argparse, importlib.machinery, importlib.util, re, shutil, subprocess, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
option, *commands = sys.argv[1:]
sub = next(a for a in d.build_parser()._actions
           if isinstance(a, argparse._SubParsersAction))
if not commands:
    commands = [c for c, p in sub.choices.items()
                if option in p._option_string_actions]
    if not commands:
        sys.exit(f"no command accepts {option} yet: name the commands it is for, "
                 f"from {' '.join(sub.choices)}")
unknown = [c for c in commands if c not in sub.choices]
if unknown:
    sys.exit(f"demoreel has no command {' '.join(unknown)}")

# A word match, as the gate's flag steps use: a bare -o is not inside "read-only".
def words(*names):
    return re.compile(rf"(?<![A-Za-z0-9_-])({'|'.join(map(re.escape, names))})"
                      r"(?![A-Za-z0-9_-])")
word = words(option)
# demoreel.1's OPTIONS has one entry per option, shared by every command: the
# line after each .TP names the option it is for.
man = open("demoreel.1", encoding="utf-8").read().replace("\\-", "-")
man = man.split("\n.SH OPTIONS\n", 1)[1].split("\n.SH ", 1)[0].split("\n")
man_entries = "\n".join(man[i + 1] for i, line in enumerate(man[:-1]) if line == ".TP")
readme = open("README.md", encoding="utf-8").read().splitlines()
pot = [e["msgid"] for e in d.read_po(open("po/demoreel.pot", encoding="utf-8").read())]

def readme_section(command):
    """The README section that documents command's options: its own, or the
    shortcuts', or § The options for the commands that start an app."""
    heading, body, fenced = None, {}, False
    for line in readme:
        fenced ^= line.startswith("```")
        if not fenced and line.startswith("#"):
            heading = line.lstrip("#").strip()
            body[heading] = []
        elif heading:
            body[heading].append(line)
    if command in ("trim", "caption", "join", "card"):
        name = "The shortcuts"
    else:
        name = next((h for h in body if h.startswith(f"`{command}`")), "The options")
    return name, "\n".join(body.get(name, []))

def in_pot(action):
    """Whether the option's help is a message in the template. The help was
    filled in from its msgid, so each {value} in a msgid matches anything."""
    if not action or not action.help:
        return False
    return any(re.fullmatch(re.sub(r"\\\{\w+\\\}", ".*", re.escape(m)), action.help,
                            re.S) for m in pot)

missing = 0
for command in commands:
    action = sub.choices[command]._option_string_actions.get(option)
    section, text = readme_section(command)
    places = [("the parser", bool(action)),
              ("its help in po/demoreel.pot", in_pot(action)),
              ("demoreel.1 § OPTIONS", bool(word.search(man_entries)))]
    for shell, script in (("bash", "demoreel.bash"), ("zsh", "_demoreel"),
                          ("fish", "demoreel.fish")):
        where = f"completions/{script}"
        if not shutil.which(shell):
            places.append((where, None))
            continue
        got = subprocess.run(["bash", "-c", 'offered "$@"', "_", shell,
                              f"demoreel {command} -"], stdout=subprocess.PIPE,
                             text=True, stdin=subprocess.DEVNULL).stdout
        places.append((where, option in (o.strip("'\" ") for o in got.splitlines())))
    # A section may name the option by its other spelling: the finishing
    # commands' sections write -o, and § The options holds --output.
    spellings = action.option_strings if action else [option]
    places.append((f"README.md § {section}", bool(words(*spellings).search(text))))
    print(f"{option} on {command}:")
    for where, ok in places:
        print(f"  {'present' if ok else 'not checked' if ok is None else 'MISSING'}"
              f"  {where}" + ("  (the shell is not installed)" if ok is None else ""))
        missing += ok is False
if word.search(man_entries):
    print("demoreel.1 has one entry for each option, whatever the command: "
          "read it to see that it covers each one above.")
sys.exit(1 if missing else 0)
PLACESPY
    exit $?
fi

if [ "${1:-}" = "--ruff-version" ]; then
    printf '%s\n' "$RUFF_VERSION"
    exit 0
fi

# The Ubuntu packages the gate needs, owned here for the same reason as the ruff
# version: the workflow installs `./ci.sh --ci-packages`, and the parity image
# below is built from the same list, so the two cannot disagree about it.
CI_PACKAGES='ffmpeg xvfb xdotool dbus-daemon x11-apps x11-utils x11-xkb-utils xterm zsh fish shellcheck'

if [ "${1:-}" = "--ci-packages" ]; then
    printf '%s\n' "$CI_PACKAGES"
    exit 0
fi

# The parity leg: this whole gate, run again inside the Ubuntu release GitHub
# runs, with that release's ffmpeg, Xvfb and xterm. A local pass on this
# machine's newer packages once went red on GitHub (DEMO-0073: x264 in Ubuntu's
# ffmpeg 6.1 spread a tiny input change across the frame, and ffmpeg 8 here did
# not). The image is built once, by hand, and reused: a cold build is never
# started inside a push. What goes into it decides its tag, so a changed package
# list or ruff version needs a rebuild, and the gate says so.
PARITY_BASE='docker.io/library/ubuntu:24.04'
# Beyond CI_PACKAGES: what GitHub's runner image already carries and this base
# does not.
PARITY_EXTRA='python3 pipx xauth procps groff-base ca-certificates'
parity_containerfile() {
    cat <<EOF
FROM $PARITY_BASE
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install --no-install-recommends -y \\
        $CI_PACKAGES $PARITY_EXTRA && rm -rf /var/lib/apt/lists/*
# Not root, as on GitHub: several checks turn on who owns a file.
RUN useradd -m ci
USER ci
ENV PATH=/home/ci/.local/bin:\$PATH
RUN pipx install "ruff==$RUFF_VERSION"
WORKDIR /home/ci
EOF
}
PARITY_IMAGE="localhost/demoreel-ci:$(parity_containerfile | sha256sum | cut -c1-12)"

if [ "${1:-}" = "--parity-build" ]; then
    command -v podman >/dev/null || { echo "podman is not installed" >&2; exit 1; }
    # The build needs nothing from the tree, so its context is an empty folder.
    ctx=$(mktemp -d)
    # Nothing kept from the last build, or a rebuild hands back its old packages.
    parity_containerfile | podman build --no-cache --pull=newer -t "$PARITY_IMAGE" -f - "$ctx"
    rmdir "$ctx"
    # Older builds are superseded by this one; nothing else uses them.
    podman images --format '{{.Repository}}:{{.Tag}}' localhost/demoreel-ci \
        | grep -vxF "$PARITY_IMAGE" | xargs -r podman rmi >/dev/null || true
    echo "built $PARITY_IMAGE"
    exit 0
fi

if [ "${1:-}" = "--version-lockstep" ]; then
    # The post_check for .claude/bump.json, run after a version bump: every
    # place the version is written has to say the same thing. Same shape as
    # --ruff-version and --docs-glob above -- the caller asks this script
    # rather than restating what it would have to keep in step by hand.
    tool=$(tool_version)
    # The newest DATED section. `[Unreleased]` cannot match: the pattern needs
    # a digit first, and that is what keeps this from passing on an uncut
    # changelog.
    notes=$(sed -n 's/^## \[\([0-9][^]]*\)\].*/\1/p' CHANGELOG.md | head -1)
    if [ -z "$tool" ]; then
        echo "could not read __version__ from demoreel" >&2
        exit 1
    fi
    if [ "$tool" != "$notes" ]; then
        echo "version drift: demoreel says '$tool', CHANGELOG's newest" >&2
        echo "dated section says '${notes:-<none>}'" >&2
        exit 1
    fi
    # Every package reads the version from __version__, so no file under
    # packaging/ may carry one of its own (DEMO-0068 INV-7).
    if grep -rnF -- "$tool" packaging/ >&2; then
        echo "packaging/ holds the version literally (above); read it from __version__" >&2
        exit 1
    fi
    printf 'version lockstep: %s\n' "$tool"
    exit 0
fi

# The packages: a .deb, one .rpm for Fedora and openSUSE, and an Arch package,
# each built from the tree and installed and run in a clean container of every
# distro it targets (docs/specs/DEMO-0068-linux-packages.md § 4.4). The full
# gate runs this, and so does the release workflow, with --out, to keep the
# files it attaches.
PKG_DEBIAN='docker.io/library/debian:stable'
PKG_UBUNTU='docker.io/library/ubuntu:24.04'
PKG_FEDORA='registry.fedoraproject.org/fedora:latest'
PKG_OPENSUSE='docker.io/opensuse/tumbleweed:latest'
PKG_ARCH='docker.io/library/archlinux:latest'

# What a release builds in: the same images, by digest. A floating tag suits the
# gate, which should fail when a distro moves, and not a release, whose files
# should come from a known image (DEMO-0068 § 4.8). ./ci.sh --release-images
# rewrites the file. Each digest is the image's list across architectures, so
# another machine pulls its own build of the same release.
RELEASE_IMAGES=packaging/release-images
RELEASE_IMAGES_DAYS=30

# Which image a distro's container runs: floating, or pinned when the first
# argument is non-empty, as --out's folder is.
pkg_image() {  # pinned distro
    local image digest
    case $2 in
    debian)   image=$PKG_DEBIAN ;;
    ubuntu)   image=$PKG_UBUNTU ;;
    fedora)   image=$PKG_FEDORA ;;
    opensuse) image=$PKG_OPENSUSE ;;
    arch)     image=$PKG_ARCH ;;
    esac
    if [ -z "$1" ]; then
        printf '%s\n' "$image"
        return
    fi
    digest=$(awk -v d="$2" '$1 == d { print $2 }' "$RELEASE_IMAGES")
    [[ $digest == sha256:* ]] || { echo "$RELEASE_IMAGES has no digest for $2" >&2; return 1; }
    printf '%s@%s\n' "${image%:*}" "$digest"
}

# Old pins are a cost too: the release is built on images with old packages.
release_images_note() {
    local refreshed age
    refreshed=$(sed -n 's/^# refreshed \([0-9-]*\)$/\1/p' "$RELEASE_IMAGES")
    # No date, or one date cannot read, is as stale as an old one: `date -d ""`
    # is today, and a bad one would end the mode that asked.
    if [ -z "$refreshed" ] || ! refreshed=$(date -d "$refreshed" +%s 2>/dev/null); then
        echo "note: $RELEASE_IMAGES says no date it was refreshed on, so its images may be old."
        echo "      refresh it before cutting a release: ./ci.sh --release-images"
        return 0
    fi
    age=$(( ($(date +%s) - refreshed) / 86400 ))
    if [ "$age" -ge "$RELEASE_IMAGES_DAYS" ]; then
        echo "note: $RELEASE_IMAGES is $age days old, so a release builds on old images."
        echo "      refresh it before cutting one: ./ci.sh --release-images"
    fi
}

if [ "${1:-}" = "--release-images-note" ]; then
    release_images_note
    exit 0
fi

if [ "${1:-}" = "--release-images" ]; then
    command -v podman >/dev/null || { echo "podman is not installed" >&2; exit 1; }
    images_new=$(mktemp -p "$(dirname "$RELEASE_IMAGES")")
    trap 'rm -f "$images_new"' EXIT
    {
        echo "# The images a release is built in. ./ci.sh --release-images rewrites this."
        echo "# refreshed $(date +%F)"
        for distro in debian ubuntu fedora opensuse arch; do
            image=$(pkg_image '' "$distro")
            podman pull --quiet "$image" >/dev/null
            # An image from a list has two digests here. Only the list's can be
            # read as a list, and it is the one every architecture shares.
            candidates=$(podman image inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "$image")
            [ -n "$candidates" ] || { echo "$image has no repository digest" >&2; exit 1; }
            list=''
            while IFS= read -r named; do
                if detail=$(podman manifest inspect "$named" 2>&1 >/dev/null); then
                    list=${named#*@}
                    break
                fi
                case $detail in
                *"is not a multi-architecture image (manifest type "*|*"is not a manifest list but a single image."*) ;;
                *) printf 'could not inspect %s:\n%s\n' "$named" "$detail" >&2; exit 1 ;;
                esac
            done <<< "$candidates"
            if [ -z "$list" ]; then
                list=$(podman image inspect --format '{{.Digest}}' "$image")
                echo "note: $image has no manifest list, so its pin is for one architecture" >&2
            fi
            printf '%s %s\n' "$distro" "$list"
        done
    } > "$images_new"
    chmod 644 "$images_new"
    mv "$images_new" "$RELEASE_IMAGES"
    echo "wrote $RELEASE_IMAGES; commit it"
    exit 0
fi

# DEMO-0368: openSUSE's mirror, part-way through an update, answered "not found
# on medium" for a repodata file, and the container stopped. Read the
# repositories again after a wait, and the third time from openSUSE's newest
# dated snapshot, whose files never change and which another server delivers.
# Then use what was read, so no later install fetches from a mirror mid-update.
zypper_refresh() {
    local try repos=${ZYPPER_REPOS:-/etc/zypp/repos.d}
    sed -Ei 's,^baseurl=http://((download|codecs)\.opensuse\.org/),baseurl=https://\1,' "$repos"/*.repo \
        || return 1
    for try in 1 2 3; do
        zypper -q -n refresh >/dev/null && return 0
        echo "note: zypper could not read the repositories (try $try of 3)" >&2
        case $try in
        1) sleep "${ZYPPER_RETRY_WAIT:-120}" ;;
        2) zypper_snapshot || sleep "${ZYPPER_RETRY_WAIT:-120}" ;;
        esac
    done
    echo "zypper could not read the repositories three times" >&2
    return 1
}
zypper_snapshot() {
    local base=https://download.opensuse.org snap
    snap=$(curl -fsSL -m 60 "$base/history/list") || return 1
    snap=${snap%%$'\n'*}    # newest first
    [[ $snap =~ ^[0-9]{8}$ ]] || return 1
    sed -i "s,^baseurl=$base/tumbleweed/,baseurl=$base/history/$snap/tumbleweed/," \
        "${ZYPPER_REPOS:-/etc/zypp/repos.d}"/*.repo
    echo "note: reading openSUSE's $snap snapshot instead" >&2
}

# Run inside each container, as root, with the work folder at /w. Its first
# argument says which distro this is; the second, what to do before testing:
# build the package here, or only install the one built elsewhere.
pkg_container_script() {
    declare -f zypper_refresh zypper_snapshot
    cat <<'EOF'
set -euo pipefail
distro=$1 build=$2 v=$3
fail() { echo "FAIL ($distro): $*" >&2; exit 1; }
# demoreel check, into $out and $rc. Its time limits catch a hang, and up to
# six containers share the host with the Ubuntu leg and other sessions: at a
# load near 15, asking ffmpeg for its encoders took over 10s and Xvfb over 15s
# (DEMO-0282). These steps test the install, not the host's speed, so a check
# that hit a limit is asked again. One that fails three times fails the step.
run_check() {
    local try
    for try in 1 2 3; do
        rc=0; out=$(demoreel check 2>&1) || rc=$?
        grep -qE 'took over [0-9]+s|private display did not start' <<<"$out" || return 0
        echo "note: demoreel check hit a time limit (try $try of 3)" >&2
        sleep 5
    done
    # Not the loop's last status, which is sleep's (DEMO-0095).
    fail "demoreel check hit a time limit three times: $out"
}
# DEMO-0277: keep what the package manager downloads. packages_check mounts a
# folder per distro at its cache, so a later run fetches only what changed.
# What the repositories offer is still read afresh every run. Arch's pacman
# keeps its downloads already.
if command -v apt-get >/dev/null; then
    rm -f /etc/apt/apt.conf.d/docker-clean
    mkdir -p /var/cache/apt/archives/partial
elif command -v dnf >/dev/null; then
    printf 'keepcache=True\nmetadata_expire=0\n' >> /etc/dnf/dnf.conf
elif command -v zypper >/dev/null; then
    zypper -q modifyrepo --all --keep-packages >/dev/null
    zypper_refresh || fail "openSUSE's repositories could not be read"
    zypper -q modifyrepo --all --no-refresh >/dev/null
fi
# /w holds the files a release attaches, and what follows installs other people's
# packages as root. Only the build may write there.
if [ "$build" != build ] && ( : > /w/.write-probe ) 2>/dev/null; then
    fail "this container can write to /w, which holds the release's files"
fi
mkdir -p /tmp/src && tar -xzf /w/demoreel-"$v".tar.gz -C /tmp/src
src=/tmp/src/demoreel-$v
# The layout every format must install: install.sh's own (INV-1).
DESTDIR=/tmp/stage PREFIX=/usr "$src"/packaging/install.sh
# Listed by the shell: openSUSE's image has no find.
staged=$(cd /tmp/stage && shopt -s globstar dotglob \
    && for p in **; do [ -d "$p" ] && [ ! -L "$p" ] || echo "/$p"; done | sort)

# DEMO-0072: README § Install from source, run as it is written. Its install
# line for this distro, sudo dropped, then install.sh with no PREFIX.
if [ "$build" = source ]; then
    fail() { echo "FAIL ($distro, from source): $*" >&2; exit 1; }
    read -r -a line </w/deps-"$distro"
    manager=${line[0]} deps=("${line[@]:2}")
    case $manager in
    apt) export DEBIAN_FRONTEND=noninteractive
         apt-get -qq -o Acquire::Retries=3 update
         apt-get -qq -o Acquire::Retries=3 install -y "${deps[@]}" python3 >/dev/null ;;
    dnf) dnf -q install -y "${deps[@]}" python3 >/dev/null ;;
    zypper) zypper -q -n install "${deps[@]}" python3 >/dev/null ;;
    pacman) pacman -Syu --noconfirm "${deps[@]}" python >/dev/null ;;
    esac
    DESTDIR=/tmp/stage-src "$src"/packaging/install.sh
    expected=$(cd /tmp/stage-src && shopt -s globstar dotglob \
        && for p in **; do [ -d "$p" ] && [ ! -L "$p" ] || echo "/$p"; done | sort)
    grep -q '^/usr/local/bin/demoreel$' <<<"$expected" \
        || fail "install.sh's default prefix is not /usr/local"
    # The folders this install will make, which --uninstall takes away again
    # once empty (DEMO-0294). A clean container has none of them.
    absent=''
    for d in /usr/local/share/zsh /usr/local/share/fish /usr/local/share/bash-completion \
             /usr/local/share/applications /usr/local/share/icons; do
        [ -e "$d" ] || absent+="$d"$'\n'
    done
    "$src"/packaging/install.sh
    while read -r p; do
        [ -e "$p" ] || fail "$p was not installed"
    done <<<"$expected"
    [ "$(command -v demoreel)" = /usr/local/bin/demoreel ] \
        || fail "demoreel on PATH is $(command -v demoreel)"
    # README's line brings every program a recording needs.
    for t in Xvfb xauth xdotool ffmpeg ffprobe dbus-daemon; do
        command -v "$t" >/dev/null || fail "$t did not come with README's install line"
    done
    help=$(PYTHONUTF8=1 LANG=fr_FR.UTF-8 demoreel --help)
    case $help in "utilisation :"*) ;; *) fail "demoreel --help is not in French";; esac
    [ "$(sha256sum </usr/local/share/demoreel/demoreel)" = "$(sha256sum <"$src"/demoreel)" ] \
        || fail "the installed script was changed"
    # Text is left out: README's line brings no font, and says check reports it.
    run_check
    case $distro in
    fedora)   [ "$rc" = 1 ] && grep -q 'dnf swap ffmpeg-free ffmpeg' <<<"$out" ;;
    opensuse) [ "$rc" = 1 ] && grep -q 'Packman' <<<"$out" ;;
    *)        [ "$rc" = 0 ] && grep -q 'record and shot: ready' <<<"$out" ;;
    esac || { echo "$out" >&2; fail "check did not say what was expected (exit $rc)"; }
    "$src"/packaging/install.sh --uninstall
    while read -r p; do
        [ ! -e "$p" ] && [ ! -L "$p" ] || fail "$p is left after --uninstall"
    done <<<"$expected"
    [ ! -e /usr/local/share/demoreel ] || fail "/usr/local/share/demoreel is left after --uninstall"
    while read -r d; do
        [ -z "$d" ] || [ ! -e "$d" ] || fail "$d, which the install made, is left after --uninstall"
    done <<<"$absent"
    echo "PASS ($distro, from source)"
    exit 0
fi

# DEMO-0068 INV-13: install from the published OBS repository, its key
# trusted, never with signature checks off. Here $distro is the target's
# package manager, and OBS_URL is its repository.
if [ "$build" = obs ]; then
    fail() { echo "FAIL ($OBS_TARGET, from OBS): $*" >&2; exit 1; }
    case $distro in
    apt)
        export DEBIAN_FRONTEND=noninteractive
        apt-get -qq -o Acquire::Retries=3 update
        apt-get -qq -o Acquire::Retries=3 install -y curl ca-certificates >/dev/null
        install -d /etc/apt/keyrings
        curl -fsSL "$OBS_URL/Release.key" -o /etc/apt/keyrings/demoreel.asc
        echo "deb [signed-by=/etc/apt/keyrings/demoreel.asc] $OBS_URL/ /" \
            > /etc/apt/sources.list.d/demoreel.list
        apt-get -qq -o Acquire::Retries=3 update
        install_pkg() { apt-get -qq -o Acquire::Retries=3 install -y demoreel >/dev/null; }
        remove_pkg() { apt-get -qq purge -y demoreel >/dev/null; }
        list_pkg() { dpkg -L demoreel; }
        pkg_version() { dpkg-query -W -f '${Version}' demoreel; }
        ;;
    dnf)
        command -v curl >/dev/null || dnf -q install -y curl >/dev/null
        curl -fsSL "$OBS_URL/$OBS_PROJECT.repo" -o /etc/yum.repos.d/demoreel.repo
        install_pkg() { dnf -q install -y demoreel >/dev/null; }
        remove_pkg() { dnf -q remove -y demoreel >/dev/null; }
        ;;
    zypper)
        zypper -q -n --gpg-auto-import-keys addrepo "$OBS_URL/$OBS_PROJECT.repo"
        install_pkg() { zypper -q -n --gpg-auto-import-keys install demoreel >/dev/null; }
        remove_pkg() { zypper -q -n remove demoreel >/dev/null; }
        ;;
    pacman)
        pacman-key --init >/dev/null 2>&1
        repo_id=${OBS_PROJECT//:/_}_$OBS_TARGET
        key=$(curl -fsSL "$OBS_URL/x86_64/$repo_id.key")
        pacman-key --add - <<<"$key" >/dev/null 2>&1
        pacman-key --lsign-key "$(gpg --with-colons --show-keys <<<"$key" | awk -F: '/^fpr/ {print $10; exit}')" >/dev/null 2>&1
        printf '[%s]\nServer = %s/$arch\n' "$repo_id" "$OBS_URL" >> /etc/pacman.conf
        pacman -Syu --noconfirm >/dev/null
        install_pkg() { pacman -S --noconfirm demoreel >/dev/null; }
        remove_pkg() { pacman -Rns --noconfirm demoreel >/dev/null; }
        list_pkg() { pacman -Qlq demoreel; }
        pkg_version() { pacman -Q demoreel | cut -d' ' -f2; }
        ;;
    *) fail "targets names an unknown package manager: $distro" ;;
    esac
    case $distro in dnf|zypper)
        list_pkg() { rpm -ql demoreel; }
        pkg_version() { rpm -q --qf '%{VERSION}-%{RELEASE}' demoreel; } ;;
    esac
    norec=''
fi

case $distro in
debian|ubuntu)
    export DEBIAN_FRONTEND=noninteractive
    apt-get -qq -o Acquire::Retries=3 update
    pkg=/w/demoreel_"$v"-1_all.deb
    install_pkg() { apt-get -qq -o Acquire::Retries=3 install -y "$@" "$pkg" >/dev/null; }
    norec=--no-install-recommends
    remove_pkg() { apt-get -qq purge -y demoreel >/dev/null; }
    list_pkg() { dpkg -L demoreel; }
    pkg_version() { dpkg-query -W -f '${Version}' demoreel; }
    ;;
fedora|opensuse)
    pkg=/w/demoreel-"$v"-1.noarch.rpm
    if [ "$distro" = fedora ]; then
        install_pkg() { dnf -q install -y "$pkg" >/dev/null; }
        norec=''
        remove_pkg() { dnf -q remove -y demoreel >/dev/null; }
    else
        # For the local file alone. --no-gpg-checks, a global option, would
        # also let an unsigned package in from the repositories.
        install_pkg() { zypper -q -n install --allow-unsigned-rpm \
            "${1:---recommends}" "$pkg" >/dev/null; }
        norec=--no-recommends
        remove_pkg() { zypper -q -n remove demoreel >/dev/null; }
    fi
    list_pkg() { rpm -ql demoreel; }
    pkg_version() { rpm -q --qf '%{VERSION}-%{RELEASE}' demoreel; }
    ;;
arch)
    pacman -Syu --noconfirm >/dev/null
    install_pkg() { pacman -U --noconfirm /w/demoreel-"$v"-1-any.pkg.tar.zst >/dev/null; }
    norec=''
    remove_pkg() { pacman -Rns --noconfirm demoreel >/dev/null; }
    list_pkg() { pacman -Qlq demoreel; }
    pkg_version() { pacman -Q demoreel | cut -d' ' -f2; }
    ;;
esac

if [ "$build" = build ]; then
    case $distro in
    debian)
        root=/tmp/deb
        DESTDIR=$root PREFIX=/usr "$src"/packaging/install.sh
        gzip -9n "$root"/usr/share/man/man1/demoreel.1
        install -Dm644 "$src"/LICENSE "$root"/usr/share/doc/demoreel/copyright
        mkdir "$root"/DEBIAN
        sed "s/@VERSION@/$v/" "$src"/packaging/debian-control > "$root"/DEBIAN/control
        dpkg-deb --root-owner-group --build "$root" /w/ >/dev/null
        ;;
    fedora)
        dnf -q install -y rpm-build >/dev/null
        mkdir -p /tmp/rpm/SOURCES
        cp /w/demoreel-"$v".tar.gz /tmp/rpm/SOURCES/
        rpmbuild -bb --quiet --define "_topdir /tmp/rpm" --define "ver $v" \
            "$src"/packaging/demoreel.spec
        cp /tmp/rpm/RPMS/noarch/demoreel-"$v"-1.noarch.rpm /w/
        ;;
    arch)
        # makepkg refuses root, so it runs as a user made for it.
        pacman -S --noconfirm --needed fakeroot binutils >/dev/null
        useradd -m build
        install -d -o build /tmp/arch
        cp /w/PKGBUILD /w/demoreel-"$v".tar.gz /tmp/arch/
        chown build /tmp/arch/*
        # INV-9: the filled PKGBUILD accepts the tarball beside it.
        (cd /tmp/arch && su build -c 'makepkg --verifysource' >/dev/null) \
            || fail "makepkg --verifysource rejected the tarball"
        # -d: building a script needs none of its run-time dependencies; the
        # install below pulls them in, and INV-4 checks it did.
        (cd /tmp/arch && su build -c 'makepkg -f -d' >/dev/null)
        cp /tmp/arch/demoreel-"$v"-1-any.pkg.tar.zst /w/
        ;;
    esac
    echo "BUILT ($distro)"
    exit 0
fi

# INV-5: without recommended packages, none of --gpu's programs comes along.
if [ -n "$norec" ]; then
    install_pkg "$norec"
    ! command -v cage >/dev/null || fail "cage came with a no-recommends install"
    remove_pkg
fi

install_pkg
# INV-1: the package's files are install.sh's, apart from the licence. pacman
# marks a folder with a trailing /, and Arch's image does not unpack manual
# pages, so a folder there may not be on disk to test.
listed=$(list_pkg | grep -v '/$' \
    | while read -r p; do [ -d "$p" ] && [ ! -L "$p" ] || echo "$p"; done \
    | grep -v '^/usr/share/\(licenses\|doc\)/demoreel/' \
    | sed 's/\.\(gz\|zst\|xz\|bz2\)$//' | sort)
[ "$listed" = "$staged" ] || {
    comm -3 <(echo "$staged") <(echo "$listed") >&2
    fail "the package's files are not install.sh's (left: staged only; indented: package only)"; }
# INV-2: the installed command finds its translations.
help=$(PYTHONUTF8=1 LANG=fr_FR.UTF-8 demoreel --help)
case $help in "utilisation :"*) ;; *) fail "demoreel --help is not in French";; esac
# INV-3: the installed script is the archive's, byte for byte.
# By checksum: Arch's image has no cmp.
[ "$(sha256sum </usr/share/demoreel/demoreel)" = "$(sha256sum <"$src"/demoreel)" ] \
    || fail "the installed script was changed"
# INV-4: every required program came from the distro's own repositories.
for t in python3 Xvfb xauth xdotool ffmpeg ffprobe dbus-daemon fc-match; do
    command -v "$t" >/dev/null || fail "$t is not installed"
done
# INV-5: with recommended packages, --gpu's programs come too. Not from
# OBS, whose packages name them through the same files (INV-13).
if [ "$distro" != arch ] && [ "$build" != obs ]; then
    for t in cage Xwayland wlr-randr wf-recorder; do
        command -v "$t" >/dev/null || fail "$t did not come as a recommended package"
    done
    # The window's PySide6 came too, where the distro has 6.8 or later.
    # Ubuntu 24.04 has no PySide6 at all.
    [ "$distro" = ubuntu ] || python3 -c 'from PySide6 import QtWidgets' \
        || fail "PySide6 did not come as a recommended package"
fi
# INV-6: it can record where the distro's ffmpeg has libx264, and says how to
# get one where it has not.
run_check
# Leap 16.0's own ffmpeg has no drawtext; Packman's, which check names there,
# has it (INV-6's one exception, OBS only).
grep -q 'text on a card or a caption: ready' <<<"$out" \
    || [ "${OBS_TARGET:-}" = openSUSE_Leap_16.0 ] \
    || { echo "$out" >&2; fail "check: text is not ready"; }
# From OBS, packaging/obs/targets says what check prints on each target.
[ "$build" = obs ] && distro=obs
case $distro in
obs)      [ "$rc" = "$EXPECT_RC" ] && grep -qF -- "$EXPECT_TEXT" <<<"$out" ;;
fedora)   [ "$rc" = 1 ] && grep -q 'dnf swap ffmpeg-free ffmpeg' <<<"$out" ;;
opensuse) [ "$rc" = 1 ] && grep -q 'Packman' <<<"$out" ;;
*)        [ "$rc" = 0 ] && grep -q 'record and shot: ready' <<<"$out" ;;
esac || { echo "$out" >&2; fail "check did not say what was expected (exit $rc)"; }
# INV-7: the package's version is the script's.
[ "$(demoreel --version)" = "demoreel $v" ] || fail "demoreel --version: $(demoreel --version)"
# OBS numbers its own builds, so there only the version part is checked.
case $(pkg_version) in
"$v-1") ;;
"$v-"*) [ "$build" = obs ] || fail "the package manager says version $(pkg_version)" ;;
*) fail "the package manager says version $(pkg_version)" ;;
esac
# INV-8: removing it removes everything it installed.
remove_pkg
while read -r p; do
    [ ! -e "$p" ] && [ ! -L "$p" ] || fail "$p is left after removal"
done <<<"$staged"
[ ! -e /usr/share/demoreel ] || fail "/usr/share/demoreel is left after removal"
echo "PASS (${OBS_TARGET:-$distro})"
EOF
}

# DEMO-0084 § 4.3, in the current folder: SHA256SUMS names exactly the other
# files there, none with a folder in its name, and every hash matches.
check_sums() {
    local listed present
    [ -f SHA256SUMS ] || { echo "there is no SHA256SUMS" >&2; return 1; }
    listed=$(awk '{ sub(/^\*/, "", $2); print $2 }' SHA256SUMS | sort)
    present=$(find . -maxdepth 1 -type f ! -name SHA256SUMS -printf '%f\n' | sort)
    if grep -q / <<<"$listed" || [ "$listed" != "$present" ]; then
        echo "SHA256SUMS does not name exactly the files beside it:" >&2
        diff <(echo "$listed") <(echo "$present") >&2 || true
        return 1
    fi
    if [ "$#" -gt 0 ] && [ "$listed" != "$(printf '%s\n' "$@" | sort)" ]; then
        echo "expected the four files for this release:" >&2
        printf '  %s\n' "$@" >&2
        return 1
    fi
    # --strict: without it a line that is no checksum is passed over, and the
    # file it names is not checked.
    sha256sum -c --strict --quiet SHA256SUMS
}

# DEMO-0084 § 4.2: the tag is signed by a key packaging/release-signers lists,
# and is this tag. git checks the signature alone (measured 2026-10-31), so an
# old signed object pushed under a new name passes it, and a signed tag can sit
# on a tree that is another version. The object may be given apart from the
# name, for one fetched somewhere other than refs/tags.
# git picks the program by the signature's kind, and a PGP one is judged by this
# machine's own keyring, not by the file: only an ssh signature may pass.
ssh_only=(-c gpg.program=false -c gpg.openpgp.program=false -c gpg.x509.program=false)
verify_tag() {  # tag [object]
    local tag=$1 object=${2:-refs/tags/$1} named version
    git "${ssh_only[@]}" -c gpg.ssh.allowedSignersFile=packaging/release-signers verify-tag "$object" >/dev/null || {
        echo "$tag is not signed by a key in packaging/release-signers" >&2
        return 1; }
    # Read to the end, or git is cut off part way through a long message.
    named=$(git cat-file tag "$object" | sed -n '1,/^$/s/^tag //p')
    [ "$named" = "$tag" ] || {
        echo "the signed object at $tag says it is the tag ${named:-<none>}" >&2
        return 1; }
    version=$(git show "$object^{commit}:demoreel" | sed -n 's/^__version__ = "\(.*\)"$/\1/p')
    [ "v$version" = "$tag" ] || {
        echo "$tag holds a demoreel whose __version__ is ${version:-<none>}" >&2
        return 1; }
    echo "$tag is signed by a key in packaging/release-signers, and names itself and its version"
}

# DEMO-0084 § 4.1's second source: the key on the GitHub account, which no file
# in the tree can change. Inside the release workflow this catches a mistake,
# such as a new key in the file and not on the account. It stops no attacker
# there: the workflow runs from the tag, which can delete this call (§ 6).
verify_tag_published() {  # tag object
    local signers rc=0
    signers=$(mktemp)
    gh api users/milnet01/ssh_signing_keys \
        --jq '.[] | "milnet01@users.noreply.github.com namespaces=\"git\" " + .key' > "$signers" \
        && [ -s "$signers" ] \
        && git "${ssh_only[@]}" -c gpg.ssh.allowedSignersFile="$signers" verify-tag "$2" >/dev/null 2>&1 || rc=$?
    rm -f "$signers"
    [ "$rc" = 0 ] || {
        echo "$1 is not signed by a key the GitHub account milnet01 publishes" >&2
        return 1; }
    echo "$1 is signed by a key the GitHub account milnet01 publishes"
}

# Whether a folder's files still hash as they did when built.
same_as_built() {  # folder, sha256sum's output then
    ( cd "$1" && sha256sum -c --quiet - <<<"$2" ) || {
        echo "a built file changed after its build, in the containers that test it" >&2
        return 1; }
}

# Build and test every package; with a folder, leave the release files there,
# built in the pinned images. In a subshell, for a trap of its own beside the
# gate's: any way out removes the work folder.
packages_check() (
    local out=$1 v work logs tree rev distro name build pids=() names=() failed=0 i built=''
    command -v podman >/dev/null || { echo "podman is not installed" >&2; return 1; }
    v=$(tool_version)
    work=$(mktemp -d)
    # Beside the folder a read-only container sees, not in it.
    logs=$work.logs
    mkdir "$logs"
    trap 'rm -rf "$work" "$logs"' EXIT
    # The tree as it stands, tracked and new files alike, as the parity leg runs
    # it. On a clean tree that is HEAD's, and then HEAD is archived, so a
    # release's tarball carries the tagged commit's time and nothing of this run.
    tree=$(GIT_INDEX_FILE="$work/index" bash -c 'git read-tree HEAD && git add -A && git write-tree')
    rev=$tree
    [ "$tree" = "$(git rev-parse 'HEAD^{tree}')" ] && rev=HEAD
    # Release files come from the tagged commit alone (DEMO-0084 § 4.2), even if
    # a later step comes to write into the workspace before this one.
    if [ -n "$out" ] && [ "$rev" != HEAD ]; then
        echo "--out builds release files, and the tree differs from HEAD:" >&2
        git status --short >&2
        return 1
    fi
    git archive --prefix="demoreel-$v/" "$rev" | gzip -n > "$work/demoreel-$v.tar.gz"
    sed -e "s/@VERSION@/$v/" \
        -e "s/@SHA256@/$(sha256sum "$work/demoreel-$v.tar.gz" | cut -d' ' -f1)/" \
        packaging/PKGBUILD > "$work/PKGBUILD"
    # INV-5 for Arch, which installs no optional dependency itself.
    for t in cage xorg-xwayland wlr-randr wf-recorder; do
        grep -q "^depends=.*\b$t\b" "$work/PKGBUILD" && { echo "PKGBUILD requires $t" >&2; return 1; }
        grep -q "'$t: " "$work/PKGBUILD" || { echo "PKGBUILD does not offer $t" >&2; return 1; }
    done
    pkg_container_script > "$work/test.sh"
    # README § Install from source's line per distro, from the table README is
    # held to (the install-lines step), without its sudo.
    python3 - "$work" <<'DEPSPY' || return 1
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
programs = demoreel.required_programs(False, True)
for distro, family in (("debian", "apt"), ("ubuntu", "apt"), ("fedora", "dnf"),
                       ("opensuse", "zypper"), ("arch", "pacman")):
    command, names = demoreel.PACKAGES[family]
    line = " ".join([command, *dict.fromkeys(names[p] for p in programs if p in names)])
    with open(f"{sys.argv[1]}/deps-{distro}", "w", encoding="utf-8") as f:
        f.write(line.removeprefix("sudo ") + "\n")
DEPSPY
    # A build wave, whose containers do nothing but build, then the waves that
    # install. Those mount the work folder read-only: they run other people's
    # packages as root, and the files they test are the ones attached. Each
    # container is a clean image, pulled again when its tag has moved, so a
    # renamed dependency fails here first. Only the downloaded packages carry
    # over, one folder per distro (DEMO-0277); no wave holds a distro twice, so
    # no two containers share a folder.
    local cache=${XDG_CACHE_HOME:-$HOME/.cache}/demoreel-ci at access image
    run_wave() {
        local wave_t0=$SECONDS wave=$*
        pids=() names=()
        while [ $# -gt 0 ]; do
            distro=$1 build=$2; shift 2
            name=$distro-$build
            access=,ro; [ "$build" = build ] && access=''
            # break, not return: the containers started already are waited for
            # below, before the folders they use are removed.
            image=$(pkg_image "$out" "$distro") || { failed=1; break; }
            case $distro in
            debian|ubuntu) at=/var/cache/apt/archives ;;
            fedora)        at=/var/cache/libdnf5 ;;
            opensuse)      at=/var/cache/zypp/packages ;;
            arch)          at=/var/cache/pacman/pkg ;;
            esac
            mkdir -p "$cache/$distro"
            podman run --rm --name "demoreel-pkg-$$-$name" --pull=newer -v "$work:/w:z$access" -v "$cache/$distro:$at:z" "$image" \
                bash /w/test.sh "$distro" "$build" "$v" > "$logs/$name.log" 2>&1 &
            pids+=($!) names+=("$name")
        done
        for i in "${!pids[@]}"; do
            if wait "${pids[$i]}"; then
                tail -1 "$logs/${names[$i]}.log"
            else
                echo "the ${names[$i]} container failed; its output:" >&2
                cat "$logs/${names[$i]}.log" >&2
                failed=1
            fi
        done
        echo "wave took $((SECONDS - wave_t0))s: $wave"
        ! $count_waves || tasks +1
    }
    # One gate's containers at a time use the cache: a second gate run, from
    # another session, waits here rather than share the folders (DEMO-0356).
    # The lock goes when this subshell ends.
    mkdir -p "$cache"
    local cache_lock
    exec {cache_lock}>"$cache/.lock"
    if ! flock -n "$cache_lock"; then
        echo "note: another gate run is using $cache; waiting for it" >&2
        flock -w 3600 "$cache_lock" || { echo "the package cache stayed in use for an hour" >&2; return 1; }
    fi
    # Check the host's inputs before trusting any subsequent container tests.
    built=$(cd "$work" && sha256sum "demoreel-$v.tar.gz" PKGBUILD test.sh deps-*)
    run_wave debian build fedora build arch build
    if [ "$failed" = 0 ] && ! same_as_built "$work" "$built"; then
        failed=1
    fi
    # The packages, once the containers that build them have stopped.
    if [ "$failed" = 0 ]; then
        built+=$'\n'$(cd "$work" && sha256sum "demoreel_$v-1_all.deb" "demoreel-$v-1.noarch.rpm")
        run_wave debian test fedora test arch test ubuntu test opensuse test
    fi
    # The install from source, in a clean container of each distro.
    [ "$failed" = 0 ] && run_wave debian source ubuntu source \
        fedora source opensuse source arch source
    # Downloads no run has read for 30 days. Through podman unshare, because a
    # package manager's own download user owns some of what it leaves there.
    # The lock stays: a new file in its place would let two runs in.
    podman unshare find "$cache" -type f ! -path "$cache/.lock" -atime +30 -delete \
        || echo "note: could not prune $cache" >&2
    # What was built is what was tested, and what goes out.
    if [ "$failed" = 0 ] && ! same_as_built "$work" "$built"; then
        failed=1
    fi
    if [ "$failed" = 0 ] && [ -n "$out" ]; then
        mkdir -p "$out"
        cp "$work/demoreel_$v-1_all.deb" "$work/demoreel-$v-1.noarch.rpm" \
            "$work/demoreel-$v.tar.gz" "$work/PKGBUILD" "$out/"
        # DEMO-0084 § 4.3: the sums of those four, by name, checked in place.
        ( cd "$out" && sha256sum "demoreel_$v-1_all.deb" "demoreel-$v-1.noarch.rpm" \
            "demoreel-$v.tar.gz" PKGBUILD > SHA256SUMS && check_sums ) || failed=1
    fi
    return "$failed"
)

if [ "${1:-}" = "--packages" ]; then
    # Called directly it always runs, and fails rather than skips when it cannot.
    out=''
    if [ "${2:-}" = "--out" ]; then
        out=${3:?--out needs a folder}
        mkdir -p "$out" && out=$(cd "$out" && pwd)
    fi
    count_waves=true; tasks 3
    packages_check "$out"
    echo "every package installed and ran on every distro it targets"
    exit 0
fi

# DEMO-0068 INV-13: after an OBS submit, install the published package from
# its repository in a clean container of every target in packaging/obs/targets,
# and run the same checks as --packages. It reads a live repository, so the
# full gate does not run it.
if [ "${1:-}" = "--obs-check" ]; then
    command -v podman >/dev/null || { echo "podman is not installed" >&2; exit 1; }
    targets=$(awk '$1 !~ /^(#|$)/' packaging/obs/targets)
    tasks "$(grep -c . <<<"$targets" || true)"
    v=$(tool_version)
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    # INV-3 compares the installed script with the release's own tarball.
    gh release download "v$v" --repo milnet01/demoreel --dir "$work" \
        --pattern "demoreel-$v.tar.gz" \
        || { echo "release v$v has no demoreel-$v.tar.gz attached" >&2; exit 1; }
    pkg_container_script > "$work/test.sh"
    # The project the other OBS scripts work on. Its package name is not asked
    # for: a repository is a project's, and serves the recipes' own name.
    # shellcheck source=packaging/obs/obs-env.sh
    . packaging/obs/obs-env.sh
    base=https://download.opensuse.org/repositories/${project//:/:/}
    pids=() names=() failed=0
    while read -r name _path image manager rc text; do
        [ -n "$name" ] || continue
        (
            status=0
            podman run --rm --pull=newer -v "$work:/w:z,ro" \
                -e OBS_TARGET="$name" -e OBS_URL="$base/$name" -e OBS_PROJECT="$project" \
                -e EXPECT_RC="$rc" -e EXPECT_TEXT="$text" \
                "$image" bash /w/test.sh "$manager" obs "$v" || status=$?
            tasks +1
            exit "$status"
        ) > "$work/$name.log" 2>&1 &
        pids+=($!) names+=("$name")
    done <<<"$targets"
    for i in "${!pids[@]}"; do
        if wait "${pids[$i]}"; then
            tail -1 "$work/${names[$i]}.log"
        else
            echo "the ${names[$i]} container failed; its output:" >&2
            cat "$work/${names[$i]}.log" >&2
            failed=1
        fi
    done
    [ "$failed" = 0 ] || exit 1
    echo "demoreel $v installed from $project on OBS and ran on every target"
    exit 0
fi

# DEMO-0084 § 4.2: will this clone sign the next release tag with a key
# packaging/release-signers lists? It signs a test message with the
# configured key and verifies it against that file. cut-release runs it
# before bumping anything (.claude/bump.json's publish_precheck). It reads
# local configuration, so the full gate does not run it.
if [ "${1:-}" = "--signing-check" ]; then
    signers=packaging/release-signers
    [ "$(git config --get tag.gpgSign || true)" = true ] \
        || { echo "tag.gpgSign is not true in this clone (CONTRIBUTING.md § Cutting a release)" >&2; exit 1; }
    [ "$(git config --get gpg.format || true)" = ssh ] \
        || { echo "gpg.format is not ssh in this clone (CONTRIBUTING.md § Cutting a release)" >&2; exit 1; }
    key=$(git config --get user.signingkey || true)
    [ -n "$key" ] && [ -r "$key" ] \
        || { echo "user.signingkey does not name a readable key file: ${key:-<unset>}" >&2; exit 1; }
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    echo "demoreel release signing check" > "$work/msg"
    ssh-keygen -Y sign -n git -f "$key" "$work/msg" 2>/dev/null \
        || { echo "could not sign with $key" >&2; exit 1; }
    principal=$(ssh-keygen -Y find-principals -f "$signers" -s "$work/msg.sig" 2>/dev/null | head -1 || true)
    if [ -z "$principal" ] || ! ssh-keygen -Y verify -f "$signers" -I "$principal" -n git \
        -s "$work/msg.sig" < "$work/msg" >/dev/null 2>&1; then
        echo "$key is not a key $signers lists" >&2
        exit 1
    fi
    echo "release tags will be signed with $(ssh-keygen -lf "$key" | cut -d' ' -f2)"
    # cut-release runs this before it bumps anything, so the note comes in time.
    release_images_note
    exit 0
fi

# It needs the tag object present locally.
if [ "${1:-}" = "--verify-tag" ]; then
    verify_tag "${2:?--verify-tag needs a tag}"
    exit 0
fi

# DEMO-0084 § 4.4: the release job's first check, before anything is built. The
# tree that will be built is the signed tag's, and the commit the build record
# will name. The tag object is fetched by name, so this never depends on what
# the checkout fetched.
if [ "${1:-}" = "--verify-release" ]; then
    tag=${2:?--verify-release needs a tag}
    git fetch --quiet --no-tags origin "+refs/tags/$tag:refs/tags/$tag"
    verify_tag "$tag"
    verify_tag_published "$tag" "refs/tags/$tag"
    head=$(git rev-parse HEAD)
    [ "$head" = "$(git rev-parse "refs/tags/$tag^{commit}")" ] || {
        echo "the tree checked out is $head, and $tag is $(git rev-parse "refs/tags/$tag^{commit}")" >&2
        exit 1; }
    # GitHub signs the build record with this commit, whatever is checked out.
    [ "${GITHUB_SHA:-$head}" = "$head" ] || {
        echo "this run started from $GITHUB_SHA, and $tag is now $head" >&2
        exit 1; }
    [ -z "$(git status --porcelain)" ] || {
        echo "the tree to build differs from $tag:" >&2
        git status --porcelain >&2
        exit 1; }
    echo "the tree to build is $tag, commit $head"
    exit 0
fi

# DEMO-0084 § 4.4. May these files go on this release? A release holding
# SHA256SUMS has a whole set, because SHA256SUMS goes last. Replacing one is a
# decision, and deleting its SHA256SUMS is how it is made.
release_assets() {  # tag
    local v=${1#v}
    printf '%s\n' "demoreel_${v}-1_all.deb" "demoreel-$v-1.noarch.rpm" "demoreel-$v.tar.gz" PKGBUILD
}

release_ready() {  # tag folder
    local names assets=()
    [[ $1 =~ ^v[0-9][0-9A-Za-z._+-]*$ ]] || { echo "expected a version tag, got $1" >&2; return 1; }
    names=$(gh release view "$1" --repo "${GITHUB_REPOSITORY:-milnet01/demoreel}" \
            --json assets --jq '.assets[].name') || {
        echo "could not read what $1 already has" >&2; return 1; }
    if grep -qxF SHA256SUMS <<<"$names"; then
        echo "$1 already has a whole set of files, so this run replaces nothing." >&2
        echo "To replace them: gh release delete-asset $1 SHA256SUMS --yes, then re-run." >&2
        return 1
    fi
    mapfile -t assets < <(release_assets "$1")
    ( cd "$2" && check_sums "${assets[@]}" ) || { echo "the files to attach fail their SHA256SUMS" >&2; return 1; }
    echo "$1 can take these files"
}

# Everything else first, so a reader never sees sums for files not yet there.
# After a failure part-way there is no SHA256SUMS on the page, which marks the
# set as unfinished, and a re-run replaces whatever did arrive.
release_attach() {  # tag folder
    local repo=${GITHUB_REPOSITORY:-milnet01/demoreel} upload_first=()
    release_ready "$1" "$2"
    mapfile -t upload_first < <(release_assets "$1")
    gh release upload "$1" "${upload_first[@]/#/"$2/"}" --clobber --repo "$repo"
    gh release upload "$1" "$2/SHA256SUMS" --clobber --repo "$repo"
    echo "$1 has its files"
}

if [ "${1:-}" = "--release-ready" ]; then
    release_ready "${2:?--release-ready needs a tag}" "${3:?--release-ready needs a folder}"
    exit 0
fi

if [ "${1:-}" = "--release-attach" ]; then
    release_attach "${2:?--release-attach needs a tag}" "${3:?--release-attach needs a folder}"
    exit 0
fi

# DEMO-0084 § 4.5: what SECURITY.md tells a user to do, against a published
# release. It reads a live release, so the full gate does not run it.
if [ "${1:-}" = "--release-check" ]; then
    tag=${2:?--release-check needs a tag}
    command -v gh >/dev/null || { echo "gh is not installed" >&2; exit 1; }
    work=$(mktemp -d)
    # Fetched to a ref of its own. Over the local tag, a moved tag would destroy
    # the good copy it should be compared with.
    fetched_ref=refs/demoreel-release-check/$$
    trap 'rm -rf "$work"; git update-ref -d "$fetched_ref" 2>/dev/null || true' EXIT
    git fetch --quiet --no-tags origin "+refs/tags/$tag:$fetched_ref"
    fetched=$(git rev-parse "$fetched_ref")
    if ! own=$(git rev-parse -q --verify "refs/tags/$tag"); then
        echo "note: this clone has no local $tag tag to compare with GitHub's" >&2
    elif [ "$own" != "$fetched" ]; then
        echo "$tag has moved: GitHub's is $fetched, and this clone's is $own" >&2
        exit 1
    fi
    verify_tag "$tag" "$fetched_ref"
    verify_tag_published "$tag" "$fetched_ref"
    gh release download "$tag" --repo milnet01/demoreel --dir "$work/assets"
    ( cd "$work/assets" && check_sums ) || { echo "$tag's assets fail their SHA256SUMS" >&2; exit 1; }
    # By digest as well as by name: the name alone passes for a tag that was
    # moved to another commit for the build and moved back afterwards.
    commit=$(git rev-parse "$fetched_ref^{commit}")
    for f in "$work"/assets/*; do
        gh attestation verify "$f" --repo milnet01/demoreel --source-ref "refs/tags/$tag" \
            --source-digest "$commit" \
            --signer-workflow milnet01/demoreel/.github/workflows/release.yml >/dev/null \
            || { echo "${f##*/} has no build record from release.yml at $tag, commit $commit" >&2; exit 1; }
    done
    echo "$tag: every file matches SHA256SUMS and has a build record from the signed commit $commit"
    release_images_note
    exit 0
fi

# DEMO-0252: what each command costs, against the figures in PERF_BASELINE.
# ./ci.sh --perf measures and compares, and fails on CPU time or peak memory
# over 1.5 times the baseline. Wall time is recorded and never judged: it moves
# with whatever else the machine is doing. Run by hand before a release; the
# gate does not run it, since it takes minutes and needs a quiet machine.
# ./ci.sh --perf-baseline measures and replaces the figures. Do that only when a
# change has been accepted as worth its cost, and commit the file.
# ./ci.sh --perf-compare BASELINE RESULTS is the comparison alone.
#
# The figures belong to one machine and one ffmpeg, which the file's header
# names, because ffmpeg's threads and so its memory follow the core count.
PERF_BASELINE=docs/perf-baseline.tsv

perf_compare() {  # baseline results; exit 1 when a figure is over the limit
    python3 - "$1" "$2" <<'PERFPY'
import sys

LIMIT = 1.5

def read(path):
    notes, rows = {}, {}
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        if line.startswith("#"):
            key, _, value = line[1:].partition(":")
            notes[key.strip()] = value.strip()
        elif line and not line.startswith("case\t"):
            case, wall, cpu, peak = line.split("\t")
            rows[case] = (float(wall), float(cpu), float(peak))
    return notes, rows

(base_notes, base), (now_notes, now) = read(sys.argv[1]), read(sys.argv[2])
for key in ("machine", "ffmpeg"):
    if base_notes.get(key) != now_notes.get(key):
        print(f"note: the baseline's {key} is {base_notes.get(key)}, this run's is "
              f"{now_notes.get(key)}, so the comparison means less")
print(f"{'case':<12} {'wall s':>7} {'CPU s':>7} {'was':>7} {'peak MB':>8} {'was':>7}")
over = []
for case, (wall, cpu, peak) in now.items():
    if case not in base:
        print(f"{case:<12} {wall:7.1f} {cpu:7.1f} {'-':>7} {peak:8.0f} {'-':>7}  no baseline")
        continue
    _, cpu_was, peak_was = base[case]
    print(f"{case:<12} {wall:7.1f} {cpu:7.1f} {cpu_was:7.1f} {peak:8.0f} {peak_was:7.0f}")
    for what, value, was, unit in (("CPU time", cpu, cpu_was, "s"),
                                   ("peak memory", peak, peak_was, "MB")):
        if value > LIMIT * was:
            over.append(f"OVER: {case}: {what} {value:.1f} {unit} is more than "
                        f"{LIMIT} times the baseline's {was:.1f} {unit}")
for case in base:
    if case not in now:
        print(f"not measured: {case}")
print("\n".join(over) if over else f"nothing is over {LIMIT} times the baseline")
if over:
    print("Other work on the machine can do this to a short command: run --perf again "
          "before looking for a cause. A real rise repeats.")
sys.exit(1 if over else 0)
PERFPY
}

perf_measure() {  # work folder and results file
    python3 - "$PWD/demoreel" "$1" "$2" <<'PERFPY'
import os, platform, shutil, signal, statistics, subprocess, sys, time

DR, work, results = sys.argv[1:]
RUNS, BUSY_LOAD = 3, 10
checkout = os.getcwd()

load = os.getloadavg()[0]
if load >= BUSY_LOAD:
    sys.exit(f"the load average is {load:.1f}, and these figures need it below "
             f"{BUSY_LOAD}. Try again when the machine is quiet.")
for tool in ("ffmpeg", "xterm"):
    if not shutil.which(tool):
        sys.exit(f"missing: {tool}")
os.chdir(work)

# Every input comes from ffmpeg, so a figure does not depend on what an app drew.
subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i",
                "testsrc2=size=1600x1000:rate=30:duration=20", "-c:v", "libx264",
                "-pix_fmt", "yuv420p", "rec.mp4"], stdin=subprocess.DEVNULL, check=True)
with open("film.txt", "w", encoding="utf-8") as f:
    f.write('''card 3 background #0f766e,#6d28d9,#9f1239 fade-in 0.5
  text "A title"
clip rec.mp4 from 1 to 9 window 80 push 4 crossfade 0.5
  text "Look at this" from 2 to 7 fade-in 0.3 fade-out 0.3
clip rec.mp4 from 9 to 17 window 80 crossfade 0.5 wipeleft
  zoom 2 x 60 y 40 from 10 to 13
card 2 fade-out 0.5
  text "The end"
''')
# Peak memory once grew with a film's scenes, and this is the case that shows it.
with open("film24.txt", "w", encoding="utf-8") as f:
    f.writelines(f"clip rec.mp4 from {i % 9 * 2} to {i % 9 * 2 + 2} window 80\n"
                 for i in range(24))
# Five videos at 1080p and 60 a second, the case DEMO-0285 was asked to hold.
subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i",
                "testsrc2=size=1920x1080:rate=60:duration=6", "-c:v", "libx264",
                "-pix_fmt", "yuv420p", "rec60.mp4"], stdin=subprocess.DEVNULL, check=True)
with open("split.txt", "w", encoding="utf-8") as f:
    f.write("split show 3\n" + "  slice rec60.mp4\n" * 5 + "  slide 2 at 2\n")

CASES = [
    ("check", ["check"]),
    ("record", ["record", "-n", "perf", "-o", "out.mp4", "-d", "10", "--", "xterm"]),
    ("record-gpu", ["record", "--gpu", "-n", "perf", "-o", "out.mp4", "-d", "10", "--", "xterm"]),
    ("shot", ["shot", "-o", "out.png", "--", "xterm"]),
    ("trim", ["trim", "rec.mp4", "-o", "out.mp4", "--from", "2", "--to", "18"]),
    ("caption", ["caption", "rec.mp4", "-o", "out.mp4", "--text", "Hello there",
                 "--from", "2", "--to", "8"]),
    ("join", ["join", "rec.mp4", "rec.mp4", "-o", "out.mp4", "--crossfade", "0.5"]),
    ("card", ["card", "-o", "out.mp4", "-d", "5", "--text", "A title"]),
    ("edit", ["edit", "film.txt", "-o", "out.mp4"]),
    ("edit-24", ["edit", "film24.txt", "-o", "out.mp4"]),
    ("edit-split", ["edit", "split.txt", "-o", "out.mp4"]),
    ("motion", ["motion", "rec.mp4"]),
    ("poster", ["poster", "rec.mp4", "-o", "out.png", "-t", "5"]),
    ("thumbnail", ["thumbnail", "rec.mp4", "-o", "out.png", "-t", "5", "--text", "A title"]),
    ("sheet", ["sheet", "rec.mp4", "-o", "out.png", "--every", "2"]),
    ("window", ["window"]),
]
GPU_TOOLS = ("cage", "Xwayland", "wlr-randr", "wf-recorder")
WINDOW_IDLE = 10

def once(name, args):
    """One run: wall s, CPU s (user + system, children included) and peak MB.

    ru_maxrss is the largest single process among the command and the children
    it waited for, not their sum, and it is the figure GNU time prints.
    """
    for leftover in ("out.mp4", "out.png"):
        if os.path.exists(leftover):
            os.remove(leftover)
    with open("stderr", "w") as err:
        begun = time.monotonic()
        proc = subprocess.Popen([DR, *args], stdin=subprocess.DEVNULL,
                                stdout=subprocess.DEVNULL, stderr=err)
        _, status, used = os.wait4(proc.pid, 0)
        wall = time.monotonic() - begun
        proc.returncode = os.waitstatus_to_exitcode(status)
    if proc.returncode:
        with open("stderr") as err:
            tail = err.read()[-1000:]
        sys.exit(f"{name} failed with exit status {proc.returncode}:\n{tail}")
    return wall, used.ru_utime + used.ru_stime, used.ru_maxrss / 1024

def window_once():
    """The window, on an Xvfb of its own: wall s is the seconds until it is
    shown, its start-up time. CPU s and peak MB take in WINDOW_IDLE seconds
    left alone after that, so a window that works while idle costs CPU here.
    It is then ended by SIGTERM; TMPDIR keeps the folder it would have
    removed inside the work folder."""
    r, w = os.pipe()
    xvfb = subprocess.Popen(["Xvfb", "-displayfd", str(w), "-screen", "0", "1280x800x24",
                             "-nolisten", "tcp"], pass_fds=(w,), stdin=subprocess.DEVNULL,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    os.close(w)
    with os.fdopen(r) as told:
        number = told.readline().strip()
    env = {**os.environ, "DISPLAY": f":{number}", "WAYLAND_DISPLAY": "",
           "XDG_SESSION_TYPE": "x11", "TMPDIR": work}
    env.pop("WAYLAND_SOCKET", None)
    try:
        with open("stderr", "w") as err:
            begun = time.monotonic()
            proc = subprocess.Popen([DR, "window"], env=env, stdin=subprocess.DEVNULL,
                                    stdout=subprocess.DEVNULL, stderr=err)
            shown, waited = None, 0
            while shown is None and time.monotonic() - begun < 30:
                waited, status, used = os.wait4(proc.pid, os.WNOHANG)
                if waited:
                    break
                found = subprocess.run(["xdotool", "search", "--onlyvisible", "--name",
                                        "^demoreel$"], env=env, capture_output=True)
                if found.stdout.strip():
                    shown = time.monotonic() - begun
                else:
                    time.sleep(0.05)
            if shown is not None:
                time.sleep(WINDOW_IDLE)
            if not waited:
                os.kill(proc.pid, signal.SIGTERM)
                _, status, used = os.wait4(proc.pid, 0)
            proc.returncode = os.waitstatus_to_exitcode(status)
    finally:
        xvfb.terminate()
        xvfb.wait()
    if shown is None:
        with open("stderr") as err:
            tail = err.read()[-1000:]
        sys.exit(f"window did not show within 30 s:\n{tail}")
    return shown, used.ru_utime + used.ru_stime, used.ru_maxrss / 1024

def first_line(*argv):
    done = subprocess.run(argv, cwd=checkout, capture_output=True, text=True,
                          stdin=subprocess.DEVNULL)
    return (done.stdout.splitlines() or ["unknown"])[0]

model = next((line.split(":", 1)[1].strip() for line in open("/proc/cpuinfo")
              if line.startswith("model name")), platform.machine())
# The queue's count (see tasks in ci.sh). A case counts as it ends, a skip too.
def tasks(count):
    if shutil.which("quiet-machine"):
        subprocess.run(["quiet-machine", "tasks", count], capture_output=True)

rows = []
tasks(str(len(CASES)))
for done, (name, args) in enumerate(CASES):
    if done:
        tasks("+1")
    missing = [t for t in GPU_TOOLS if name == "record-gpu" and not shutil.which(t)]
    if name == "window" and subprocess.run(["python3", "-c", "import PySide6"],
                                           capture_output=True).returncode:
        missing = ["PySide6"]
    if missing:
        print(f"skipped {name}: missing {', '.join(missing)}", flush=True)
        continue
    print(f"measuring {name}, {RUNS} runs", flush=True)
    runs = [window_once() if name == "window" else once(name, args) for _ in range(RUNS)]
    rows.append((name, *(statistics.median(column) for column in zip(*runs))))
tasks("+1")

with open(results, "w", encoding="utf-8") as f:
    f.write("# demoreel's figures for ./ci.sh --perf, the median of "
            f"{RUNS} runs. Made by ./ci.sh --perf-baseline.\n"
            f"# date: {time.strftime('%Y-%m-%d')}\n"
            f"# commit: {first_line('git', 'rev-parse', '--short', 'HEAD')}\n"
            f"# machine: {model}, {os.cpu_count()} threads\n"
            f"# ffmpeg: {first_line('ffmpeg', '-version')}\n"
            "# wall_s and cpu_s are seconds, cpu_s user + system with children. "
            "peak_mb is the largest single process.\n"
            f"# window's wall_s is its start-up; its cpu_s adds {WINDOW_IDLE} s idle.\n"
            "case\twall_s\tcpu_s\tpeak_mb\n")
    for name, wall, cpu, peak in rows:
        f.write(f"{name}\t{wall:.2f}\t{cpu:.2f}\t{peak:.0f}\n")
PERFPY
}

if [ "${1:-}" = "--perf-compare" ]; then
    perf_compare "${2:?usage: ./ci.sh --perf-compare BASELINE RESULTS}" \
        "${3:?usage: ./ci.sh --perf-compare BASELINE RESULTS}"
    exit
fi

if [ "${1:-}" = "--perf" ]; then
    [ -f "$PERF_BASELINE" ] || { echo "no $PERF_BASELINE: make it with ./ci.sh --perf-baseline" >&2; exit 2; }
    perf_work=$(mktemp -d)
    trap 'rm -rf "$perf_work"' EXIT
    perf_now=$perf_work/results
    perf_measure "$perf_work" "$perf_now"
    perf_compare "$PERF_BASELINE" "$perf_now"
    exit
fi

if [ "${1:-}" = "--perf-baseline" ]; then
    perf_work=$(mktemp -d)
    trap 'rm -rf "$perf_work"' EXIT
    perf_now=$perf_work/results
    perf_measure "$perf_work" "$perf_now"
    cp "$perf_now" "$PERF_BASELINE.new"
    mv "$PERF_BASELINE.new" "$PERF_BASELINE"
    echo "wrote $PERF_BASELINE; commit it"
    exit 0
fi

# The decision itself, not just the glob it turns on. Callers hand over the
# changed paths and run ./ci.sh with whatever comes out, so nobody reimplements
# the matching. Empty input prints nothing: a change set we cannot see gets the
# full gate.
docs_mode() {
    local globs path g matched seen=false
    IFS='|' read -r -a globs <<<"$DOCS_GLOB"
    while IFS= read -r path || [ -n "$path" ]; do
        [ -z "$path" ] && continue
        seen=true
        matched=false
        for g in "${globs[@]}"; do
            # shellcheck disable=SC2053  # $g is a glob here, deliberately
            [[ $path == $g ]] && { matched=true; break; }
        done
        if ! $matched; then
            return 0
        fi
    done
    if $seen; then
        printf '%s\n' '--docs'
    fi
}

if [ "${1:-}" = "--docs-mode" ]; then
    docs_mode
    exit 0
fi

# The same decision over a range. --no-renames lists a
# rename's old name as well as its new one: `git mv packaging/install.sh
# packaging/install.md` otherwise reads as a change to documentation alone.
docs_mode_between() {
    local changed_paths
    changed_paths=$(git diff --name-only --no-renames "$1" "$2" 2>/dev/null) || {
        echo "no resolvable range, so the full gate runs" >&2
        return 0
    }
    docs_mode <<<"$changed_paths"
}
if [ "${1:-}" = "--docs-mode-between" ]; then
    docs_mode_between "${2:?needs two commits}" "${3:?needs two commits}"
    exit 0
fi

github_passed_base() {
    local runs heads sha
    if [ -z "${GH_TOKEN:-}" ]; then
        echo "no GitHub token, so the full gate runs" >&2
        return 1
    fi
    if [ -z "${GITHUB_REPOSITORY:-}" ] || [ -z "${GITHUB_REF_NAME:-}" ]; then
        echo "no GitHub repository or branch, so the full gate runs" >&2
        return 1
    fi
    # GitHub lists newest first. Bound the lookup even after a branch was rewritten.
    if ! runs=$(timeout -k 2s 30s gh api --method GET "repos/$GITHUB_REPOSITORY/actions/workflows/ci.yml/runs" \
            -f branch="$GITHUB_REF_NAME" -f event=push -f status=success -F per_page=100 2>/dev/null); then
        echo "could not read passing GitHub runs, so the full gate runs" >&2
        return 1
    fi
    if ! heads=$(python3 -c '
import json, re, sys
runs = json.load(sys.stdin)["workflow_runs"]
if not isinstance(runs, list) or len(runs) > 100:
    sys.exit(1)
for run in runs:
    if (run["head_branch"] != sys.argv[1] or run["event"] != "push"
            or run["status"] != "completed" or run["conclusion"] != "success"
            or not re.fullmatch(r"[0-9a-f]{40}", run["head_sha"])):
        sys.exit(1)
    print(run["head_sha"])
' "$GITHUB_REF_NAME" <<<"$runs" 2>/dev/null); then
        echo "unexpected GitHub run data, so the full gate runs" >&2
        return 1
    fi
    while IFS= read -r sha; do
        if [ -n "$sha" ] && git merge-base --is-ancestor "$sha" "$HEAD_SHA" 2>/dev/null; then
            printf '%s\n' "$sha"
            return 0
        fi
    done <<<"$heads"
    echo "no passing GitHub run at an ancestor, so the full gate runs" >&2
    return 1
}

# A push's previous tip may never have passed. A pull request still covers
# its whole diff, and a run started by hand gets the full gate.
if [ "${1:-}" = "--github-mode" ]; then
    if [ -z "${HEAD_SHA:-}" ] || ! git cat-file -e "$HEAD_SHA^{commit}" 2>/dev/null; then
        echo "no resolvable range, so the full gate runs" >&2
        exit 0
    fi
    case "${EVENT_NAME:-}" in
        pull_request) base=${PR_BASE_SHA:-} ;;
        push) base=$(github_passed_base) || exit 0 ;;
        *) base='' ;;
    esac
    if [ -n "$base" ] && git cat-file -e "$base^{commit}" 2>/dev/null; then
        docs_mode_between "$base" "$HEAD_SHA"
    else
        echo "no resolvable range, so the full gate runs" >&2
    fi
    exit 0
fi

DOCS_ONLY=false
[ "${1:-}" = "--docs" ] && DOCS_ONLY=true
FINISHING_ONLY=false
[ "${1:-}" = "--finishing" ] && FINISHING_ONLY=true

# Each step ends with "took 1.2s: NAME", which ./ci.sh --summary ranks
# (DEMO-0277). The line names its step because a header is not always the
# step a time belongs to. A step that fails prints no time.
since() {  # start, in microseconds -> seconds since then, one decimal
    local us=$(( ${EPOCHREALTIME/./} - $1 ))
    printf '%d.%d' $(( us / 1000000 )) $(( us / 100000 % 10 ))
}
step_end() {
    [ -n "${step_t0:-}" ] || return 0
    local took; took=$(since "$step_t0")
    printf 'took %ss: %s\n' "$took" "$step_name"
    [ -z "$gate_steps_file" ] || printf '%s\t%s\n' "$took" "$step_name" >>"$gate_steps_file"
    step_t0=
    gate_done=$((gate_done + 1)); tasks +1
}
step() {
    step_end
    printf '\n=== %s ===\n' "$1"
    step_name=$1; step_t0=${EPOCHREALTIME/./}
}
gate_end() { step_end; printf '\n=== %s ===\n' "$1"; }
# A part of a check that did not run here. It prints a line ./ci.sh --summary
# lists, and it is counted for the gate's last line: a skip is not a pass.
skipped() {
    echo "skipped: $*"
    echo "$*" >>"$tmp/skipped"
}
skipped_line() {  # how many parts skipped [, what passed]
    local parts=parts
    [ "$1" != 1 ] || parts=part
    echo "${2:-all checks passed}; $1 $parts SKIPPED, which ./ci.sh --summary lists"
}
# The last line of the gate or one of its modes: what passed, and how many
# parts did not run (DEMO-0095: two modes and two early exits left them out).
gate_finish() {  # what passed
    step_end
    [ "$gate_total" = 0 ] || [ "$gate_total" = "$gate_done" ] \
        || echo "note: tasks_in counted $gate_total tasks and $gate_done ran, so the queue's percentage was off"
    if [ -s "$tmp/skipped" ]; then
        gate_end "$(skipped_line "$(wc -l <"$tmp/skipped")" "$1")"
    else
        gate_end "$1"
    fi
}

# End what this shell started and still has running, for every way out of the
# gate. It asks bash at the moment of asking, never a list kept along the way: a
# pid from a list may have ended long ago and now be someone else's, and a signal
# would reach them (a step below has stop refuse that same mistake). A finishing
# worker leads a process group, so the group goes as well; anything else has no
# group of that number. A run ends as `demoreel stop` would end it, so it gets
# the time to finish its video and take its display down.
stop_children() {
    local pid pids left _
    pids=$(jobs -rp)
    for pid in $pids; do
        kill "$pid" 2>/dev/null || true
        kill -- "-$pid" 2>/dev/null || true
    done
    # A group outlasts its leader for a moment, while demoreel takes itself down.
    for _ in $(seq 1 100); do
        left=$(jobs -rp)
        for pid in $pids; do
            ! kill -0 -- "-$pid" 2>/dev/null || left=yes
        done
        [ -n "$left" ] || return 0
        sleep 0.1
    done
    for pid in $pids; do
        kill -KILL -- "-$pid" 2>/dev/null || true
    done
    for pid in $(jobs -rp); do
        kill -KILL "$pid" 2>/dev/null || true
    done
}

# The finishing commands (edit, trim, caption, join, card, motion, poster, thumbnail, sheet), held
# to README.md § "Finishing a recording". One definition, run by the full gate
# and alone by `./ci.sh --finishing`. Every input is made by ffmpeg from a
# generated source, so nothing here needs a display and it takes seconds.
#
# Each check quotes the README sentence it holds. A refusal is believed for one
# of three reasons: the same command made valid succeeded first, it names the
# line or the words at fault, or at the least it is none of the failures in
# expect_refused, so "refused" is not a command that fails whatever it is given.
finishing_checks() {
    local selected=${1:-} DR="$PWD/demoreel" ft="$tmp/fin" fo fe rc
    mkdir -p "$ft/log" "$ft/out" "$ft/shim"
    fo="$ft/log/stdout"; fe="$ft/log/stderr"
    local REAL_FFMPEG; REAL_FFMPEG=$(command -v ffmpeg)

    # ---- helpers ----------------------------------------------------------
    fail() { echo "FAIL: $*" >&2; exit 1; }
    show_err() { sed 's/^/    stderr: /' "$fe" >&2; }
    # Runs demoreel from the folder holding the inputs. rc, stdout and stderr
    # are kept for the assertions. FIN_PATH lets one check put a shim first.
    # stdin is /dev/null: in a `while read ... <<CASES` loop it is the cases left,
    # and a program under demoreel that read it would eat them without a sound.
    run() { run_reading "$@" </dev/null; }
    # For `edit -`, which reads its script from the stdin it is given.
    run_reading() {
        rc=0
        ( cd "$ft" && export SHIM_LOG="$ft/log/ffmpeg.calls" \
              REAL_FFMPEG="$REAL_FFMPEG" && PATH="${FIN_PATH:-$PATH}" \
              "$DR" "$@" ) >"$fo" 2>"$fe" || rc=$?
    }
    expect_ok() {
        [ "$rc" -eq 0 ] && return 0
        echo "FAIL: $1: expected exit 0, got $rc" >&2; show_err; exit 1
    }
    # Refused: non-zero, said why, and did not pretend to finish. The stub's
    # own message is not a reason, and neither is a check's own mistake: a script
    # it never wrote, an input it forgot, a shim that fails too early, a crash.
    # A file a check means to be missing is called nothing.*, or named in WORDS.
    expect_refused() {  # what [the words the refusal must hold]
        [ "$rc" -ne 0 ] || fail "$1: expected it to be refused (non-zero exit), got exit 0"
        [ -s "$fe" ] || fail "$1: refused without saying why (stderr empty)"
        if grep -q 'not built yet' "$fe"; then
            echo "FAIL: $1: expected a refusal naming the mistake, got: " >&2
            show_err; exit 1
        fi
        if [ -n "${2:-}" ]; then
            grep -qF -- "$2" "$fe" || { echo "FAIL: $1: expected a refusal saying: $2" >&2
                                        show_err; exit 1; }
        elif grep -Eq 'could not read the script|there is no file|did not say which formats' < <(grep -v 'nothing\.' "$fe"); then
            echo "FAIL: $1: refused for the check's own mistake, not the one it means:" >&2
            show_err; exit 1
        fi
        if grep -q Traceback "$fe"; then
            echo "FAIL: $1: a crash is not a refusal:" >&2; show_err; exit 1
        fi
        [ ! -s "$fo" ] || fail "$1: refused but printed on stdout: $(cat "$fo")"
    }
    expect_stdout_path() {
        local got; got=$(cat "$fo")
        [ "$got" = "$2" ] || fail "$1: stdout should be the path alone
    expected: $2
    actual:   $got"
    }
    # Two measurements that both came back empty are not two that agree, and
    # awk reads an empty or non-numeric value as 0, so "N/A" would pass for a
    # sound that starts at 0. A measurement that failed is a failure.
    assert_eq() {
        [ -n "$2$3" ] || fail "$1: both sides are empty, so nothing was compared"
        [ "$2" = "$3" ] || fail "$1
    expected: $2
    actual:   $3"
    }
    assert_numbers() {  # what, then each value
        local what=$1 value; shift
        for value in "$@"; do
            [[ $value =~ ^[-+]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][-+]?[0-9]+)?$ ]] \
                || fail "$what: '$value' is not a number, so nothing was compared"
        done
    }
    assert_near() {  # what expected actual tolerance
        assert_numbers "$1" "$2" "$3" "$4"
        awk -v e="$2" -v a="$3" -v t="$4" \
            'BEGIN { d = a - e; if (d < 0) d = -d; exit !(d <= t) }' \
            || fail "$1
    expected: $2 (within $4)
    actual:   $3"
    }
    assert_between() {  # what low high actual
        assert_numbers "$1" "$2" "$3" "$4"
        awk -v lo="$2" -v hi="$3" -v a="$4" 'BEGIN { exit !(a >= lo && a <= hi) }' \
            || fail "$1
    expected: between $2 and $3
    actual:   $4"
    }
    # For a measurement that means "nothing found", taken on its own line so its
    # status stops the check: as an argument here, a failed one reads as empty.
    assert_empty() { [ -z "$2" ] || fail "$1
    expected nothing
    actual:   $2"; }
    assert_absent() { [ ! -e "$2" ] || fail "$1: expected nothing at $2, but it exists"; }
    assert_file() { [ -s "$2" ] || fail "$1: expected a file at $2, none there"; }
    snap() { ( cd "$ft" && find . -type f -not -path './log/*' -not -path './.xdg/*' -print0 | sort -z \
                 | xargs -0 -r sha256sum | sha256sum ); }
    px() { python3 "$ft/px.py" "$@"; }
    v_dur() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1"; }
    v_frames() { ffprobe -v error -count_frames -select_streams v:0 \
                   -show_entries stream=nb_read_frames -of csv=p=0 "$1"; }
    v_size() { ffprobe -v error -select_streams v:0 \
                 -show_entries stream=width,height -of csv=s=x:p=0 "$1"; }
    a_streams() { ffprobe -v error -select_streams a -show_entries stream=index \
                    -of csv=p=0 "$1" | wc -l; }
    # The sound's mean or loudest level in dB over FROM to TO seconds.
    a_level() {  # mean|max file from to
        ffmpeg -nostdin -hide_banner -i "$2" -map 0:a \
            -af "atrim=start=$3:end=$4,volumedetect" -f null - 2>&1 \
            | sed -n "s/.*$1_volume: \\(-*[0-9.inf]*\\) dB.*/\\1/p"
    }
    a_mean() { a_level mean "$@"; }
    a_max() { a_level max "$@"; }
    # Where a 3 kHz beep starts: the ends of silence once lower sound is cut.
    a_onsets() {
        ffmpeg -nostdin -hide_banner -i "$1" -map 0:a \
            -af "highpass=f=1500,silencedetect=n=-30dB:d=0.05" -f null - 2>&1 \
            | sed -n 's/.*silence_end: \([0-9.]*\).*/\1/p'
    }
    # Where silence starts, at -50 dB for 0.01 s.
    a_gaps() {
        ffmpeg -nostdin -hide_banner -i "$1" -map 0:a \
            -af "silencedetect=n=${2:--50dB}:d=${3:-0.01}" -f null - 2>&1 \
            | sed -n 's/.*silence_start: \(-*[0-9.]*\).*/\1/p'
    }
    v_rate() { ffprobe -v error -select_streams v:0 \
                 -show_entries stream=avg_frame_rate -of csv=p=0 "$1" \
                 | awk -F/ '{ printf "%.2f", $1 / $2 }'; }
    # H.264, yuv420p, index before the pictures, and SOUNDS sound streams (0
    # unless given). One is AAC, 48000 Hz, stereo, from 0 to within 0.1 s of
    # the picture's end (DEMO-0177 INV-3).
    assert_finished() {
        local f=$1 what=$2 want=${3:-0} codec audio atoms
        assert_file "$what" "$f"
        codec=$(ffprobe -v error -select_streams v:0 \
                  -show_entries stream=codec_name,pix_fmt -of csv=p=0 "$f")
        assert_eq "$what: video codec and pixel format" "h264,yuv420p" "$codec"
        audio=$(a_streams "$f")
        assert_eq "$what: number of audio streams" "$want" "$audio"
        if [ "$want" -eq 1 ]; then
            assert_eq "$what: sound stream codec, rate and channels" "aac,48000,2" \
                "$(ffprobe -v error -select_streams a -show_entries \
                     stream=codec_name,sample_rate,channels -of csv=p=0 "$f")"
            # shellcheck disable=SC2046  # its numbers are meant as separate words
            set -- $(ffprobe -v error -show_entries stream=codec_type,start_time,duration \
                       -of csv=p=0 "$f" | awk -F, '{ print $1, $2, $2 + $3 }' | sort | tr '\n' ' ')
            # audio START END video START END, sorted by type
            assert_near "$what: the sound starts at 0" 0 "$2" 0.001
            assert_near "$what: the sound ends with the picture" "$6" "$3" 0.1
        fi
        atoms=$(px atoms "$f")
        printf '%s\n' "$atoms" | awk '{ for (i = 1; i <= NF; i++) {
                if ($i == "moov" && !m) m = i; if ($i == "mdat" && !d) d = i }
                exit !(m && d && m < d) }' \
            || fail "$what: the index (moov) must come before the pictures (mdat)
    expected: moov before mdat
    actual:   top-level boxes in order: $atoms"
    }
    # Frame counts are exact; lengths are checked to a frame or so.
    assert_len() {  # what file frames rate
        assert_eq "$1: number of frames" "$3" "$(v_frames "$2")"
        assert_near "$1: length in seconds" "$(awk -v n="$3" -v r="$4" 'BEGIN{print n/r}')" \
            "$(v_dur "$2")" 0.06
    }
    # Which frame of SRC is frame IDX of FILE (argmin of picture difference).
    assert_is_frame() {  # what file idx src src_idx [lo hi]
        local got; got=$(px match "$2" "$3" "$4" "${@:6}")
        assert_eq "$1: frame $3 of $(basename "$2") should be frame $5 of $(basename "$4")" "$5" "$got"
    }
    luma() { px mean "$1" "$2"; }
    assert_dark() {  # what out idx src src_idx
        local o s; o=$(luma "$2" "$3"); s=$(luma "$4" "$5")
        awk -v o="$o" -v s="$s" 'BEGIN { exit !(o < 0.25 * s) }' \
            || fail "$1: frame $3 should be nearly black
    expected: brightness below 25% of the input's ($s), i.e. under $(awk -v s="$s" 'BEGIN{print 0.25*s}')
    actual:   $o"
    }
    assert_bright() {
        local o s; o=$(luma "$2" "$3"); s=$(luma "$4" "$5")
        awk -v o="$o" -v s="$s" 'BEGIN { exit !(o > 0.8 * s) }' \
            || fail "$1: frame $3 should be the ordinary picture
    expected: brightness above 80% of the input's ($s), i.e. over $(awk -v s="$s" 'BEGIN{print 0.8*s}')
    actual:   $o"
    }
    # Text on a clip shows as a changed bottom strip against the input.
    text_on() {  # what out idx src src_idx
        local n; n=$(px changed "$2" "$3" "$4" "$5" bottom)
        awk -v n="$n" 'BEGIN { exit !(n >= 300) }' \
            || fail "$1: text should be on screen at frame $3
    expected: at least 300 changed pixels in the bottom strip
    actual:   $n"
    }
    text_off() {
        local n; n=$(px changed "$2" "$3" "$4" "$5" bottom)
        awk -v n="$n" 'BEGIN { exit !(n <= 100) }' \
            || fail "$1: no text should be on screen at frame $3
    expected: at most 100 changed pixels in the bottom strip
    actual:   $n"
    }
    # A card's pixel near a fraction of the frame, against an expected colour.
    assert_colour() {  # what file idx fx fy r g b tol
        local got; got=$(px px "$2" "$3" "$4" "$5")
        set -- "$1" "$got" "$6" "$7" "$8" "$9"
        awk -v g="$2" -v r="$3" -v gg="$4" -v b="$5" -v t="$6" 'BEGIN {
            split(g, c, " ");
            d1 = c[1] - r; d2 = c[2] - gg; d3 = c[3] - b
            if (d1 < 0) d1 = -d1; if (d2 < 0) d2 = -d2; if (d3 < 0) d3 = -d3
            exit !(d1 <= t && d2 <= t && d3 <= t) }' \
            || fail "$1: colour
    expected: $3 $4 $5 (within $6 in each channel)
    actual:   $2"
    }
    # A 320x240 card at 10 a second, written to out/NAME.
    card() { local out=$1; shift; run card -o "$ft/out/$out" -s 320x240 -r 10 "$@"; expect_ok "card $*"; }
    # Line N of the report in $motion_out.
    l() { printf '%s\n' "$motion_out" | sed -n "$1p"; }
    # A script on standard input, made into out/NAME at 320x240 and 10 a second
    # (a script with a clip in it takes the clip's shape instead).
    ed() { local out=$1; cat > "$ft/sc.txt"; run edit sc.txt -o "$ft/out/$out" -s 320x240 -r 10; }
    ed_ok() { ed "$@"; expect_ok "edit $1 ($(tr '\n' '|' < "$ft/sc.txt"))"; }
    # The same at 640x480, where DEMO-0153's spec measures its texts.
    ed640() { local out=$1; cat > "$ft/sc.txt"; run edit sc.txt -o "$ft/out/$out" -s 640x480 -r 10; }
    # How many pixels of frame IDX match SPEC (see px.py `find`); the rest of the
    # words are the region, as fractions of the frame.
    n_of() { px find "$@" | awk '{ print $1 }'; }
    # For a check under `ulimit -v`. Address space grows with the cores: x264 is held
    # to four threads, but ffmpeg's decoders and filters take one each, and each
    # thread reserves its stack and an arena. So a limit set on twelve cores failed a
    # larger machine and let a runaway through on four. Measured, in pieces then all
    # in one ffmpeg, 2026-10-31: 2.2 and 5.5 GB on ffmpeg 9.0, 4.1 and over 5 GB on
    # Ubuntu's 6.1, at four cores. GitHub's runner failed pc1 at 4.5 GB and passed it
    # at 5.5, unmeasured between, with the same four cores. On one or two a runaway
    # can stay under a limit.
    four_cores() {
        taskset -c "$(python3 -c 'import os; print(*sorted(os.sched_getaffinity(0))[:4], sep=",")')" "$@"
    }
    # A comparison of two numbers, spelled out when it fails.
    assert_cmp() {  # what a op b, where a and b may be sums or joined tests
        [[ "$2 $4" =~ ^[-+*/().0-9eE\ \&\|\<\>=!]+$ ]] \
            || fail "$1: '$2' or '$4' is not a number, so nothing was compared"
        # A measurement that came back empty leaves an operator at an end, as
        # "$middle - 20" does, or a lone e that awk reads as 0.
        local side
        for side in "$2" "$4"; do
            side=$(sed -E 's/^ +//; s/ +$//' <<<"$side")
            [[ -n $side && ! $side =~ ^([*/\&\|\<\>=]|[-+!]\ ) && ! $side =~ [-+*/\&\|\<\>=!]$ ]] \
                || fail "$1: '$side' has an operator with nothing on one side, so a measurement is missing"
            [[ $(sed -E 's/([0-9]+\.?[0-9]*|\.[0-9]+)([eE][-+]?[0-9]+)?//g' <<<"$side") != *[eE.]* ]] \
                || fail "$1: '$side' holds an e or a dot that is no number"
        done
        awk "BEGIN { exit !($2 $3 $4) }" || fail "$1
    expected: $2 $3 $4
    actual:   $2 = $(awk "BEGIN { print $2 }" 2>/dev/null), wanted $3 $4"
    }
    # Refused, the message names line N, and nothing was left at -o.
    refused_naming_line() {  # what out line
        expect_refused "$1"
        grep -qiE "line[^0-9]{0,3}$3([^0-9.]|\$)" "$fe" || fail "$1: the message should name line $3
    expected: 'line $3' on stderr
    actual:   $(cat "$fe")"
        assert_absent "$1" "$ft/out/$2"
    }
    # Each check below runs on its own, so one failing does not hide the next:
    # a check that fails ends only itself, and the run fails at the end.
    #
    # They also run side by side, FIN_JOBS at a time, each in its own copy of
    # the inputs: its own sc.txt, ffmpeg log, stdout and stderr, and its own
    # tree for `snap` to hash. That is safe here and not for the recording
    # checks (DEMO-0042, DEMO-0120): their few time limits are far above what they
    # measure, so a busy machine makes them slower, not wrong. Each runs at lower priority, so
    # the rest of the machine keeps its share, and its output is printed in
    # the list's order once all are done.
    fin_names=(); fin_funcs=()
    fin_step() {
        if [ -z "$selected" ] || [ "$2" = "$selected" ]; then
            fin_names+=("$1"); fin_funcs+=("$2")
        fi
    }
    fin_one() {  # index: run one check in a fresh copy of the inputs
        local w="$tmp/fin-steps/$1" t0=${EPOCHREALTIME/./}
        mkdir -p "$w"
        # A run's edit-* folder goes under the check, not the real state directory.
        mkdir -m 700 "$w/.xdg"
        export XDG_RUNTIME_DIR="$w/.xdg"
        ( cd "$ft" && find . -mindepth 1 -maxdepth 1 ! -name out ! -name log \
              -exec cp -a {} "$w/" \; )
        mkdir -p "$w/out" "$w/log"
        ft=$w; fo="$w/log/stdout"; fe="$w/log/stderr"
        set +e; ( set -e; "${fin_funcs[$1]}" ); echo $? > "$w.rc"
        # A passed check's inputs and films go now, not when the gate ends: /tmp
        # is RAM here. A failed one's stay, to look at.
        [ "$(cat "$w.rc")" != 0 ] || rm -rf "$w"
        since "$t0" > "$w.time"
        tasks +1
    }
    # A check that hangs fails, group and all, rather than hanging the gate. The
    # slowest takes under a minute here, beside the others.
    fin_watchdog() {  # the worker it watches
        local limit=${FIN_CHECK_LIMIT:-600} _
        for _ in $(seq 1 "$limit"); do
            sleep 1
            kill -0 "$1" 2>/dev/null || return 0
        done
        echo "FAIL: this check ran past its limit of $limit s"
        trap '' TERM
        kill -- "-$1" 2>/dev/null || true
        sleep 5
        kill -KILL -- "-$1" 2>/dev/null || true
    }
    fin_run() {
        local i timing_suffix='' jobs=${FIN_JOBS:-$(( $(nproc) < 4 ? $(nproc) : 4 ))}
        case $jobs in
            '' | *[!0-9]* | 0)
                echo "FIN_JOBS is how many checks run at once, a whole number above 0, not '$jobs'" >&2
                exit 1 ;;
        esac
        # Checked here, once: in the watchdog a bad one failed every check at
        # once, as having run past its limit.
        case ${FIN_CHECK_LIMIT:-600} in
            *[!0-9]* | 0 | 0*)
                echo "FIN_CHECK_LIMIT is a check's limit in seconds, a whole number above 0, not '$FIN_CHECK_LIMIT'" >&2
                exit 1 ;;
        esac
        mkdir -p "$tmp/fin-steps"
        # The checks' own times overlap, so the batch is timed as a step too.
        if [ -z "$selected" ]; then
            step "finishing: the checks below, run side by side"
            timing_suffix=', beside the others'
        fi
        for i in "${!fin_funcs[@]}"; do
            while [ "$(jobs -rp | wc -l)" -ge "$jobs" ]; do wait -n || true; done
            # Job control for this launch alone: the worker leads a process group
            # of its own, so stop_children reaches its demoreel and ffmpeg too.
            set -m
            ( renice -n 10 "$BASHPID" >/dev/null 2>&1 || true
              worker=$BASHPID  # read here: in the line below it would be the watchdog's
              fin_watchdog "$worker" &
              fin_one "$i" ) > "$tmp/fin-steps/$i.log" 2>&1 < /dev/null &
            set +m
        done
        wait || true
        step_end
        gate_done=$((gate_done + ${#fin_funcs[@]}))
        for i in "${!fin_funcs[@]}"; do
            printf '\n=== %s ===\n' "${fin_names[$i]}"
            cat "$tmp/fin-steps/$i.log"
            printf 'took %ss%s: %s\n' \
                "$(cat "$tmp/fin-steps/$i.time" 2>/dev/null)" "$timing_suffix" "${fin_names[$i]}"
            # The line ./ci.sh --summary looks for: every step is printed,
            # so the last header is not the step that failed.
            [ "$(cat "$tmp/fin-steps/$i.rc" 2>/dev/null)" = 0 ] \
                || { echo "this check failed"; fin_failed=$((fin_failed + 1)); }
        done
    }
    fin_failed=0

    fin_s0() {
    # Each of these once passed as a measurement of 0, or as two that agreed.
    accepted() { if ( "$@" ) 2>/dev/null; then fail "accepted, and should not: ${*:2}"; fi; }
    accepted assert_near what 0 N/A 0.001
    accepted assert_near what 0 '' 0.001
    accepted assert_near what '' '' 1
    accepted assert_between what 0 1 N/A
    accepted assert_between what 0 1 ''
    accepted assert_eq what '' ''
    accepted assert_cmp what '' '>=' 0
    accepted assert_cmp what N/A '>=' 0
    accepted assert_cmp what inf '>=' 0
    # The controls: real numbers, a sum and a joined test still compare.
    assert_near "control: near" 1 1.04 0.05
    assert_near "control: near, a negative with an exponent" -1e1 -10.5 1
    assert_between "control: between" 0 1 .5
    assert_eq "control: equal" same same
    assert_cmp "control: a sum" "(1 + 2) / 2" '>=' 1
    assert_cmp "control: a joined test" "3 - 1 >= 1 && 3 - 1" '<=' 2
    echo "an empty or wordy measurement fails its check, and real numbers still compare"
    }
    # ---- the pieces every check works from --------------------------------
    # -nostdin: ffmpeg 6.1 reads keys from whatever stdin it has, so a q shortens
    # an input and a list on stdin loses letters (measured). 9.0 does not.
    ff() { ffmpeg -nostdin -v error -y "$@"; }
    x264=(-c:v libx264 -pix_fmt yuv420p -movflags +faststart)
    fin_inputs() {
    # A: 6 s, 320x240, 10/s, a different hue each second, a bar that moves so
    # no two frames match, and a sound track, which a film made from it keeps.
    # C: moving 0-3 s, still 3-5, moving 5-7, still 7-9, so the stills start and
    # end at known times. B: another rate. W and T: another shape.
    cat > "$ft/px.py" <<'FINPY'
import subprocess, sys

REGIONS = {"full": (0, 1), "top": (0, .7), "bottom": (.8, 1),
           "centre": (.35, .65), "topband": (0, .3), "lower": (.6, 1)}


def run(cmd):
    return subprocess.run(cmd, capture_output=True, check=True,
                          stdin=subprocess.DEVNULL).stdout


def size(f):
    out = run(["ffprobe", "-v", "error", "-select_streams", "v:0",
               "-show_entries", "stream=width,height", "-of", "csv=s=x:p=0",
               f]).decode().strip()
    w, h = out.split("x")
    return int(w), int(h)


def frames(f, w=80, h=50):
    raw = run(["ffmpeg", "-nostdin", "-v", "error", "-i", f, "-vf",
               f"scale={w}:{h}:flags=area", "-fps_mode", "passthrough",
               "-f", "rawvideo", "-pix_fmt", "rgb24", "-"])
    n = w * h * 3
    return [raw[i:i + n] for i in range(0, len(raw) - n + 1, n)]


def one(f, idx, w=80, h=50):
    # Only frame idx is scaled and handed over, and decoding stops after it.
    n = w * h * 3
    raw = run(["ffmpeg", "-nostdin", "-v", "error", "-i", f, "-vf",
               f"select=eq(n\\,{idx}),scale={w}:{h}:flags=area",
               "-fps_mode", "passthrough", "-frames:v", "1",
               "-f", "rawvideo", "-pix_fmt", "rgb24", "-"])
    if len(raw) < n:
        sys.exit(f"{f} has {len(frames(f, w, h))} frames, no frame {idx}")
    return raw[:n]


def cut(data, w, h, name):
    a, b = REGIONS[name]
    return data[int(a * h) * w * 3:int(b * h) * w * 3]


def luma(data):
    r, g, b = data[0::3], data[1::3], data[2::3]
    return (0.299 * sum(r) + 0.587 * sum(g) + 0.114 * sum(b)) / max(len(r), 1)


def dist(x, y):
    return sum(abs(p - q) for p, q in zip(x, y)) / max(len(x), 1)


def main(argv):
    cmd = argv[0]
    if cmd == "mean":        # FILE IDX [REGION]
        d = cut(one(argv[1], int(argv[2])), 80, 50,
                argv[3] if len(argv) > 3 else "full")
        print(f"{luma(d):.2f}")
    elif cmd == "diff":      # FILE IDX FILE IDX [REGION]
        reg = argv[5] if len(argv) > 5 else "full"
        a = cut(one(argv[1], int(argv[2])), 80, 50, reg)
        b = cut(one(argv[3], int(argv[4])), 80, 50, reg)
        print(f"{dist(a, b):.2f}")
    elif cmd == "match":     # FILE IDX SRC [LO HI]: which SRC frame is FILE's IDX
        target = one(argv[1], int(argv[2]))
        src = frames(argv[3])
        lo = int(argv[4]) if len(argv) > 4 else 0
        hi = int(argv[5]) if len(argv) > 5 else len(src) - 1
        best = min(range(lo, min(hi, len(src) - 1) + 1),
                   key=lambda i: dist(target, src[i]))
        print(best)
    elif cmd == "bbox":      # FILE IDX #RRGGBB: box of what differs from the background
        f, idx, hexcol = argv[1], int(argv[2]), argv[3].lstrip("#")
        bg = tuple(int(hexcol[i:i + 2], 16) for i in (0, 2, 4))
        w, h = size(f)
        d = one(f, idx, w, h)
        xs, ys = [], []
        for y in range(h):
            row = d[y * w * 3:(y + 1) * w * 3]
            for x in range(w):
                p = row[x * 3:x * 3 + 3]
                if max(abs(p[i] - bg[i]) for i in range(3)) > 60:
                    xs.append(x)
                    ys.append(y)
        if not xs:
            print("none")
        else:
            print(min(xs) / w, min(ys) / h, (max(xs) + 1) / w, (max(ys) + 1) / h)
    elif cmd == "px":        # FILE IDX FX FY: colour near that fraction of the frame
        f, idx = argv[1], int(argv[2])
        fx, fy = float(argv[3]), float(argv[4])
        w, h = size(f)
        d = one(f, idx, w, h)
        x0, y0 = int(fx * w), int(fy * h)
        acc = [0, 0, 0]
        n = 0
        for y in range(max(y0 - 2, 0), min(y0 + 3, h)):
            for x in range(max(x0 - 2, 0), min(x0 + 3, w)):
                for i in range(3):
                    acc[i] += d[(y * w + x) * 3 + i]
                n += 1
        print(*(round(a / n) for a in acc))
    elif cmd == "minmax":    # FILE IDX REGION: darkest and brightest luma at full size
        f, idx = argv[1], int(argv[2])
        w, h = size(f)
        d = cut(one(f, idx, w, h), w, h, argv[3])
        ls = [0.299 * d[i] + 0.587 * d[i + 1] + 0.114 * d[i + 2]
              for i in range(0, len(d), 3)]
        print(f"{min(ls):.0f} {max(ls):.0f}")
    elif cmd == "changed":   # FILE IDX FILE IDX REGION: pixels differing by >40
        f, idx = argv[1], int(argv[2])
        w, h = size(f)
        a = cut(one(f, idx, w, h), w, h, argv[5])
        b = cut(one(argv[3], int(argv[4]), w, h), w, h, argv[5])
        print(sum(1 for i in range(0, len(a), 3)
                  if max(abs(a[i + k] - b[i + k]) for k in range(3)) > 40))
    elif cmd == "whitened":  # FILE IDX SRC IDX REGION: pixels white here, not white there
        f, idx = argv[1], int(argv[2])
        w, h = size(f)
        a = cut(one(f, idx, w, h), w, h, argv[5])
        b = cut(one(argv[3], int(argv[4]), w, h), w, h, argv[5])
        print(sum(1 for i in range(0, len(a), 3)
                  if min(a[i:i + 3]) > 220 and min(b[i:i + 3]) <= 220))
    elif cmd == "find":      # FILE IDX SPEC [X0 Y0 X1 Y1]: count and box of matching pixels
        # SPEC is #RRGGBB:TOLERANCE (each channel within it), dark:LUMA or
        # light:LUMA. The box is in fractions of the frame; the region likewise.
        f, idx, spec = argv[1], int(argv[2]), argv[3]
        w, h = size(f)
        d = one(f, idx, w, h)
        rx0, ry0, rx1, ry1 = (float(v) for v in argv[4:8]) if len(argv) > 4 else (0, 0, 1, 1)
        kind, _, val = spec.partition(":")
        if kind.startswith("#"):
            want = tuple(int(kind[i:i + 2], 16) for i in (1, 3, 5))
            tol = float(val or 60)

            def hit(p):
                return max(abs(p[i] - want[i]) for i in range(3)) <= tol
        else:
            lim = float(val)

            def hit(p):
                y = 0.299 * p[0] + 0.587 * p[1] + 0.114 * p[2]
                return y < lim if kind == "dark" else y > lim
        xs, ys = [], []
        for y in range(int(ry0 * h), int(ry1 * h)):
            for x in range(int(rx0 * w), int(rx1 * w)):
                o = (y * w + x) * 3
                if hit(d[o:o + 3]):
                    xs.append(x)
                    ys.append(y)
        if not xs:
            print(0)
        else:
            print(len(xs), min(xs) / w, min(ys) / h, (max(xs) + 1) / w,
                  (max(ys) + 1) / h)
    elif cmd == "onsets":    # FILE LUMA: frames where the picture turns brighter than LUMA
        lit = [luma(d) > float(argv[2]) for d in frames(argv[1])]
        print(*(i for i, on in enumerate(lit) if on and (i == 0 or not lit[i - 1])))
    elif cmd == "atoms":     # FILE: top-level boxes in order
        names = []
        with open(argv[1], "rb") as fh:
            while True:
                head = fh.read(8)
                if len(head) < 8:
                    break
                n = int.from_bytes(head[:4], "big")
                names.append(head[4:].decode("latin1"))
                if n == 0:
                    break
                head_size = 8
                if n == 1:
                    n = int.from_bytes(fh.read(8), "big")
                    head_size = 16
                if n < head_size:
                    sys.exit(f"{argv[1]}: a box of {n} bytes cannot hold its own header")
                fh.seek(n - head_size, 1)
        print(*names)
    else:
        sys.exit(f"px.py: unknown command {cmd}")


main(sys.argv[1:])
FINPY
    ff -f lavfi -i "testsrc2=s=320x240:r=10:d=6" -f lavfi -i "sine=d=6" \
       -f lavfi -i "color=c=white:s=16x240:r=10:d=6" \
       -filter_complex "[0:v]hue=h='floor(t)*60'[b];[b][2:v]overlay=x='mod(n*5,300)':y=0,format=yuv420p[v]" \
       -map '[v]' -map 1:a -c:a aac -shortest "${x264[@]}" "$ft/A.mp4"
    ff -f lavfi -i "testsrc2=s=320x240:r=10:d=8" \
       -vf "select=eq(n\\,77),hue=h=120" -frames:v 1 "$ft/still1.png"
    ff -f lavfi -i "testsrc2=s=320x240:r=10:d=8" \
       -vf "select=eq(n\\,33),hue=h=240" -frames:v 1 "$ft/still2.png"
    ff -f lavfi -i "testsrc2=s=320x240:r=10:d=3" \
       -loop 1 -framerate 10 -t 2 -i "$ft/still1.png" \
       -f lavfi -i "testsrc2=s=320x240:r=10:d=2" \
       -loop 1 -framerate 10 -t 2 -i "$ft/still2.png" \
       -filter_complex "[0:v]setsar=1,format=yuv420p[a];[1:v]fps=10,setsar=1,format=yuv420p[b];[2:v]hue=h=200,setsar=1,format=yuv420p[c];[3:v]fps=10,setsar=1,format=yuv420p[d];[a][b][c][d]concat=n=4:v=1:a=0[v]" \
       -map '[v]' "${x264[@]}" "$ft/C.mp4"
    ff -f lavfi -i "testsrc=s=320x240:r=15:d=4" "${x264[@]}" "$ft/B.mp4"
    ff -f lavfi -i "testsrc2=s=640x240:r=10:d=3" "${x264[@]}" "$ft/W.mp4"
    ff -f lavfi -i "testsrc2=s=320x480:r=10:d=3" "${x264[@]}" "$ft/T.mp4"
    ff -f lavfi -i "testsrc=s=320x240:r=3:d=3" -r 30 "${x264[@]}" "$ft/S.mp4"
    # Left half moving, right half one grey: DEMO-0211's motion --region.
    ff -f lavfi -i "testsrc2=s=160x240:r=10:d=3" -f lavfi -i "color=c=#808080:s=160x240:r=10:d=3" \
       -filter_complex hstack "${x264[@]}" "$ft/H.mp4"
    ff -f lavfi -i "color=c=#808080:s=320x240:r=10:d=4" "${x264[@]}" "$ft/G.mp4"
    # A tenth of a second of 3 kHz, which a_onsets finds: DEMO-0186's sound.
    ff -f lavfi -i "sine=f=3000:d=0.1" "$ft/click.wav"
    ff -f lavfi -i "color=c=#00C000:s=800x800" -frames:v 1 "$ft/sq.png"
    # F: 30 a second, a new picture on each frame up to number 40, then still.
    # N: 29.97 a second, where no frame starts on a whole second.
    ff -f lavfi -i "testsrc2=s=320x240:r=30:d=3" \
       -vf "select='lte(n,40)',tpad=stop_mode=clone:stop_duration=2,fps=30" -t 3 "${x264[@]}" "$ft/F.mp4"
    ff -f lavfi -i "testsrc2=s=320x240:r=30000/1001:d=4" "${x264[@]}" "$ft/N.mp4"
    printf 'this is not a video\n' > "$ft/bad.mp4"
    # K: black at 10 a second, white for 0.2 s at 2.0 and 4.0 s with a 3 kHz
    # beep at the same moments. The sound checks and the speed checks use it.
    ff -f lavfi -i "color=c=black:s=320x240:r=10:d=6" \
       -f lavfi -i "aevalsrc='sin(2*PI*3000*t)*(between(t,2,2.1)+between(t,4,4.1))':s=48000:d=6" \
       -filter_complex "[0:v]format=yuv420p,geq=lum='if(between(T,2,2.15)+between(T,4,4.15),235,16)':cb=128:cr=128[v]" \
       -map '[v]' -map 1:a -c:a aac "${x264[@]}" "$ft/K.mp4"
    # Pictures for cards.
    ff -f lavfi -i "testsrc2=s=100x80:r=10:d=1" -vf "select=eq(n\\,3)" -frames:v 1 "$ft/small.png"
    ff -f lavfi -i "testsrc2=s=800x400:r=10:d=1" -vf "select=eq(n\\,3)" -frames:v 1 "$ft/wide.png"
    ff -f lavfi -i "color=c=red:s=100x80,format=rgba,geq=r=255:g=0:b=0:a='if(lt(X,50),255,0)'" \
       -frames:v 1 "$ft/half.png"
    ff -f lavfi -i "testsrc2=s=100x80:r=10:d=1,hue=h='n*36'" -f gif "$ft/spin.gif"
    ff -f lavfi -i "testsrc2=s=100x80:r=10:d=1,hue=h='n*36'" -plays 0 -f apng "$ft/spin.png"
    assert_eq "A has 60 frames" 60 "$(v_frames "$ft/A.mp4")"
    assert_eq "C has 90 frames" 90 "$(v_frames "$ft/C.mp4")"
    assert_eq "spin.png is animated (frames)" 10 \
        "$(ffprobe -v error -count_frames -select_streams v:0 -show_entries stream=nb_read_frames -of csv=p=0 "$ft/spin.png")"
    cat > "$ft/shim/ffmpeg" <<'SHIM'
#!/bin/sh
# Logs every call, then runs the real ffmpeg. SHIM_MODE=nodraw also makes text
# drawing unavailable, as on an ffmpeg built without it; SHIM_MODE=nox264 leaves
# libx264 out of the encoders it lists.
echo "$*" >> "$SHIM_LOG"
if [ "$SHIM_MODE" = nodraw ]; then
    case " $* " in
        *" -filters "*) "$REAL_FFMPEG" "$@" | grep -v drawtext; exit 0 ;;
        *drawtext*) echo "shim: no drawtext here" >&2; exit 1 ;;
    esac
fi
if [ "$SHIM_MODE" = nox264 ]; then
    case " $* " in
        *" -encoders "*) "$REAL_FFMPEG" "$@" | grep -v libx264; exit 0 ;;
    esac
fi
exec "$REAL_FFMPEG" "$@"
SHIM
    chmod +x "$ft/shim/ffmpeg"
    echo "inputs made: A (6 s, sound), C (stills at 3-5 and 7-9), B, W, T, S, pictures"
    }
    if [ -z "$selected" ]; then
        step "finishing: inputs are generated, not recorded"
        fin_inputs
    else
        # Wait on a job group so a signal to the gate alone also ends fixture generation.
        set -m
        fin_inputs </dev/null &
        local inputs_pid=$!
        set +m
        wait "$inputs_pid"
    fi

    # ---- trim -------------------------------------------------------------
    fin_s1() {
    # README: "The frame on screen at `from` is the first one kept, and the frame
    # on screen at `to` is the last one kept." A frame every 0.1 s: 2 to 4.5 is the
    # 26 frames from number 20 to number 45.
    run trim A.mp4 -o "$ft/out/t1.mp4" --from 2 --to 4.5
    expect_ok "trim --from 2 --to 4.5"
    assert_len "trim 2 to 4.5" "$ft/out/t1.mp4" 26 10
    assert_is_frame "trim: first frame" "$ft/out/t1.mp4" 0 "$ft/A.mp4" 20
    assert_is_frame "trim: last frame" "$ft/out/t1.mp4" 25 "$ft/A.mp4" 45
    # "Leave one out and that end stays where it is."
    run trim A.mp4 -o "$ft/out/t2.mp4" --from 4
    expect_ok "trim --from 4"
    assert_len "trim from 4, no --to" "$ft/out/t2.mp4" 20 10
    assert_is_frame "trim from 4: first frame" "$ft/out/t2.mp4" 0 "$ft/A.mp4" 40
    run trim A.mp4 -o "$ft/out/t3.mp4" --to 1.9
    expect_ok "trim --to 1.9"
    assert_len "trim to 1.9, no --from" "$ft/out/t3.mp4" 20 10
    assert_is_frame "trim to 1.9: first frame" "$ft/out/t3.mp4" 0 "$ft/A.mp4" 0
    assert_is_frame "trim to 1.9: last frame" "$ft/out/t3.mp4" 19 "$ft/A.mp4" 19
    echo "trim cut on the frames asked for and kept the one at --to"

    }
    fin_s2() {
    # README: "Every command that writes a video writes an H.264 `.mp4` with
    # its index at the front" and "A clip keeps its own sound." A has sound, so
    # each film made from it has one sound track, and a card alone has none.
    # And: "stdout carries the finished path and nothing else."
    run trim A.mp4 -o "$ft/out/f1.mp4" --from 1 --to 3
    expect_ok "trim of a video with sound"
    expect_stdout_path "trim" "$ft/out/f1.mp4"
    assert_finished "$ft/out/f1.mp4" "trim of a video with sound" 1
    run caption A.mp4 -o "$ft/out/f2.mp4" --text hi
    expect_ok "caption"
    expect_stdout_path "caption" "$ft/out/f2.mp4"
    assert_finished "$ft/out/f2.mp4" caption 1
    run join A.mp4 B.mp4 -o "$ft/out/f3.mp4"
    expect_ok "join"
    expect_stdout_path "join" "$ft/out/f3.mp4"
    assert_finished "$ft/out/f3.mp4" join 1
    run card -o "$ft/out/f4.mp4" -d 1 -s 320x240 -r 10
    expect_ok "card"
    expect_stdout_path "card" "$ft/out/f4.mp4"
    assert_finished "$ft/out/f4.mp4" card
    printf 'clip A.mp4 from 1 to 2\n' > "$ft/f5.txt"
    run edit f5.txt -o "$ft/out/f5.mp4"
    expect_ok "edit"
    expect_stdout_path "edit" "$ft/out/f5.mp4"
    assert_finished "$ft/out/f5.mp4" edit 1
    echo "trim, caption, join, card and edit each wrote a yuv420p H.264 file, index first, with A's sound and the card silent, path alone on stdout"

    }
    fin_s3() {
    # README: "-o ... may not be one of the files being read. A command never
    # writes over its own input." and "-o must end in .mp4; any other ending is
    # refused."
    cp "$ft/A.mp4" "$ft/in.mp4"; cp "$ft/B.mp4" "$ft/in2.mp4"
    ln -sf in.mp4 "$ft/alias.mp4"
    run trim in.mp4 -o "$ft/out/ctl.mp4" --to 2
    expect_ok "control: trim to another file"
    printf 'clip in.mp4 from 1 to 2\n' > "$ft/self.txt"
    before=$(snap)
    for target in "$ft/in.mp4" ./in.mp4 alias.mp4; do
        run trim in.mp4 -o "$target" --to 2
        expect_refused "trim with -o $target (the input itself)" "also a file this command reads"
    done
    run caption in.mp4 -o in.mp4 --text hi
    expect_refused "caption with -o the input" "also a file this command reads"
    run join in.mp4 in2.mp4 -o in2.mp4
    expect_refused "join with -o one of its inputs" "also a file this command reads"
    run card -o in.mp4 -d 1 --like in.mp4
    expect_refused "card with -o the file --like reads" "also a file this command reads"
    run edit self.txt -o in.mp4
    expect_refused "edit with -o a clip the script reads" "also a file this command reads"
    assert_eq "an input is left untouched by a refused command" "$before" "$(snap)"
    for bad in out.mov out.txt out noext.MP4x; do
        run trim in.mp4 -o "$ft/out/$bad" --to 2
        expect_refused "trim with -o ending in the wrong way ($bad)"
        assert_absent "trim -o $bad" "$ft/out/$bad"
    done
    for cmd in caption card join; do
        case $cmd in
            caption) set -- caption in.mp4 --text hi ;;
            card)    set -- card -d 1 ;;
            join)    set -- join in.mp4 in2.mp4 ;;
        esac
        run "$@" -o "$ft/out/wrong.mov"
        expect_refused "$cmd with -o ending .mov" "must end in .mp4"
        assert_absent "$cmd -o .mov" "$ft/out/wrong.mov"
    done
    run edit self.txt -o "$ft/out/wrong.mov"
    expect_refused "edit with -o ending .mov" "must end in .mp4"
    assert_absent "edit -o .mov" "$ft/out/wrong.mov"
    echo "an input is never overwritten; -o must end in .mp4"

    }
    fin_s4() {
    # README: "A time past the end of the file is an error, not a guess." and
    # "A `to` equal to the file's length, as `motion` prints it, is accepted and
    # means the last frame."
    run trim A.mp4 -o "$ft/out/e1.mp4" --to 6
    expect_ok "trim --to 6 (the length of a 6 s file)"
    assert_eq "trim --to <length>: frames (means the last frame)" 60 "$(v_frames "$ft/out/e1.mp4")"
    for args in "--to 6.5" "--to 99" "--from 6.5" "--from 99 --to 100"; do
        # shellcheck disable=SC2086  # each case is several words
        run trim A.mp4 -o "$ft/out/e2.mp4" $args
        expect_refused "trim $args on a 6 s file"
        assert_absent "trim $args" "$ft/out/e2.mp4"
    done
    run motion A.mp4 --to 99
    expect_refused "motion --to 99 on a 6 s file"
    run poster A.mp4 -t 99 -o "$ft/out/e3.png"
    expect_refused "poster -t 99 on a 6 s file"
    assert_absent "poster -t 99" "$ft/out/e3.png"
    printf 'clip A.mp4 from 2 to 99\n' > "$ft/e4.txt"
    run edit e4.txt -o "$ft/out/e4.mp4"
    expect_refused "edit: clip to 99 on a 6 s file" "line 1: \`to 99\`"
    echo "times past the end were refused; --to at the length was accepted"

    }
    fin_s5() {
    # README: "A command that fails leaves nothing at `-o`. A file already there
    # is left as it was."
    cp "$ft/B.mp4" "$ft/out/keep.mp4"
    keep=$(sha256sum < "$ft/out/keep.mp4")
    run trim A.mp4 -o "$ft/out/keep.mp4" --to 2
    expect_ok "control: a good trim may write over an older output"
    cp "$ft/B.mp4" "$ft/out/keep.mp4"
    printf 'clip A.mp4 from 2 to 99\n' > "$ft/e5.txt"
    before=$(snap)
    for what in "trim A.mp4 --to 99" "trim bad.mp4 --to 1" "caption bad.mp4 --text hi" \
                "join A.mp4 W.mp4" "join A.mp4 bad.mp4" "join A.mp4"; do
        # shellcheck disable=SC2086  # each case is several words
        run ${what%% *} ${what#* } -o "$ft/out/keep.mp4"
        expect_refused "$what, -o an existing file"
        assert_eq "$what: the file already at -o" "$keep" "$(sha256sum < "$ft/out/keep.mp4")"
        # shellcheck disable=SC2086  # each case is several words
        run ${what%% *} ${what#* } -o "$ft/out/nothing.mp4"
        expect_refused "$what"
        assert_absent "$what" "$ft/out/nothing.mp4"
    done
    run edit e5.txt -o "$ft/out/keep.mp4"
    expect_refused "edit with a bad line, -o an existing file" "line 1: \`to 99\`"
    assert_eq "edit: the file already at -o" "$keep" "$(sha256sum < "$ft/out/keep.mp4")"
    assert_eq "no stray file after failures" "$before" "$(snap)"
    echo "failures left nothing new and the older file byte for byte"

    # ---- motion -----------------------------------------------------------
    }
    fin_s6() {
    # README: the report is `duration`, `frames`, `new frames`, `new frames per
    # second`, `last change`, then one `still` line for each stretch.
    run motion C.mp4
    expect_ok "motion C.mp4"
    motion_out=$(cat "$fo")
    grep -qE '^duration: [0-9]+\.[0-9]{3}$' <<<"$(l 1)" \
        || fail "motion line 1: expected 'duration: N.NNN', actual: '$(l 1)'"
    grep -qE '^frames: [0-9]+$' <<<"$(l 2)" \
        || fail "motion line 2: expected 'frames: N', actual: '$(l 2)'"
    grep -qE '^new frames: [0-9]+$' <<<"$(l 3)" \
        || fail "motion line 3: expected 'new frames: N', actual: '$(l 3)'"
    grep -qE '^new frames per second: [0-9]+\.[0-9]{2}$' <<<"$(l 4)" \
        || fail "motion line 4: expected 'new frames per second: N.NN', actual: '$(l 4)'"
    grep -qE '^last change: [0-9]+\.[0-9]{3}$' <<<"$(l 5)" \
        || fail "motion line 5: expected 'last change: N.NNN', actual: '$(l 5)'"
    rest=$(printf '%s\n' "$motion_out" | sed -n '6,$p')
    # An empty line is no line: the report may have no still line at all.
    grep -qvE '^(still: [0-9]+\.[0-9]{3} to [0-9]+\.[0-9]{3} \([0-9]+\.[0-9]{3}\))?$' <<<"$rest" \
        && fail "motion: every line after the fifth should be 'still: N.NNN to N.NNN (N.NNN)'
    actual: $rest"
    # What the numbers mean, on a clip made to stand still at 3-5 and at 7-9.
    assert_eq "motion: frames" "$(v_frames "$ft/C.mp4")" "$(l 2 | sed 's/^frames: //')"
    assert_near "motion: duration" 9 "$(l 1 | sed 's/^duration: //')" 0.06
    new=$(l 3 | sed 's/^new frames: //')
    assert_between "motion: new frames (30 + 1 + 20 + 1 by the clip's construction)" 50 56 "$new"
    assert_near "motion: new frames per second is new frames over duration" \
        "$(awk -v n="$new" 'BEGIN { printf "%.2f", n / 9 }')" \
        "$(l 4 | sed 's/^new frames per second: //')" 0.1
    echo "the plain report has the README's lines, in its order"

    }
    fin_s6r() {
    # README: "`--region x,y,w,h` looks at one rectangle of the picture and
    # ignores the rest ... The rectangle must fit inside the video, or
    # `motion` stops before reading it." H.mp4 moves on its left half only.
    run motion H.mp4 --region 0,0,160,240
    expect_ok "motion --region over the moving half"
    assert_eq "motion --region over the moving half: new frames = frames" 30 "$(sed -n 's/^new frames: //p' "$fo")"
    run motion H.mp4 --region 161,1,150,200
    expect_ok "motion --region over the still half"
    assert_eq "motion --region over the still half: only the first frame is new" 1 "$(sed -n 's/^new frames: //p' "$fo")"
    assert_eq "motion --region over the still half: one still line, the whole video" 1 "$(grep -c '^still:' "$fo")"
    run motion H.mp4
    expect_ok "motion H.mp4 without --region"
    assert_eq "motion without --region sees the moving half" 30 "$(sed -n 's/^new frames: //p' "$fo")"
    run motion H.mp4 --region 200,0,160,240
    expect_refused "motion --region wider than the video"
    grep -q 'does not fit inside the 320x240 picture' "$fe" \
        || fail "motion --region too wide: expected 'does not fit inside the 320x240 picture', actual: $(cat "$fe")"
    run motion H.mp4 --region 1,2,3
    expect_refused "motion --region with three numbers"
    echo "motion --region measures the rectangle alone, and refuses one that does not fit"

    }
    fin_s7() {
    # README: "`last change` — the time of the last new frame." "`still` — one
    # line for each stretch with no change longer than `--still` seconds (1
    # unless you say). Its start is the time of the last new frame before it,
    # its end is the time of the next new frame, or the end of the video, and
    # its length is in brackets. No such stretch, no such line."
    run motion C.mp4
    expect_ok "motion C.mp4"
    motion_out=$(cat "$fo")
    rest=$(printf '%s\n' "$motion_out" | sed -n '6,$p')
    last=$(l 5 | sed 's/^last change: //')
    assert_near "motion: last change (the clip goes still for good at 7.0)" 7 "$last" 0.25
    assert_eq "motion: number of still lines (3-5 and 7-9)" 2 "$(printf '%s\n' "$rest" | grep -c '^still:')"
    s1=$(printf '%s\n' "$rest" | sed -n 1p); s2=$(printf '%s\n' "$rest" | sed -n 2p)
    read -r _ a1 _ b1 c1 <<<"$s1"; c1=${c1//[()]/}
    read -r _ a2 _ b2 c2 <<<"$s2"; c2=${c2//[()]/}
    assert_near "first still: start" 3 "$a1" 0.25
    assert_near "first still: end (the next new picture)" 5 "$b1" 0.25
    assert_near "first still: bracketed length is end minus start" "$(awk -v a="$a1" -v b="$b1" 'BEGIN{print b-a}')" "$c1" 0.002
    assert_near "second still: start" 7 "$a2" 0.25
    assert_near "second still: end (the end of the video)" 9 "$b2" 0.06
    assert_eq "the last still starts at the last change" "$last" "$a2"
    # `--still`: only stretches longer than it.
    run motion C.mp4 --still 2.5
    expect_ok "motion --still 2.5"
    assert_eq "motion --still 2.5: still lines (both stretches are 2 s)" 0 "$(grep -c '^still:' "$fo" || true)"
    run motion C.mp4 --still 1.5
    expect_ok "motion --still 1.5"
    assert_eq "motion --still 1.5: still lines" 2 "$(grep -c '^still:' "$fo")"
    # A clip that never stops has none, and its last change is its last frame.
    run motion A.mp4
    expect_ok "motion A.mp4"
    assert_eq "motion of a clip that never stands still: still lines" 0 "$(grep -c '^still:' "$fo" || true)"
    assert_eq "motion of a moving clip: new frames = frames" 60 "$(sed -n 's/^new frames: //p' "$fo")"
    assert_near "motion of a moving clip: last change is its last frame" 5.9 "$(sed -n 's/^last change: //p' "$fo")" 0.06
    assert_near "motion of a moving clip: new frames per second" 10 "$(sed -n 's/^new frames per second: //p' "$fo")" 0.05
    # `--from` and `--to` look at part; the times printed are still file times.
    run motion C.mp4 --from 6 --to 9
    expect_ok "motion --from 6 --to 9"
    assert_near "motion --from 6 --to 9: duration is the part looked at" 3 "$(sed -n 's/^duration: //p' "$fo")" 0.06
    sl=$(grep '^still:' "$fo" | tail -1)
    read -r _ a3 _ _ _ <<<"$sl"
    assert_near "motion --from 6 --to 9: the still starts at its time in the file, not in the part" 7 "$a3" 0.25
    # README: "A file can be stored at 30 frames a second and show three new ones."
    run motion S.mp4
    expect_ok "motion of a 3-new-frames-a-second clip stored at 30"
    assert_between "motion: new frames per second of a video stored at 30 showing 3" 2.5 3.5 "$(sed -n 's/^new frames per second: //p' "$fo")"
    assert_eq "motion: frames of a video stored at 30" "$(v_frames "$ft/S.mp4")" "$(sed -n 's/^frames: //p' "$fo")"
    echo "last change and the still lines match the clip's construction"

    }
    fin_s8() {
    # README: "`--json` prints the same report as one JSON object" with keys
    # duration, frames, new_frames, new_frames_per_second, last_change, still
    # (a list of {from, to, seconds}).
    run motion C.mp4
    cp "$fo" "$ft/log/plain"
    run motion C.mp4 --json
    expect_ok "motion --json"
    python3 - "$fo" "$ft/log/plain" <<'JSONPY' || fail "motion --json disagrees with the plain report (see above)"
import json, re, sys
try:
    data = json.loads(open(sys.argv[1]).read())
except ValueError as e:
    sys.exit(f"expected one JSON object on stdout, got: {open(sys.argv[1]).read()[:200]!r} ({e})")
want = ["duration", "frames", "new_frames", "new_frames_per_second",
        "last_change", "still"]
if not isinstance(data, dict) or sorted(data) != sorted(want):
    sys.exit(f"expected keys {sorted(want)}, actual {sorted(data) if isinstance(data, dict) else data!r}")
plain = open(sys.argv[2]).read()
def field(name):
    return float(re.search(rf"^{name}: ([0-9.]+)", plain, re.M).group(1))
for key, name in [("duration", "duration"), ("frames", "frames"),
                  ("new_frames", "new frames"),
                  ("new_frames_per_second", "new frames per second"),
                  ("last_change", "last change")]:
    if abs(data[key] - field(name)) > 0.006:
        sys.exit(f"{key}: expected {field(name)} (the plain report's '{name}'), actual {data[key]}")
stills = re.findall(r"^still: ([0-9.]+) to ([0-9.]+) \(([0-9.]+)\)", plain, re.M)
if len(data["still"]) != len(stills):
    sys.exit(f"still: expected {len(stills)} entries, actual {len(data['still'])}")
for got, (a, b, c) in zip(data["still"], stills):
    if sorted(got) != ["from", "seconds", "to"]:
        sys.exit(f"a still entry should have keys from, to, seconds; actual {sorted(got)}")
    for k, v in (("from", a), ("to", b), ("seconds", c)):
        if abs(got[k] - float(v)) > 0.006:
            sys.exit(f"still {k}: expected {v}, actual {got[k]}")
JSONPY
    echo "the JSON has the README's keys and the plain report's numbers"

    }
    fin_s9() {
    # README: "Reads the video and changes nothing." "`motion` writes no file".
    before=$(snap)
    run motion C.mp4 --still 0.7 --from 1 --to 8
    expect_ok "motion --still 0.7 --from 1 --to 8"
    run motion C.mp4 --json
    expect_ok "motion --json"
    assert_eq "motion left the folder as it was" "$before" "$(snap)"
    echo "motion made and changed no file"

    }
    fin_s10() {
    # README: "So `to` set to the `last change` that `motion` prints ends the
    # scene on the last new picture."
    run motion C.mp4
    expect_ok "motion C.mp4"
    lc=$(sed -n 's/^last change: //p' "$fo")
    lcframe=$(awk -v t="$lc" 'BEGIN { printf "%d", t * 10 + 0.5 }')
    run trim C.mp4 -o "$ft/out/rt.mp4" --to "$lc"
    expect_ok "trim --to $lc"
    assert_eq "trim --to <last change>: frames (the last new picture is the last frame)" \
        "$((lcframe + 1))" "$(v_frames "$ft/out/rt.mp4")"
    assert_is_frame "trim --to <last change>: last frame is the last new picture" \
        "$ft/out/rt.mp4" "$lcframe" "$ft/C.mp4" "$lcframe" 0 "$lcframe"
    run motion "$ft/out/rt.mp4"
    expect_ok "motion of the trimmed clip"
    assert_near "motion of the trimmed clip: its last change is its last frame" \
        "$(awk -v n="$lcframe" 'BEGIN { print n / 10 }')" "$(sed -n 's/^last change: //p' "$fo")" 0.06
    printf 'clip C.mp4 to %s\n' "$lc" > "$ft/rt.txt"
    run edit rt.txt -o "$ft/out/rt2.mp4"
    expect_ok "edit: clip C.mp4 to <last change>"
    assert_eq "edit: clip to <last change>: frames" "$((lcframe + 1))" "$(v_frames "$ft/out/rt2.mp4")"
    echo "trim and edit both ended on the last new picture"

    # ---- poster -----------------------------------------------------------
    }
    fin_s11() {
    # README: "Saves the frame on screen at `-t`, or `--time`, as a picture."
    # "`-o` ends in `.png` or `.jpg`." One picture, the size of the video.
    run poster A.mp4 -t 2.5 -o "$ft/out/p1.png"
    expect_ok "poster -t 2.5 -o .png"
    expect_stdout_path "poster" "$ft/out/p1.png"
    assert_eq "poster .png: codec, size" "png,320,240" \
        "$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height -of csv=p=0 "$ft/out/p1.png")"
    assert_eq "poster .png: one picture" 1 "$(v_frames "$ft/out/p1.png")"
    assert_is_frame "poster -t 2.5" "$ft/out/p1.png" 0 "$ft/A.mp4" 25
    run poster A.mp4 --time 2.55 -o "$ft/out/p2.png"
    expect_ok "poster --time 2.55"
    assert_is_frame "poster --time 2.55 (frame 25 is on screen from 2.5 to 2.6)" "$ft/out/p2.png" 0 "$ft/A.mp4" 25
    run poster A.mp4 -t 4.1 -o "$ft/out/p3.jpg"
    expect_ok "poster -t 4.1 -o .jpg"
    expect_stdout_path "poster .jpg" "$ft/out/p3.jpg"
    assert_eq "poster .jpg: codec, size" "mjpeg,320,240" \
        "$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height -of csv=p=0 "$ft/out/p3.jpg")"
    assert_is_frame "poster -t 4.1 .jpg" "$ft/out/p3.jpg" 0 "$ft/A.mp4" 41
    echo "poster saved frame 25 and frame 41 as a .png and a .jpg"

    }
    fin_s12() {
    # README: "`-t` is required. `-o` ends in `.png` or `.jpg`." "A time past
    # the end of the file is an error".
    run poster A.mp4 -t 1 -o "$ft/out/ok.png"
    expect_ok "control: poster -t 1"
    for bad in p.bmp p.jpeg p.mp4 p; do
        run poster A.mp4 -t 1 -o "$ft/out/$bad"
        expect_refused "poster with -o $bad"
        assert_absent "poster -o $bad" "$ft/out/$bad"
    done
    run poster A.mp4 -t 6.5 -o "$ft/out/late.png"
    expect_refused "poster -t 6.5 on a 6 s file"
    assert_absent "poster -t 6.5" "$ft/out/late.png"
    run poster A.mp4 -o "$ft/out/notime.png"
    expect_refused "poster without -t"
    assert_absent "poster without -t" "$ft/out/notime.png"
    run poster "$(printf '%0256d' 0).mp4" -t 1 -o "$ft/out/long-name.png"
    expect_refused "poster with a file name too long for the filesystem" "File name too long"
    echo "poster refused the wrong endings, a late time and a missing -t"

    # ---- thumbnail --------------------------------------------------------
    }
    # Frame N of a video cut to WxH at the centre and scaled to 1280x720: what
    # a thumbnail of it should be. Stretched instead of cut, it differs.
    thumb_ref() {  # src n crop out
        ff -i "$1" -vf "select=eq(n\\,$2),$3,scale=1280:720" -frames:v 1 "$4"
    }
    # A thumbnail is near its reference, and nearer it than a stretched frame.
    assert_cut() {  # what thumb src n crop
        local ref bent near far
        ref="$ft/out/ref-${2##*/}.png"; bent="$ft/out/bent-${2##*/}.png"
        thumb_ref "$3" "$4" "$5" "$ref"
        thumb_ref "$3" "$4" "null" "$bent"
        near=$(px diff "$2" 0 "$ref" 0); far=$(px diff "$2" 0 "$bent" 0)
        awk -v n="$near" -v f="$far" 'BEGIN { exit !(n < 3 && f > 3 * n) }' \
            || fail "$1: the thumbnail should be frame $4 cut with $5, not stretched
    expected: under 3 from the cut frame, and over three times that from the stretched one
    actual:   $near from the cut frame, $far from the stretched one"
    }
    fin_s11t() {
    # README: "a frame of the video at 1280x720 ... cut to 16:9, never
    # padded: a 16:10 frame loses a strip at its top and bottom, and a
    # wider one at its sides." A is 320x240, W is 640x240.
    run thumbnail A.mp4 -t 2.5 -o "$ft/out/th1.png"
    expect_ok "thumbnail -t 2.5 -o .png"
    expect_stdout_path "thumbnail" "$ft/out/th1.png"
    assert_eq "thumbnail .png: codec, size" "png,1280,720" \
        "$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height -of csv=p=0 "$ft/out/th1.png")"
    assert_cut "thumbnail of a 4:3 frame" "$ft/out/th1.png" "$ft/A.mp4" 25 "crop=320:180"
    # Compared as a .png: a .jpg's own blur puts it 5 from its reference,
    # where the next frame is 7 away.
    run thumbnail W.mp4 --time 1.2 -o "$ft/out/th2.png"
    expect_ok "thumbnail --time 1.2"
    assert_cut "thumbnail of a frame wider than 16:9" "$ft/out/th2.png" "$ft/W.mp4" 12 "crop=427:240"
    run thumbnail W.mp4 -t 1.2 -o "$ft/out/th2.jpg"
    expect_ok "thumbnail -o .jpg"
    assert_eq "thumbnail .jpg: codec, size" "mjpeg,1280,720" \
        "$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height -of csv=p=0 "$ft/out/th2.jpg")"
    # README: "--text draws a title of one line, large, near the bottom".
    run thumbnail A.mp4 -t 2.5 --text "Saving a file" -o "$ft/out/th3.png"
    expect_ok "thumbnail --text"
    text_on "thumbnail --text" "$ft/out/th3.png" 0 "$ft/out/th1.png" 0
    assert_eq "thumbnail --text leaves the top alone" 0.00 \
        "$(px diff "$ft/out/th3.png" 0 "$ft/out/th1.png" 0 top)"
    echo "thumbnail cut a 4:3 and a wide frame to 1280x720, and drew a title"

    }
    fin_s12t() {
    # README: "-o ends in .jpg or .png", "A time past the end is an error",
    # a title is one line that fits, and a picture over 2 MB is refused.
    run thumbnail A.mp4 -t 1 -o "$ft/out/ok.jpg"
    expect_ok "control: thumbnail -t 1"
    for bad in t.bmp t.jpeg t.mp4; do
        run thumbnail A.mp4 -t 1 -o "$ft/out/$bad"
        expect_refused "thumbnail with -o $bad"
        assert_absent "thumbnail -o $bad" "$ft/out/$bad"
    done
    run thumbnail A.mp4 -t 6.5 -o "$ft/out/late.jpg"
    expect_refused "thumbnail -t 6.5 on a 6 s file"
    assert_absent "thumbnail -t 6.5" "$ft/out/late.jpg"
    for words in "" "  " "two
lines" "A title far too long to fit across a thumbnail at its size"; do
        run thumbnail A.mp4 -t 1 --text "$words" -o "$ft/out/words.jpg"
        expect_refused "thumbnail --text $(printf %q "$words")"
        assert_absent "thumbnail --text $(printf %q "$words")" "$ft/out/words.jpg"
    done
    # A frame of noise is 2.6 MB as a .png and 0.9 MB as a .jpg (DEMO-0175).
    ff -f lavfi -i "nullsrc=s=1280x720:r=10:d=0.2,geq=random(1)*255:random(2)*255:random(3)*255" \
       -crf 18 "${x264[@]}" "$ft/noise.mp4"
    run thumbnail noise.mp4 -t 0 -o "$ft/out/noise.png"
    expect_refused "thumbnail of noise as a .png, over 2 MB"
    grep -q "2 MB" "$fe" || fail "thumbnail over 2 MB: the refusal should name the limit: $(cat "$fe")"
    assert_absent "thumbnail over 2 MB" "$ft/out/noise.png"
    run thumbnail noise.mp4 -t 0 -o "$ft/out/noise.jpg"
    expect_ok "thumbnail of noise as a .jpg, under 2 MB"
    # DEMO-0542. A .jpg can pass the limit too, and is not told that a .jpg is
    # smaller. Only a frame made for it does, by a hair, so the limit comes down.
    cat >"$ft/smallthumb.py" <<'THUMBPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.THUMB_MOST_BYTES = 200_000
sys.argv = ["demoreel", *sys.argv[2:]]
d.main()
THUMBPY
    rc=0
    ( cd "$ft" && python3 smallthumb.py "$DR" thumbnail noise.mp4 -t 0 -o "$ft/out/big.jpg" ) \
        >"$fo" 2>"$fe" </dev/null || rc=$?
    expect_refused "a .jpg thumbnail over the limit" "at most 2 MB"
    ! grep -q "as a .jpg is smaller" "$fe" || fail "a .jpg was told a .jpg is smaller: $(cat "$fe")"
    assert_absent "a .jpg thumbnail over the limit" "$ft/out/big.jpg"
    echo "thumbnail refused the wrong endings, a late time, bad titles and a picture over 2 MB"

    # ---- sheet ------------------------------------------------------------
    }
    sheet_cut() {  # sheet crop out: one rectangle of a sheet, as a picture
        ffmpeg -nostdin -v error -y -i "$1" -vf "crop=$2" "$3"
    }
    fin_s11s() {
    # README: "Takes the frames on screen at the moments `--every` or `--at`
    # names, the way `poster` takes one, and lays them out in rows ... Under
    # each frame is the time that frame appears". A's frames are 320 wide, so
    # a tile is the frame as it is, and its band is 43 pixels.
    run sheet A.mp4 --every 2 -o "$ft/out/s1.png"
    expect_ok "sheet --every 2 -o .png"
    expect_stdout_path "sheet" "$ft/out/s1.png"
    assert_eq "sheet --every 2: three frames in a row, with a band under them" "png,960,283" \
        "$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height -of csv=p=0 "$ft/out/s1.png")"
    for n in 0 1 2; do
        sheet_cut "$ft/out/s1.png" "320:240:$((n * 320)):0" "$ft/out/s1-$n.png"
        assert_is_frame "sheet --every 2, tile $n" "$ft/out/s1-$n.png" 0 "$ft/A.mp4" $((n * 20))
    done
    run sheet A.mp4 --at 2.55,0.33 --columns 1 -o "$ft/out/s2.jpg"
    expect_ok "sheet --at 2.55,0.33 --columns 1 -o .jpg"
    assert_eq "sheet --columns 1: two frames, one under the other" "mjpeg,320,566" \
        "$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height -of csv=p=0 "$ft/out/s2.jpg")"
    sheet_cut "$ft/out/s2.jpg" "320:240:0:0" "$ft/out/s2-0.png"
    assert_is_frame "sheet --at 2.55, first tile" "$ft/out/s2-0.png" 0 "$ft/A.mp4" 25
    sheet_cut "$ft/out/s2.jpg" "320:240:0:283" "$ft/out/s2-1.png"
    assert_is_frame "sheet --at 0.33, second tile, in the order asked" "$ft/out/s2-1.png" 0 "$ft/A.mp4" 3
    # The time printed is the frame's start: 2.55 and 2.5 print the same
    # 2.500, and 2.6 prints another.
    for t in 2.5 2.55 2.6; do
        run sheet A.mp4 --at "$t" -o "$ft/out/l$t.png"
        expect_ok "sheet --at $t"
        sheet_cut "$ft/out/l$t.png" "320:43:0:240" "$ft/out/band$t.png"
    done
    assert_eq "sheet: 2.55's label is 2.5's" "0.00" "$(px diff "$ft/out/band2.55.png" 0 "$ft/out/band2.5.png" 0)"
    assert_cmp "sheet: 2.6's label differs from 2.5's" "$(px diff "$ft/out/band2.6.png" 0 "$ft/out/band2.5.png" 0)" ">" 0.3
    assert_cmp "sheet: the band holds a label" "$(px mean "$ft/out/band2.5.png" 0)" ">" 5
    run sheet A.mp4 --at 1,2 --width 160 -o "$ft/out/s3.png"
    expect_ok "sheet --width 160"
    assert_eq "sheet --width 160: frames scaled to 160 wide" "320,141" \
        "$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$ft/out/s3.png")"
    run sheet A.mp4 --at 1 --region 0,0,160,120 -o "$ft/out/s4.png"
    expect_ok "sheet --region"
    assert_eq "sheet --region 0,0,160,120: the rectangle, not scaled up" "160,141" \
        "$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$ft/out/s4.png")"
    # DEMO-0482. Frames close together come from one read of the video. The
    # sheet is the one a seek for each makes, a time asked for twice included.
    # Each way runs with the other's function gone, so only its own can have made it.
    cat > "$ft/sheetways.py" <<'SHEETPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
if sys.argv[2] == "seeks":
    d.SHEET_READ_MOST, d.grab_frames = 0, None
else:
    d.grab_frame = None
sys.argv = ["demoreel", *sys.argv[3:]]
d.main()
SHEETPY
    for way in seeks read; do
        rc=0
        ( cd "$ft" && python3 sheetways.py "$DR" "$way" sheet A.mp4 --at 5.9,2,0.33,2,0 \
            -o "$ft/out/way-$way.png" ) >"$fo" 2>"$fe" || rc=$?
        expect_ok "sheet, its frames by $way"
    done
    cmp -s "$ft/out/way-seeks.png" "$ft/out/way-read.png" \
        || fail "sheet: one read of the video made another sheet than a seek for each frame"
    echo "sheet laid out the frames asked for, in order, each over its own time"

    }
    fin_no_output() {
    # README: "Without `-o`, a command writes to the current folder, named after
    # the file it works from and the time" ... "A name already taken gets a
    # number, so nothing is written over." These are docs/cli-steps.md's commands.
    local spec stem ending words got
    printf 'clip A.mp4 from 0 to 1\n' >"$ft/no-o.txt"
    run poster A.mp4 -t 1 -o "$ft/no-o.png"
    expect_ok "control: poster -o"
    # Only the name is checked, so the films are small and short: a card is
    # 1600x1000 at 30 unless told, and a join of A with itself lasts 12 s.
    ffmpeg -nostdin -v error -i "$ft/A.mp4" -t 1 -c copy -y "$ft/short.mp4"
    for spec in 'A|.mp4|trim A.mp4 --to 1' 'A|.mp4|caption A.mp4 --text Hello' \
                'A|.mp4|join A.mp4 short.mp4' 'card|.mp4|card --text Title -d 0.5 -s 320x240 -r 10' \
                'no-o|.mp4|card -d 0.5 -s 320x240 -r 10 no-o.png' 'no-o|.mp4|edit no-o.txt' \
                'A|.png|poster A.mp4 -t 1' 'A|.jpg|thumbnail A.mp4 -t 1' \
                'A|.png|sheet A.mp4'; do
        IFS='|' read -r stem ending words <<<"$spec"
        # shellcheck disable=SC2086 # each case is several words
        run $words
        expect_ok "$words"
        got=$(cat "$fo")
        case $got in
            "$ft/$stem"-[0-9]*"$ending") ;;
            *) fail "$words: expected $ft/$stem-<time>$ending, actual: $got" ;;
        esac
        [ -s "$got" ] || fail "$words: printed $got, and it is not there"
        rm -f "$got"
    done
    run_reading edit - <"$ft/no-o.txt"
    expect_ok "edit - without -o"
    got=$(cat "$fo")
    case $got in "$ft/film-"[0-9]*.mp4) rm -f "$got" ;;
        *) fail "edit - : expected a film-<time>.mp4, actual: $got" ;;
    esac
    # The clock is held still here, since a second's boundary would hide this.
    ( cd "$ft/out" && python3 - "$DR" <<'NOOPY'
import importlib.machinery, importlib.util, pathlib, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.time.strftime = lambda _: "NOW"
names = []
for _ in range(3):
    path = d.timestamped_output("taken", ".png")
    names.append(path.name)
    path.touch()
assert names == ["taken-NOW.png", "taken-NOW-2.png", "taken-NOW-3.png"], names
NOOPY
    ) || fail "a name already taken did not get a number"
    echo "every command named its file after what it worked from, and a taken name got a number"

    }
    fin_s12s() {
    # README: "A sheet holds at
    # most 100 frames" ... "A time past the end is an error."
    run sheet A.mp4 --at 1 -o "$ft/out/ok.png"
    expect_ok "control: sheet --at 1"
    for bad in "--at 6.5" "--at 1,x" "--every 0" "--every -1" "--every 0.05" \
               "--at 1 --every 1" "--at 1 --width 40" "--at 1 --columns 0" \
               "--at 1 --region 200,0,160,240"; do
        # shellcheck disable=SC2086 # each case is several words
        run sheet A.mp4 $bad -o "$ft/out/bad.png"
        expect_refused "sheet $bad"
        assert_absent "sheet $bad" "$ft/out/bad.png"
        if [ "$bad" = "--every 0.05" ]; then
            grep -q 'at most 100 frames' "$fe" \
                || fail "sheet --every 0.05: expected 'at most 100 frames', actual: $(cat "$fe")"
        fi
    done
    for bad in p.bmp p.mp4; do
        run sheet A.mp4 --at 1 -o "$ft/out/$bad"
        expect_refused "sheet with -o $bad"
        assert_absent "sheet -o $bad" "$ft/out/$bad"
    done
    echo "sheet refused late and malformed times, too many frames and bad sizes"
    }
    fin_s12a() {
    run sheet A.mp4 --every 1e-308 -o "$ft/out/tiny.png"
    expect_refused "sheet --every 1e-308" "a sheet holds at most 100 frames"
    assert_absent "too many frames for a sheet" "$ft/out/tiny.png"
    echo "the tiny sheet interval was refused with the 100-frame limit"
    }
    fin_s12n() {
    # README: "With neither, it takes 12 frames spread evenly over the video, or
    # every frame of a video with fewer." A has 60 frames; a tile and its band
    # are 320x283.
    run sheet A.mp4 -o "$ft/out/s12.png"
    expect_ok "sheet with neither --every nor --at"
    assert_eq "sheet with neither: 12 frames in rows of 4" "png,1280,849" \
        "$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height -of csv=p=0 "$ft/out/s12.png")"
    sheet_cut "$ft/out/s12.png" "320:240:320:0" "$ft/out/s12-1.png"
    assert_is_frame "sheet with neither, second tile" "$ft/out/s12-1.png" 0 "$ft/A.mp4" 5
    sheet_cut "$ft/out/s12.png" "320:240:960:566" "$ft/out/s12-11.png"
    assert_is_frame "sheet with neither, last tile" "$ft/out/s12-11.png" 0 "$ft/A.mp4" 55
    run card -o "$ft/out/five.mp4" -d 0.5 -r 10 -s 320x240
    expect_ok "control: a clip of five frames"
    run sheet "$ft/out/five.mp4" -o "$ft/out/s5.png"
    expect_ok "sheet of a clip with fewer frames than 12"
    assert_eq "sheet with neither, five frames: all five" "png,1280,566" \
        "$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height -of csv=p=0 "$ft/out/s5.png")"
    # A 2x4 grid holds five to eight, so the slots past the fifth must be empty:
    # a repeated or padded frame would fill them. Measured 2026-11-05 with px
    # mean: a filled slot 18.26, an empty one 0.
    sheet_cut "$ft/out/s5.png" "320:240:0:283" "$ft/out/s5-5.png"
    sheet_cut "$ft/out/s5.png" "320:240:320:283" "$ft/out/s5-6.png"
    assert_cmp "sheet of five: the fifth slot holds a frame" "$(px mean "$ft/out/s5-5.png" 0)" ">" 8
    assert_cmp "sheet of five: the sixth slot is empty" "$(px mean "$ft/out/s5-6.png" 0)" "<" 2
    echo "sheet with neither spread 12 frames evenly, or took all of a shorter video"

    # ---- join -------------------------------------------------------------
    }
    fin_s13() {
    # README: "`--crossfade` applies at every join; without it each join is a
    # plain cut." "The two scenes overlap for that long, so the film is that
    # much shorter than its scenes added together." A is 6 s and B is 4 s.
    run join A.mp4 B.mp4 -o "$ft/out/j1.mp4"
    expect_ok "join A B"
    assert_len "join, plain cut (6 + 4)" "$ft/out/j1.mp4" 100 10
    assert_is_frame "join: frame 10 is still A's" "$ft/out/j1.mp4" 10 "$ft/A.mp4" 10
    run join A.mp4 B.mp4 -o "$ft/out/j2.mp4" --crossfade 0.5
    expect_ok "join --crossfade 0.5"
    assert_len "join with one crossfade (6 + 4 - 0.5)" "$ft/out/j2.mp4" 95 10
    run join A.mp4 B.mp4 A.mp4 -o "$ft/out/j3.mp4" --crossfade 0.5
    expect_ok "join of three, --crossfade 0.5"
    assert_len "join of three with a crossfade at each join (16 - 2 x 0.5)" "$ft/out/j3.mp4" 150 10
    run join A.mp4 B.mp4 A.mp4 -o "$ft/out/j4.mp4"
    expect_ok "join of three, plain cuts"
    assert_len "join of three with plain cuts (6 + 4 + 6)" "$ft/out/j4.mp4" 160 10
    echo "lengths: plain cuts add up; each crossfade takes its overlap off"

    }
    fin_s14() {
    # README: "The film's picture size and frame rate are the first clip's ...
    # Every other clip is scaled to the film's size and brought to its frame
    # rate. A clip whose shape differs from the film's, wider or taller, is
    # refused rather than stretched." "`join` takes two or more videos."
    run join B.mp4 A.mp4 -o "$ft/out/j5.mp4"
    expect_ok "join B A"
    assert_eq "join: size is the first clip's" 320x240 "$(v_size "$ft/out/j5.mp4")"
    assert_eq "join: frame rate is the first clip's (B is 15 a second)" 15.00 "$(v_rate "$ft/out/j5.mp4")"
    run join A.mp4 B.mp4 -o "$ft/out/j6.mp4"
    expect_ok "control: join A B"
    assert_eq "join: frame rate is the first clip's (A is 10 a second)" 10.00 "$(v_rate "$ft/out/j6.mp4")"
    for other in W.mp4 T.mp4; do
        run join A.mp4 "$other" -o "$ft/out/j7.mp4"
        expect_refused "join A with $other, a different shape"
        assert_absent "join with $other" "$ft/out/j7.mp4"
    done
    run join A.mp4 -o "$ft/out/j8.mp4"
    expect_refused "join of one video"
    assert_absent "join of one video" "$ft/out/j8.mp4"
    echo "join took the first clip's size and rate, and refused wider and taller clips"

    # ---- card -------------------------------------------------------------
    }
    fin_s14a() {
    ff -f lavfi -i "color=red:s=160x120:r=10:d=1" \
        -vf "drawbox=x=40:y=0:w=80:h=120:color=blue:t=fill,setsar=3/2" \
        "${x264[@]}" "$ft/anamorphic.mp4"
    run trim anamorphic.mp4 --no-sound -o "$ft/out/film.mp4"
    expect_ok "film from non-square pixels"
    assert_eq "film's display size" 240x120 "$(v_size "$ft/out/film.mp4")"
    run poster anamorphic.mp4 -t 0 -o "$ft/out/poster.png"
    expect_ok "poster from non-square pixels"
    assert_eq "poster's display size" 240x120 "$(v_size "$ft/out/poster.png")"
    run sheet anamorphic.mp4 --at 0 -o "$ft/out/sheet.png"
    expect_ok "sheet from non-square pixels"
    assert_eq "sheet's display width plus a time below its 120-pixel picture" \
        240x152 "$(v_size "$ft/out/sheet.png")"
    run thumbnail anamorphic.mp4 -t 0 -o "$ft/out/thumb.png"
    expect_ok "thumbnail from non-square pixels"
    assert_colour "thumbnail crops to 16:9 in display pixels" \
        "$ft/out/thumb.png" 0 .237 .5 0 0 255 30
    printf 'clip anamorphic.mp4\n' > "$ft/stretch.txt"
    run edit stretch.txt -s 160x120 -o "$ft/out/stretch.mp4"
    expect_refused "a film of the stored shape" "will not stretch it"
    # A widescreen DVD's shape comes to an odd 853.3 pixels.
    ff -f lavfi -i "color=red:s=720x480:r=10:d=0.5" -vf setsar=32/27 "${x264[@]}" "$ft/dvd.mp4"
    run trim dvd.mp4 --to 0.4 --no-sound -o "$ft/out/dvd.mp4"
    expect_ok "film from a widescreen DVD's pixels"
    assert_eq "the DVD film's display size" 854x480 "$(v_size "$ft/out/dvd.mp4")"
    echo "films and stills kept the displayed shape of non-square pixels"
    }
    fin_s15() {
    # README: "`card` takes `-d` for its length, 3 seconds unless you say." "Its size
    # and frame rate come from `--like FILE`; `-s` and `-r` set them by hand and
    # win over `--like`. With none of them it is 1600x1000 at 30."
    run card -o "$ft/out/c1.mp4" -d 2 --like B.mp4
    expect_ok "card -d 2 --like B.mp4"
    assert_eq "card --like: size is the clip's" 320x240 "$(v_size "$ft/out/c1.mp4")"
    assert_eq "card --like: rate is the clip's" 15.00 "$(v_rate "$ft/out/c1.mp4")"
    assert_len "card -d 2" "$ft/out/c1.mp4" 30 15
    run card -o "$ft/out/c2.mp4" -d 1 --like B.mp4 -s 200x100 -r 12
    expect_ok "card --like with -s and -r"
    assert_eq "card: -s wins over --like" 200x100 "$(v_size "$ft/out/c2.mp4")"
    assert_eq "card: -r wins over --like" 12.00 "$(v_rate "$ft/out/c2.mp4")"
    run card -o "$ft/out/c3.mp4" -d 1
    expect_ok "card -d 1"
    assert_eq "card with none of them: size" 1600x1000 "$(v_size "$ft/out/c3.mp4")"
    assert_eq "card with none of them: rate" 30.00 "$(v_rate "$ft/out/c3.mp4")"
    run card -o "$ft/out/c4.mp4"
    expect_ok "card without -d"
    assert_len "card without -d" "$ft/out/c4.mp4" 90 30
    echo "card took its shape from --like, -s and -r, and the defaults"

    }
    fin_s16() {
    # README: "`background #202830` sets the colour ... Without it the background
    # is `#101418`." "On a card, the text is the card's title: bold, near the
    # top when the card has a picture and in the middle when it has none. Its
    # height is 7% of the frame's. It is white on a dark background and
    # near-black on a light one."
    card k1.mp4 -d 1
    assert_colour "card with no --background: colour of the frame" "$ft/out/k1.mp4" 5 0.05 0.05 16 20 24 8
    assert_colour "card with no --background: colour of the middle" "$ft/out/k1.mp4" 5 0.5 0.5 16 20 24 8
    card k2.mp4 -d 1 --background '#204060'
    assert_colour "card --background #204060" "$ft/out/k2.mp4" 5 0.05 0.05 32 64 96 8
    card k3.mp4 -d 1 --text 'Saving'
    # shellcheck disable=SC2046  # its numbers are meant as separate words
    set -- $(px minmax "$ft/out/k3.mp4" 5 topband)
    [ "$2" -lt 60 ] || fail "card title on a dark card, no picture: the top stays plain
    expected: brightest pixel in the top band under 60
    actual:   $2"
    # shellcheck disable=SC2046  # its numbers are meant as separate words
    set -- $(px minmax "$ft/out/k3.mp4" 5 centre)
    [ "$2" -ge 200 ] || fail "card title on a dark card: white text in the middle
    expected: brightest pixel in the middle band at least 200
    actual:   $2"
    bb=$(px bbox "$ft/out/k3.mp4" 5 '#101418')
    [ "$bb" != none ] || fail "card --text: expected text on the card, found nothing"
    assert_between "card title, no picture: vertical centre of the text is the middle" 0.4 0.6 \
        "$(echo "$bb" | awk '{ print ($2 + $4) / 2 }')"
    h_default=$(echo "$bb" | awk '{ print $4 - $2 }')
    card k4.mp4 -d 1 --text 'Saving' --text-size 14
    bb2=$(px bbox "$ft/out/k4.mp4" 5 '#101418')
    assert_between "card --text-size 14 is twice the height of the default 7" 1.6 2.5 \
        "$(awk -v a="$h_default" -v b="$(echo "$bb2" | awk '{ print $4 - $2 }')" 'BEGIN { print b / a }')"
    card k5.mp4 -d 1 --text 'Saving' --background '#f0f0f0'
    # shellcheck disable=SC2046  # its numbers are meant as separate words
    set -- $(px minmax "$ft/out/k5.mp4" 5 centre)
    [ "$1" -le 70 ] || fail "card title on a light card: near-black text
    expected: darkest pixel in the middle band at most 70
    actual:   $1"
    card k6.mp4 -d 1 small.png --text 'Saving'
    # shellcheck disable=SC2046  # its numbers are meant as separate words
    set -- $(px minmax "$ft/out/k6.mp4" 5 topband)
    [ "$2" -ge 200 ] || fail "card title with a picture: text near the top
    expected: brightest pixel in the top band at least 200
    actual:   $2"
    echo "background, title colour, title place and title size are as README says"

    }
    fin_s17() {
    # README: "A file name after the seconds puts that picture on the card ...
    # It is scaled to fit and centred, never stretched and never enlarged. A
    # see-through picture shows the background through it."
    card m1.mp4 -d 1 small.png
    bb=$(px bbox "$ft/out/m1.mp4" 5 '#101418')
    [ "$bb" != none ] || fail "card with small.png: nothing but background on the card"
    # shellcheck disable=SC2086  # its numbers are meant as separate words
    set -- $bb
    assert_near "small 100x80 picture on 320x240: left edge (110/320)" 0.344 "$1" 0.05
    assert_near "small picture: top edge (80/240)" 0.333 "$2" 0.05
    assert_near "small picture: right edge (210/320)" 0.656 "$3" 0.05
    assert_near "small picture: bottom edge (160/240)" 0.667 "$4" 0.05
    card m2.mp4 -d 1 wide.png
    # shellcheck disable=SC2046  # its numbers are meant as separate words
    set -- $(px bbox "$ft/out/m2.mp4" 5 '#101418')
    assert_near "wide 800x400 picture: left edge (fits the width)" 0 "$1" 0.05
    assert_near "wide picture: right edge" 1 "$3" 0.05
    assert_near "wide picture: top edge (scaled, not stretched, to 320x160)" 0.167 "$2" 0.05
    assert_near "wide picture: bottom edge" 0.833 "$4" 0.05
    card m3.mp4 -d 1 half.png
    assert_colour "see-through picture: the opaque half is red" "$ft/out/m3.mp4" 5 0.42 0.5 255 0 0 70
    assert_colour "see-through picture: the clear half shows the background" "$ft/out/m3.mp4" 5 0.578 0.5 16 20 24 8
    echo "the picture was fitted, centred and left see-through where it is"
    run card -d 1 small.png -s 100x2000 -o "$ft/out/no-room.mp4"
    expect_refused "card too narrow for its picture" "too narrow for its picture"
    assert_absent "card too narrow for its picture" "$ft/out/no-room.mp4"

    }
    fin_s18() {
    # README: "An animated picture (`.gif`, or an animated `.png`) plays at its
    # own speed and starts again when it ends, until the card is over." The
    # pictures are one second long, ten frames, a different colour in each.
    for pic in spin.gif spin.png; do
        card an.mp4 -d 3 "$pic"
        assert_len "card $pic -d 3" "$ft/out/an.mp4" 30 10
        moving=$(px changed "$ft/out/an.mp4" 2 "$ft/out/an.mp4" 5 centre)
        again=$(px changed "$ft/out/an.mp4" 5 "$ft/out/an.mp4" 15 centre)
        again2=$(px changed "$ft/out/an.mp4" 5 "$ft/out/an.mp4" 25 centre)
        late=$(px changed "$ft/out/an.mp4" 22 "$ft/out/an.mp4" 25 centre)
        assert_between "$pic: the picture animates (pixels that differ, frame 2 against 5)" 1000 100000 "$moving"
        assert_between "$pic: it starts again after its own second (frame 5 against 15)" 0 500 "$again"
        assert_between "$pic: and again (frame 5 against 25)" 0 500 "$again2"
        assert_between "$pic: it is still animating past its own length (frame 22 against 25)" 1000 100000 "$late"
    done
    echo ".gif and animated .png played, looped and kept playing to the end of the card"

    }
    fin_s18a() {
    ff -f lavfi -i "testsrc=s=64x48:r=2:d=1" \
        -vf format=rgba64be -c:v apng -f apng "$ft/wide.png"
    ff -f lavfi -i "testsrc=s=64x48:r=2:d=1" \
        -vf format=rgba -c:v apng -f apng "$ft/narrow.png"
    assert_eq "the animation decodes to two 16-bit RGBA frames" rgba64be,2 \
        "$(ffprobe -v error -count_frames -select_streams v:0 \
            -show_entries stream=pix_fmt,nb_read_frames -of csv=p=0 "$ft/wide.png")"
    cat > "$ft/picture-cap.py" <<'PICTURECAP'
import runpy
import sys

app = runpy.run_path(sys.argv.pop(1))
# Between two frames of 64x48 at 4 and 8 bytes per pixel.
app["main"].__globals__["PICTURE_BYTES"] = 2 * 64 * 48 * 6
app["main"]()
PICTURECAP
    local picture rc
    for picture in narrow wide; do
        rc=0
        (cd "$ft" && python3 picture-cap.py "$DR" card "$picture.png" -d 1 \
            -s 160x120 -r 10 -o "$ft/out/$picture.mp4") > "$fo" 2> "$fe" || rc=$?
        if [ "$picture" = narrow ]; then
            expect_ok "8-bit animated PNG within the cap"
        else
            expect_refused "16-bit animated PNG over the cap" "too big an animation to hold in memory"
            assert_absent "animation over the cap" "$ft/out/wide.mp4"
        fi
    done
    echo "the 16-bit animation was refused at the cap that held the 8-bit one"
    }
    fin_s19() {
    # README: "Text too wide for the frame at its size is refused. Nothing is
    # shrunk without you asking."
    run card -o "$ft/out/w1.mp4" -d 1 -s 320x240 --text 'Short'
    expect_ok "control: card --text Short"
    run card -o "$ft/out/w2.mp4" -d 1 -s 320x240 --text 'This title is far too wide to ever fit across so small a picture'
    expect_refused "card with a title far wider than 320 pixels"
    assert_absent "card with too wide a title" "$ft/out/w2.mp4"
    # DEMO-0297. A line wider than the measuring strip was cut off there, so
    # 100 and 200 letters measured alike and the smaller size it suggested was
    # too large. Twice the letters must suggest half the size.
    local fit100 fit200
    run card -o "$ft/out/w3.mp4" -d 1 -s 320x240 --text-size 20 --text "$(printf 'W%.0s' $(seq 1 100))"
    expect_refused "a line of 100 letters"
    fit100=$(grep -oE 'about [0-9.]+ would fit' "$fe" | grep -oE '[0-9.]+')
    run card -o "$ft/out/w3.mp4" -d 1 -s 320x240 --text-size 20 --text "$(printf 'W%.0s' $(seq 1 200))"
    expect_refused "a line of 200 letters"
    fit200=$(grep -oE 'about [0-9.]+ would fit' "$fe" | grep -oE '[0-9.]+')
    assert_numbers "the sizes suggested" "$fit100" "$fit200"
    assert_cmp "200 letters suggest about half the size 100 do ($fit200 against $fit100)" \
        "$fit200 * 2 - $fit100 <= 0.2 && $fit100 - $fit200 * 2" "<=" 0.2
    echo "a too-wide title was refused, not shrunk, and the size it suggests is in proportion"

    # ---- caption ----------------------------------------------------------
    }
    fin_s20() {
    # README: "A text shows from its `from` up to its `to` and not on the frame at
    # `to`" and "`caption` never cuts the video." "On a clip, the text sits on a
    # dark band across the bottom of the picture". Frames are compared with the
    # input's; only the bottom strip is looked at.
    run caption A.mp4 -o "$ft/out/n1.mp4" --text 'Opening a file' --from 1 --to 3
    expect_ok "caption --from 1 --to 3"
    assert_len "caption keeps the whole video" "$ft/out/n1.mp4" 60 10
    text_off "caption, before the window" "$ft/out/n1.mp4" 5 "$ft/A.mp4" 5
    text_off "caption, just before the window" "$ft/out/n1.mp4" 9 "$ft/A.mp4" 9
    text_on  "caption, first frame of the window" "$ft/out/n1.mp4" 10 "$ft/A.mp4" 10
    text_on  "caption, inside the window" "$ft/out/n1.mp4" 20 "$ft/A.mp4" 20
    text_on  "caption, last frame of the window" "$ft/out/n1.mp4" 29 "$ft/A.mp4" 29
    text_off "caption, on the frame at --to" "$ft/out/n1.mp4" 30 "$ft/A.mp4" 30
    text_off "caption, after the window" "$ft/out/n1.mp4" 50 "$ft/A.mp4" 50
    # "Left out, the text stays for the whole scene."
    run caption A.mp4 -o "$ft/out/n2.mp4" --text 'Always here'
    expect_ok "caption with no --from or --to"
    text_on "caption with no times, first frame" "$ft/out/n2.mp4" 0 "$ft/A.mp4" 0
    text_on "caption with no times, last frame" "$ft/out/n2.mp4" 59 "$ft/A.mp4" 59
    # "`size 4` sets another height, as a percentage of the frame's."
    run caption A.mp4 -o "$ft/out/n3.mp4" --text 'Big' --text-size 12
    expect_ok "caption --text-size 12"
    small=$(px whitened "$ft/out/n2.mp4" 20 "$ft/A.mp4" 20 bottom)
    big=$(px whitened "$ft/out/n3.mp4" 20 "$ft/A.mp4" 20 bottom)
    awk -v s="$small" -v b="$big" 'BEGIN { exit !(b > 1.3 * s) }' \
        || fail "caption --text-size 12 should cover more of the frame than the default 5
    expected: more than 1.3 x $small newly white pixels in the bottom strip
    actual:   $big"
    # Two texts, each with its own window; back to back is allowed.
    run caption A.mp4 -o "$ft/out/n4.mp4" --text one --from 1 --to 3 --text two --from 3 --to 5
    expect_ok "caption with back-to-back texts"
    text_on  "back to back: last frame of the first text" "$ft/out/n4.mp4" 29 "$ft/A.mp4" 29
    text_on  "back to back: first frame of the second text" "$ft/out/n4.mp4" 30 "$ft/A.mp4" 30
    text_off "back to back: after the second" "$ft/out/n4.mp4" 50 "$ft/A.mp4" 50
    echo "text showed on frames 10 to 29 only, and back-to-back texts were accepted"
    ff -f lavfi -i 'color=gray:s=320x240:r=30:d=3' "${x264[@]}" "$ft/text-time.mp4"
    printf 'clip text-time.mp4 speed 3\n  text "one" to 2\n' > "$ft/text-time.txt"
    run edit text-time.txt -o "$ft/out/text-to.mp4"
    expect_ok "speed 3 with text to 2"
    text_on "speed 3: text on the frame before to 2" "$ft/out/text-to.mp4" 19 "$ft/text-time.mp4" 0
    text_off "speed 3: no text on the frame at to 2" "$ft/out/text-to.mp4" 20 "$ft/text-time.mp4" 0
    printf 'clip text-time.mp4 speed 3\n  text "one" from 2\n' > "$ft/text-time.txt"
    run edit text-time.txt -o "$ft/out/text-from.mp4"
    expect_ok "speed 3 with text from 2"
    text_off "speed 3: no text on the frame before from 2" "$ft/out/text-from.mp4" 19 "$ft/text-time.mp4" 0
    text_on "speed 3: text on the frame at from 2" "$ft/out/text-from.mp4" 20 "$ft/text-time.mp4" 0

    }
    fin_s21() {
    # README: "A `--from`, `--to` or `--text-size` belongs to the `--text` before
    # it, and one given before the first `--text` is refused: `caption` never
    # cuts the video." Texts whose times overlap are stacked (DEMO-0153 INV-4).
    run caption A.mp4 -o "$ft/out/r0.mp4" --text one --from 1 --to 3
    expect_ok "control: caption with one text"
    for args in "--from 1 --text one" "--to 3 --text one" "--text-size 8 --text one"; do
        # shellcheck disable=SC2086  # each case is several words
        run caption A.mp4 -o "$ft/out/r1.mp4" $args
        expect_refused "caption $args"
        assert_absent "caption $args" "$ft/out/r1.mp4"
    done
    run caption A.mp4 -o "$ft/out/r2.mp4" --text one --from 1 --to 4 --text two --from 3 --to 5
    expect_ok "caption with texts overlapping between 3 and 4"
    run caption A.mp4 -o "$ft/out/r3.mp4" --text one --text two --from 2 --to 3
    expect_ok "caption with a whole-video text and another beside it"
    run caption A.mp4 -o "$ft/out/r4.mp4" --text 'This is far too wide to fit across a small frame at any ordinary size at all'
    expect_refused "caption with text wider than the frame"
    assert_absent "caption with too wide a text" "$ft/out/r4.mp4"
    echo "a stray --from was refused, and overlapping texts made a film"

    # ---- fades ------------------------------------------------------------
    }
    fin_s22() {
    # README: "`fade-in 1` — the scene starts black and the picture arrives over
    # a second. `fade-out 1` — the picture goes to black over the scene's last
    # second. `fade-at 12` — the picture goes to black just before that moment
    # and comes back just after. Nothing is cut and the scene keeps its length."
    run trim A.mp4 -o "$ft/out/d1.mp4" --fade-in 1 --fade-out 1 --fade-at 3
    expect_ok "trim with --fade-in 1 --fade-out 1 --fade-at 3"
    assert_len "trim with only fades cuts nothing" "$ft/out/d1.mp4" 60 10
    assert_dark   "fade-in: the first frame" "$ft/out/d1.mp4" 0 "$ft/A.mp4" 0
    assert_bright "fade-in: arrived after a second" "$ft/out/d1.mp4" 12 "$ft/A.mp4" 12
    assert_bright "before the fade-at" "$ft/out/d1.mp4" 20 "$ft/A.mp4" 20
    assert_dark   "fade-at 3: the frame at 3" "$ft/out/d1.mp4" 30 "$ft/A.mp4" 30
    assert_bright "after the fade-at" "$ft/out/d1.mp4" 40 "$ft/A.mp4" 40
    assert_bright "before the fade-out" "$ft/out/d1.mp4" 45 "$ft/A.mp4" 45
    assert_dark   "fade-out: the last frame" "$ft/out/d1.mp4" 59 "$ft/A.mp4" 59
    printf 'clip A.mp4 fade-in 1 fade-out 1 fade-at 3\n' > "$ft/d2.txt"
    run edit d2.txt -o "$ft/out/d2.mp4"
    expect_ok "edit: clip with fade-in, fade-out and fade-at"
    assert_len "edit clip with only fades" "$ft/out/d2.mp4" 60 10
    assert_dark   "edit fade-in: first frame" "$ft/out/d2.mp4" 0 "$ft/A.mp4" 0
    assert_bright "edit fade-in: arrived" "$ft/out/d2.mp4" 12 "$ft/A.mp4" 12
    assert_dark   "edit fade-at 3: the frame at 3" "$ft/out/d2.mp4" 30 "$ft/A.mp4" 30
    assert_bright "edit, between the fades" "$ft/out/d2.mp4" 45 "$ft/A.mp4" 45
    assert_dark   "edit fade-out: last frame" "$ft/out/d2.mp4" 59 "$ft/A.mp4" 59
    # "Each half takes `fade-length` seconds, half a second unless the line
    # says otherwise": a longer fade is still dark further from the moment.
    run trim A.mp4 -o "$ft/out/d3.mp4" --fade-at 3 --fade-length 1
    expect_ok "trim --fade-at 3 --fade-length 1"
    assert_dark "fade-length 1: the frame at 3" "$ft/out/d3.mp4" 30 "$ft/A.mp4" 30
    assert_bright "fade-length 1: well before" "$ft/out/d3.mp4" 15 "$ft/A.mp4" 15
    assert_bright "fade-length 1: well after" "$ft/out/d3.mp4" 45 "$ft/A.mp4" 45
    run caption A.mp4 -o "$ft/out/d4.mp4" --text hi --fade-in 1 --fade-out 1
    expect_ok "caption --fade-in 1 --fade-out 1"
    assert_dark "caption --fade-in: first frame" "$ft/out/d4.mp4" 0 "$ft/A.mp4" 0
    assert_dark "caption --fade-out: last frame" "$ft/out/d4.mp4" 59 "$ft/A.mp4" 59
    ff -i "$ft/A.mp4" -vf fps=30 "${x264[@]}" "$ft/fade30.mp4"
    run trim fade30.mp4 --from 1.333 --to 2.333 --fade-at 1.833 --fade-at 1.867 \
        -o "$ft/out/fade30.mp4"
    expect_ok "fade-at half a second from either end of a cut, to thousandths"
    assert_len "fade-at near the cut ends" "$ft/out/fade30.mp4" 31 30
    echo "the three fades darkened the frames named and left every length alone"

    # ---- edit -------------------------------------------------------------
    }
    fin_s23() {
    # README: the example script shape. "Each line is one scene, played in the
    # order written. A blank line, or a line starting with `#`, is ignored. A
    # `#` anywhere else is an ordinary character." "A file named in a script is
    # looked for from the folder you run demoreel in." The scenes, in the film:
    #   0.0-3.0  clip A from 1 to 3.9 (30 frames), fade-in, one text
    #   3.0-5.0  card 2 with a title (which has a # in it)
    #   5.0-8.0  clip C from 2 to 4.9
    #   7.5-10.4 card 2.9 with spin.png, crossfade 0.5 into the clip, fade-out
    cat > "$ft/film.txt" <<'SCRIPT'
# the opening
clip A.mp4 from 1 to 3.9 fade-in 0.5
  text "Opening a file" from 1.5 to 2.5

card 2
  text "Saving # 2"

# a clip that goes still, then a card with a picture
clip C.mp4 from 2 to 4.9

card 2.9 spin.png crossfade 0.5 fade-out 0.5
  text "The saved file"
SCRIPT
    : > "$ft/log/ffmpeg.calls"
    FIN_PATH="$ft/shim:$PATH" run edit film.txt -o "$ft/out/E1.mp4"
    expect_ok "edit film.txt"
    expect_stdout_path "edit" "$ft/out/E1.mp4"
    assert_finished "$ft/out/E1.mp4" "edit" 1
    assert_len "edit (3 + 2 + 3 + 2.9 - 0.5)" "$ft/out/E1.mp4" 104 10
    assert_eq "edit: size is the first clip's" 320x240 "$(v_size "$ft/out/E1.mp4")"
    assert_eq "edit: rate is the first clip's" 10.00 "$(v_rate "$ft/out/E1.mp4")"
    # README: "`edit` encodes each frame once however many scenes the film
    # has." The picture is drawn in pieces, so several runs encode, and none
    # of them may read what another encoded. Found by the encoder's own name,
    # as a whole word. A bare "264" also matched digits in a temporary path,
    # which failed this step at random.
    encodes=$(grep -cw 'libx264' "$ft/log/ffmpeg.calls" || true)
    assert_cmp "edit: ffmpeg runs that encode H.264 (four scenes)" "$encodes" ">=" 1
    # The pattern has to find the run that joins the pieces, or the count
    # below reads 0 whatever is encoded again.
    again=$(grep -cE -- '-i [^ ]*(demoreel-piece|pieces\.txt)' "$ft/log/ffmpeg.calls" || true)
    assert_cmp "control: ffmpeg runs that read a piece or the list of pieces" "$again" ">=" 1
    again=$(grep -w 'libx264' "$ft/log/ffmpeg.calls" \
              | grep -cE -- '-i [^ ]*(demoreel-piece|pieces\.txt)' || true)
    assert_eq "edit: runs that encode a piece again" 0 "$again"
    # With no codec named, ffmpeg encodes with its own default and says so nowhere.
    again=$(grep -E -- '-i [^ ]*(demoreel-piece|pieces\.txt)' "$ft/log/ffmpeg.calls" \
              | grep -cvE -- '-c:v copy( |$)' || true)
    assert_eq "edit: runs that read a piece and do not say to copy it" 0 "$again"
    # README: "the plan goes to stderr" - each scene, and where it ends.
    local scene
    for scene in 1 2 3 4; do
        grep -q "^demoreel: scene $scene: " "$fe" || fail "edit: the plan on stderr should list scene $scene
    expected: a line starting 'demoreel: scene $scene: '
    actual:   $(cat "$fe")"
    done
    grep -q '^demoreel: scene 4: card spin\.png, 7\.500 to 10\.400$' "$fe" || fail "edit: the plan should say the film ends at 10.4
    expected: 'demoreel: scene 4: card spin.png, 7.500 to 10.400' on stderr
    actual:   $(cat "$fe")"
    # The scenes, in order (a frame from inside each).
    assert_is_frame "edit scene 1 (clip A from 1): frame 20 is A's frame 30" "$ft/out/E1.mp4" 20 "$ft/A.mp4" 30
    text_on  "edit scene 1: its text, 1.5 to 2.5 in the clip, on screen at 0.5 of the film" "$ft/out/E1.mp4" 10 "$ft/A.mp4" 20
    text_off "edit scene 1: its text is gone at the clip's 2.5" "$ft/out/E1.mp4" 16 "$ft/A.mp4" 26
    # shellcheck disable=SC2046  # its numbers are meant as separate words
    set -- $(px minmax "$ft/out/E1.mp4" 32 topband)
    [ "$2" -lt 60 ] || fail "edit scene 2 (a card): the top of the card should be plain background
    actual: brightest pixel in the top band $2"
    # shellcheck disable=SC2046  # its numbers are meant as separate words
    set -- $(px minmax "$ft/out/E1.mp4" 32 centre)
    [ "$2" -ge 200 ] || fail "edit scene 2: the card's title (with a # in it) should be white in the middle
    actual: brightest pixel in the middle band $2"
    assert_is_frame "edit scene 3 (clip C from 2): frame 55 is C's frame 25" "$ft/out/E1.mp4" 55 "$ft/C.mp4" 25 0 29
    assert_colour "edit scene 4 (card): the card's own corner is the default background" "$ft/out/E1.mp4" 90 0.02 0.02 16 20 24 10
    bb=$(px bbox "$ft/out/E1.mp4" 90 '#101418')
    [ "$bb" != none ] || fail "edit scene 4: expected spin.png and a title on the card, found only background"
    # From a file and from standard input are the same film.
    run_reading edit - -o "$ft/out/E2.mp4" < "$ft/film.txt"
    expect_ok "edit - (script on standard input)"
    expect_stdout_path "edit -" "$ft/out/E2.mp4"
    assert_eq "edit from stdin: frames, as from the file" "$(v_frames "$ft/out/E1.mp4")" "$(v_frames "$ft/out/E2.mp4")"
    assert_near "edit from stdin: length, as from the file" "$(v_dur "$ft/out/E1.mp4")" "$(v_dur "$ft/out/E2.mp4")" 0.02
    # A line is split as a shell splits it; inside double quotes \" is a quote.
    printf 'card 1\n  text "say \\"hi\\""\n' > "$ft/q.txt"
    run edit q.txt -o "$ft/out/E3.mp4" -s 320x240 -r 10
    expect_ok "edit: a text with \\\" inside double quotes"
    # shellcheck disable=SC2046  # its numbers are meant as separate words
    set -- $(px minmax "$ft/out/E3.mp4" 5 centre)
    [ "$2" -ge 200 ] || fail "edit: the quoted text should be on the card; brightest middle pixel $2"
    echo "edit made the four scenes in order in one encode, from a file and from stdin"

    }
    fin_s24() {
    # README: "The film's picture size and frame rate are the first clip's. `-s`
    # and `-r` set them by hand. A film with no clip in it, cards only, is
    # 1600x1000 at 30 unless you say." "A clip whose shape differs from the
    # film's, wider or taller, is refused rather than stretched."
    printf 'clip B.mp4\nclip A.mp4\n' > "$ft/g1.txt"
    run edit g1.txt -o "$ft/out/G1.mp4"
    expect_ok "edit: clip B then clip A"
    assert_eq "edit: size (the first clip's)" 320x240 "$(v_size "$ft/out/G1.mp4")"
    assert_eq "edit: rate (the first clip's, 15)" 15.00 "$(v_rate "$ft/out/G1.mp4")"
    assert_len "edit (4 + 6, at B's 15)" "$ft/out/G1.mp4" 150 15
    run edit g1.txt -o "$ft/out/G2.mp4" -s 160x120 -r 5
    expect_ok "edit -s 160x120 -r 5"
    assert_eq "edit -s: size" 160x120 "$(v_size "$ft/out/G2.mp4")"
    assert_eq "edit -r: rate" 5.00 "$(v_rate "$ft/out/G2.mp4")"
    printf 'card 1\n' > "$ft/g2.txt"
    run edit g2.txt -o "$ft/out/G3.mp4"
    expect_ok "edit: cards only"
    assert_eq "edit, cards only: size" 1600x1000 "$(v_size "$ft/out/G3.mp4")"
    assert_eq "edit, cards only: rate" 30.00 "$(v_rate "$ft/out/G3.mp4")"
    printf 'clip A.mp4\nclip W.mp4\n' > "$ft/g3.txt"
    run edit g3.txt -o "$ft/out/G4.mp4"
    expect_refused "edit with a wider second clip"
    grep -qiE 'line[^0-9]{0,3}2([^0-9.]|$)' "$fe" || fail "edit with a wider second clip: the message should name line 2
    actual: $(cat "$fe")"
    assert_absent "edit with a wider second clip" "$ft/out/G4.mp4"
    echo "size and rate followed the first clip, -s and -r, and the cards-only default"

    }
    fin_s25() {
    # README: "Everything is checked before anything is made. A mistake in the
    # last line of a script stops the run at once, and the message names the
    # line."
    run_reading edit - -o "$ft/out/closed.mp4" <&-
    expect_refused "edit with stdin closed" "could not read the script -"
    base='clip A.mp4 from 1 to 3
  text "One" from 1 to 2

# a comment
card 1
'
    printf '%s' "$base" > "$ft/h0.txt"
    run edit h0.txt -o "$ft/out/H0.mp4"
    expect_ok "control: the script without its bad last line"
    n=0
    # A time past the end (line 6); a word the language does not have (line 6);
    # a text too wide for the frame, on line 7 under the card on line 6.
    for tail in 'clip A.mp4 from 2 to 99' 'clip A.mp4 blur 3' \
                'card 1
  text "This title is far too wide to ever fit across so small a picture"'; do
        n=$((n + 1))
        printf '%s%s\n' "$base" "$tail" > "$ft/h$n.txt"
        want=6; [ "$n" -eq 3 ] && want=7
        : > "$ft/log/ffmpeg.calls"
        before=$(snap)
        FIN_PATH="$ft/shim:$PATH" run edit "h$n.txt" -o "$ft/out/H$n.mp4"
        expect_refused "edit with a bad last line ($tail)"
        grep -qiE "line[^0-9]{0,3}$want([^0-9.]|\$)" "$fe" || fail "edit with a bad last line: the message should name line $want
    expected: 'line $want' on stderr
    actual:   $(cat "$fe")"
        assert_eq "edit with a bad last line: ffmpeg runs that encode (nothing is made first)" 0 "$(grep -cw 'libx264' "$ft/log/ffmpeg.calls" || true)"
        assert_absent "edit with a bad last line" "$ft/out/H$n.mp4"
        assert_eq "edit with a bad last line left the folder as it was" "$before" "$(snap)"
    done
    echo "three bad last lines were named by line number and stopped the run before any encode"
    local named
    named=$(printf 'clip\342\200\250name.mp4')
    cp "$ft/A.mp4" "$ft/$named"
    printf '# comment\r\nclip "%s"\r\n' "$named" > "$ft/separator.txt"
    run edit separator.txt -o "$ft/out/separator.mp4"
    expect_ok "edit keeps U+2028 inside a quoted file name"
    printf 'bad\r\n' >> "$ft/separator.txt"
    run edit separator.txt -o "$ft/out/separator-bad.mp4"
    refused_naming_line "edit counts the lines around U+2028" separator-bad.mp4 3

    }
    fin_s26() {
    # README: "`crossfade 0.5` — fade from the scene before into this one, over
    # half a second, where a plain cut would otherwise be. The two scenes
    # overlap for that long, so the film is that much shorter than its scenes
    # added together."
    printf 'clip A.mp4 from 0 to 2.9\nclip B.mp4 from 0 to 2 crossfade 0.5\n' > "$ft/x1.txt"
    run edit x1.txt -o "$ft/out/X1.mp4"
    expect_ok "edit with a crossfade"
    assert_near "edit crossfade: length (3 + 2.07 - 0.5)" 4.5 "$(v_dur "$ft/out/X1.mp4")" 0.2
    printf 'clip A.mp4 from 0 to 2.9\nclip B.mp4 from 0 to 2\n' > "$ft/x2.txt"
    run edit x2.txt -o "$ft/out/X2.mp4"
    expect_ok "edit without a crossfade"
    assert_near "edit plain cut: length (3 + 2.07)" 5.0 "$(v_dur "$ft/out/X2.mp4")" 0.2
    awk -v c="$(v_dur "$ft/out/X1.mp4")" -v p="$(v_dur "$ft/out/X2.mp4")" \
        'BEGIN { d = p - c; exit !(d > 0.35 && d < 0.65) }' \
        || fail "edit: a crossfade 0.5 should make the film 0.5 s shorter than plain cuts
    expected: difference between 0.35 and 0.65
    actual:   plain $(v_dur "$ft/out/X2.mp4") crossfade $(v_dur "$ft/out/X1.mp4")"
    echo "the crossfade took its overlap off the film"
    # DEMO-0150: a transition name after the seconds. Halfway through, a
    # wipeleft still shows the red scene on the left and the blue one on the
    # right, where the plain fade is the same mix on both sides.
    for t in "fade" "wipeleft"; do
        printf 'card 2 background #ff0000\ncard 2 background #0000ff crossfade 1 %s\n' \
            "$t" | ed_ok "xt-$t.mp4"
    done
    assert_colour "crossfade 1 wipeleft halfway: the left is the scene before" \
        "$ft/out/xt-wipeleft.mp4" 15 0.1 0.5 255 0 0 40
    assert_colour "crossfade 1 wipeleft halfway: the right is the scene after" \
        "$ft/out/xt-wipeleft.mp4" 15 0.9 0.5 0 0 255 40
    assert_colour "crossfade 1 with no name halfway: a fade, the same mix on the left" \
        "$ft/out/xt-fade.mp4" 15 0.1 0.5 128 0 128 40
    printf 'card 2\ncard 2 crossfade 1 wipe-left\n' > "$ft/xt3.txt"
    run edit xt3.txt -o "$ft/out/xt3.mp4"
    refused_naming_line "edit refuses a crossfade's unknown transition" xt3.mp4 2
    grep -q "not a transition" "$fe" || fail "an unknown transition should be named as one
    actual:   $(cat "$fe")"
    echo "a crossfade took a transition's name, wiped where asked, and refused a name xfade lacks"

    }
    fin_s27() {
    # README: the shortcuts "take the script's words as options and do exactly
    # what the script would."
    run trim A.mp4 -o "$ft/out/S1.mp4" --from 1 --to 3.9
    expect_ok "trim --from 1 --to 3.9"
    printf 'clip A.mp4 from 1 to 3.9\n' > "$ft/s1.txt"
    run edit s1.txt -o "$ft/out/S2.mp4"
    expect_ok "edit: clip A.mp4 from 1 to 3.9"
    assert_eq "trim and one-line script: frames" "$(v_frames "$ft/out/S1.mp4")" "$(v_frames "$ft/out/S2.mp4")"
    assert_near "trim and one-line script: length" "$(v_dur "$ft/out/S1.mp4")" "$(v_dur "$ft/out/S2.mp4")" 0.02
    assert_eq "trim and one-line script: frames is what the times say" 30 "$(v_frames "$ft/out/S1.mp4")"
    d=$(px diff "$ft/out/S1.mp4" 10 "$ft/out/S2.mp4" 10)
    assert_between "trim and one-line script: the same picture at frame 10 (difference)" 0 3 "$d"
    run join A.mp4 B.mp4 -o "$ft/out/S3.mp4" --crossfade 0.5
    expect_ok "join --crossfade 0.5"
    printf 'clip A.mp4\nclip B.mp4 crossfade 0.5\n' > "$ft/s2.txt"
    run edit s2.txt -o "$ft/out/S4.mp4"
    expect_ok "edit: two clips with a crossfade"
    assert_near "join and its script: length" "$(v_dur "$ft/out/S3.mp4")" "$(v_dur "$ft/out/S4.mp4")" 0.05
    assert_eq "join and its script: frames" "$(v_frames "$ft/out/S3.mp4")" "$(v_frames "$ft/out/S4.mp4")"
    # Frame 57 is inside the crossfade (5.5 to 6), and frame 80 is B's.
    for i in 57 80; do
        d=$(px diff "$ft/out/S3.mp4" "$i" "$ft/out/S4.mp4" "$i")
        assert_between "join and its script: the same picture at frame $i (difference)" 0 3 "$d"
    done
    run card -o "$ft/out/S5.mp4" -d 2 --like B.mp4 --text 'Saving a file'
    expect_ok "card --like B.mp4 --text"
    printf 'card 2\n  text "Saving a file"\n' > "$ft/s3.txt"
    run edit s3.txt -o "$ft/out/S6.mp4" -s 320x240 -r 15
    expect_ok "edit: card 2 with a text"
    assert_eq "card and its script: frames" "$(v_frames "$ft/out/S5.mp4")" "$(v_frames "$ft/out/S6.mp4")"
    assert_eq "card and its script: size" "$(v_size "$ft/out/S5.mp4")" "$(v_size "$ft/out/S6.mp4")"
    d=$(px diff "$ft/out/S5.mp4" 15 "$ft/out/S6.mp4" 15)
    assert_between "card and its script: the same picture at frame 15 (difference)" 0 3 "$d"
    echo "trim, join and card matched the scripts that say the same"

    # ---- check ------------------------------------------------------------
    }
    fin_s28() {
    # README: "`demoreel check` draws a line of text to find out, and reports
    # the finishing commands and their text on lines of their own. Those lines
    # never change its exit status, which still says only whether the default
    # backend can record." The shim makes drawing text impossible while
    # recording still works.
    local fin_line='edit, trim, caption, join, card, motion, poster, thumbnail and sheet'
    run check
    rc_plain=$rc; cp "$fo" "$ft/log/check.out"; cat "$fe" >> "$ft/log/check.out"
    : > "$ft/log/ffmpeg.calls"
    SHIM_MODE=nodraw FIN_PATH="$ft/shim:$PATH" run check
    rc_nodraw=$rc; cp "$fo" "$ft/log/check.nodraw"; cat "$fe" >> "$ft/log/check.nodraw"
    finl=$(grep -F "$fin_line: " "$ft/log/check.out" || true)
    [ "${finl##*: }" = ready ] || fail "check: expected the line '$fin_line: ready'
    actual output: $(cat "$ft/log/check.out")"
    txtl=$(grep -F 'text on a card or a caption: ' "$ft/log/check.out" || true)
    [ -n "$txtl" ] || fail "check: expected a line about drawing text
    actual output: $(cat "$ft/log/check.out")"
    grep -q 'record' "$ft/log/check.out" || fail "check: the line about recording is gone
    actual output: $(cat "$ft/log/check.out")"
    txtl2=$(grep -F 'text on a card or a caption: NOT READY' "$ft/log/check.nodraw" || true)
    [ -n "$txtl2" ] && [ "$txtl2" != "$txtl" ] || fail "check with no way to draw text: its text line should say NOT READY
    with text:    $txtl
    without text: $txtl2"
    assert_eq "check: exit status with no way to draw text is the one it has with it" "$rc_plain" "$rc_nodraw"
    # With no libx264, the finishing commands' own line goes NOT READY and says why.
    SHIM_MODE=nox264 FIN_PATH="$ft/shim:$PATH" run check
    cp "$fo" "$ft/log/check.nox264"; cat "$fe" >> "$ft/log/check.nox264"
    grep -qF "$fin_line: NOT READY" "$ft/log/check.nox264" || fail "check with no libx264: expected '$fin_line: NOT READY'
    actual output: $(cat "$ft/log/check.nox264")"
    grep -qF 'this ffmpeg has no libx264, which every video uses.' "$ft/log/check.nox264" || fail "check with no libx264: the finishing line should say why
    actual output: $(cat "$ft/log/check.nox264")"
    echo "check reported the finishing commands and their text; the exit status stayed $rc_plain"
    }
    fin_s29() {
    # README: "`colour #FFD040` sets the text's colour, written `#RRGGBB`."
    # "Text on a band is white unless `colour` says otherwise." Counted in
    # pixels near the colour, never by comparing encoded frames.
    ed_ok k1.mp4 <<'E'
card 2
  text "Hello" size 20
E
    ed_ok k2.mp4 <<'E'
card 2
  text "Hello" size 20 colour #FFD040
E
    ed_ok k3.mp4 <<'E'
card 2
  text "Hello" size 20 colour #20A0FF
E
    assert_cmp "control: a card's text with no colour is white (pixels near white)" "$(n_of "$ft/out/k1.mp4" 5 '#FFFFFF:60')" '>=' 400
    assert_cmp "control: a card's text with no colour has no #FFD040 in it" "$(n_of "$ft/out/k1.mp4" 5 '#FFD040:50')" '<=' 20
    assert_cmp "colour #FFD040: pixels near #FFD040" "$(n_of "$ft/out/k2.mp4" 5 '#FFD040:50')" '>=' 400
    assert_cmp "colour #FFD040: pixels near white (the text is not white)" "$(n_of "$ft/out/k2.mp4" 5 '#FFFFFF:60')" '<=' 20
    assert_cmp "colour #20A0FF: pixels near #20A0FF" "$(n_of "$ft/out/k3.mp4" 5 '#20A0FF:50')" '>=' 400
    assert_cmp "colour #20A0FF: pixels near #FFD040 (the colour asked for, not the last one)" "$(n_of "$ft/out/k3.mp4" 5 '#FFD040:50')" '<=' 20
    # The same on a clip, where the text sits on the band.
    ed_ok k4.mp4 <<'E'
clip G.mp4
  text "Hello" size 20
E
    ed_ok k5.mp4 <<'E'
clip G.mp4
  text "Hello" size 20 colour #FFD040
E
    assert_cmp "clip text with no colour: white pixels in the lower part" "$(n_of "$ft/out/k4.mp4" 5 '#FFFFFF:60' 0 .6 1 1)" '>=' 400
    assert_cmp "clip text with no colour: no #FFD040 pixels" "$(n_of "$ft/out/k4.mp4" 5 '#FFD040:50' 0 .6 1 1)" '<=' 20
    assert_cmp "clip text, colour #FFD040: pixels near #FFD040 in the lower part" "$(n_of "$ft/out/k5.mp4" 5 '#FFD040:50' 0 .6 1 1)" '>=' 400
    assert_cmp "clip text, colour #FFD040: white pixels in the lower part" "$(n_of "$ft/out/k5.mp4" 5 '#FFFFFF:60' 0 .6 1 1)" '<=' 20
    # "Text on a band is white unless `colour` says otherwise", on a light card,
    # where a dark text would be the default without a band.
    ed_ok k6.mp4 <<'E'
card 2 background #f0f0f0
  text "Hello" size 20 band on
E
    ed_ok k7.mp4 <<'E'
card 2 background #f0f0f0
  text "Hello" size 20 band on colour #FF2020
E
    read -r nd _ dy0 _ dy1 <<<"$(px find "$ft/out/k6.mp4" 5 dark:100)"
    assert_cmp "band on, a light card: a dark band is there (dark pixels)" "${nd:-0}" '>=' 2000
    in0=$(awk -v a="$dy0" 'BEGIN { print a + 0.03 }'); in1=$(awk -v a="$dy1" 'BEGIN { print a - 0.03 }')
    assert_cmp "text on a band, no colour, on a light card: white pixels inside the band" "$(n_of "$ft/out/k6.mp4" 5 '#FFFFFF:40' 0 "$in0" 1 "$in1")" '>=' 300
    assert_cmp "text on a band, colour #FF2020: red pixels inside the band" "$(n_of "$ft/out/k7.mp4" 5 '#FF2020:60' 0 "$in0" 1 "$in1")" '>=' 300
    assert_cmp "text on a band, colour #FF2020: white pixels inside the band" "$(n_of "$ft/out/k7.mp4" 5 '#FFFFFF:40' 0 "$in0" 1 "$in1")" '<=' 20
    echo "colour was the text's colour, on a card and on a clip, and white on a band without it"

    }
    fin_s30() {
    # README: "`outline #000000` draws a line of that colour round each letter,
    # and `shadow #000000` a shadow of that colour below and to the right of it."
    ed_ok o1.mp4 <<'E'
card 2
  text "Hello" size 20
E
    ed_ok o2.mp4 <<'E'
card 2
  text "Hello" size 20 outline #FF0000
E
    ed_ok o3.mp4 <<'E'
card 2
  text "Hello" size 20 shadow #00FF00
E
    read -r _ wx0 wy0 wx1 wy1 <<<"$(px find "$ft/out/o2.mp4" 5 '#FFFFFF:60')"
    assert_cmp "outline: the text itself is still there (white pixels)" "$(n_of "$ft/out/o2.mp4" 5 '#FFFFFF:60')" '>=' 400
    assert_cmp "control: no outline, no red pixels" "$(n_of "$ft/out/o1.mp4" 5 '#FF0000:70')" '<=' 20
    read -r rn rx0 ry0 rx1 ry1 <<<"$(px find "$ft/out/o2.mp4" 5 '#FF0000:70')"
    assert_cmp "outline #FF0000: red pixels" "${rn:-0}" '>=' 400
    assert_cmp "outline: reaches left of the text (red left edge, text left edge)" "${rx0:-1}" '<' "$wx0"
    assert_cmp "outline: reaches above the text (red top edge, text top edge)" "${ry0:-1}" '<' "$wy0"
    assert_cmp "outline: reaches right of the text (red right edge, text right edge)" "${rx1:-0}" '>' "$wx1"
    assert_cmp "outline: reaches below the text (red bottom edge, text bottom edge)" "${ry1:-0}" '>' "$wy1"
    read -r _ wx0 wy0 wx1 wy1 <<<"$(px find "$ft/out/o3.mp4" 5 '#FFFFFF:60')"
    assert_cmp "control: no shadow, no green pixels" "$(n_of "$ft/out/o1.mp4" 5 '#00FF00:90')" '<=' 20
    read -r gn gx0 gy0 gx1 gy1 <<<"$(px find "$ft/out/o3.mp4" 5 '#00FF00:90')"
    assert_cmp "shadow #00FF00: green pixels" "${gn:-0}" '>=' 300
    assert_cmp "shadow: reaches right of the text (green right edge, text right edge)" "${gx1:-0}" '>' "$wx1"
    assert_cmp "shadow: reaches below the text (green bottom edge, text bottom edge)" "${gy1:-0}" '>' "$wy1"
    # Below and to the right, not round: it starts no further left or higher
    # than the text does, give or take a pixel or two.
    assert_cmp "shadow: does not reach left of the text (green left edge, text left edge less 0.01)" "${gx0:-0}" '>=' "$(awk -v a="$wx0" 'BEGIN { print a - 0.01 }')"
    assert_cmp "shadow: does not reach above the text (green top edge, text top edge less 0.01)" "${gy0:-0}" '>=' "$(awk -v a="$wy0" 'BEGIN { print a - 0.01 }')"
    echo "outline surrounded the text and the shadow fell below and to its right"

    }
    fin_s31() {
    # README: "Text wider than the frame less a twentieth of its width at each
    # side is refused, its outline counted." The widest size that fits is found
    # by asking, so the check does not depend on which font the machine has.
    # The control is the same line at that size, accepted without the outline.
    fits() {  # size [outline words]: run rc is 0 when the line is accepted
        printf 'card 1\n  text "Hello world" size %s %s\n' "$1" "${2:-}" > "$ft/wf.txt"
        run edit wf.txt -o "$ft/out/wf.mp4" -s 320x240 -r 10
    }
    lo=5; hi=60
    fits "$lo"; expect_ok "control: 'Hello world' at size $lo"
    fits "$hi"; [ "$rc" -ne 0 ] || fail "size $hi should be too wide for 320 pixels, but it was accepted"
    for _ in 1 2 3 4 5 6 7 8 9; do
        mid=$(awk -v a="$lo" -v b="$hi" 'BEGIN { printf "%.3f", (a + b) / 2 }')
        fits "$mid"
        if [ "$rc" -eq 0 ]; then lo=$mid; else hi=$mid; fi
    done
    rm -f "$ft/out/wf.mp4"
    fits "$lo"
    expect_ok "control: the widest size that fits ($lo), no outline"
    rm -f "$ft/out/wf.mp4"
    fits "$lo" 'outline #000000'
    expect_refused "the same line at size $lo with an outline, which makes it too wide"
    grep -qiE 'line[^0-9]{0,3}2([^0-9.]|$)' "$fe" || fail "the outline refusal should name line 2
    actual: $(cat "$fe")"
    assert_absent "outline made the text too wide" "$ft/out/wf.mp4"
    fits "$(awk -v a="$lo" 'BEGIN { print a - 3 }')" 'outline #000000'
    expect_ok "control: an outline on a size that has room for it"
    echo "an outline counted toward the width: $lo fits without one and is refused with one"

    }
    fin_s32() {
    # README: "`fade-in 0.5` brings the text in over half a second from its
    # `from`, and `fade-out 0.5` takes it away over the half second before its
    # `to`." A clip of one flat grey, the text from 0.5 to 3.5 with a second of
    # fade at each end, so frame N is at N/10. "Fainter" is counted as white
    # pixels: only a text at nearly full strength has any.
    ed_ok fd1.mp4 <<'E'
clip G.mp4
  text "Hello" size 15 from 0.5 to 3.5 band off
E
    ed_ok fd2.mp4 <<'E'
clip G.mp4
  text "Hello" size 15 from 0.5 to 3.5 fade-in 1 fade-out 1 band off
E
    assert_cmp "control: with no fade the text is at full strength on its first frame (frame 5)" "$(n_of "$ft/out/fd1.mp4" 5 light:200 0 .6 1 1)" '>=' 300
    assert_cmp "fade-in 1: text fainter on its first frame (frame 5, white pixels)" "$(n_of "$ft/out/fd2.mp4" 5 light:200 0 .6 1 1)" '<=' 20
    assert_cmp "fade-in 1: text still faint at 0.3 s in (frame 8)" "$(n_of "$ft/out/fd2.mp4" 8 light:200 0 .6 1 1)" '<=' 20
    assert_cmp "fade-in 1: text at full strength just after the fade (frame 16)" "$(n_of "$ft/out/fd2.mp4" 16 light:200 0 .6 1 1)" '>=' 300
    assert_cmp "fade-in and fade-out: full strength in the middle (frame 20)" "$(n_of "$ft/out/fd2.mp4" 20 light:200 0 .6 1 1)" '>=' 300
    assert_cmp "fade-out 1: text still at full strength just before the fade (frame 24)" "$(n_of "$ft/out/fd2.mp4" 24 light:200 0 .6 1 1)" '>=' 300
    assert_cmp "fade-out 1: text faint 0.3 s before its end (frame 32)" "$(n_of "$ft/out/fd2.mp4" 32 light:200 0 .6 1 1)" '<=' 20
    assert_cmp "fade-out 1: text faint on its last frame (frame 34)" "$(n_of "$ft/out/fd2.mp4" 34 light:200 0 .6 1 1)" '<=' 20
    # The same on a card, whose text counts from the card's start.
    ed_ok fd4.mp4 <<'E'
card 2
  text "Hello" size 20 fade-in 0.8 fade-out 0.8
E
    assert_cmp "card, fade-in 0.8: faint on the first frames (frame 1)" "$(n_of "$ft/out/fd4.mp4" 1 light:200)" '<=' 20
    assert_cmp "card, fade-in 0.8 fade-out 0.8: full strength in the middle (frame 10)" "$(n_of "$ft/out/fd4.mp4" 10 light:200)" '>=' 300
    assert_cmp "card, fade-out 0.8: faint on the last frames (frame 19)" "$(n_of "$ft/out/fd4.mp4" 19 light:200)" '<=' 20
    echo "the text was faint at each end of its window and full in the middle"

    }
    fin_s32b() {
    # "Its band fades with it, which needs an ffmpeg whose text filter can size
    # its own box (`boxw` in `ffmpeg -h filter=drawtext`). On one that cannot,
    # a text that fades with its band on is refused."
    printf 'clip G.mp4\n  text "Hello" size 15 from 0.5 to 3.5 fade-in 1 fade-out 1\n' > "$ft/fd3.txt"
    run edit fd3.txt -o "$ft/out/fd3.mp4" -s 320x240 -r 10
    dt_help=$(ffmpeg -hide_banner -h filter=drawtext 2>&1 || true)
    if grep -q boxw <<<"$dt_help"; then
        expect_ok "edit: a fading text on a band (this ffmpeg has boxw)"
        assert_cmp "control: full-strength band under a full-strength text (frame 20, dark pixels)" "$(n_of "$ft/out/fd3.mp4" 20 dark:100 0 .6 1 1)" '>=' 2000
        assert_cmp "fade-in: the band is faint with the text (frame 6, dark pixels)" "$(n_of "$ft/out/fd3.mp4" 6 dark:100 0 .6 1 1)" '<=' 20
        assert_cmp "fade-out: the band is faint with the text (frame 34, dark pixels)" "$(n_of "$ft/out/fd3.mp4" 34 dark:100 0 .6 1 1)" '<=' 20
        echo "the band faded with the text"
        # DEMO-0153 INV-7: a sliding band rises with its text, as INV-5's does.
        ed640 sl2.mp4 < <(printf 'card 2 background #F0F0F0\n  text "Rise" size 10 band on slide-in 1\n')
        expect_ok "edit: a sliding text on a band"
        b2=$(px find "$ft/out/sl2.mp4" 2 dark:225 | awk '{ print $3 * 480 }')
        b15=$(px find "$ft/out/sl2.mp4" 15 dark:225 | awk '{ print $3 * 480 }')
        assert_cmp "slide-in on a band: the band is 9 to 15 px low at frame 2 ($b2 against $b15)" \
            "$b2 - $b15 >= 9 && $b2 - $b15" "<=" 15
        echo "a sliding band rose with its text"
    else
        refused_naming_line "a fading text on a band, with an ffmpeg that has no boxw" fd3.mp4 2
        echo "this ffmpeg has no boxw: the fading text on a band was refused, as README says"
        skipped "this ffmpeg has no boxw, so a fading text on a band was not drawn"
        skipped "this ffmpeg has no boxw, so a sliding band rising with its text did not run"
    fi
    }
    fin_s33() {
    # README: "The two together may not be longer than the text shows."
    ed_ok ft0.mp4 <<'E'
clip G.mp4
  text "Hello" from 1 to 2 fade-in 0.4 fade-out 0.4 band off
E
    ed ft1.mp4 <<'E'
clip G.mp4
  text "Hello" from 1 to 2 fade-in 0.7 fade-out 0.7 band off
E
    refused_naming_line "fades of 0.7 + 0.7 on a text that shows for 1" ft1.mp4 2
    ed ft2.mp4 <<'E'
clip G.mp4
  text "Hello" from 1 to 2 fade-in 1.5 band off
E
    refused_naming_line "a fade-in of 1.5 on a text that shows for 1" ft2.mp4 2
    ed ft3.mp4 <<'E'
card 2
  text "Hello" fade-in 1.5 fade-out 1 band off
E
    refused_naming_line "fades of 1.5 + 1 on a card text that shows for the card's 2" ft3.mp4 2
    ed_ok ft4.mp4 <<'E'
card 2
  text "Hello" fade-in 1.5 fade-out 0.4 band off
E
    echo "fades longer than the text shows were refused; shorter ones were not"

    }
    fin_s34() {
    # README: "`band off` takes the dark band away, and `band on` gives a card's
    # text one." "On a clip, the text sits on a dark band across the bottom of
    # the picture". A flat grey clip and a flat grey card, so a band is the dark
    # pixels and nothing else is.
    ed_ok b1.mp4 <<'E'
clip G.mp4
  text "Hello" size 15
E
    ed_ok b2.mp4 <<'E'
clip G.mp4
  text "Hello" size 15 band off
E
    assert_cmp "control: a clip's text has a dark band by default (dark pixels)" "$(n_of "$ft/out/b1.mp4" 5 dark:100)" '>=' 2000
    assert_cmp "band off on a clip: no dark pixels" "$(n_of "$ft/out/b2.mp4" 5 dark:100)" '<=' 20
    assert_cmp "band off on a clip: the text is still there (white pixels)" "$(n_of "$ft/out/b2.mp4" 5 light:200)" '>=' 300
    ed_ok b3.mp4 <<'E'
card 2 background #808080
  text "Hello" size 15
E
    ed_ok b4.mp4 <<'E'
card 2 background #808080
  text "Hello" size 15 band on
E
    ed_ok b5.mp4 <<'E'
card 2 background #808080
  text "Hello" size 15 band off
E
    assert_cmp "control: a card's text has no band by default (dark pixels)" "$(n_of "$ft/out/b3.mp4" 5 dark:100)" '<=' 20
    assert_cmp "band on for a card: a dark band across the frame (dark pixels)" "$(n_of "$ft/out/b4.mp4" 5 dark:100)" '>=' 2000
    assert_cmp "band on for a card: the band reaches the frame's left edge (dark pixels in the leftmost 2%)" "$(n_of "$ft/out/b4.mp4" 5 dark:100 0 0 .02 1)" '>=' 20
    assert_cmp "band on for a card: the band reaches the frame's right edge (dark pixels in the rightmost 2%)" "$(n_of "$ft/out/b4.mp4" 5 dark:100 .98 0 1 1)" '>=' 20
    assert_cmp "band off for a card: no dark pixels" "$(n_of "$ft/out/b5.mp4" 5 dark:100)" '<=' 20
    echo "band off took the band away and band on gave a card's text one"

    }
    fin_s35() {
    # README: "`at top`, `at middle` or `at bottom` says where it sits. With a
    # band, the band runs across the frame there, against the edge at the top or
    # bottom. Without one, the text sits a twentieth of the frame's height in
    # from that edge." Sizes are read off the drawn pixels, to within a few
    # percent, because the letters' own spacing differs from font to font.
    local -A text_top text_bottom
    for at in top middle bottom; do
        ed_ok "p-$at.mp4" <<E
card 2
  text "Hello" size 10 at $at band off
E
        read -r n x0 y0 x1 y1 <<<"$(px find "$ft/out/p-$at.mp4" 5 '#FFFFFF:60')"
        assert_cmp "at $at, no band: the text is drawn (white pixels)" "${n:-0}" '>=' 200
        text_top[$at]=$y0 text_bottom[$at]=$y1
    done
    assert_cmp "at top, no band: the top of the text is about a twentieth of the height in" "${text_top[top]}" '>=' 0.03
    assert_cmp "at top, no band: the top of the text is about a twentieth of the height in" "${text_top[top]}" '<=' 0.12
    assert_cmp "at middle, no band: the text's centre is the frame's" "(${text_top[middle]} + ${text_bottom[middle]}) / 2" '>=' 0.44
    assert_cmp "at middle, no band: the text's centre is the frame's" "(${text_top[middle]} + ${text_bottom[middle]}) / 2" '<=' 0.56
    assert_cmp "at bottom, no band: the bottom of the text is about a twentieth of the height in" "${text_bottom[bottom]}" '<=' 0.96
    assert_cmp "at bottom, no band: the bottom of the text is about a twentieth of the height in" "${text_bottom[bottom]}" '>=' 0.88
    # With a band: a flat grey card, so the band is the dark pixels.
    for at in top middle bottom; do
        ed_ok "q-$at.mp4" <<E
card 2 background #808080
  text "Hello" size 10 at $at band on
E
        read -r n x0 y0 x1 y1 <<<"$(px find "$ft/out/q-$at.mp4" 5 dark:100)"
        assert_cmp "at $at, band: a band is there (dark pixels)" "${n:-0}" '>=' 2000
        assert_cmp "at $at, band: it runs across the frame (left edge)" "$x0" '<=' 0.01
        assert_cmp "at $at, band: it runs across the frame (right edge)" "$x1" '>=' 0.99
        read -r tn _ ty0 _ ty1 <<<"$(px find "$ft/out/q-$at.mp4" 5 light:200)"
        assert_cmp "at $at, band: the text is drawn (white pixels)" "${tn:-0}" '>=' 200
        assert_cmp "at $at, band: the text is inside the band (its top is not above the band's)" "${ty0:-0}" '>=' "$y0"
        assert_cmp "at $at, band: the text is inside the band (its bottom is not below the band's)" "${ty1:-1}" '<=' "$y1"
        case $at in
            top)    assert_cmp "at top, band: against the top edge" "$y0" '<=' 0.005
                    assert_cmp "at top, band: not against the bottom edge" "$y1" '<' 0.5 ;;
            bottom) assert_cmp "at bottom, band: against the bottom edge" "$y1" '>=' 0.995
                    assert_cmp "at bottom, band: not against the top edge" "$y0" '>' 0.5 ;;
            middle) assert_cmp "at middle, band: clear of the top edge" "$y0" '>' 0.15
                    assert_cmp "at middle, band: clear of the bottom edge" "$y1" '<' 0.85 ;;
        esac
    done
    # On a clip the band is at the bottom unless `at` says otherwise.
    ed_ok q-clip1.mp4 <<'E'
clip G.mp4
  text "Hello" size 10
E
    ed_ok q-clip2.mp4 <<'E'
clip G.mp4
  text "Hello" size 10 at top
E
    read -r _ _ y0 _ y1 <<<"$(px find "$ft/out/q-clip1.mp4" 5 dark:100)"
    assert_cmp "a clip's text with no at: band against the bottom edge" "${y1:-0}" '>=' 0.995
    assert_cmp "a clip's text with no at: band not against the top edge" "${y0:-0}" '>' 0.5
    read -r _ _ y0 _ y1 <<<"$(px find "$ft/out/q-clip2.mp4" 5 dark:100)"
    assert_cmp "a clip's text, at top: band against the top edge" "${y0:-1}" '<=' 0.005
    assert_cmp "a clip's text, at top: band not against the bottom edge" "${y1:-0}" '<' 0.5
    echo "the text and its band sat at the top, middle and bottom as asked"

    }
    fin_s36() {
    # README: "On a card, the picture is fitted into the room left between a text
    # at the top and a text at the bottom, and a text in the middle lies over
    # it." sq.png is a green square, larger than the card, so it fills the
    # card's height unless a text takes some of it. The texts are white and the
    # picture green, so the two are told apart by colour.
    ed_ok pf0.mp4 <<'E'
card 2 sq.png
E
    read -r _ _ full0 _ full1 <<<"$(px find "$ft/out/pf0.mp4" 5 '#00C000:60')"
    assert_cmp "control: a picture with no text is there and tall (its height)" "${full1:-0} - ${full0:-0}" '>=' 0.8
    ed_ok pf1.mp4 <<'E'
card 2 sq.png
  text "Hello" size 12 at top band off
E
    read -r _ _ ty0 _ ty1 <<<"$(px find "$ft/out/pf1.mp4" 5 '#FFFFFF:60')"
    read -r _ _ gy0 _ gy1 <<<"$(px find "$ft/out/pf1.mp4" 5 '#00C000:60')"
    assert_cmp "a text at the top: the text is drawn" "${ty1:-0}" '>' 0
    assert_cmp "a text at the top: the picture starts below the text (picture top, text bottom)" "${gy0:-0}" '>=' "${ty1:-1}"
    assert_cmp "a text at the top: the picture is smaller than it is with no text (its height)" "${gy1:-1} - ${gy0:-0}" '<' "$full1 - $full0 - 0.1"
    ed_ok pf2.mp4 <<'E'
card 2 sq.png
  text "Top" size 12 at top band off from 0 to 1
  text "Bottom" size 12 at bottom band off from 1 to 2
E
    read -r _ _ ty0 _ ty1 <<<"$(px find "$ft/out/pf2.mp4" 5 '#FFFFFF:60')"
    read -r _ _ gy0 _ gy1 <<<"$(px find "$ft/out/pf2.mp4" 5 '#00C000:60')"
    assert_cmp "top and bottom texts, while the top one shows: the picture starts below it (picture top, text bottom)" "${gy0:-0}" '>=' "${ty1:-1}"
    assert_cmp "top and bottom texts, while the top one shows: the picture is smaller than the card's height" "${gy1:-1} - ${gy0:-0}" '<' "$full1 - $full0 - 0.1"
    read -r _ _ by0 _ by1 <<<"$(px find "$ft/out/pf2.mp4" 15 '#FFFFFF:60')"
    read -r _ _ gy0 _ gy1 <<<"$(px find "$ft/out/pf2.mp4" 15 '#00C000:60')"
    assert_cmp "top and bottom texts, while the bottom one shows: the picture ends above it (picture bottom, text top)" "${gy1:-1}" '<=' "${by0:-0}"
    assert_cmp "top and bottom texts, while the bottom one shows: the picture is smaller than the card's height" "${gy1:-1} - ${gy0:-0}" '<' "$full1 - $full0 - 0.1"
    ed_ok pf3.mp4 <<'E'
card 2 sq.png
  text "Hello" size 12 at middle band off
E
    read -r wn _ ty0 _ ty1 <<<"$(px find "$ft/out/pf3.mp4" 5 '#FFFFFF:60')"
    read -r _ _ gy0 _ gy1 <<<"$(px find "$ft/out/pf3.mp4" 5 '#00C000:60')"
    assert_cmp "a text in the middle: the picture keeps the height it has with no text (top edge)" "${gy0:-1}" '<=' "$full0 + 0.02"
    assert_cmp "a text in the middle: the picture keeps the height it has with no text (bottom edge)" "${gy1:-0}" '>=' "$full1 - 0.02"
    assert_cmp "a text in the middle lies over the picture (white pixels)" "${wn:-0}" '>=' 200
    assert_cmp "a text in the middle lies over the picture (text top, picture top)" "${ty0:-0}" '>' "${gy0:-1}"
    assert_cmp "a text in the middle lies over the picture (text bottom, picture bottom)" "${ty1:-1}" '<' "${gy1:-0}"
    # With a band the room left is what the band leaves: a flat grey card, so
    # the band is the dark pixels down the frame's left edge, clear of the picture.
    ed_ok pf4.mp4 <<'E'
card 2 sq.png background #808080
  text "Hello" size 12 at top band on
E
    read -r _ _ _ _ by1 <<<"$(px find "$ft/out/pf4.mp4" 5 dark:100 0 0 .08 1)"
    read -r _ _ gy0 _ _ <<<"$(px find "$ft/out/pf4.mp4" 5 '#00C000:60')"
    assert_cmp "a text at the top with a band: the picture starts below the band (picture top, band bottom)" "${gy0:-0}" '>=' "${by1:-1}"
    echo "the picture was fitted between top and bottom texts, and left whole under a middle one"

    }
    fin_s37() {
    # README: "`font "DejaVu Serif"` draws it in that font family, by the name
    # `fc-list` gives it". The families are asked of the machine, never named
    # here: the gate also runs where only DejaVu is installed. Two families
    # that draw are found, and they have to differ from the default and from
    # each other; the same family twice has to agree, or the difference means
    # nothing.
    if ! command -v fc-match >/dev/null || ! command -v fc-list >/dev/null; then
        # README: "on a machine without that program ... a font asked for by
        # name is refused."
        ed ff0.mp4 <<'E'
card 2
  text "Hello" font "DejaVu Serif"
E
        refused_naming_line "a font asked for by name on a machine without fc-match" ff0.mp4 2
        echo "no fc-match here: a font asked for by name was refused, as README says"
        skipped "no fc-match, so a font drawn by name did not run"
        return 0
    fi
    drawn() {  # out family: a card in that family; sets rc
        ed "$1" <<E
card 2
  text "Hamburgefonts" size 12 font "$2"
E
    }
    all=$(fc-list : family | sed 's/,.*//' | sort -u \
            | grep -viE 'symbol|emoji|math|dingbat|outline|console|syriac|estrangelo|serto|special|ocr|cursor|chancery|gallant' || true)
    # Serifs and monospaces first: they look least like the default.
    fams=$( { printf '%s\n' "$all" | grep -iE 'serif|mono' || true
              printf '%s\n' "$all" | grep -viE 'serif|mono' || true; } | head -14)
    ed_ok fa0.mp4 <<'E'
card 2
  text "Hamburgefonts" size 12
E
    found=""; nfound=0
    while IFS= read -r fam; do
        [ -n "$fam" ] || continue
        drawn "fa-$nfound.mp4" "$fam"
        [ "$rc" -eq 0 ] || continue
        [ "$(n_of "$ft/out/fa-$nfound.mp4" 5 '#FFFFFF:60')" -ge 200 ] || continue
        found="$found$fam
"
        nfound=$((nfound + 1))
        [ "$nfound" -ge 2 ] && break
    done <<<"$fams"
    [ "$nfound" -ge 2 ] || fail "font: expected two installed families to draw text
    expected: two of the families \`fc-list : family\` gives are accepted and draw
    actual:   $nfound did; candidates were: $(printf '%s' "$fams" | tr '\n' ',')
    the last refusal, if any: $(cat "$fe")"
    fam1=$(printf '%s' "$found" | sed -n 1p); fam2=$(printf '%s' "$found" | sed -n 2p)
    drawn fa-again.mp4 "$fam1"; expect_ok "font \"$fam1\" a second time"
    same=$(px changed "$ft/out/fa-again.mp4" 5 "$ft/out/fa-0.mp4" 5 full)
    assert_cmp "control: the same family twice draws the same (pixels that differ)" "$same" '<=' 20
    d_def=$(px changed "$ft/out/fa-0.mp4" 5 "$ft/out/fa0.mp4" 5 full)
    assert_cmp "font \"$fam1\" draws differently from the default (pixels that differ)" "$d_def" '>=' 200
    d_def2=$(px changed "$ft/out/fa-1.mp4" 5 "$ft/out/fa0.mp4" 5 full)
    assert_cmp "font \"$fam2\" draws differently from the default (pixels that differ)" "$d_def2" '>=' 200
    d_two=$(px changed "$ft/out/fa-0.mp4" 5 "$ft/out/fa-1.mp4" 5 full)
    assert_cmp "\"$fam1\" and \"$fam2\" draw differently from each other (pixels that differ)" "$d_two" '>=' 200
    # "Anything after a colon is handed to `fc-match` as written, so
    # `font "DejaVu Serif:bold"` asks for the family's bold." Only where the
    # family has a bold to ask for.
    bolded=""
    for fam in "$fam1" "$fam2"; do
        wr=$(fc-match -f '%{weight}' "$fam"); wb=$(fc-match -f '%{weight}' "$fam:bold")
        if [ "$wr" != "$wb" ]; then bolded=$fam; break; fi
    done
    if [ -n "$bolded" ]; then
        drawn fa-b.mp4 "$bolded:bold"; expect_ok "font \"$bolded:bold\""
        drawn fa-r.mp4 "$bolded"; expect_ok "font \"$bolded\""
        d_bold=$(px changed "$ft/out/fa-b.mp4" 5 "$ft/out/fa-r.mp4" 5 full)
        assert_cmp "font \"$bolded:bold\" draws differently from \"$bolded\" (pixels that differ)" "$d_bold" '>=' 100
    else
        skipped "neither $fam1 nor $fam2 has a bold face here, so \":bold\" did not run"
    fi
    # "A value with a `/` in it is a font file and is used as it is."
    file=$(fc-match -f '%{file}' "$fam1")
    case $file in /*) [ -f "$file" ] || file="" ;; *) file="" ;; esac
    if [ -n "$file" ]; then
        drawn fa-f.mp4 "$file"; expect_ok "font \"$file\""
        d_file=$(px changed "$ft/out/fa-f.mp4" 5 "$ft/out/fa0.mp4" 5 full)
        assert_cmp "font FILE ($file) draws differently from the default (pixels that differ)" "$d_file" '>=' 200
    else
        skipped "fc-match gave no file for $fam1, so a font file did not run"
    fi
    # Refused: a control that succeeds first, then a family the machine lacks, a
    # general name, and a value with a / that is not a file.
    drawn fr0.mp4 "$fam1"; expect_ok "control: font \"$fam1\""
    for bad in "No Such Family Xyzzy" serif sans-serif monospace "/no/such/font.ttf" "./nofile.ttf" /usr; do
        drawn fr1.mp4 "$bad"
        refused_naming_line "font \"$bad\"" fr1.mp4 2
    done
    echo "families drew differently; a missing family, a general name and a bad path were refused"

    }
    fin_s37g() {
    # DEMO-0535. Compare the default to the covering file, and make sure the
    # fixture really needs a change of font before using it.
    local original covering files with_first
    if ! command -v fc-match >/dev/null || ! command -v fc-list >/dev/null; then
        skipped "fontconfig tools are missing, so Japanese font fallback did not run"
        return 0
    fi
    original=$(fc-match -f '%{file}' 'sans:bold')
    covering=$(fc-match -f '%{file}' 'sans:bold:charset=65e5 672c')
    files=$(fc-list ':charset=65e5 672c:index=0' -f '%{file}\n')
    with_first=$(fc-list ':charset=65e5:index=0' -f '%{file}\n')
    if ! grep -Fxq -- "$covering" <<<"$files" || grep -Fxq -- "$original" <<<"$with_first"; then
        skipped "no separate font for the Japanese fallback fixture, so Japanese font fallback did not run"
        return 0
    fi
    ed_ok glyph-file.mp4 <<E
card 1
  text "日本" size 12 font "$covering"
E
    ed_ok glyph-default.mp4 <<'E'
card 1
  text "日本" size 12
E
    # The file's first face is what naming the file draws. Where that is thinner
    # than regular, demoreel's own choice is the regular one instead.
    if fc-query -i 0 -f '%{weight}\n' "$covering" | awk '/^[0-9]+$/ && $1 < 80 { thin = 1 } END { exit !thin }'; then
        assert_cmp "Japanese card text is not drawn in a thin face (pixels that differ)" \
            "$(px changed "$ft/out/glyph-default.mp4" 5 "$ft/out/glyph-file.mp4" 5 full)" '>=' 50
        # Missing characters all draw the same box, so these two would match.
        for words in 日 本; do
            ed_ok "glyph-card-$words.mp4" <<E
card 1
  text "$words" size 12
E
        done
        assert_cmp "two Japanese card texts draw different characters (pixels that differ)" \
            "$(px changed "$ft/out/glyph-card-日.mp4" 5 "$ft/out/glyph-card-本.mp4" 5 full)" '>=' 50
    else
        assert_cmp "Japanese card text matches the covering font (pixels that differ)" \
            "$(px changed "$ft/out/glyph-default.mp4" 5 "$ft/out/glyph-file.mp4" 5 full)" '<=' 20
    fi
    for words in 日 本; do
        ed_ok "glyph-$words.mp4" <<E
split to 1
  slice G.mp4 label "$words" size 12
  slice G.mp4
E
    done
    assert_cmp "two Japanese split labels draw different characters (pixels that differ)" \
        "$(px changed "$ft/out/glyph-日.mp4" 5 "$ft/out/glyph-本.mp4" 5 full)" '>=' 50
    ed glyph-named.mp4 <<E
card 1
  text "日本" font "$original"
E
    refused_naming_line "a named font missing Japanese text" glyph-named.mp4 2
    grep -Fq -- "$original" "$fe" && grep -Fq '日' "$fe" \
        || fail "the refusal must name $original and 日. It said $(cat "$fe")"
    ed glyph-absent.mp4 <<E
split to 1
  slice G.mp4 label "$(printf '\364\217\277\277')"
  slice G.mp4
E
    refused_naming_line "a split label no font covers" glyph-absent.mp4 2
    grep -Fq 'U+10FFFF' "$fe" || fail "the refusal must name U+10FFFF. It said $(cat "$fe")"
    # An emoji most machines have only in a colour font, which drawtext cannot draw.
    if [ -n "$(fc-list ':charset=1f389:color=true' file)" ] && [ -z "$(fc-list ':charset=1f389:color=false' file)" ]; then
        ed glyph-emoji.mp4 <<'E'
card 1
  text "🎉"
E
        refused_naming_line "an emoji only a colour font has" glyph-emoji.mp4 2
        grep -Fq 'U+1F389' "$fe" || fail "the refusal must name U+1F389. It said $(cat "$fe")"
    else
        skipped "no emoji that only a colour font has, so the refusal of one did not run"
    fi
    echo "Japanese text used a covering font on a card and a split, and missing characters were refused"
    }
    fin_s38() {
    # README: "Each line is one scene" ... "Everything is checked before
    # anything is made ... the message names the line." "A command that fails
    # leaves nothing at `-o`. A file already there is left as it was." Each
    # value that is not one the README names is refused after a control with the
    # value that is.
    ed_ok v0.mp4 <<'E'
card 1
  text "Hi" colour #FFD040 band on at top
E
    keep=$(sha256sum < "$ft/out/v0.mp4")
    for bad in 'colour red' 'colour #FFD04' 'colour FFD040' 'colour #GGGGGG' 'band maybe' 'band 1' 'at left' 'at centre'; do
        cp "$ft/out/v0.mp4" "$ft/out/v1.mp4"
        : > "$ft/log/ffmpeg.calls"
        printf 'card 1\n  text "Hi" %s\n' "$bad" > "$ft/v1.txt"
        FIN_PATH="$ft/shim:$PATH" run edit v1.txt -o "$ft/out/v1.mp4" -s 320x240 -r 10
        expect_refused "text ... $bad"
        grep -qiE 'line[^0-9]{0,3}2([^0-9.]|$)' "$fe" || fail "text ... $bad: the message should name line 2
    expected: 'line 2' on stderr
    actual:   $(cat "$fe")"
        assert_eq "text ... $bad: the file already at -o" "$keep" "$(sha256sum < "$ft/out/v1.mp4")"
        assert_eq "text ... $bad: ffmpeg runs that encode (nothing is made first)" 0 "$(grep -cw 'libx264' "$ft/log/ffmpeg.calls" || true)"
        rm -f "$ft/out/v2.mp4"
        run edit v1.txt -o "$ft/out/v2.mp4" -s 320x240 -r 10
        assert_absent "text ... $bad" "$ft/out/v2.mp4"
    done
    # The line named is the bad one, not a neighbour: a bad value under the
    # third scene of four.
    printf 'card 1\ncard 1\n  text "ok"\ncard 1\n  text "Hi" band maybe\ncard 1\n' > "$ft/v3.txt"
    run edit v3.txt -o "$ft/out/v3.mp4" -s 320x240 -r 10
    refused_naming_line "a bad band value on line 5 of a script of six" v3.mp4 5
    echo "eight bad values were refused, named by line, and left nothing"

    }
    fin_s39() {
    # README: "A text's `font`, `colour`, `outline`, `shadow`, `band`, `at` and
    # its own fades are the script's alone. A shortcut sets a text's words,
    # times and size." Each shortcut is run first without the option, and
    # succeeds; then with it, and is refused, naming the option.
    run caption A.mp4 -o "$ft/out/sc0.mp4" --text hi --from 1 --to 2
    expect_ok "control: caption --text hi --from 1 --to 2"
    run card -o "$ft/out/sc1.mp4" -d 1 -s 320x240 -r 10 --text hi
    expect_ok "control: card -d 1 --text hi"
    for opt in "--font Sans" "--colour #FFD040" "--outline #000000" "--shadow #000000" \
               "--band off" "--at top" "--text-fade-in 0.5" "--text-fade-out 0.5"; do
        # shellcheck disable=SC2086  # each case is several words
        run caption A.mp4 -o "$ft/out/sc2.mp4" --text hi --from 1 --to 2 $opt
        expect_refused "caption ... $opt"
        grep -q -- "${opt%% *}" "$fe" || fail "caption ... $opt: the refusal should name the option
    expected: '${opt%% *}' on stderr
    actual:   $(cat "$fe")"
        assert_absent "caption ... $opt" "$ft/out/sc2.mp4"
        # shellcheck disable=SC2086  # each case is several words
        run card -o "$ft/out/sc3.mp4" -d 1 -s 320x240 -r 10 --text hi $opt
        expect_refused "card ... $opt"
        grep -q -- "${opt%% *}" "$fe" || fail "card ... $opt: the refusal should name the option
    expected: '${opt%% *}' on stderr
    actual:   $(cat "$fe")"
        assert_absent "card ... $opt" "$ft/out/sc3.mp4"
    done
    echo "caption and card refused each of the script-only text words"
    }
    fin_s40() {
    # README: "`motion` prints a time to a thousandth of a second, so wherever a
    # time picks a frame, one within half a thousandth before a frame's start
    # means that frame." "The frame on screen at `from` is the first one kept,
    # and the frame on screen at `to` is the last one kept." F is 30 a second
    # and moves up to frame 40, which starts at 1.33333: motion prints 1.333,
    # just short of it (DEMO-0137).
    run motion F.mp4
    expect_ok "motion F.mp4"
    lc=$(sed -n 's/^last change: //p' "$fo")
    assert_eq "motion F.mp4: last change (frame 40 of a 30-a-second clip, to three decimals)" 1.333 "$lc"
    run trim F.mp4 -o "$ft/out/z1.mp4" --to "$lc"
    expect_ok "trim F.mp4 --to $lc"
    assert_eq "trim --to <last change> at 30 a second: frames (0 to 40)" 41 "$(v_frames "$ft/out/z1.mp4")"
    assert_is_frame "trim --to <last change> at 30 a second: the last frame is the last new picture" \
        "$ft/out/z1.mp4" 40 "$ft/F.mp4" 40 30 40
    # 0.067 is frame 2's start (0.06667) rounded up, and 0.1 is frame 3's.
    run trim F.mp4 -o "$ft/out/z2.mp4" --from 0.067 --to 0.1
    expect_ok "trim F.mp4 --from 0.067 --to 0.1"
    assert_eq "trim --from 0.067 --to 0.1 at 30 a second: frames (2 and 3)" 2 "$(v_frames "$ft/out/z2.mp4")"
    assert_is_frame "trim --from 0.067: the first frame is the one on screen then" \
        "$ft/out/z2.mp4" 0 "$ft/F.mp4" 2 0 10
    # A time inside a frame keeps the frame on screen, not the next one.
    run trim F.mp4 -o "$ft/out/z3.mp4" --from 0.05 --to 0.1
    expect_ok "trim F.mp4 --from 0.05 --to 0.1"
    assert_is_frame "trim --from 0.05: the first frame is frame 1, on screen from 0.0333" \
        "$ft/out/z3.mp4" 0 "$ft/F.mp4" 1 0 10
    # 0.033 is frame 1's start (0.03333) rounded down.
    run poster F.mp4 -t 0.033 -o "$ft/out/z4.png"
    expect_ok "poster F.mp4 -t 0.033"
    assert_is_frame "poster -t 0.033 at 30 a second" "$ft/out/z4.png" 0 "$ft/F.mp4" 1 0 10
    # README: "On a clip these are times in the clip's own file, like the clip's
    # `from` and `to`": the same number works on both lines (DEMO-0136). N is
    # 29.97 a second, where no frame starts at 2.
    printf 'clip N.mp4 from 2\n  text "Hi" from 2 to 3\n' > "$ft/z5.txt"
    run edit z5.txt -o "$ft/out/z5.mp4"
    expect_ok "edit: a clip from 2 with a text from 2, at 29.97 a second"
    printf 'clip F.mp4 from 0.033\n  text "Hi" from 0.033 to 1\n' > "$ft/z6.txt"
    run edit z6.txt -o "$ft/out/z6.mp4"
    expect_ok "edit: a clip from 0.033 with a text from 0.033, at 30 a second"
    printf 'clip N.mp4 from 2\n  text "Hi" from 1 to 3\n' > "$ft/z7.txt"
    run edit z7.txt -o "$ft/out/z7.mp4"
    expect_refused "edit: a text from 1 on a clip from 2"
    assert_absent "edit: a text from 1 on a clip from 2" "$ft/out/z7.mp4"
    echo "motion's times cut on the frame they were printed for at 30 a second, and a text started with its clip"
    }
    fin_s40a() {
    # Two pictures far apart. Print pts_time to six significant digits as 6.1 does.
    ff -f lavfi -i color=black:s=64x64:r=30:d=0.06 \
        -vf "drawbox=c=white:t=fill:enable=n,setpts=N*37036" -fps_mode passthrough -bf 0 "$ft/far.mp4"
    cat > "$ft/shim/ffmpeg" <<'SIX'
#!/bin/sh
case " $* " in
    *metadata=print*) "$REAL_FFMPEG" "$@" | awk -Fpts_time: 'NF==2 {printf "%spts_time:%.6g\n",$1,$2; next} {print}';;
    *) exec "$REAL_FFMPEG" "$@";;
esac
SIX
    FIN_PATH="$ft/shim:$PATH" run motion far.mp4
    expect_ok "motion of a change at 37036/30 seconds"
    assert_eq "motion past 1000 seconds" "last change: 1234.533" "$(sed -n '5p' "$fo")"
    echo "motion kept 1234.533 with six significant digits in pts_time"
    }
    # ---- sound and music (DEMO-0177) --------------------------------------
    fin_s41() {
    # README: "A clip keeps its own sound" and "`--no-sound` leaves the
    # videos' own sound out". DEMO-0177 INV-1: no sound in, no music, no track.
    run join --no-sound A.mp4 B.mp4 -o "$ft/out/ns1.mp4"
    expect_ok "join --no-sound A.mp4 B.mp4"
    assert_finished "$ft/out/ns1.mp4" "join --no-sound" 0
    run join A.mp4 B.mp4 -o "$ft/out/ns2.mp4"
    expect_ok "control: join A.mp4 B.mp4"
    assert_finished "$ft/out/ns2.mp4" "join, keeping A's sound" 1
    printf 'clip A.mp4 to 2 sound off\ncard 1\nclip B.mp4\n' > "$ft/ns3.txt"
    run edit ns3.txt -o "$ft/out/ns3.mp4"
    expect_ok "edit: A with sound off, a card and B"
    assert_finished "$ft/out/ns3.mp4" "edit with every clip's sound off" 0
    echo "with no clip's sound and no music the film has no sound track"
    }
    fin_s42() {
    # DEMO-0177 INV-2 and INV-3. K (made with the inputs above). Q: grey, 2 s,
    # its sound a low tone that ends 0.4 s before its picture. Three cards of
    # 1.04 s each keep 10 frames, so adding up `length` would run 0.12 s ahead.
    ff -f lavfi -i "color=c=#404040:s=320x240:r=10:d=2" \
       -f lavfi -i "sine=f=200:d=1.6" -map 0:v -map 1:a -c:a aac "${x264[@]}" "$ft/Q.mp4"
    printf 'card 1.04\ncard 1.04\ncard 1.04\nclip Q.mp4\nclip K.mp4 from 1.3 to 5 crossfade 0.5\n' > "$ft/st1.txt"
    run edit st1.txt -o "$ft/out/st1.mp4"
    expect_ok "edit: cards, a short-sound clip, then K with a crossfade"
    assert_finished "$ft/out/st1.mp4" "cards, Q and K" 1
    flashes=$(px onsets "$ft/out/st1.mp4" 128)
    # silencedetect also reports the film's own end; only a beep counts.
    beeps=$(a_onsets "$ft/out/st1.mp4" \
              | awk -v end="$(v_dur "$ft/out/st1.mp4")" '$1 < end - 0.05' | tr '\n' ' ')
    # shellcheck disable=SC2086  # its numbers are meant as separate words
    set -- $flashes
    assert_eq "the film shows K's two flashes" 2 "$#"
    # shellcheck disable=SC2086  # its numbers are meant as separate words
    set -- $beeps
    assert_eq "the film plays K's two beeps (found at: $beeps)" 2 "$#"
    i=0
    # shellcheck disable=SC2086  # its numbers are meant as separate words
    for frame in $flashes; do
        i=$((i + 1))
        beep=$(printf '%s\n' $beeps | sed -n "${i}p")
        assert_near "flash $i (frame $frame) and its beep ($beep) are together" \
            "$(awk -v f="$frame" 'BEGIN { print f / 10 }')" "$beep" 0.040
    done
    # A cut to the same clip: reading only to `scene.read` leaves 0.05 s of
    # silence at the join.
    printf 'clip A.mp4 to 2\nclip A.mp4\n' > "$ft/st2.txt"
    run edit st2.txt -o "$ft/out/st2.mp4"
    expect_ok "edit: A to 2, then A"
    gaps=$(a_gaps "$ft/out/st2.mp4")
    assert_empty "no silence where A to 2 is cut to A" "$gaps"
    # DEMO-0177 § 14: a sound stream that starts 0.5 s after its picture in its
    # own file keeps that gap. Its beep is at 1.5 s of its own, so 2.0 s here,
    # with the flash; lining the two streams' starts up puts it at 1.5.
    ff -f lavfi -i "aevalsrc='sin(2*PI*3000*t)*between(t,1.5,1.6)':s=48000:d=3.5" \
       -c:a aac "$ft/late.m4a"
    ff -i "$ft/K.mp4" -itsoffset 0.5 -i "$ft/late.m4a" -map 0:v -map 1:a -c copy "$ft/L.mp4"
    printf 'clip L.mp4 to 3\n' > "$ft/st3.txt"
    run edit st3.txt -o "$ft/out/st3.mp4"
    expect_ok "edit: a clip whose sound starts 0.5 s after its picture"
    assert_near "a late sound stream keeps its gap: its beep is with the flash at 2.0" 2.0 \
        "$(a_onsets "$ft/out/st3.mp4" | head -1)" 0.040
    echo "flashes and beeps stayed within 40 ms through cards, a short sound, a cut, a crossfade and a late sound stream"
    }
    fin_s43() {
    # DEMO-0177 INV-4. A's sound is a steady tone.
    printf 'clip A.mp4 fade-in 1 fade-out 1 fade-at 3\n' > "$ft/sf1.txt"
    run edit sf1.txt -o "$ft/out/sf1.mp4"
    expect_ok "edit: A with fade-in, fade-out and fade-at"
    full=$(a_mean "$ft/out/sf1.mp4" 1.95 2.05)
    for span in "0 0.1 fade-in" "2.95 3.05 fade-at" "5.9 6.0 fade-out"; do
        # shellcheck disable=SC2086  # each case is several words
        set -- $span
        assert_cmp "the $3 fades the sound: $1-$2 s against 2.0 s" \
            "$(a_mean "$ft/out/sf1.mp4" "$1" "$2")" "<=" "$full - 20"
    done
    echo "the sound faded with the picture at the start, the end and the fade-at"
    }
    fin_s43a() {
    ff -f lavfi -i "color=white:s=160x120:r=10:d=2" -f lavfi -i "sine=d=2" \
        "${x264[@]}" -c:a aac "$ft/white.mp4"
    run trim white.mp4 --from 0 -o "$ft/out/plain.mp4"
    expect_ok "clip without fades"
    run trim white.mp4 --fade-in 0.00001 --fade-out 0.00001 --fade-at 1 \
        --fade-length 0.00001 -o "$ft/out/tiny.mp4"
    expect_ok "clip with fades that round to zero"
    assert_colour "a fade-in that rounds to zero leaves the first frame white" \
        "$ft/out/tiny.mp4" 0 .5 .5 255 255 255 5
    assert_eq "tiny fades leave the audio peak at the start alone" \
        "$(a_max "$ft/out/plain.mp4" 0 0.1)" "$(a_max "$ft/out/tiny.mp4" 0 0.1)"
    assert_colour "a fade-at that rounds to zero leaves its frame white" \
        "$ft/out/tiny.mp4" 10 .5 .5 255 255 255 5
    assert_colour "a fade-out that rounds to zero leaves the last frame white" \
        "$ft/out/tiny.mp4" 19 .5 .5 255 255 255 5
    echo "fades that round to zero left the clip bright and audible"
    }
    fin_s44() {
    # DEMO-0177 INV-5.
    printf 'clip A.mp4 to 1.9\nclip A.mp4 to 1.9 sound off\nclip A.mp4 to 1.9 volume -6\n' > "$ft/sv1.txt"
    run edit sv1.txt -o "$ft/out/sv1.mp4"
    expect_ok "edit: A, A with sound off, A at volume -6"
    first=$(a_mean "$ft/out/sv1.mp4" 0.1 1.9)
    assert_cmp "sound off: the second clip is silent" \
        "$(a_max "$ft/out/sv1.mp4" 2.1 3.9)" "<=" -60
    assert_near "volume -6: the third clip is 6 dB below the first ($first)" \
        "$(awk -v f="$first" 'BEGIN { print f - 6 }')" "$(a_mean "$ft/out/sv1.mp4" 4.1 5.9)" 1
    echo "sound off silenced one clip and volume -6 lowered another by 6 dB"
    }
    # A mono 440 Hz tone, and the same 20 dB quieter.
    tones() {
        [ -s "$ft/loud.wav" ] && return 0
        ff -f lavfi -i "sine=f=440:d=4" "$ft/loud.wav"
        ff -f lavfi -i "sine=f=440:d=4" -af volume=-20dB "$ft/quiet.wav"
    }
    fin_s45() {
    # DEMO-0177 INV-6 and INV-7.
    tones
    for case in "loud.wav -30" "quiet.wav -30" "loud.wav -20"; do
        # shellcheck disable=SC2086  # each case is several words
        set -- $case
        printf 'card 9\nmusic %s level %s\n' "$1" "$2" | ed_ok "mu-$1$2.mp4"
        assert_finished "$ft/out/mu-$1$2.mp4" "music $1 at level $2" 1
        assert_near "music $1 at level $2 averages it over 2-5 s" "$2" \
            "$(a_mean "$ft/out/mu-$1$2.mp4" 2 5)" 1
    done
    own=$(ffmpeg -nostdin -hide_banner -i "$ft/quiet.wav" \
            -af "aresample=48000,aformat=channel_layouts=stereo,volumedetect" -f null - 2>&1 \
          | sed -n 's/.*mean_volume: \(-*[0-9.]*\) dB.*/\1/p')
    printf 'card 9\nmusic quiet.wav normalise off level -6\n' | ed_ok mu-off.mp4
    assert_near "normalise off level -6: 6 dB below the file's own $own dB" \
        "$(awk -v o="$own" 'BEGIN { print o - 6 }')" "$(a_mean "$ft/out/mu-off.mp4" 2 5)" 1
    echo "normalised music averaged the level asked whatever the file's own; normalise off took it as a gain"
    }
    fin_s46() {
    # DEMO-0177 INV-8: 2.5 s of music under a 9 s card.
    ff -f lavfi -i "sine=f=440:d=2.5" "$ft/short.wav"
    printf 'card 9\nmusic short.wav\n' | ed_ok mr1.mp4
    # A stream that stops early has no silence in it to find, so its length
    # is checked first: assert_finished wants it to end with the picture.
    assert_finished "$ft/out/mr1.mp4" "2.5 s of music under a 9 s card" 1
    gaps=$(a_gaps "$ft/out/mr1.mp4" -60dB 0.05 \
             | awk '$1 > 0.1 && $1 < 8.5' | tr '\n' ' ')
    assert_empty "music repeated to the end with no gap" "$gaps"
    middle=$(a_mean "$ft/out/mr1.mp4" 2 5)
    assert_cmp "the music fades in" "$(a_mean "$ft/out/mr1.mp4" 0 0.1)" "<=" "$middle - 20"
    assert_cmp "the music fades out" "$(a_mean "$ft/out/mr1.mp4" 8.9 9)" "<=" "$middle - 20"
    printf 'card 9\nmusic short.wav fade-in 0 fade-out 0\n' | ed_ok mr2.mp4
    middle=$(a_mean "$ft/out/mr2.mp4" 2 5)
    assert_near "fade-in 0: full at the start" "$middle" "$(a_mean "$ft/out/mr2.mp4" 0 0.1)" 1
    assert_near "fade-out 0: full at the end" "$middle" "$(a_mean "$ft/out/mr2.mp4" 8.9 9)" 1
    # DEMO-0191: a video whose 8 s of picture outlasts its 2.5 s of sound,
    # under a 5 s card. Looped by the file's length, its sound stopped at 2.5 s.
    ff -f lavfi -i "testsrc2=d=8:s=160x120" -i "$ft/short.wav" -map 0:v -map 1:a \
       -c:v libx264 -c:a aac "$ft/mv.mp4"
    printf 'card 5\nmusic mv.mp4 fade-in 0 fade-out 0\n' | ed_ok mr3.mp4
    assert_finished "$ft/out/mr3.mp4" "a video's 2.5 s of sound under a 5 s card" 1
    gaps=$(a_gaps "$ft/out/mr3.mp4" -60dB 0.05 \
             | awk '$1 > 0.1 && $1 < 4.9' | tr '\n' ' ')
    assert_empty "a video's music repeated by its sound's length, not its picture's" "$gaps"
    echo "2.5 s of music filled a 9 s film with no gap, and faded in and out unless told not to; a video's sound repeated by its own length"
    }
    fin_s47() {
    # DEMO-0177 INV-9.
    tones
    printf 'card 12\nmusic loud.wav level -30\n  level -42 from 4 to 7 ramp 0.5\n' | ed_ok ml1.mp4
    assert_near "a level line holds -42 from 4 to 7" -42 "$(a_mean "$ft/out/ml1.mp4" 4.2 6.8)" 1
    assert_near "before the level line the music is at -30" -30 "$(a_mean "$ft/out/ml1.mp4" 2 3)" 1
    assert_near "after the level line the music is back at -30" -30 "$(a_mean "$ft/out/ml1.mp4" 8 9)" 1
    echo "a level line set its stretch and the music came back after it"
    }
    fin_s48() {
    # DEMO-0177 INV-10. P: a quiet tone with one loud burst at 2 s, so its peak
    # sits far above its mean: at level -20 it would peak above 0 dB.
    ff -f lavfi -i "aevalsrc='(0.02+0.8*between(t,2,2.02))*sin(2*PI*440*t)':s=48000:d=4" \
       "$ft/peaky.wav"
    printf 'card 9\nmusic peaky.wav level -20\n' | ed_ok mp1.mp4
    assert_near "the music's peak is held at -1 dB" -1 "$(a_max "$ft/out/mp1.mp4" 0 9)" 0.5
    grep -q "would peak above" "$fe" || fail "a lowered level should say so on stderr
    actual:   $(cat "$fe")"
    ff -f lavfi -i "color=c=gray:s=320x240:r=10:d=3" -f lavfi -i "sine=f=440:d=3" \
       -filter_complex "[1:a]volume=8[a]" -map 0:v -map '[a]' -c:a aac "${x264[@]}" "$ft/FS.mp4"
    printf 'clip FS.mp4 volume 6\n' > "$ft/mp2.txt"
    run edit mp2.txt -o "$ft/out/mp2.mp4"
    expect_ok "a clip at full scale turned up 6 dB"
    grep -q "full scale" "$fe" || fail "a film reaching full scale should say so on stderr
    actual:   $(cat "$fe")"
    echo "the music was kept off full scale, and both notes were given without failing the run"
    }
    fin_s48a() {
    ff -f lavfi -i "aevalsrc=2*sin(2*PI*1000*t):s=48000:d=2:c=stereo" \
        -c:a pcm_f32le "$ft/float.wav"
    printf 'card 2\nmusic float.wav normalise off fade-in 0 fade-out 0\n' | ed_ok float.mp4
    local peak
    peak=$(ffmpeg -nostdin -hide_banner -i "$ft/out/float.mp4" \
        -af "atrim=start=0.25:end=1.75,astats=measure_perchannel=none:measure_overall=Peak_level" \
        -f null - 2>&1 | sed -n 's/.*Peak level dB: //p')
    assert_near "float music's decoded film peak in dB" -1 "$peak" 0.5
    echo "float music above full scale was turned down to the film's peak limit"
    }
    fin_s49() {
    # DEMO-0177 INV-11: README's "Everything is checked before anything is
    # made", for the new words. Each bad line is line 2 or later.
    tones
    printf 'clip A.mp4 to 2\nmusic loud.wav\n  level -40 from 0.5 to 1\n' > "$ft/bm0.txt"
    run edit bm0.txt -o "$ft/out/bm0.mp4"
    expect_ok "control: a clip, music and a level line"
    n=0
    while IFS='|' read -r want script; do
        n=$((n + 1))
        printf '%b' "$script" > "$ft/bm$n.txt"
        : > "$ft/log/ffmpeg.calls"
        FIN_PATH="$ft/shim:$PATH" run edit "bm$n.txt" -o "$ft/out/bm$n.mp4"
        refused_naming_line "edit refuses: $(printf '%b' "$script" | tr '\n' '|')" "bm$n.mp4" "$want"
        assert_eq "edit refuses ($script): no encode started" 0 \
            "$(grep -cw 'libx264' "$ft/log/ffmpeg.calls" || true)"
    done <<'CASES'
3|clip A.mp4 to 2\nmusic loud.wav\nmusic quiet.wav\n
2|clip A.mp4 to 2\nlevel -40\n
3|clip A.mp4 to 2\nmusic loud.wav\ntext "hi"\n
2|clip A.mp4 to 2\nmusic nothing.wav\n
2|clip A.mp4 to 2\nmusic B.mp4\n
2|clip A.mp4 to 2\nmusic loud.wav level 5\n
3|clip A.mp4 to 2\nmusic loud.wav\nlevel loud\n
1|clip A.mp4 to 2 volume 30\n
1|clip A.mp4 to 2 volume up\n
1|clip A.mp4 to 2 sound maybe\n
2|clip A.mp4 to 2\nmusic loud.wav normalise maybe\n
3|clip A.mp4 to 2\nmusic loud.wav\nlevel -40 from 1.5 to 1\n
3|clip A.mp4 to 2\nmusic loud.wav\nlevel -40 from 1 to 9\n
4|clip A.mp4 to 2\nmusic loud.wav\nlevel -40 from 0.2 to 0.6\nlevel -45 from 1 to 1.5\n
2|clip A.mp4 to 2\nmusic loud.wav fade-in 1.5 fade-out 1\n
1|clip B.mp4 volume -3\n
CASES
    run join A.mp4 B.mp4 -o "$ft/out/bm-j.mp4" --music-level -25
    expect_refused "join --music-level without --music"
    grep -q -- "--music-level" "$fe" || fail "join --music-level without --music: the message should name the option
    actual:   $(cat "$fe")"
    assert_absent "join --music-level without --music" "$ft/out/bm-j.mp4"
    echo "$n bad music, level, sound and volume words, and a --music option alone, were each refused before any encode"
    }
    fin_s66() {
    # DEMO-0186. The clip crossfades in at 0.5 s and plays at speed 2, so its
    # sound at 2.5 in its file, 1 s into the scene, lands at 1.5 in the film.
    printf 'card 1\n  sound click.wav at 0.3\nclip G.mp4 from 0.5 speed 2 crossfade 0.5\n  sound click.wav at 2.5 volume -6\n' \
        | ed_ok sx1.mp4
    assert_finished "$ft/out/sx1.mp4" "sounds alone give a film a sound track" 1
    # shellcheck disable=SC2046  # its numbers are meant as separate words
    set -- $(a_onsets "$ft/out/sx1.mp4" | tr '\n' ' ')
    assert_near "the card's sound starts at 0.3" 0.3 "${1:-none}" 0.04
    assert_near "the clip's sound starts at 1.5" 1.5 "${2:-none}" 0.04
    grep -q "sound click.wav at 1.500" "$fe" || fail "the plan should say when the clip's sound plays
    actual:   $(cat "$fe")"
    assert_near "volume -6 plays the sound 6 dB quieter" \
        "$(awk -v a="$(a_max "$ft/out/sx1.mp4" 0.2 0.5)" 'BEGIN { print a - 6 }')" \
        "$(a_max "$ft/out/sx1.mp4" 1.4 1.7)" 1
    # Mixed with a clip's own sound and music: three inputs to one amix.
    tones
    printf 'clip A.mp4 to 3\n  sound click.wav at 1\nmusic quiet.wav\n' | ed_ok sx2.mp4
    assert_finished "$ft/out/sx2.mp4" "a sound mixed with a clip's sound and music" 1
    assert_near "the sound starts at 1 over the clip and music" 1 \
        "$(a_onsets "$ft/out/sx2.mp4" | head -n 1)" 0.04
    # A sound running past the film's end is cut there.
    ff -f lavfi -i "sine=f=3000:d=3" "$ft/long.wav"
    printf 'card 2\n  sound long.wav at 1.5\n' | ed_ok sx3.mp4
    assert_finished "$ft/out/sx3.mp4" "a sound longer than the rest of the film" 1
    echo "sounds played at their moments in the film, at their volume, mixed with a clip's sound and music, and were cut at the film's end"
    }
    fin_s66a() {
    # Read the graph's samples without encoding 50 minutes of silent AAC.
    python3 - "$DR" "$ft/click.wav" <<'LATESOUND' || exit 1
import importlib.machinery, importlib.util, re, resource, subprocess, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
graph = d.sound_graph({"film_at": 3000, "volume": 0}, 0, 0, 3001)
heard = subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-nostats", "-i", sys.argv[2],
                        "-filter_complex", graph + ";[e0]asetpts=N/SR/TB,silencedetect=n=-30dB:d=1",
                        "-f", "null", "-"], capture_output=True, text=True, check=True)
peak = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
if peak > 512 * 1024:
    sys.exit(f"FAIL: one sound at 50 minutes took {peak} KiB, over 512 MiB")
starts = re.findall(r"silence_end: ([0-9.]+)", heard.stderr)
if len(starts) != 1 or abs(float(starts[0]) - 3000) > 0.04:
    sys.exit(f"FAIL: sound starts at {starts}, expected 3000 seconds")
LATESOUND
    echo "one sound played at 3000 seconds within 512 MiB"
    }
    fin_s67() {
    # DEMO-0186: README's "Everything is checked before anything is made",
    # for the sound line.
    printf 'clip A.mp4 to 2\n  sound click.wav at 1 volume -3\n' > "$ft/bs0.txt"
    run edit bs0.txt -o "$ft/out/bs0.mp4"
    expect_ok "control: a clip with a sound line"
    n=0
    while IFS='|' read -r want script; do
        n=$((n + 1))
        printf '%b' "$script" > "$ft/bs$n.txt"
        : > "$ft/log/ffmpeg.calls"
        FIN_PATH="$ft/shim:$PATH" run edit "bs$n.txt" -o "$ft/out/bs$n.mp4"
        refused_naming_line "edit refuses: $(printf '%b' "$script" | tr '\n' '|')" "bs$n.mp4" "$want"
        assert_eq "edit refuses ($script): no encode started" 0 \
            "$(grep -cw 'libx264' "$ft/log/ffmpeg.calls" || true)"
    done <<'CASES'
1|sound click.wav\ncard 1\n
3|card 1\nmusic click.wav\nsound click.wav\n
2|card 1\nsound\n
2|card 1\nsound nothing.wav\n
2|card 1\nsound G.mp4\n
2|card 1\nsound click.wav at 1\n
2|clip A.mp4 from 1 to 2\nsound click.wav at 0.5\n
2|card 1\nsound click.wav at -1\n
2|card 1\nsound click.wav volume 30\n
2|card 1\nsound click.wav volume up\n
2|card 1\nsound click.wav loud 3\n
CASES
    echo "$n bad sound lines were each refused before any encode, naming their line"
    }
    fin_s68() {
    # DEMO-0192. The film's ffmpeg is stopped by the memory it uses, not by
    # the address space it reserves: a windowed trailer reserved 4-6 GB while
    # using 1.3 GB, and the old limit on address space failed it.
    python3 - "$DR" <<'CAPPY'
import importlib.machinery, importlib.util, os, sys, time
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
MB = 1024 ** 2
assert d.memory_cap() == os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES") // 2
# Holds 400 MB, touched, then waits.
uses = [sys.executable, "-c", "import time; b = bytearray(400 * 2**20); time.sleep(20)"]
start = time.monotonic()
done, stopped = d.run_capped(uses, 60, 100 * MB)
took = time.monotonic() - start
assert stopped and done.returncode != 0, (stopped, done.returncode)
# The program sleeps for 20 s, so anything well short of that was the cap.
assert took < 15, f"stopped after {took:.1f} s"
# Reserves far more than the cap and touches almost none of it, for long enough
# to be looked at several times. Half the machine's memory, so the kernel grants
# it on a small machine too, and it is still many times the 200 MB cap.
half = os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES") // 2
reserves = [sys.executable, "-c",
            f"import mmap, time; m = mmap.mmap(-1, {half}); m[0] = 1; time.sleep(1.5)"]
done, stopped = d.run_capped(reserves, 60, 200 * MB)
assert not stopped and done.returncode == 0, (stopped, done.returncode, done.stderr)
done, stopped = d.run_capped([sys.executable, "-c", "print('ok')"], 60, 200 * MB)
assert (stopped, done.returncode, done.stdout) == (False, 0, "ok\n"), (stopped, done)
print(f"400 MB in use was stopped under a 100 MB cap in {took:.1f} s; "
      "half the machine reserved and unused was not")
CAPPY
    # Through edit: a film whose ffmpeg passes the cap is refused, saying so.
    cat >"$ft/tinycap.py" <<'CAPPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.memory_cap = lambda: 1024 ** 2
sys.argv = ["demoreel", *sys.argv[2:]]
d.main()
CAPPY
    # Long enough to outlast several of run_capped's 0.25 s looks: a 2 s
    # card was made in 0.24 s on ubuntu:24.04 and never looked at.
    printf 'card 30\n' > "$ft/cap.txt"
    rc=0
    ( cd "$ft" && python3 tinycap.py "$DR" edit cap.txt -o "$ft/out/cap.mp4" ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_refused "a film over its memory cap"
    grep -q "of memory making the film" "$fe" || {
        echo "FAIL: a film over its memory cap did not say why:" >&2; show_err; exit 1; }
    assert_absent "a film over its memory cap leaves no film" "$ft/out/cap.mp4"
    echo "a film's ffmpeg over its cap is stopped and the run says why"
    }
    fin_s69() {
    # DEMO-0252. A film's picture is drawn in pieces of a few scenes, so its
    # memory does not grow with its length: see four_cores for the measurements.
    # The crossfades are 2.5
    # frames, so xfade rounds where each starts: 139 frames is what one ffmpeg
    # drew of this film. Counting them matters: out of memory, ffmpeg can exit
    # 0 with a short file.
    { echo "clip A.mp4 to 1 window 80"
      for _ in $(seq 15); do echo "clip A.mp4 to 1 window 80 crossfade 0.25"; done
    } > "$ft/pc1.txt"
    rc=0
    ( ulimit -v 5250000; cd "$ft" && four_cores "$DR" edit pc1.txt -o "$ft/out/pc1.mp4" ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_ok "16 windowed scenes with crossfades, inside 5.25 GB on four cores"
    assert_eq "16 windowed scenes: frames" 139 "$(v_frames "$ft/out/pc1.mp4")"
    # The same film from pieces and from one piece: the same frames, each
    # within x264's noise, and the same sound. Cuts, cards, holds and
    # crossfades of whole and part frames meet the joins between pieces.
    ff -f lavfi -i "sine=f=220:d=3" "$ft/pcm.wav"
    cat > "$ft/pc2.txt" <<'PIECES'
music pcm.wav level -12
card 1.5 fade-in 0.5
  text "Title"
clip A.mp4 from 0.5 to 3 crossfade 0.4
  text "one" from 1 to 2
clip A.mp4 from 1 to 4 window 70 push 4 fade-at 2
clip A.mp4 from 2 to 3 speed 2 hold 1 crossfade 0.25 wipeleft
card 1
  text "middle"
clip A.mp4 to 2 window 80 crossfade 0.5
  zoom 2 from 0.5 to 1.5
clip A.mp4 from 3 to 5 volume -6
clip A.mp4 to 1.5 crossfade 0.35
card 1 fade-out 0.5
  text "end"
PIECES
    cat > "$ft/onepiece.py" <<'ONEPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.PIECE_SCENES = 1000
sys.argv = ["demoreel", *sys.argv[2:]]
d.main()
ONEPY
    run edit pc2.txt -o "$ft/out/pc2.mp4"
    expect_ok "a mixed film, in pieces"
    rc=0
    ( cd "$ft" && python3 onepiece.py "$DR" edit pc2.txt -o "$ft/out/pc2-one.mp4" ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_ok "a mixed film, in one piece"
    assert_eq "a mixed film: frames in pieces and in one" \
        "$(v_frames "$ft/out/pc2-one.mp4")" "$(v_frames "$ft/out/pc2.mp4")"
    worst=$(ffmpeg -nostdin -v error -i "$ft/out/pc2-one.mp4" -i "$ft/out/pc2.mp4" \
        -lavfi "[0:v][1:v]psnr=stats_file=$ft/pc2.psnr" -f null - \
        && awk '{ split($6, v, ":"); p = v[2] == "inf" ? 99 : v[2] + 0
                  if (NR == 1 || p < m) m = p } END { print m }' "$ft/pc2.psnr")
    assert_cmp "a mixed film: its worst frame in pieces against one piece (PSNR dB)" "$worst" ">" 35
    # The samples themselves. Subtracting one track from the other with amix
    # read -22 dB on ffmpeg 6.1.1 for a file against itself.
    for f in pc2 pc2-one; do
        ff -i "$ft/out/$f.mp4" -map 0:a -f s16le "$ft/$f.pcm"
    done
    cmp -s "$ft/pc2.pcm" "$ft/pc2-one.pcm" \
        || fail "a mixed film: its sound in pieces is not its sound in one piece"
    # DEMO-0483. A piece that starts with a crossfade draws the scene before from
    # there, and the frames are those of the scene drawn whole: a push, a zoom, a
    # text and a fade, each timed from the scene's start, are all under way then.
    cat > "$ft/pc4.txt" <<'TAILS'
clip A.mp4 to 1
clip A.mp4 to 1
clip A.mp4 from 1 to 4 window 70 push 10 fade-out 1
  zoom 2 x 20 y 30 from 2 to 3.9
  text "late" from 2 to 3.9 fade-in 1.5
clip A.mp4 to 2 crossfade 0.45
clip A.mp4 to 1
clip A.mp4 from 1 to 4 speed 1.5
  zoom 2 x 80 y 30 from 2 to 3.9
clip A.mp4 to 2 crossfade 0.5
TAILS
    cat > "$ft/tails.py" <<'TAILPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
late, given = d.late_start, []
def kept(*args):
    given.append(0.0 if whole else late(*args))
    return given[-1]
whole, d.late_start = sys.argv[2] == "whole", kept
sys.argv = ["demoreel", *sys.argv[3:]]
d.main()
sys.exit(0 if whole or sum(1 for s in given if s) >= 2 else "no scene was drawn from late on")
TAILPY
    # Two of a clip's frames to one of the film's: every other one falls halfway,
    # so a clip timed one tick out shows the frame beside.
    ff -f lavfi -i testsrc2=s=160x120:r=60:d=4 -pix_fmt yuv420p "$ft/sixty.mp4"
    cat > "$ft/pc5.txt" <<'TAILS'
clip sixty.mp4 to 0.5
clip sixty.mp4 to 0.5
clip sixty.mp4 from 1 to 3
clip sixty.mp4 to 1 crossfade 0.5
clip sixty.mp4 to 0.5
clip sixty.mp4 from 1 to 4 speed 2
clip sixty.mp4 to 1 crossfade 0.5
TAILS
    for f in pc4:10 pc5:30; do
        rate=${f#*:} f=${f%:*}
        for way in whole late; do
            rc=0
            ( cd "$ft" && python3 tails.py "$DR" "$way" edit "$f.txt" -r "$rate" \
                -o "$ft/out/$f-$way.mp4" ) >"$fo" 2>"$fe" || rc=$?
            expect_ok "$f: crossfades over joins, the scene before drawn $way"
            ff -i "$ft/out/$f-$way.mp4" -f framemd5 "$ft/$f-$way.md5"
        done
        cmp -s "$ft/$f-whole.md5" "$ft/$f-late.md5" \
            || fail "$f: a scene drawn from its crossfade on has other frames than the scene drawn whole"
    done
    # A .mkv states a steady rate over a gap, where a frame's number is not its time.
    ff -f lavfi -i testsrc2=s=160x120:r=50:d=3 -vf "select='not(between(n,60,90))'" \
        -fps_mode passthrough -pix_fmt yuv420p "$ft/gap.mkv"
    python3 - "$DR" "$ft/sixty.mp4" "$ft/gap.mkv" <<'STEADYPY' || fail "which clips are steady"
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
got = [d.probe(path, "line 1")["steady"] for path in sys.argv[2:]]
sys.exit(None if got == [True, False] else f"steady: {got}, not [True, False]")
STEADYPY
    # A piece short of its frames fails the run, whatever ffmpeg's exit status
    # says, and a failed run leaves no piece behind.
    sed 's/^d.PIECE_SCENES = 1000$/d.stored_frames = lambda path: 1/' \
        "$ft/onepiece.py" > "$ft/shortpiece.py"
    rc=0
    ( cd "$ft" && python3 shortpiece.py "$DR" edit pc2.txt -o "$ft/out/pc3.mp4" ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_refused "a film with a piece short of its frames"
    assert_absent "a film with a piece short of its frames leaves no film" "$ft/out/pc3.mp4"
    leftovers=$(find "$ft/out" -name '.demoreel-*' | wc -l)
    assert_eq "a failed film leaves no piece behind" 0 "$leftovers"
    echo "a long windowed film fits in 5.25 GB, and pieces make the film one ffmpeg would"
    }
    fin_s69g() {
    # Padding takes both graphs over Linux's single-argument limit without
    # having to open hundreds of files or draw hundreds of captions.
    python3 - "$DR" "$ft" <<'LONGGRAPH' || exit 1
import importlib.machinery, importlib.util, os, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
os.chdir(sys.argv[2])
padding = " " * 131072
picture, sound, run = d.scene_graph, d.sound_graph, d.run_film_ffmpeg
def long_picture(*args):
    inputs, graph = picture(*args)
    graph[0] += padding
    return inputs, graph
def check(cmd, *args):
    longest = max(len(os.fsencode(word)) for word in cmd)
    if longest >= len(padding):
        sys.exit(f"FAIL: ffmpeg argument of {longest} bytes exceeds 131071")
    run(cmd, *args)
d.scene_graph = long_picture
d.sound_graph = lambda *args: sound(*args) + padding
d.run_film_ffmpeg = check
scenes, music = d.parse_script("card 1\nsound click.wav at 0.5\n")
d.make_film(scenes, "out/long.mp4", "32x32", 2)
LONGGRAPH
    assert_finished "$ft/out/long.mp4" "long filter graphs" 1
    echo "both long graphs made a film with sound"
    }
    fin_s69a() {
    # Count the seconds allowed for drawing, without waiting for a timeout.
    python3 - "$DR" "$ft/out/pieces.mp4" <<'PIECETIME' || exit 1
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
seconds = []
run = d.run_film_ffmpeg
def timed(cmd, length, *args):
    if "-frames:v" in cmd:
        seconds.append(length)
    run(cmd, length, *args)
d.run_film_ffmpeg = timed
scenes, music = d.parse_script("card 1\ncard 1\ncard 60\ncard 3 crossfade 0.5\n")
d.make_film(scenes, sys.argv[2], "32x32", 2)
if seconds[1:] != [63]:
    sys.exit(f"FAIL: crossfade piece allowed {seconds[1:]} seconds of drawing, expected [63]")
PIECETIME
    echo "the crossfade piece got time for both scenes it drew"
    }
    fin_s70() {
    # README: "-o may not be one of the files being read." The script is read
    # too. A file where a folder must go was a traceback (DEMO-0094).
    printf 'card 1\n  text "hi"\n' >"$ft/own.mp4"
    local script_sum; script_sum=$(sha256sum <"$ft/own.mp4")
    run edit own.mp4 -o out/own-control.mp4
    expect_ok "control: edit reads a script with any name"
    run edit own.mp4 -o own.mp4
    expect_refused "edit writing over its own script"
    grep -q 'never writes over its own input' "$fe" \
        || { show_err; fail "edit's script: refused, but not for being read"; }
    assert_eq "edit's script is as it was" "$script_sum" "$(sha256sum <"$ft/own.mp4")"
    : >"$ft/out/not-a-folder"
    run poster A.mp4 -t 0.1 -o out/not-a-folder/p.png
    expect_refused "a folder that cannot be made"
    grep -q 'could not write to' "$fe" && ! grep -q Traceback "$fe" \
        || { show_err; fail "a folder that cannot be made: not said in words"; }
    python3 - "$DR" "$ft" <<'DELETEDCWDPY'
import os, subprocess, sys
from pathlib import Path
script, folder = Path(sys.argv[1]), Path(sys.argv[2])
gone = folder / "gone"
gone.mkdir()
os.chdir(gone)
gone.rmdir()
absolute = folder / "out" / "from-gone.png"
for output in (absolute, Path("relative.png")):
    result = subprocess.run([script, "poster", folder / "A.mp4", "-t", "0.1", "-o", output],
                            capture_output=True, text=True, timeout=30)
    if output == absolute:
        if result.returncode != 0 or not absolute.is_file():
            sys.exit(f"absolute -o from a deleted folder failed: {result.stderr}")
    elif result.returncode != 1 or "could not write to relative.png" not in result.stderr \
            or "Traceback" in result.stderr:
        sys.exit(f"relative -o from a deleted folder was not refused cleanly: {result.stderr}")
DELETEDCWDPY
    echo "a script is not written over, and the folder's failure is one line"
    }
    # stderr_clean WHAT [TEXT...]: stderr holds no raw control code, C1 code or
    # bidi control, no line but demoreel's own first starts `demoreel: forged`,
    # and each TEXT is there as it is.
    stderr_clean() {
        python3 - "$fe" "$@" <<'CLEANPY' || { show_err; exit 1; }
import re, sys
path, what, *wanted = sys.argv[1:]
raw = open(path, "rb").read()
problems = []
if re.search(rb"[\x00-\x08\x0b-\x1f\x7f]", raw):
    problems.append("a raw control code")
if re.search(rb"\xc2[\x80-\x9f]|\xe2\x80[\xaa-\xae]|\xe2\x81[\xa6-\xa9]", raw):
    problems.append("a raw C1 code or bidi control")
if re.search(rb"^demoreel: forged", raw, re.MULTILINE):
    problems.append("a forged demoreel: line")
if b"Traceback" in raw:
    problems.append("a traceback")
for text in wanted:
    if text.encode("utf-8", "surrogateescape") not in raw:
        problems.append(f"no {text!r}")
if problems:
    sys.exit(f"FAIL: {what}: {'; '.join(problems)}")
CLEANPY
    }
    fin_s72() {
    # DEMO-0094. Every value a message fills is escaped, a line break too; a
    # program's words are indented under the message, and nothing else moves.
    local esc nl c1 rtl fsi name
    esc=$(printf '\033'); c1=$(printf '\302\233'); rtl=$(printf '\342\200\256')
    fsi=$(printf '\342\201\250')
    nl=$'\n'
    # A name that is not there, in each of the messages that quote it.
    printf 'clip "e%s]52;c;eA==%sx.mp4"\n' "$esc" "$(printf '\007')" > "$ft/s.txt"
    run edit s.txt -o "$ft/out/n.mp4"
    expect_refused "a clip whose name holds ESC is not there" "there is no file"
    stderr_clean "there is no file, ESC" '\x1b]52;c;eA==\x07x.mp4'
    printf 'clip "a%sb%sc.mp4"\n' "$c1" "$rtl" > "$ft/s.txt"
    run edit s.txt -o "$ft/out/n.mp4"
    expect_refused "a clip whose name holds C1 and bidi is not there" "there is no file"
    # shellcheck disable=SC1003  # the text is a backslash and u202e
    stderr_clean "there is no file, C1 and bidi" 'a\x9bb\''u202ec.mp4'
    # A script's own line, quoted beside the refusal.
    printf 'bogus %s[31mred%s\n' "$esc" "$fsi" > "$ft/s.txt"
    run edit s.txt -o "$ft/out/n.mp4"
    expect_refused "an unknown first word"
    stderr_clean "the raw line" '\x1b[31mred'
    printf 'clip "unclosed %s[31m%s\n' "$esc" "$fsi" > "$ft/s.txt"
    run edit s.txt -o "$ft/out/n.mp4"
    expect_refused "a line that cannot be split"
    stderr_clean "the raw line that cannot be split" '\x1b[31m'
    printf '# a clip\nclip "a\000b.mp4"\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/n.mp4"
    expect_refused "a NUL in a clip path" "line 2 cannot be read"
    stderr_clean "the raw line with a NUL" 'a\x00b.mp4'
    printf 'card 1\ntext hi font "a\000b"\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/n.mp4"
    expect_refused "a NUL in a font name" "line 2 cannot be read"
    stderr_clean "the font line with a NUL" 'a\x00b'
    # A real file: a newline in its name would forge a line, on the path that works.
    name="n${nl}demoreel: forged line.mp4"
    cp "$ft/A.mp4" "$ft/$name"
    run trim "$name" --to 0.5 -o "$ft/out/forged.mp4"
    expect_ok "a name holding a newline makes a film"
    stderr_clean "the plan's note" 'n\x0ademoreel: forged line.mp4'
    expect_stdout_path "the finished path" "$ft/out/forged.mp4"
    assert_file "the film" "$ft/out/forged.mp4"
    # A file that is not a video: ffprobe says so, naming the file.
    printf 'not a video' > "$ft/$name"
    run trim "$name" --to 0.5 -o "$ft/out/bad.mp4"
    expect_refused "a name holding a newline that is not a video"
    stderr_clean "the probe's refusal"
    # An ordinary name in any language prints as it is, and a name with a
    # backslash is not changed either.
    name='été 映画 a\b.mp4'
    cp "$ft/A.mp4" "$ft/$name"
    run trim "$name" --to 0.5 -o "$ft/out/ordinary.mp4"
    expect_ok "an ordinary name"
    stderr_clean "an ordinary name" "$name"
    # What ffmpeg says repeats names and tags, so it is untrusted too.
    mkdir -p "$ft/tail"
    {
        # shellcheck disable=SC2016  # written into a script, which expands it
        printf '#!/bin/sh\ncase "$*" in *-demuxers*) exec "%s" "$@" ;; esac\n' "$(command -v ffmpeg)"
        printf 'printf "first\\ndemoreel: forged\\n\\033[31mred\\302\\233\\n" >&2\nexit 1\n'
    } > "$ft/tail/ffmpeg"
    chmod +x "$ft/tail/ffmpeg"
    FIN_PATH="$ft/tail:$PATH" run poster A.mp4 -t 0.1 -o "$ft/out/tail.png"
    expect_refused "poster with an ffmpeg that fails"
    stderr_clean "ffmpeg's own words" '  demoreel: forged' '\x1b[31mred\x9b'
    run trim A.mp4 --to 1 "x${esc}[31m${nl}demoreel: forged${fsi}end"
    [ "$rc" -eq 2 ] || fail "an unknown argument: exit $rc"
    stderr_clean "argparse's error" '\x1b[31m' '\u2068end'
    # Each layer on its own, since through a message the next one hides it.
    python3 - "$DR" <<'LAYERSPY' || exit 1
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
bad = "\x1b\x7f\x9b\u202e\u2068\u2029\udcff\n"
shown = r"\x1b\x7f\x9b" + "\\" + "u202e" + "\\" + "u2068" + "\\" + "u2029" + r"\xff\x0a"
fsi, pdi = d.FIRST_STRONG_ISOLATE, d.POP_DIRECTIONAL_ISOLATE
checks = [
    ("a value", d._fill("a {x}", {"x": bad}, False), "a " + shown),
    ("a value with marks", d._fill("a {x}", {"x": bad}, True), f"a {fsi}{shown}{pdi}"),
    ("an ordinary value", d._fill("{x}", {"x": "été 映画 a\\b\u200f"}, False), "été 映画 a\\b\u200f"),
    ("a template's own line break and marks", d._fill("a\n\u200f{x}", {"x": "b"}, False), "a\n\u200fb"),
    ("Said is left alone", d._fill("{x}", {"x": d.Said("a\n  b")}, False), "a\n  b"),
    # A message inside a message, as {where} holds "line 2", keeps its marks,
    # and the values in it stay escaped.
    ("a filled message's own marks", d._fill("{w}: b", {"w": d._fill("l {n}", {"n": 2}, True)}, True),
     f"{fsi}l {fsi}2{pdi}{pdi}: b"),
    ("a value inside a filled message", d._fill("{w}", {"w": d._fill("{x}", {"x": bad}, True)}, False),
     f"{fsi}{shown}{pdi}"),
    ("the last pass", d.to_terminal("a\x1b\x9b\u202e\udcff\nb\tc\ndemoreel: d\u2068e\u2069"),
     r"a\x1b\x9b" + "\\" + r"u202e\xff" + "\nb\tc\n  demoreel: d\u2068e\u2069"),
    ("a program's words", d.last_said(b"one\ndemoreel: two\n\x1bthree\xff", lines=None),
     "one\n  demoreel: two\n  \\x1bthree\ufffd"),
    ("the last of them", d.last_said("one\ntwo\nthree", lines=2), "two\n  three"),
]
failed = [f"{what}: {got!r}, not {want!r}" for what, got, want in checks if got != want]
if failed:
    sys.exit("FAIL: " + "; ".join(failed))
LAYERSPY
    }
    fin_s73() {
    # DEMO-0094. A name that is not UTF-8 reaches Python as surrogates, and
    # outside the C locale a strict stream raises on them.
    local name out envs want
    # The folder too: -o's folder is what the list of a film's pieces names.
    name=$(printf 'b\377.mp4'); out="$ft/out/$(printf 'd\377')/$(printf 'o\377.mp4')"
    cp "$ft/A.mp4" "$ft/$name"
    for envs in C C.UTF-8; do
        rc=0
        ( cd "$ft" && LC_ALL=$envs "$DR" join "$name" "$name" -o "$out" ) >"$fo" 2>"$fe" || rc=$?
        expect_ok "join under LC_ALL=$envs"
        stderr_clean "the plan under LC_ALL=$envs" 'b\xff.mp4'
        want=$(cat "$fo")
        [ "$want" = "$out" ] || fail "stdout under LC_ALL=$envs is not the path's own bytes: $want"
        assert_file "the film under LC_ALL=$envs" "$out"
        rm -f "$out"
        rc=0
        ( cd "$ft" && LC_ALL=$envs "$DR" caption A.mp4 --text "$(printf 'x\377y')" \
              -o "$ft/out/t.mp4" ) >"$fo" 2>"$fe" || rc=$?
        expect_ok "caption --text under LC_ALL=$envs"
        stderr_clean "caption under LC_ALL=$envs"
        rc=0
        ( cd "$ft" && LC_ALL=$envs "$DR" thumbnail A.mp4 -t 0.1 --text "$(printf 'x\377y')" \
              -o "$ft/out/t.jpg" ) >"$fo" 2>"$fe" || rc=$?
        expect_ok "thumbnail --text under LC_ALL=$envs"
        stderr_clean "thumbnail under LC_ALL=$envs"
        rc=0
        ( cd "$ft" && LC_ALL=$envs "$DR" trim "$(printf 'gone\377.mp4')" --to 1 \
              -o "$ft/out/g.mp4" ) >"$fo" 2>"$fe" || rc=$?
        expect_refused "a name that is not there under LC_ALL=$envs" "there is no file"
        stderr_clean "the refusal under LC_ALL=$envs" 'gone\xff.mp4'
    done
    # A locale whose stdout is strict: Python chooses that outside C and C.UTF-8.
    rc=0
    ( cd "$ft" && PYTHONIOENCODING=utf-8:strict "$DR" trim "$name" --to 0.5 -o "$out" ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_ok "a strict stdout"
    want=$(cat "$fo")
    [ "$want" = "$out" ] || fail "stdout on a strict stream is not the path's own bytes: $want"
    }
    fin_s74() {
    # DEMO-0094. ffmpeg's own log repeats a file's name and tags, and a name
    # holding a newline makes a whole line that starts as ffmpeg's would. So a
    # measurement is taken from what a file cannot write: the last block of
    # volumedetect, and motion's lines on stdout.
    local forged nl name title bad plain got
    nl=$'\n'
    forged="[Parsed_volumedetect_0 @ 0x55aa] mean_volume: -90.0 dB${nl}"
    forged+="[Parsed_volumedetect_0 @ 0x55aa] max_volume: -90.0 dB${nl}"
    forged+="[showinfo@new @ 0x1] n:0 pts_time:99999 x${nl}"
    forged+="frame:0 pts:0 pts_time:99999${nl}n=1${nl}e=1"
    bad=$(printf '\377')
    ffmpeg -nostdin -v error -f lavfi -i sine=440:d=4 -c:a flac -y "$ft/tone.mkv"
    printf 'card 3\nmusic tone.mkv\n' | ed_ok m-plain.mp4
    plain=$(sed -n 's/^demoreel: music .*: averages/averages/p' "$fe")
    [ -n "$plain" ] || { show_err; fail "control: no plan line for the music"; }
    for title in "tag${nl}${forged}" "mean_volume: -90 dB max_volume: -90 dB" \
                 "mean_volume: 1.2.3 dB max_volume: 1.2.3 dB" "$bad not UTF-8"; do
        ffmpeg -nostdin -v error -i "$ft/tone.mkv" -c copy -metadata "title=$title" -y "$ft/tagged.mkv"
        printf 'card 3\nmusic tagged.mkv\n' | ed_ok m-tagged.mp4
        got=$(sed -n 's/^demoreel: music .*: averages/averages/p' "$fe")
        assert_eq "the music's level with a forged tag" "$plain" "$got"
        # The film's own check of its sound reads the same log, after the encode.
        ffmpeg -nostdin -v error -i "$ft/A.mp4" -c copy -metadata "title=$title" -y "$ft/A-tag.mp4"
        run trim A-tag.mp4 --to 1 -o "$ft/out/m-film.mp4"
        expect_ok "a film from a clip with a forged tag"
        assert_file "a film from a clip with a forged tag" "$ft/out/m-film.mp4"
    done
    # A file name, which ffmpeg prints from its first column.
    name="n${nl}${forged}.mkv"
    cp "$ft/tone.mkv" "$ft/$name"
    run card -d 3 --music "$name" -o "$ft/out/m-named.mp4"
    expect_ok "a card with music under a forged name"
    assert_eq "the music's level with a forged name" "$plain" \
        "$(sed -n 's/^demoreel: music .*: averages/averages/p' "$fe")"
    python3 - "$DR" "$ft/tone.mkv" "$ft/tagged.mkv" "$ft/$name" <<'LOUDPY' || exit 1
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
want = d.loudest(sys.argv[2])
assert want is not None and want > -60, want
for path in sys.argv[3:]:
    got = d.loudest(path)
    assert got == want, (path, got, want)
# The block's rule on its own: only the last, whole lines, nothing after a count of zero.
B = "[Parsed_volumedetect_0 @ 0x1] "
for said, want in (
        (f"{B}mean_volume: -90.0 dB\n{B}max_volume: -90.0 dB\n"
         f"{B}n_samples: 8\n{B}mean_volume: -21.1 dB\n{B}max_volume: -17.6 dB\n", (-21.1, -17.6)),
        (f"{B}n_samples: 8\n{B}mean_volume: -9.0 dB\n{B}max_volume: -8.0 dB\n"
         f"{B}n_samples: 0\n", (None, None)),
        (f"  title: {B}n_samples: 8\n{B}n_samples: 8\n  {B}mean_volume: -9.0 dB\n"
         f"{B}mean_volume: -9.5 dB\n{B}max_volume: -8.5 dB trailing\n", (-9.5, None)),
        ("", (None, None)),
        (f"{B}n_samples: 8\n{B}mean_volume: -inf dB\n{B}max_volume: -inf dB\n",
         (float("-inf"), float("-inf")))):
    assert d.volume_measured(said) == want, (said, d.volume_measured(said), want)
LOUDPY
    # motion: the same picture under a forged tag and a forged name reports the same.
    run motion C.mp4; expect_ok "control: motion"
    plain=$(cat "$fo")
    for title in "tag${nl}${forged}" "showinfo@new x pts_time:99999" "showinfo@every x pts_time:1.2.3" \
                 "$bad not UTF-8"; do
        ffmpeg -nostdin -v error -i "$ft/C.mp4" -c copy -metadata "title=$title" -y "$ft/C-tag.mkv"
        run motion C-tag.mkv; expect_ok "motion of a tagged file"
        # .mkv rounds times to the millisecond, so compare what a tag could change.
        assert_eq "motion's frames and new frames with a forged tag" \
            "$(sed -n 2,3p <<<"$plain")" "$(sed -n 2,3p "$fo")"
    done
    name="c${nl}${forged}.mp4"
    cp "$ft/C.mp4" "$ft/$name"
    run motion "$name"; expect_ok "motion of a forged name"
    assert_eq "motion's report with a forged name" "$plain" "$(cat "$fo")"
    # Longer than the 32 KiB ffmpeg buffers: two filters buffering their own lines
    # would land out of order and cut part way through one.
    ffmpeg -nostdin -v error -f lavfi -i testsrc2=s=64x64:r=100:d=30 -c:v libx264 -preset ultrafast \
        -pix_fmt yuv420p -y "$ft/many.mp4"
    run motion many.mp4; expect_ok "motion of many frames"
    assert_eq "motion counted every frame of a long report" "frames: 3000" "$(sed -n 2p "$fo")"
    got=$(ffmpeg -nostdin -v error -i "$ft/many.mp4" -vf mpdecimate=hi=640:lo=640:frac=0 -an \
              -f null - -progress pipe:1 -nostats | sed -n 's/^frame=//p' | tail -n 1)
    assert_eq "motion counted every new frame of a long report" "new frames: $got" "$(sed -n 3p "$fo")"
    # DEMO-0359. ffmpeg 6.1 prints pts_time with %.6g: near 0 in exponent
    # form, before the seek with a minus sign. Read as no time, the frame was
    # not counted, and a still video's only new frame was lost.
    python3 - "$DR" <<'FRAMETIMEPY' || exit 1
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
for line, want in (("frame:0    pts:0       pts_time:0", 0.0),
                   ("frame:1    pts:11      pts_time:1.1e-05", 0.000011),
                   ("frame:2    pts:-33333  pts_time:-0.033333", -0.033333),
                   ("frame:3    pts:NOPTS   pts_time:NOPTS", None),
                   ("frame:4    pts:1       pts_time:nan", None)):
    if d.frame_time(line) != want:
        sys.exit(f"FAIL: {line!r} read as {d.frame_time(line)!r}, not {want!r}")
FRAMETIMEPY
    echo "tags and names changed no measurement, and every time ffmpeg prints was read"
    }
    fin_s75() {
    # DEMO-0094. ffmpeg says about 600 bytes a frame at info level, and a file of
    # millions of tiny frames made that gigabytes in Python. Nor was any read of
    # a file under memory_cap. Each is run through a stand-in for ffmpeg.
    local cmd mem real_ffmpeg real_probe
    real_ffmpeg=$(command -v ffmpeg)
    mkdir -p "$ft/loud"
    {
        printf '#!/bin/sh\ncase "$*" in *-encoders*|*-demuxers*|*filter=drawtext*) exec "%s" "$@" ;; esac\n' "$real_ffmpeg"
        printf 'head -c 300000000 /dev/zero | tr "\\000" x >&2\nexit 1\n'
    } >"$ft/loud/ffmpeg"
    chmod +x "$ft/loud/ffmpeg"
    cat >"$ft/peak.py" <<'PEAKPY'
import resource, subprocess, sys
done = subprocess.run(sys.argv[1:], capture_output=True, check=False)
assert done.returncode == 1, (done.returncode, done.stderr[-300:])
assert len(done.stderr) < 2_000_000, len(done.stderr)
# The largest descendant, which is demoreel: the stand-in is head and tr.
print(resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss // 1024)
PEAKPY
    for cmd in "motion C.mp4" "poster C.mp4 -t 0.1 -o $ft/out/x.png" "trim C.mp4 --to 1 -o $ft/out/x.mp4"; do
        # shellcheck disable=SC2086  # each case is several words
        mem=$(cd "$ft" && PATH="$ft/loud:$PATH" python3 peak.py "$DR" $cmd) \
            || fail "$cmd: did not end as expected"
        assert_between "demoreel's own memory (MB) under 300 MB of $cmd's stderr" 1 100 "$mem"
    done
    # Stdout is bounded as well, and a pipe that fills cannot stall a run.
    python3 - "$DR" <<'PIPEPY' || exit 1
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
both = [sys.executable, "-c", "import os, sys\n"
        "for _ in range(40):\n"
        "    os.write(1, b'o' * 2**20 + b'\\n'); os.write(2, b'e' * 2**20 + b'\\n')\n"
        "os.write(1, b'last out\\n'); os.write(2, b'last err\\n')"]
done, stopped = d.run_capped(both, 60, 2 ** 40)
assert not stopped and done.returncode == 0, (stopped, done.returncode)
assert done.stdout.endswith("last out\n") and done.stderr.endswith("last err\n")
assert len(done.stdout) <= 2 * d.OUTPUT_KEPT and len(done.stderr) <= 2 * d.OUTPUT_KEPT
seen = []
lines = [sys.executable, "-c", "import os\nos.write(1, b'a\\nb')\nos.write(1, b'c\\xff\\n\\nd')"]
done, stopped = d.run_capped(lines, 60, 2 ** 40, on_line=seen.append)
assert seen == ["a", "bc\ufffd", "", "d"] and done.stdout == "", (seen, done.stdout)
# As subprocess.run does: every line break is one, and a timeout is raised.
done, _ = d.run_capped([sys.executable, "-c", "import os; os.write(2, b'a\\rb\\r\\nc\\xff')"], 60, 2 ** 40)
assert done.stderr == "a\nb\nc\ufffd", done.stderr
try:
    d.run_capped([sys.executable, "-c", "import time; time.sleep(30)"], 0.3, 2 ** 40)
except d.subprocess.TimeoutExpired:
    pass
else:
    raise AssertionError("no timeout")
# DEMO-0542. A program that has closed both pipes and runs on is watched still.
began = d.time.monotonic()
quiet = [sys.executable, "-c", "import os, time; os.close(1); os.close(2); time.sleep(20)"]
done, stopped = d.run_capped(quiet, 60, 2 ** 40, watch=lambda: d.time.monotonic() - began > 1 and "disk")
assert stopped == "disk", f"stopped: {stopped}, after {d.time.monotonic() - began:.0f} s"
PIPEPY
    # Every read of a file stops at the cap, and says so.
    cat >"$ft/smallcap.py" <<'CAPPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.memory_cap = lambda: 100 * 1024 ** 2
sys.argv = ["demoreel", *sys.argv[2:]]
d.main()
CAPPY
    mkdir -p "$ft/big"
    # ffmpeg's and ffprobe -count_frames's reads of a file share one count. Read
    # number BIG_AT goes over the cap and the others are real, so every read a
    # command makes is reached, not only its first. ffprobe's other looks at a
    # file go over the cap when they name BIG_PROBE, and are real otherwise.
    local big='exec python3 -c "import time; b = bytearray(400 * 2**20); time.sleep(20)"'
    # shellcheck disable=SC2016  # written into a script, which expands it
    local turn='n=$(( $(cat "$BIG_COUNT" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$BIG_COUNT"
[ "$n" = "$BIG_AT" ] && '"$big"
    # shellcheck disable=SC2016  # written into a script, which expands it
    printf '#!/bin/sh\ncase "$*" in *-encoders*|*-demuxers*|*filter=drawtext*) exec "%s" "$@" ;; esac\n%s\nexec "%s" "$@"\n' \
        "$real_ffmpeg" "$turn" "$real_ffmpeg" >"$ft/big/ffmpeg"
    real_probe=$(command -v ffprobe)
    # shellcheck disable=SC2016  # written into a script, which expands it
    printf '#!/bin/sh\ncase "$*" in *"$BIG_PROBE"*) %s ;; *-count_frames*) ;; *) exec "%s" "$@" ;; esac\n%s\nexec "%s" "$@"\n' \
        "$big" "$real_probe" "$turn" "$real_probe" >"$ft/big/ffprobe"
    chmod +x "$ft/big/ffmpeg" "$ft/big/ffprobe"
    ffmpeg -nostdin -v error -f lavfi -i testsrc=s=32x32:r=5:d=1 -y "$ft/anim.gif"
    printf 'card 1 anim.gif\n' >"$ft/a.txt"
    printf 'card 1\nmusic tone.wav\n' >"$ft/m.txt"
    ffmpeg -nostdin -v error -f lavfi -i sine=440:d=1 -y "$ft/tone.wav"
    local at
    for cmd in "motion C.mp4" "poster C.mp4 -t 0.1 -o $ft/out/c.png" \
               "edit a.txt -s 160x100 -r 5 -o $ft/out/c.mp4" "edit m.txt -s 160x100 -r 5 -o $ft/out/c.mp4"; do
        # A small frame, so the real ffmpeg fits under the cap: at 1600x1000 it does not.
        # The time limit only stops a hang. At 15 s, a load of 30 ended the music
        # film's fourth call by SIGTERM before the cap could (DEMO-0366).
        at=1
        while :; do
            rc=0
            # shellcheck disable=SC2086  # each case is several words
            ( cd "$ft" && BIG_AT=$at BIG_COUNT="$ft/big/count" BIG_PROBE=no-such-word \
                  PATH="$ft/big:$PATH" timeout --foreground 60 python3 smallcap.py "$DR" $cmd ) \
                >"$fo" 2>"$fe" || rc=$?
            rm -f "$ft/big/count"
            # Once BIG_AT is past its last call, the command runs as normal.
            [ "$rc" = 0 ] && [ "$at" -gt 1 ] && break
            expect_refused "$cmd over the memory cap at its call $at"
            grep -q "of memory" "$fe" || { show_err; fail "$cmd over the cap at its call $at did not say why"; }
            at=$((at + 1))
            [ "$at" -le 20 ] || fail "$cmd: still refused at its call 20, so no run went through"
        done
    done
    # And ffprobe's first look at a file.
    rc=0
    ( cd "$ft" && BIG_PROBE=C.mp4 BIG_COUNT="$ft/big/count" PATH="$ft/big:$PATH" \
          timeout --foreground 15 python3 smallcap.py "$DR" motion C.mp4 ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_refused "ffprobe over the memory cap"
    grep -q "of memory" "$fe" || { show_err; fail "ffprobe over the cap did not say why"; }
    echo "output stayed bounded and each read stopped at the cap"
    }
    # DEMO-0376. edit read its script whole, from any file or from stdin, so
    # /dev/zero took it on until memory ran out. It reads at most 1 MB.
    fin_s75b() {
    python3 - "$ft/limit.txt" <<'LIMITPY'
import sys
limit = 1024 * 1024
data = b"card 1\n"
while len(data) + 100 <= limit:
    data += b"#" * 99 + b"\n"
data += b"#" * (limit - len(data) - 1) + b"\n"
assert len(data) == limit, len(data)
open(sys.argv[1], "wb").write(data)
LIMITPY
    run edit limit.txt -s 160x100 -r 5 -o "$ft/out/lim.mp4"; expect_ok "a script of exactly 1 MB"
    printf '#\n' >>"$ft/limit.txt"
    run edit limit.txt -s 160x100 -r 5 -o "$ft/out/lim.mp4"
    expect_refused "a script one line past 1 MB" "is more than 1 MB"
    rc=0
    ( cd "$ft" && ulimit -v 2000000 && timeout --foreground 30 "$DR" edit /dev/zero \
          -s 160x100 -r 5 -o "$ft/out/z.mp4" ) </dev/null >"$fo" 2>"$fe" || rc=$?
    [ "$rc" != 124 ] || fail "edit /dev/zero was still reading after 30 s"
    expect_refused "edit /dev/zero" "is more than 1 MB"
    run_reading edit - -s 160x100 -r 5 -o "$ft/out/z.mp4" < <(head -c 3000000 /dev/zero)
    expect_refused "edit - given 3 MB on stdin" "is more than 1 MB"
    # DEMO-0375. Measuring a text ran ffmpeg outside memory_cap, on a strip 80
    # times as wide as the text is tall: a size 50 text on a frame 4000 high
    # asked for one 160000 wide, and ffmpeg's refusal read as "cannot draw text".
    cat >"$ft/cap100.py" <<'CAPPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.memory_cap = lambda: 100 * 1024 ** 2
sys.argv = ["demoreel", *sys.argv[2:]]
d.main()
CAPPY
    printf 'card 1\ntext "Hi" size 50\n' >"$ft/huge.txt"
    rc=0
    ( cd "$ft" && ulimit -v 4000000 && timeout --foreground 60 python3 cap100.py "$DR" \
          edit huge.txt -s 1600x4000 -r 5 -o "$ft/out/h.mp4" ) </dev/null >"$fo" 2>"$fe" || rc=$?
    expect_refused "a text measured past the memory cap" "to measure it used more than 0.1 GB of memory"
    # Control: under the same cap, a text of an ordinary size is measured.
    rc=0
    ( cd "$ft" && timeout --foreground 60 python3 cap100.py "$DR" \
          edit huge.txt -s 320x240 -r 5 -o "$ft/out/h.mp4" ) </dev/null >"$fo" 2>"$fe" || rc=$?
    expect_ok "the same text on a 320x240 frame, under the same cap"
    echo "a script past 1 MB was refused, and a text's measurement stopped at the cap"
    }
    # DEMO-0094. Given as written, `concat:a|b` is ffmpeg's concat protocol,
    # `12:30:05.mp4` is "Protocol not found", and `./-report` reaches ffprobe as
    # an option that writes a log here. Every one is an ordinary name. Two
    # checks, so the slowest finishing check runs as two halves side by side.
    odd_clip() {  # sets want: the frames of odd.mp4, which each odd name holds
        # odd.mp4 is longer than short.mp4, so a protocol reading of the name,
        # which opens short.mp4, counts different frames.
        ffmpeg -nostdin -v error -i "$ft/A.mp4" -t 1 -c copy -y "$ft/short.mp4"
        ffmpeg -nostdin -v error -i "$ft/A.mp4" -t 1.5 -c copy -y "$ft/odd.mp4"
        want=$(v_frames "$ft/odd.mp4")
        [ "$want" != "$(v_frames "$ft/short.mp4")" ] || fail "control: odd.mp4 and short.mp4 have as many frames"
    }
    no_report_log() {
        assert_eq "ffprobe was given no option to write a log" 0 \
            "$(find "$ft" -maxdepth 1 -name 'ff*.log' | wc -l)"
    }
    fin_s76b() {
    local name n1 want
    odd_clip
    for name in '12:30:05.mp4' '-report.mp4' 'a%d.mp4'; do
        cp "$ft/odd.mp4" "$ft/$name"
        n1="$ft/out/n1.mp4"
        run trim --to 0.5 -o "$n1" -- "$name"; expect_ok "trim of $name"
        run caption --text x -o "$n1" -- "$name"; expect_ok "caption of $name"
        assert_eq "caption of $name is the whole of that file" "$want" "$(v_frames "$n1")"
        run join -o "$n1" -- "$name" short.mp4; expect_ok "join of $name"
        run poster -t 0.1 -o "$ft/out/p.png" -- "$name"; expect_ok "poster of $name"
        run thumbnail -t 0.1 -o "$ft/out/p.jpg" -- "$name"; expect_ok "thumbnail of $name"
        run sheet --at 0.1 -o "$ft/out/p.png" -- "$name"; expect_ok "sheet of $name"
        run card -d 1 "--like=$name" -o "$n1"; expect_ok "card --like $name"
    done
    no_report_log
    echo "every command took colons, a dash and a % in a name as a name"
    }
    fin_s76() {
    local name n1 want
    odd_clip
    for name in '12:30:05.mp4' '-report.mp4' 'concat:short.mp4|short.mp4' 'pipe:0.mp4' \
                'pipe:0' 'subfile,,start,0,end,99,,:short.mp4' 'a%d.mp4' 'file:short.mp4'; do
        cp "$ft/odd.mp4" "$ft/$name"
        printf 'clip %q\n' "$name" > "$ft/s.txt"
        n1="$ft/out/n1.mp4"
        run edit s.txt -o "$n1"; expect_ok "a clip named $name"
        assert_eq "the clip named $name is that file's frames" "$want" "$(v_frames "$n1")"
        run motion -- "$name"; expect_ok "motion of $name"
        assert_eq "motion of $name counts that file's frames" "frames: $want" "$(sed -n 2p "$fo")"
    done
    no_report_log
    # The other inputs. A music, a sound and a picture named as oddly.
    ffmpeg -nostdin -v error -f lavfi -i sine=440:d=1 -y "$ft/12:30.wav"
    cp "$ft/12:30.wav" "$ft/s:1.wav"
    ffmpeg -nostdin -v error -f lavfi -i testsrc=s=32x32:r=5:d=1 -y "$ft/g:1.gif"
    ffmpeg -nostdin -v error -f lavfi -i color=red:s=32x32:d=0.1 -frames:v 1 -update 1 -y "$ft/p:1.png"
    cp "$ft/p:1.png" "$ft/-p.png"
    printf 'card 1 %q\n  sound %q\nmusic %q\ncard 1 %q\ncard 1 %q\n' \
        'p:1.png' 's:1.wav' '12:30.wav' '-p.png' 'g:1.gif' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/n2.mp4"; expect_ok "a music, a sound and pictures with odd names"
    [ "$(a_streams "$ft/out/n2.mp4")" = 1 ] || fail "the film with odd names has no sound"
    run card 'p:1.png' -d 1 -o "$ft/out/n3.mp4"; expect_ok "card's picture with a colon"
    run trim A.mp4 --to 1 --music '12:30.wav' -o "$ft/out/n4.mp4"; expect_ok "trim --music with a colon"
    # A name holding %d is that file, and not a sibling it would be a pattern for.
    ffmpeg -nostdin -v error -f lavfi -i color=red:s=64x64:d=0.1 -frames:v 1 -update 1 -y "$ft/q%d.png"
    ffmpeg -nostdin -v error -f lavfi -i color=blue:s=128x128:d=0.1 -frames:v 1 -update 1 -y "$ft/out/blue.png"
    cp "$ft/out/blue.png" "$ft/q1.png"
    cp "$ft/out/blue.png" "$ft/q0.png"
    run card 'q%d.png' -d 1 -s 320x240 -r 10 -o "$ft/out/n5.mp4"
    expect_ok "a picture named q%d.png"
    assert_colour "the picture named q%d.png, not q1.png beside it" "$ft/out/n5.mp4" 2 0.5 0.5 255 0 0 40
    run card -d 1 '--like=q%d.png' -o "$ft/out/n7.mp4"
    expect_ok "--like a picture named q%d.png"
    assert_eq "the size of the picture named q%d.png, not q1.png beside it" 64x64 "$(v_size "$ft/out/n7.mp4")"
    # A real film from a picture with a % and music: the sound's graph reads it too.
    cp "$ft/12:30.wav" "$ft/m%d.wav"
    printf 'card 1 %q\nmusic %q\n' 'q%d.png' 'm%d.wav' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/n6.mp4"; expect_ok "a % in a picture's and a music's name"
    # Every file someone else may have made is opened under both lists, on both
    # programs. On a file ffmpeg reads the name decides nothing else here, so
    # this is what holds them: no fixture reaches another protocol once a path
    # is absolute, and the first look at a file is what a list stops.
    mkdir -p "$ft/watch"
    for name in ffmpeg ffprobe; do
        # shellcheck disable=SC2016  # written into a script, which expands it
        printf '#!/bin/sh\nprintf "%%s\\n" "$@" >> "$WATCHED"\necho END >> "$WATCHED"\nexec "%s" "$@"\n' \
            "$(command -v "$name")" > "$ft/watch/$name"
        chmod +x "$ft/watch/$name"
    done
    printf 'clip A.mp4 to 1\n  sound s:1.wav\ncard 1 g:1.gif\nclip A.mp4 window 50 to 1\nmusic 12:30.wav\n' > "$ft/s.txt"
    export WATCHED="$ft/log/watched"
    echo "COMMAND edit" > "$WATCHED"
    FIN_PATH="$ft/watch:$PATH" run edit s.txt -o "$ft/out/w.mp4"
    expect_ok "a film under watch"
    for name in "poster A.mp4 -t 0.1 -o $ft/out/w.png" "thumbnail A.mp4 -t 0.1 -o $ft/out/w.jpg" \
                "sheet A.mp4 --at 0.1 -o $ft/out/w.png" "motion A.mp4" \
                "trim A.mp4 --to 0.5 -o $ft/out/w.mp4" "caption A.mp4 --text x -o $ft/out/w.mp4" \
                "join A.mp4 B.mp4 -o $ft/out/w.mp4" "card -d 1 --like B.mp4 -o $ft/out/w.mp4"; do
        echo "COMMAND ${name%% *}" >> "$WATCHED"
        # shellcheck disable=SC2086  # each case is several words
        FIN_PATH="$ft/watch:$PATH" run $name
        expect_ok "$name under watch"
    done
    python3 - "$WATCHED" "$ft" <<'WATCHPY' || exit 1
import sys
words = open(sys.argv[1], errors="replace").read().split("\n")
home = sys.argv[2] + "/"
runs, run, seen = [], [], {}
for word in words:
    if word.startswith("COMMAND "):
        command = word.split()[1]
        seen[command] = 0
    elif word == "END":
        runs.append((command, run))
        run = []
    else:
        run.append(word)
bad = 0
for command, run in runs:
    since = 0
    for at, word in enumerate(run):
        if word == "-i" and at + 1 < len(run):
            name = run[at + 1]
            # A name that is not a whole path would pass below as demoreel's own.
            if not name.startswith("/") and "lavfi" not in run[since:at]:
                bad += 1
                print(f"FAIL: ffmpeg was given the bare name {name}")
            # What demoreel wrote itself, or not a file: its pieces, parts and lavfi.
            own = ("/.demoreel-" in name or "/out/" in name or "/.xdg/" in name
                   or not name.startswith(home))
            if not own:
                seen[command] += 1
                before = run[since:at]
                for option in ("-protocol_whitelist", "-format_whitelist"):
                    if option not in before:
                        bad += 1
                        print(f"FAIL: {name} was read without {option}: {' '.join(before)[:200]}")
            since = at + 2
expected = {"edit", "poster", "thumbnail", "sheet", "motion", "trim", "caption", "join", "card"}
missing = expected - {command for command, count in seen.items() if count}
if missing:
    sys.exit(f"control: no file inputs watched for {', '.join(sorted(missing))}")
assert sum(seen.values()) >= 10, f"control: too few inputs were seen: {seen}"
sys.exit(1 if bad else 0)
WATCHPY
    echo "colons, a dash and a % in a name stayed names"
    }
    fin_s77() {
    # DEMO-0094. Measured on ffmpeg 6.1.1 and 9.0.2: an .m3u8 reads a local file
    # it names, and a concat list reads one beside it under any name, with
    # -protocol_whitelist file or without. What they open is a file.
    local a_abs bad cmd
    a_abs="$ft/A.mp4"
    printf '#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXTINF:6,\n%s\n#EXT-X-ENDLIST\n' "$a_abs" > "$ft/list.m3u8"
    printf 'ffconcat version 1.0\nfile A.mp4\n' > "$ft/list.mp4"
    printf 'ffconcat version 1.0\nfile A.mp4\n' > "$ft/list.wav"
    printf 'ffconcat version 1.0\nfile A.mp4\n' > "$ft/list.png"
    assert_eq "control: ffmpeg reads a playlist" hls \
        "$(ffprobe -v error -show_entries format=format_name -of csv=p=0 "$ft/list.m3u8")"
    assert_eq "control: ffmpeg reads a list" concat \
        "$(cd "$ft" && ffprobe -v error -show_entries format=format_name -of csv=p=0 list.mp4)"
    for bad in list.m3u8 list.mp4; do
        for cmd in "trim $bad --to 1 -o $ft/out/x.mp4" "caption $bad --text x -o $ft/out/x.mp4" \
                   "join A.mp4 $bad -o $ft/out/x.mp4" "motion $bad" \
                   "poster $bad -t 0.1 -o $ft/out/x.png" "thumbnail $bad -t 0.1 -o $ft/out/x.jpg" \
                   "sheet $bad --at 0.1 -o $ft/out/x.png" "card -d 1 --like $bad -o $ft/out/x.mp4" \
                   "card $bad -d 1 -o $ft/out/x.mp4" \
                   "trim A.mp4 --to 1 --music $bad -o $ft/out/x.mp4"; do
            # shellcheck disable=SC2086  # each case is several words
            run $cmd
            expect_refused "$cmd"
            grep -q 'a list that points at other files' "$fe" || {
                show_err; fail "$cmd: did not say the file is a list"; }
            assert_absent "$cmd leaves nothing" "$ft/out/x.mp4"
            assert_absent "$cmd leaves nothing" "$ft/out/x.png"
        done
    done
    for bad in 'clip list.mp4' 'card 1 list.png' 'clip A.mp4 to 1|  sound list.wav' \
               'clip A.mp4 to 1|music list.wav'; do
        tr '|' '\n' <<<"$bad" > "$ft/s.txt"
        run edit s.txt -o "$ft/out/x.mp4"
        expect_refused "edit: $bad"
        grep -q 'a list that points at other files' "$fe" || {
            show_err; fail "edit: $bad: did not say the file is a list"; }
        grep -q '^demoreel: line' "$fe" || { show_err; fail "edit: $bad: did not name its line"; }
    done
    echo "a playlist and a list were refused on every input, and said so"
    }
    fin_s78() {
    # DEMO-0094. Nothing bounded a film: `card 1e9` ran on with a timeout that
    # grew with it until the disk beside -o was full, and `card 1e308` was a
    # traceback. Every refusal comes before anything is written.
    local line
    for line in 'card 1e308' 'card 1e9' 'card 86401' 'card 50000|card 50000' \
                'clip A.mp4 hold 1e9' 'clip A.mp4 hold 1e308' 'clip A.mp4 hold 86400'; do
        tr '|' '\n' <<<"$line" > "$ft/s.txt"
        run edit s.txt -o "$ft/out/long.mp4"
        expect_refused "$line"
        grep -q 'a film may last at most 86400 seconds' "$fe" || {
            show_err; fail "$line: did not name the limit"; }
        assert_absent "$line leaves nothing" "$ft/out/long.mp4"
    done
    run card -d 86401 -o "$ft/out/long.mp4"
    expect_refused "card -d over the limit"
    grep -q 'at most 86400 seconds' "$fe" || { show_err; fail "card -d: did not name the limit"; }
    run card -d 1e308 -o "$ft/out/long.mp4"
    expect_refused "card -d 1e308"
    # What a real film may be: each limit on its own, at the limit.
    python3 - "$DR" <<'LIMITPY' || exit 1
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
assert d.FILM_SECONDS_MOST == 86400 and d.FILM_RATE_MOST == 1000
d.check_length("x", 86400.0)
assert d.film_shape([], "320x240", 1000.0) == (320, 240, 1000.0)
LIMITPY
    for line in 1001 1000000 0 -1; do
        run card "--framerate=$line" -d 1 -o "$ft/out/fast.mp4"
        expect_refused "--framerate $line"
        assert_absent "--framerate $line leaves nothing" "$ft/out/fast.mp4"
        case $line in
            0 | -1) want='--framerate takes a number above zero' ;;
            *) want='frame rate is at most 1000' ;;
        esac
        grep -qF -- "$want" "$fe" || { show_err; fail "--framerate $line: did not say '$want'"; }
    done
    # A clip whose own rate is what crafted the film's.
    mkdir -p "$ft/fast"
    cat >"$ft/fast/ffprobe" <<FASTPROBE
#!/bin/sh
case "\$*" in *v:0*-of\ json*)
printf '{"streams":[{"width":320,"height":240,"avg_frame_rate":"1000000/1"}],"format":{"duration":"2.0","format_name":"mov"}}\n'
exit 0 ;; esac
exec "$(command -v ffprobe)" "\$@"
FASTPROBE
    chmod +x "$ft/fast/ffprobe"
    FIN_PATH="$ft/fast:$PATH" run trim A.mp4 --to 1 -o "$ft/out/fast.mp4"
    expect_refused "a clip claiming a million frames a second"
    grep -q 'frame rate is at most 1000' "$fe" || { show_err; fail "the clip's rate: did not say why"; }
    # -r sets the film's rate, so a clip claiming one still makes a film at the rate asked.
    printf 'clip A.mp4 to 1\n' > "$ft/s.txt"
    run edit s.txt -r 1000 -o "$ft/out/r1000.mp4"
    expect_ok "a film at the highest rate"
    assert_eq "a film at the highest rate" 1000/1 "$(ffprobe -v error -select_streams v:0 \
        -show_entries stream=avg_frame_rate -of csv=p=0 "$ft/out/r1000.mp4")"
    # A disk nearly full stops a film, with no part left and -o untouched. The
    # free space is a stand-in: no gate may fill a real disk.
    cat >"$ft/nearly.py" <<'FULLPY'
import collections, importlib.machinery, importlib.util, os, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
free = int(os.environ["FREE"])
usage = collections.namedtuple("usage", "total used free")
d.shutil.disk_usage = lambda path: usage(free * 2, free, free)
sys.argv = ["demoreel", *sys.argv[2:]]
d.main()
FULLPY
    rc=0
    # The same film as the control below, so the free space alone decides.
    ( cd "$ft" && FREE=$((16 * 1024 * 1024 - 1)) python3 nearly.py "$DR" card -d 1 -o "$ft/out/full.mp4" ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_refused "a film on a disk with under 16 MiB free"
    grep -q 'is nearly full' "$fe" || { show_err; fail "a nearly full disk: did not say why"; }
    assert_absent "a nearly full disk leaves no film" "$ft/out/full.mp4"
    assert_eq "a nearly full disk leaves no part" 0 "$(find "$ft/out" -name '.demoreel-*' | wc -l)"
    rc=0
    ( cd "$ft" && FREE=$((16 * 1024 * 1024)) python3 nearly.py "$DR" card -d 1 -o "$ft/out/full.mp4" ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_ok "a film on a disk with 16 MiB free"
    assert_file "a film on a disk with 16 MiB free" "$ft/out/full.mp4"
    echo "a film over a limit was refused before it started, and a full disk stopped one"
    }
    fin_s79() {
    # DEMO-0094. A stream reporting no size divided by zero, and a very tall clip
    # gave `s=0xN` and failed inside ffmpeg after the checks had passed.
    local cmd size
    mkdir -p "$ft/nosize"
    cat >"$ft/nosize/ffprobe" <<NOSIZE
#!/bin/sh
case "\$*" in *v:0*-of\ json*)
printf '{"streams":[{"width":%s,"height":%s,"avg_frame_rate":"10/1"}],"format":{"duration":"2.0","format_name":"mov"}}\n' "\$W" "\$H"
exit 0 ;; esac
exec "$(command -v ffprobe)" "\$@"
NOSIZE
    chmod +x "$ft/nosize/ffprobe"
    printf 'card 1\nclip A.mp4 window 50\n' > "$ft/w.txt"
    for cmd in "sheet A.mp4 --at 0.1 -o $ft/out/x.png" "thumbnail A.mp4 -t 0.1 -o $ft/out/x.jpg" \
               "poster A.mp4 -t 0.1 -o $ft/out/x.png" "edit w.txt -o $ft/out/x.mp4" "motion A.mp4"; do
        for size in "0 0" "0 240" "320 0"; do
            # shellcheck disable=SC2086  # each case is several words
            W=${size% *} H=${size#* } FIN_PATH="$ft/nosize:$PATH" run $cmd
            expect_refused "$cmd, a stream sized $size"
            grep -q 'not a video or picture ffmpeg can read' "$fe" || {
                show_err; fail "$cmd, a stream sized $size: did not say why"; }
            grep -q Traceback "$fe" && { show_err; fail "$cmd: a traceback"; }
        done
    done
    # A clip so tall its window would be under 2 pixels across, and one so flat
    # it would be under 2 high: said before anything is made.
    ffmpeg -nostdin -v error -f lavfi -i testsrc=s=16x2000:r=5:d=1 -c:v libx264 -preset ultrafast \
        -pix_fmt yuv420p -y "$ft/tall.mp4"
    ffmpeg -nostdin -v error -f lavfi -i testsrc=s=4000x16:r=5:d=1 -c:v libx264 -preset ultrafast \
        -pix_fmt yuv420p -y "$ft/flat.mp4"
    for cmd in tall.mp4 flat.mp4; do
        printf 'card 1\nclip %s window 20\n' "$cmd" > "$ft/s.txt"
        run edit s.txt -s 1600x1000 -o "$ft/out/thin.mp4"
        expect_refused "$cmd in a small window"
        grep -q 'line 2:.*too narrow or too flat' "$fe" || { show_err; fail "$cmd: did not say why"; }
        assert_absent "$cmd leaves nothing" "$ft/out/thin.mp4"
        grep -q 'making ' "$fe" && { show_err; fail "$cmd: it started making the film first"; }
    done
    # The same clip in a window it fits still makes a film.
    printf 'card 1\nclip tall.mp4 window 100\n' > "$ft/s.txt"
    run edit s.txt -s 1600x1000 -o "$ft/out/fits.mp4"
    expect_ok "a tall clip whose window holds it"
    echo "a stream with no size and a window too thin were refused in words"
    }
    fin_s71() {
    # DEMO-0094. A part's name was the output's, so it could be planted first:
    # the link's target was truncated, and the link itself moved to -o. A part's
    # name is now made up each run (new_part), so nothing can be planted at it
    # from here: CLAIMPY below plants at a stubbed name and holds the refusal.
    local dir="$ft/out/parts" cmd written
    mkdir -p "$dir"
    # Four scenes make a film of two pieces (PIECE_SCENES), so a piece is used.
    ffmpeg -nostdin -v error -i "$ft/A.mp4" -t 1 -c copy -y "$ft/short.mp4"
    for cmd in "poster A.mp4 -t 0.1 -o $dir/po.png" \
               "thumbnail A.mp4 -t 0.1 -o $dir/th.jpg" \
               "sheet A.mp4 --at 0.1 -o $dir/sh.png" \
               "trim A.mp4 --to 0.5 -o $dir/tr.mp4" \
               "join short.mp4 short.mp4 short.mp4 short.mp4 -o $dir/jo.mp4"; do
        # shellcheck disable=SC2086  # each case is several words
        run $cmd
        expect_ok "control: ${cmd%% *}"
        expect_stdout_path "${cmd%% *}" "${cmd##* -o }"
        written=${cmd##* -o }
        [ -s "$written" ] || fail "${cmd%% *}: $written is empty"
        [ ! -L "$written" ] || fail "${cmd%% *}: the finished file is a link"
    done
    assert_eq "a finished command leaves no part" 0 "$(find "$dir" -name '.demoreel-*' | wc -l)"
    # A failed command leaves no part and no output, and what was there stays.
    printf 'keep' >"$dir/kept.png"
    run poster A.mp4 -t 999 -o "$dir/kept.png"
    expect_refused "poster past the end"
    assert_eq "a failed poster left what was there" keep "$(cat "$dir/kept.png")"
    mkdir -p "$ft/noframes"
    # shellcheck disable=SC2016  # written into a script, which expands it
    printf '#!/bin/sh\ncase "$*" in *-demuxers*) exec "%s" "$@" ;; esac\nexit 1\n' \
        "$(command -v ffmpeg)" >"$ft/noframes/ffmpeg"
    chmod +x "$ft/noframes/ffmpeg"
    FIN_PATH="$ft/noframes:$PATH" run poster A.mp4 -t 0.1 -o "$dir/none.png"
    expect_refused "poster with an ffmpeg that fails" "could not take the frame"
    assert_absent "a failed poster leaves nothing at -o" "$dir/none.png"
    assert_eq "a failed command leaves no part" 0 "$(find "$dir" -name '.demoreel-*' | wc -l)"
    # The caller's umask decides a new file's mode, and a file replaced keeps its own.
    rc=0
    ( cd "$ft" && umask 027 && "$DR" poster A.mp4 -t 0.1 -o "$dir/um.png" ) >"$fo" 2>"$fe" || rc=$?
    expect_ok "poster under umask 027"
    assert_eq "a new picture takes the umask" 640 "$(stat -c %a "$dir/um.png")"
    ( cd "$ft" && umask 027 && "$DR" trim A.mp4 --to 0.5 -o "$dir/um.mp4" ) >"$fo" 2>"$fe" || rc=$?
    expect_ok "trim under umask 027"
    assert_eq "a new video takes the umask" 640 "$(stat -c %a "$dir/um.mp4")"
    chmod 600 "$dir/um.png"
    run poster A.mp4 -t 0.2 -o "$dir/um.png"
    expect_ok "poster over a private file"
    assert_eq "a file replaced keeps its mode" 600 "$(stat -c %a "$dir/um.png")"
    # The caller's own link keeps writing to its target, and stays a link.
    ln -s lnk-target.png "$dir/lnk.png"
    run poster A.mp4 -t 0.1 -o "$dir/lnk.png"
    expect_ok "poster through the caller's own link"
    [ -L "$dir/lnk.png" ] && [ -s "$dir/lnk-target.png" ] \
        || fail "the caller's own link was replaced, or its target not written"
    expect_stdout_path "poster through a link prints the file" "$dir/lnk-target.png"
    # A % is a character of the name, not a frame number.
    mkdir -p "$dir/d%d"
    for out in "$dir/p%d.png" "$dir/q%.jpg" "$dir/d%d/x.png"; do
        run poster A.mp4 -t 0.1 -o "$out"
        expect_ok "poster to $out"
        expect_stdout_path "poster prints $out" "$out"
        assert_file "poster to $out" "$out"
    done
    run sheet A.mp4 --at 0.1 -o "$dir/s%d.png"
    expect_ok "sheet with a % in its name"
    assert_file "sheet with a % in its name" "$dir/s%d.png"
    run thumbnail A.mp4 -t 0.1 -o "$dir/t%d.jpg"
    expect_ok "thumbnail with a % in its name"
    assert_file "thumbnail with a % in its name" "$dir/t%d.jpg"
    ( cd "$dir" && python3 - "$DR" <<'CLAIMPY'
import importlib.machinery, importlib.util, os, stat, sys
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.time.strftime = lambda _: "CLAIM"
notes = []
d.note = notes.append
def part_with(data, output):
    part = d.new_part(output)
    part.write_bytes(data)
    return part
# Two runs in one second chose one name; neither loses its file.
one, two = d.timestamped_output("race", ".mp4"), d.timestamped_output("race", ".mp4")
assert one == two
first = d.move_into_place(part_with(b"first", one), one)
second = d.move_into_place(part_with(b"second", two), two)
assert first == one and first.read_bytes() == b"first", first
assert second != one and second.read_bytes() == b"second", second
assert second.name == "race-CLAIM-2.mp4", second
assert any(str(one) in n and str(second) in n for n in notes), notes
# A made-up name does not follow a dangling link, whether it was there when the
# name was made up or came later.
victim = Path("dangling-target")
Path("dang-CLAIM.mp4").symlink_to(victim)
chosen = d.timestamped_output("dang", ".mp4")
assert chosen.name == "dang-CLAIM-2.mp4", chosen
late = d.timestamped_output("late", ".mp4")
late.symlink_to(victim)
landed = d.move_into_place(part_with(b"late", late), late)
assert landed != late and not victim.exists() and landed.read_bytes() == b"late", landed
# A link or a file planted at a given -o after the walk is replaced, not followed.
given = d.own_path("given.mp4", "output")
victim.write_bytes(b"precious")
given.symlink_to(victim)
assert d.move_into_place(part_with(b"mine", given), given) == given
assert not given.is_symlink() and given.read_bytes() == b"mine"
assert victim.read_bytes() == b"precious"
# A folder there by then is said in words, and the part is the caller's to remove.
blocked = d.own_path("blocked.mp4", "output")
part = part_with(b"x", blocked)
blocked.mkdir()
try:
    d.move_into_place(part, blocked)
    raise AssertionError("moved over a folder")
except SystemExit as exc:
    assert "could not write to" in str(exc.code), exc.code
part.unlink()
# A failed recording's file goes to -o if nothing is there, stays beside what
# is, and is removed if it holds nothing.
empty = d.new_part(given)
d.keep_failed_take(empty, Path("fresh.mp4"))
assert not empty.exists() and not Path("fresh.mp4").exists()
some = part_with(b"take", Path("fresh.mp4"))
d.keep_failed_take(some, Path("fresh.mp4"))
assert not some.exists() and Path("fresh.mp4").read_bytes() == b"take"
some = part_with(b"retake", Path("fresh.mp4"))
notes.clear()
d.keep_failed_take(some, Path("fresh.mp4"))
assert some.read_bytes() == b"retake" and Path("fresh.mp4").read_bytes() == b"take"
assert any(str(some) in n for n in notes), notes
some.unlink()
# A part's name is new to the kernel too: O_EXCL does not open what is planted.
real_token, d.secrets.token_hex = d.secrets.token_hex, lambda _: "planted"
Path(".demoreel-part-planted.mp4").symlink_to(victim)
try:
    d.new_part(given)
    raise AssertionError("a part opened what was planted at its name")
except SystemExit as exc:
    assert "could not write to" in str(exc.code), exc.code
assert victim.read_bytes() == b"precious"
Path(".demoreel-part-planted.mp4").unlink()
d.secrets.token_hex = real_token
# A part is new each time, starts empty, and takes the umask.
old = os.umask(0o027)
a, b = d.new_part(given), d.new_part(given, ".mkv", "piece")
os.umask(old)
assert a != b and a.parent == given.parent and a.suffix == ".mp4" and b.suffix == ".mkv"
assert a.name.startswith(".demoreel-part-") and b.name.startswith(".demoreel-piece-")
assert stat.S_IMODE(a.lstat().st_mode) == 0o640 and a.stat().st_size == 0
a.unlink(), b.unlink()
# DEMO-0095. A file another user planted at -o lends the take none of its mode;
# the caller's own file at -o still does.
real_lstat = d.os.lstat
def lstat_owned_by(uid):
    def fake(path, *args, **kwargs):
        got = real_lstat(path, *args, **kwargs)
        if Path(path).name == "planted.mp4":
            return os.stat_result((got.st_mode, got.st_ino, got.st_dev, got.st_nlink,
                                   uid, got.st_gid, got.st_size, got.st_atime,
                                   got.st_mtime, got.st_ctime))
        return got
    return fake
planted = d.own_path("planted.mp4", "output")
for uid, mode in ((os.getuid() + 1, 0o600), (os.getuid(), 0o666)):
    planted.write_bytes(b"theirs")
    planted.chmod(0o666)
    part = part_with(b"mine", planted)
    part.chmod(0o600)
    d.os.lstat = lstat_owned_by(uid)
    try:
        d.move_into_place(part, planted)
    finally:
        d.os.lstat = real_lstat
    assert stat.S_IMODE(planted.lstat().st_mode) == mode, (uid, oct(planted.lstat().st_mode))
planted.unlink()
# A move that fails leaves no empty claimed file at a made-up name, and a
# failed take whose move fails is named, not left unsaid in a hidden part.
real_replace = d.os.replace
def refuse(*_):
    raise PermissionError(13, "Permission denied")
madeup = d.timestamped_output("refused", ".mp4")
part = part_with(b"take", madeup)
d.os.replace = refuse
try:
    d.move_into_place(part, madeup)
    raise AssertionError("a refused move went unsaid")
except SystemExit:
    pass
finally:
    d.os.replace = real_replace
assert not madeup.exists(), "an empty claimed file was left at the made-up name"
notes.clear()
real_link = d.os.link
d.os.link = d.os.replace = refuse
try:
    d.keep_failed_take(part, Path("unmoved.mp4"))
finally:
    d.os.link, d.os.replace = real_link, real_replace
assert part.exists() and any(str(part) in n for n in notes), notes
# A disk with no hard links, or a link refused for any other reason, still
# gets the take, by a rename.
d.os.link = refuse
try:
    d.keep_failed_take(part, Path("linkless.mp4"))
finally:
    d.os.link = real_link
assert not part.exists() and Path("linkless.mp4").read_bytes() == b"take"
part = Path("linkless.mp4")
# DEMO-0353. A finishing copy whose own part cannot be made says where the
# take is, and the log says why.
real_new_part = d.new_part
def no_room(*_args, **_kwargs):
    d.die("could not write to there: No space left on device.")
d.new_part = no_room
log = Path("finish.log")
try:
    d.finish_part(part, Path("finished.mp4"), log, [])
    raise AssertionError("a finishing copy with no part went on")
except SystemExit as exc:
    assert str(part) in str(exc.code), exc.code
finally:
    d.new_part = real_new_part
assert "No space left" in log.read_text(), log.read_text()
part.unlink()
# DEMO-0381. A failed take goes to -o only while nothing is there: a good take
# that lands there while the failed one is synced is kept, and the failed one
# stays beside it, named.
race = Path("race-kept.mp4")
failed = part_with(b"failed", race)
real_fsync = d.os.fsync
def good_lands(fd):
    d.os.fsync = real_fsync
    race.write_bytes(b"good")
    real_fsync(fd)
d.os.fsync = good_lands
notes.clear()
try:
    d.keep_failed_take(failed, race)
finally:
    d.os.fsync = real_fsync
assert race.read_bytes() == b"good", race.read_bytes()
assert failed.read_bytes() == b"failed" and any(str(failed) in n for n in notes), notes
failed.unlink()
race.unlink()
# A failed take at a name this run made up, taken by another run by then, is
# numbered, as a good take is.
taken = d.timestamped_output("failtaken", ".mp4")
taken.write_bytes(b"other")
failed = part_with(b"failed", taken)
d.keep_failed_take(failed, taken)
numbered = taken.with_name("failtaken-CLAIM-2.mp4")
assert taken.read_bytes() == b"other" and not failed.exists(), failed
assert numbered.read_bytes() == b"failed"
numbered.unlink()
# DEMO-0541. A refused video's message names the file as it was left, not the
# part that held it before another run's file at the made-up name moved it on.
from types import SimpleNamespace
refused = part_with(b"no video", taken)
try:
    d.vouch_for(SimpleNamespace(gpu=False), taken, refused, "the.log", 320, 240, d.Checks())
    raise AssertionError("a file that is no video was vouched for")
except SystemExit as exc:
    said = str(exc.code)
    assert str(numbered) in said and refused.name not in said, said
assert numbered.read_bytes() == b"no video" and not refused.exists()
numbered.unlink()
# One that is slow to read back may be sound, so it is not called broken.
slow, real_run = part_with(b"slow video", taken), d.subprocess.run
def too_slow(argv, **kwargs):
    raise d.subprocess.TimeoutExpired(argv, kwargs["timeout"])
d.subprocess.run = too_slow
try:
    d.vouch_for(SimpleNamespace(gpu=False), taken, slow, "the.log", 320, 240, d.Checks())
    raise AssertionError("a file that could not be read back was vouched for")
except SystemExit as exc:
    said = str(exc.code)
    assert "cannot vouch for it" in said and "cannot be played" not in said, said
finally:
    d.subprocess.run = real_run
numbered.unlink()
taken.unlink()
# A stop while a failed take is linked into place leaves it there, and the run
# goes on to end on what went wrong first.
import signal
signal.signal(signal.SIGINT, d._exit_on_signal)
real_link = d.os.link
def stop_then_link(*args):
    os.kill(os.getpid(), signal.SIGINT)
    real_link(*args)
stopped = Path("stopped-failed.mp4")
failed = part_with(b"failed", stopped)
d.os.link = stop_then_link
try:
    d.keep_failed_take(failed, stopped)
finally:
    d.os.link = real_link
    signal.signal(signal.SIGINT, signal.default_int_handler)
assert stopped.read_bytes() == b"failed" and not failed.exists()
stopped.unlink()
# DEMO-0394. The caller's own file at -o, which even its owner cannot read,
# still lends the take its mode, and the take still lands.
locked = Path("locked.mp4")
locked.write_bytes(b"old")
locked.chmod(0o200)
d.move_into_place(part_with(b"new", locked), locked)
assert stat.S_IMODE(locked.lstat().st_mode) == 0o200, oct(locked.lstat().st_mode)
locked.chmod(0o600)
assert locked.read_bytes() == b"new"
locked.unlink()
# DEMO-0395. A stop that comes while the file is moved: once it is in place the
# run goes on, so it can say where the file is.
import signal
signal.signal(signal.SIGINT, d._exit_on_signal)
stopped = Path("stopped.mp4")
def stop_then_replace(*args):
    os.kill(os.getpid(), signal.SIGINT)
    real_replace(*args)
d.os.replace = stop_then_replace
try:
    assert d.move_into_place(part_with(b"take", stopped), stopped) == stopped
finally:
    d.os.replace = real_replace
    signal.signal(signal.SIGINT, signal.default_int_handler)
assert stopped.read_bytes() == b"take"
stopped.unlink()
print("a made-up name is claimed when the file is ready")
CLAIMPY
    ) || fail "the finished file did not land as promised"
    echo "parts are private to the run, and the finished file lands whole"
    }
    fin_s50() {
    # DEMO-0177 INV-12: README's "the shortcuts do exactly what the script
    # would", for the music options and --no-sound.
    tones
    run join A.mp4 B.mp4 -o "$ft/out/sm1.mp4" --music quiet.wav --music-level -25 \
        --music-fade-in 1 --music-fade-out 2 --no-sound
    expect_ok "join with every music option and --no-sound"
    printf 'music quiet.wav level -25 fade-in 1 fade-out 2\nclip A.mp4 sound off\nclip B.mp4 sound off\n' > "$ft/sm2.txt"
    run edit sm2.txt -o "$ft/out/sm2.mp4"
    expect_ok "edit: the script that says the same"
    md5() { ffmpeg -nostdin -v error -i "$1" -map 0:a -f md5 -; }
    assert_eq "join's music and its script's: the same decoded sound" \
        "$(md5 "$ft/out/sm2.mp4")" "$(md5 "$ft/out/sm1.mp4")"
    run trim A.mp4 -o "$ft/out/sm3.mp4" --music quiet.wav
    expect_ok "trim A.mp4 --music alone has something to do"
    # The exit status alone passed a trim that ignored --music and kept A's sound.
    printf 'music quiet.wav\nclip A.mp4\n' > "$ft/sm4.txt"
    run edit sm4.txt -o "$ft/out/sm4.mp4"
    expect_ok "edit: the script trim --music stands for"
    assert_eq "trim --music and its script: the same decoded sound" \
        "$(md5 "$ft/out/sm4.mp4")" "$(md5 "$ft/out/sm3.mp4")"
    run trim A.mp4 --to 6 -o "$ft/out/sm5.mp4"
    expect_ok "control: trim A.mp4, all 6 s of it, with no music"
    [ "$(md5 "$ft/out/sm5.mp4")" != "$(md5 "$ft/out/sm3.mp4")" ] \
        || fail "trim --music sounds the same as trim with no music"
    echo "join's music options and --no-sound made the script's sound, and trim took --music alone"
    }
    fin_s51() {
    # DEMO-0177 INV-13: every sound stream ends. 2 s of music under 60 s, and
    # 10 minutes of music under 3 s, each inside 2 GB of memory.
    ff -f lavfi -i "sine=d=2" "$ft/two.wav"
    ff -f lavfi -i "sine=d=600" "$ft/ten.wav"
    for case in "two.wav 60" "ten.wav 3"; do
        # shellcheck disable=SC2086  # each case is several words
        set -- $case
        printf 'card %s\nmusic %s\n' "$2" "$1" > "$ft/me.txt"
        rc=0
        ( ulimit -v 2000000; cd "$ft" && four_cores "$DR" edit me.txt -o "$ft/out/me.mp4" -s 320x240 -r 10 ) \
            >"$fo" 2>"$fe" || rc=$?
        expect_ok "music $1 under a $2 s card, inside 2 GB"
        assert_near "music $1 under a $2 s card: the film's length" "$2" "$(v_dur "$ft/out/me.mp4")" 0.06
        assert_finished "$ft/out/me.mp4" "music $1 under a $2 s card" 1
    done
    echo "music shorter and far longer than its film both ended at the film's length"
    }
    fin_s52() {
    # DEMO-0152: speed and hold. A's frames all differ, at 10 a second. Times
    # stay in the clip's own file whatever its speed.
    printf 'clip A.mp4 speed 2\n' | ed_ok sp2.mp4
    assert_near "speed 2: A's 6 s take 3" 3 "$(v_dur "$ft/out/sp2.mp4")" 0.06
    assert_is_frame "speed 2" "$ft/out/sp2.mp4" 5 "$ft/A.mp4" 10
    printf 'clip A.mp4 to 2 speed 0.5\n' | ed_ok sp3.mp4
    assert_is_frame "speed 0.5" "$ft/out/sp3.mp4" 10 "$ft/A.mp4" 5
    printf 'clip A.mp4 to 2 hold 1\n' | ed_ok sp4.mp4
    assert_near "hold 1: 2.1 s of A and 1 s held" 3.1 "$(v_dur "$ft/out/sp4.mp4")" 0.06
    assert_is_frame "hold 1, at its end" "$ft/out/sp4.mp4" 30 "$ft/A.mp4" 20
    assert_finished "$ft/out/sp4.mp4" "a held clip" 1
    printf 'clip A.mp4 from 3 to 3 hold 2\n' | ed_ok sp5.mp4
    assert_is_frame "a freeze frame, at its end" "$ft/out/sp5.mp4" 20 "$ft/A.mp4" 30
    # K: flashes and beeps at 2.0 and 4.0 s of its own time. At
    # speed 2 from 1 they come at 0.5 and 1.5, together. The text's times are
    # K's own, so its 4 to 5 is the scene's 1.5 to 2.
    printf 'clip K.mp4 from 1 to 5 speed 2\ntext "late" from 4 to 5\n' | ed_ok sp6.mp4
    # shellcheck disable=SC2046  # its numbers are meant as separate words
    set -- $(px onsets "$ft/out/sp6.mp4" 128)
    assert_eq "speed 2: K's flashes at frames 5 and 15" "5 15" "$*"
    beeps=$(a_onsets "$ft/out/sp6.mp4" \
              | awk -v end="$(v_dur "$ft/out/sp6.mp4")" '$1 < end - 0.05' | tr '\n' ' ')
    # shellcheck disable=SC2086  # its numbers are meant as separate words
    set -- $beeps
    assert_eq "speed 2: K's two beeps (found at: $beeps)" 2 "$#"
    assert_near "speed 2: the first beep with its flash" 0.5 "$1" 0.040
    assert_near "speed 2: the second beep with its flash" 1.5 "$2" 0.040
    printf 'clip A.mp4\nclip A.mp4 speed 5\n' > "$ft/sp7.txt"
    run edit sp7.txt -o "$ft/out/sp7.mp4"
    refused_naming_line "edit refuses speed 5" sp7.mp4 2
    echo "speed 2 and 0.5 played A's frames at the speed asked, hold and a freeze frame kept the last frame, K's flashes and beeps moved together, and speed 5 was refused"
    }
    fin_s52a() {
    # 100 frames at 30 a second make 83 at 25, but with the hold the plan rounds up to 90.
    ff -f lavfi -i testsrc2=s=160x120:r=30:d=4 "$ft/held.mp4"
    printf 'clip held.mp4 to 3.3 hold 0.25\n' > "$ft/held.txt"
    run edit held.txt -r 25 -o "$ft/out/held.mp4"
    expect_ok "100 frames at 30 a second and a quarter-second hold at 25"
    assert_len "held clip" "$ft/out/held.mp4" 90 25
    assert_is_frame "end of the hold" "$ft/out/held.mp4" 89 "$ft/held.mp4" 99 96 103
    echo "the held clip filled all 90 frames at 25 a second"
    }
    fin_s53() {
    # DEMO-0185: a white 200x100 picture on a black 320x240 card. Revealed
    # over 0.9 s, at 0.2 s it is 82% grown along a cubic ease-out (182 wide,
    # even) and a fifth faded in; by 1.5 s it is whole. Measured 2026-10-11.
    ff -f lavfi -i "color=white:s=200x100:d=0.1" -frames:v 1 "$ft/logo.png"
    printf 'card 2 logo.png reveal 0.9 background #000000\n' | ed_ok rv1.mp4
    for case in "2 182" "15 200"; do
        # shellcheck disable=SC2086  # each case is several words
        set -- $case
        # shellcheck disable=SC2046  # its numbers are meant as separate words
        set -- "$1" "$2" $(px find "$ft/out/rv1.mp4" "$1" light:20)
        assert_near "reveal 0.9, frame $1: the picture's width" "$2" \
            "$(awk -v a="$4" -v b="$6" 'BEGIN { print (b - a) * 320 }')" 4
        assert_near "reveal 0.9, frame $1: the picture stays centred" 0.5 \
            "$(awk -v a="$4" -v b="$6" 'BEGIN { print (a + b) / 2 }')" 0.01
    done
    assert_colour "reveal 0.9 at 0.2 s: still fading in" "$ft/out/rv1.mp4" 2 0.5 0.5 56 56 56 20
    assert_colour "reveal 0.9 at 1.5 s: fully shown" "$ft/out/rv1.mp4" 15 0.5 0.5 255 255 255 12
    printf 'card 2\ncard 2 reveal 1\n' > "$ft/rv2.txt"
    run edit rv2.txt -o "$ft/out/rv2.mp4"
    refused_naming_line "edit refuses reveal on a card with no picture" rv2.mp4 2
    echo "a revealed picture grew from 82% and faded in over the seconds asked, centred, and a card with no picture refused reveal"
    }
    fin_s53a() {
    local rate
    for rate in 1 2; do
        ff -f lavfi -i "color=white:s=200x100:r=$rate:d=2" \
            -vf "drawbox=color=red:t=fill:enable='gte(t,1/$rate)'" "$ft/slow.gif"
        printf 'card 2.5 slow.gif reveal 0.9 background #000000\n' | ed_ok slow.mp4
        assert_colour "reveal on a $rate fps GIF at 0.2 s" \
            "$ft/out/slow.mp4" 2 .5 .5 56 56 56 20
        assert_colour "looped $rate fps GIF returns to white at 2.2 s" \
            "$ft/out/slow.mp4" 22 .5 .5 255 255 255 12
    done
    echo "1 and 2 fps GIFs faded in on film frames and looped at their own speed"
    }
    # DEMO-0183: a clip in a window. `px bbox` is the box of what differs
    # from the background; the room at 320x240 is 296x216 at (12, 12).
    bbox_near() {  # what file idx colour x0 y0 x1 y1 tol
        local what=$1 tol=$9 got edge want
        got=$(px bbox "$2" "$3" "$4")
        # shellcheck disable=SC2086  # its numbers are meant as separate words
        set -- $got "$5" "$6" "$7" "$8"
        for edge in left top right bottom; do
            want=$5
            assert_near "$what: the box's $edge edge ($got)" "$want" "$1" "$tol"
            shift
        done
    }
    fin_s54() {
    # DEMO-0183 INV-1: window 50 of the room is a 148x108 box, and A (4:3)
    # fills its height: 144x108 at (88, 66).
    printf 'clip A.mp4 window 50\n' | ed_ok wn1.mp4
    bbox_near "A in window 50" "$ft/out/wn1.mp4" 5 '#101418' 0.275 0.275 0.725 0.725 0.01
    # A windowed scene keeps every frame of its clip. ffmpeg 6.1.1 once lost
    # the last one where the window's overlay ended with the clip.
    assert_eq "A in window 50: all 60 frames" 60 "$(v_frames "$ft/out/wn1.mp4")"
    # INV-2: W is 640x240, so it fills the box's width, 148x55.5, rounded down
    # to 148x54 at (86, 93). Without a window it is still refused (the join
    # step "join A with W.mp4, a different shape").
    printf 'clip W.mp4 window 50\n' | ed_ok wn2.mp4
    bbox_near "W in window 50" "$ft/out/wn2.mp4" 5 '#101418' 0.269 0.388 0.731 0.613 0.02
    echo "a window took its share of the room, centred, and a clip of another shape was fitted into it"
    }
    fin_s55() {
    # DEMO-0183 INV-3 and INV-4. G is flat #808080; at 640x480 window 100 is
    # 576x432 at (32, 24), its radius about 9 px, its shadow's sigma about 11
    # and its drop about 5.
    printf 'clip G.mp4 window 100\n' > "$ft/wn3.txt"
    run edit wn3.txt -o "$ft/out/wn3.mp4" -s 640x480 -r 10
    expect_ok "edit: G in window 100 at 640x480"
    assert_colour "window: the box's top-left corner is background" \
        "$ft/out/wn3.mp4" 5 0.05 0.05 16 20 24 10
    assert_colour "window: the middle of its top edge is the clip" \
        "$ft/out/wn3.mp4" 5 0.5 "$(awk 'BEGIN { print 27 / 480 }')" 128 128 128 10
    printf 'clip G.mp4 window 100 background #c0c0c0\n' > "$ft/wn4.txt"
    run edit wn4.txt -o "$ft/out/wn4.mp4" -s 640x480 -r 10
    expect_ok "edit: G in window 100 on #c0c0c0"
    lum() { px px "$ft/out/wn4.mp4" 5 "$1" "$2" | awk '{ print $1 }'; }
    corner=$(lum 0.01 0.01)
    above=$(lum 0.5 "$(awk 'BEGIN { print 20 / 480 }')")
    below=$(lum 0.5 "$(awk 'BEGIN { print 460 / 480 }')")
    past=$(lum 0.5 "$(awk 'BEGIN { print 468 / 480 }')")
    assert_cmp "window: 4 px below it ($below) is darker than 4 px above ($above)" \
        "$below" "<=" "$above - 20"
    assert_cmp "window: 12 px below it ($past) is darker than the corner ($corner)" \
        "$past" "<=" "$corner - 15"
    echo "a window's corners were rounded and it cast a blurred shadow below it"
    }
    fin_s56() {
    # DEMO-0183 INV-5.
    n=0
    while IFS= read -r words; do
        n=$((n + 1))
        printf 'clip A.mp4 %s\n' "$words" > "$ft/wb$n.txt"
        : > "$ft/log/ffmpeg.calls"
        FIN_PATH="$ft/shim:$PATH" run edit "wb$n.txt" -o "$ft/out/wb$n.mp4"
        refused_naming_line "edit refuses clip A.mp4 $words" "wb$n.mp4" 1
        assert_eq "edit refuses ($words): no encode started" 0 \
            "$(grep -cw 'libx264' "$ft/log/ffmpeg.calls" || true)"
    done <<'CASES'
window 10
window 101
window big
window 50 background ""
window 50 background red
window 50 background #ff0000,
window 50 background #ff0000,red
window 50 background #000001,#000002,#000003,#000004,#000005,#000006,#000007,#000008,#000009
background #202830
CASES
    echo "$n bad window and clip background words were each refused before any encode"
    }
    fin_s58() {
    # DEMO-0178. Two reds make a flat red gradient, so what is left is the
    # darkening to 38% (97) and the vignette, darker at the corner.
    printf 'card 3 background #ff0000,#ff0000\n' | ed_ok gr1.mp4
    assert_colour "gradient card: the middle is red at 38%" "$ft/out/gr1.mp4" 5 0.5 0.5 97 0 0 6
    assert_colour "gradient card: the corner is darkened by the vignette" \
        "$ft/out/gr1.mp4" 5 0.02 0.02 10 0 0 8
    printf 'clip A.mp4 window 50 background #ff0000,#ff0000\n' | ed_ok gr2.mp4
    assert_colour "gradient behind a window: above it is red at 38%, less the vignette" \
        "$ft/out/gr2.mp4" 5 0.5 0.03 56 0 0 8
    # Red to blue moves, and moves as far in a second whatever the rate.
    printf 'card 3 background #ff0000,#0000ff\n' > "$ft/gr3.txt"
    for r in 10 30; do
        run edit gr3.txt -o "$ft/out/gr3-$r.mp4" -s 320x240 -r "$r"
        expect_ok "edit: a red-to-blue gradient card at $r a second"
    done
    assert_cmp "gradient: frames 0 and 29 differ ($(px diff "$ft/out/gr3-10.mp4" 0 "$ft/out/gr3-10.mp4" 29))" \
        "$(px diff "$ft/out/gr3-10.mp4" 0 "$ft/out/gr3-10.mp4" 29)" ">=" 3
    assert_cmp "gradient: 2.5 s in is the same picture at 10 and 30 a second" \
        "$(px diff "$ft/out/gr3-10.mp4" 25 "$ft/out/gr3-30.mp4" 75)" "<=" 1.5
    run edit gr3.txt -o "$ft/out/gr3-again.mp4" -s 320x240 -r 10
    expect_ok "edit: the same gradient card again"
    assert_cmp "gradient: the same script makes the same picture" \
        "$(px diff "$ft/out/gr3-10.mp4" 15 "$ft/out/gr3-again.mp4" 15)" "<=" 0.5
    echo "a gradient was darkened with a vignette, behind a card and a window, and moved at one speed whatever the rate"
    }
    fin_s57() {
    # DEMO-0183 INV-6, partial: a windowed scene and a crossfade, 6 + 4 - 0.5.
    # The limit is virtual memory; this film's resident peak is near 120 MB.
    printf 'clip A.mp4 window 80\nclip B.mp4 crossfade 0.5\n' > "$ft/wn5.txt"
    rc=0
    ( ulimit -v 3000000; cd "$ft" && four_cores "$DR" edit wn5.txt -o "$ft/out/wn5.mp4" ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_ok "a windowed clip then a crossfade, inside 3 GB"
    assert_len "a windowed clip then a crossfade (6 + 4 - 0.5)" "$ft/out/wn5.mp4" 95 10
    echo "a windowed scene ended where the plan says, before a crossfade"
    }
    fin_s59() {
    # DEMO-0184. push 20 grows window 50's 144x108 box (fin_s54) to 172x128
    # about its middle, (160, 120), steadily: half way at frame 30 of 60.
    printf 'clip A.mp4 window 50 push 20\n' | ed_ok ps1.mp4
    bbox_near "push 20, first frame" "$ft/out/ps1.mp4" 0 '#101418' 0.275 0.275 0.725 0.725 0.01
    bbox_near "push 20, frame 30" "$ft/out/ps1.mp4" 30 '#101418' 0.253 0.25 0.747 0.75 0.01
    bbox_near "push 20, last frame" "$ft/out/ps1.mp4" 59 '#101418' 0.231 0.233 0.769 0.767 0.01
    # H is white on its left half and black on its right. Zooming 2 on its
    # right edge's middle leaves 1 - z/2 of the window white; the window is
    # 288x216 at (16, 12), so the white's right edge is 0.05 + 0.9 (1 - z/2).
    # z follows smoothstep between 1 and 3 s: 1.156 at 1.5 s (a steady zoom
    # would be 1.25, and an edge at 0.388), 1.5 at 2 s, 2 from 3 s on.
    ff -f lavfi -i "color=c=white:s=320x240:r=10:d=4,drawbox=x=160:y=0:w=160:h=240:c=black:t=fill" \
        "${x264[@]}" "$ft/H.mp4"
    printf 'clip H.mp4 window 100\n  zoom 2 x 100 y 50 from 1 to 3\n' | ed_ok zm1.mp4
    edge() { px find "$ft/out/zm1.mp4" "$1" light:200 | awk '{ print ($1 ? $4 : 0) }'; }
    assert_near "zoom: before it starts, half the window is white" 0.5 "$(edge 5)" 0.01
    assert_near "zoom: at 1.5 s, eased in" 0.431 "$(edge 15)" 0.015
    assert_near "zoom: at 2 s, half way" 0.275 "$(edge 20)" 0.015
    assert_eq "zoom: at 3 s it has reached the black half" 0 "$(edge 30)"
    assert_eq "zoom: and it stays there" 0 "$(edge 39)"
    echo "a push grew the window steadily about its middle, and a zoom eased in on its point and stayed"
    }
    fin_s60() {
    n=0
    while IFS='|' read -r line script; do
        n=$((n + 1))
        printf '%b\n' "$script" > "$ft/zb$n.txt"
        : > "$ft/log/ffmpeg.calls"
        FIN_PATH="$ft/shim:$PATH" run edit "zb$n.txt" -o "$ft/out/zb$n.mp4"
        refused_naming_line "edit refuses: $script" "zb$n.mp4" "$line"
        assert_eq "edit refuses ($script): no encode started" 0 \
            "$(grep -cw 'libx264' "$ft/log/ffmpeg.calls" || true)"
    done <<'CASES'
1|clip A.mp4 push 5
1|clip A.mp4 window 50 push 25
1|clip A.mp4 window 90 push 20
2|clip A.mp4 window 50\n  zoom 5
2|clip A.mp4 window 50\n  zoom 1
2|clip A.mp4 window 50\n  zoom
2|clip A.mp4 window 50\n  zoom 2 x 120
2|clip A.mp4 window 50\n  zoom 2 from 3 to 2
2|clip A.mp4 window 50\n  zoom 2 to 9
3|clip A.mp4 window 50\n  zoom 2\n  zoom 3
2|card 2\n  zoom 2
2|clip A.mp4 window 50\n  zoom 2 speed 2
CASES
    # DEMO-0542. A factor and a percentage are refused as what they are, not as seconds.
    local words
    while IFS='|' read -r script words; do
        printf '%b\n' "$script" > "$ft/s.txt"
        run edit s.txt -o "$ft/out/x.mp4"
        expect_refused "edit: $script" "$words"
    done <<'CASES'
clip A.mp4 speed -1|speed is between 0.25 and 4, not -1
clip A.mp4 speed fast|speed takes a number, not 'fast'
clip A.mp4 window 50 push -5|push is how much the window grows, in percent, from 0 to 20, not -5
clip A.mp4 window 50 push far|push takes a number, not 'far'
CASES
    echo "$n bad push and zoom lines were each refused, naming the line, before any encode"
    }
    fin_s61() {
    # DEMO-0153 INV-1 and INV-2, at 640x480 on #101418: size 10 is 48 px.
    ed640 st1.mp4 < <(printf 'card 2\n  text "Heading" colour #FFFFFF size 10\n  text "Second" colour #FF4040 size 6 from 0.5\n')
    expect_ok "edit: two texts on screen together"
    read -r _ _ wt _ wb <<<"$(px find "$ft/out/st1.mp4" 10 '#FFFFFF:40')"
    read -r _ _ rt _ rb <<<"$(px find "$ft/out/st1.mp4" 10 '#FF4040:60')"
    assert_cmp "stack: Heading ($wt to $wb) ends above Second ($rt to $rb)" "$wb" "<=" "$rt"
    assert_near "stack: centred at the middle" 0.5 "$(awk "BEGIN { print ($wt + $rb) / 2 }")" 0.03
    read -r _ x0 y0 x1 y1 <<<"$(px find "$ft/out/st1.mp4" 2 '#FFFFFF:40')"
    read -r _ X0 Y0 X1 Y1 <<<"$(px find "$ft/out/st1.mp4" 10 '#FFFFFF:40')"
    for e in "x0 $x0 $X0" "y0 $y0 $Y0" "x1 $x1 $X1" "y1 $y1 $Y1"; do
        # shellcheck disable=SC2086  # each case is several words
        set -- $e
        assert_near "stack: Heading's $1 stays put when Second arrives" "$3" "$2" 0.003
    done
    echo "texts on screen together were stacked in the script's order, centred, and stayed put"
    }
    fin_s62() {
    # DEMO-0153 INV-4.
    printf 'card 2\n  text "Top" at top\n  text "Bottom" at bottom\n' | ed_ok st2.mp4
    assert_cmp "texts at two places: text in the top fifth" \
        "$(n_of "$ft/out/st2.mp4" 10 light:40 0 0 1 .2)" ">" 0
    assert_cmp "texts at two places: text in the bottom fifth" \
        "$(n_of "$ft/out/st2.mp4" 10 light:40 0 .8 1 1)" ">" 0
    echo "a text at the top and one at the bottom showed together"
    }
    fin_s63() {
    # DEMO-0153 INV-5. The rise is 24 px; at frame 2 it is 24 x 0.8^3, about
    # 12 px, low (a steady rise would be 19), and faint.
    ed640 sl1.mp4 < <(printf 'card 2\n  text "Rise" size 10 slide-in 1\n')
    expect_ok "edit: a sliding text"
    t2=$(px find "$ft/out/sl1.mp4" 2 light:40 | awk '{ print $3 * 480 }')
    t15=$(px find "$ft/out/sl1.mp4" 15 light:40 | awk '{ print $3 * 480 }')
    assert_cmp "slide-in: 9 to 15 px low at frame 2 ($t2 against $t15)" \
        "$t2 - $t15 >= 9 && $t2 - $t15" "<=" 15
    assert_cmp "slide-in: faint at frame 2" "$(px minmax "$ft/out/sl1.mp4" 2 full | awk '{ print $2 }')" "<" 120
    assert_cmp "slide-in: whole at frame 15" "$(px minmax "$ft/out/sl1.mp4" 15 full | awk '{ print $2 }')" ">" 200
    echo "a sliding text rose into place, easing out, as it faded in"
    }
    fin_s64() {
    # DEMO-0153 INV-6.
    n=0
    while IFS='|' read -r line size script; do
        n=$((n + 1))
        printf '%b\n' "$script" > "$ft/sb$n.txt"
        run edit "sb$n.txt" -o "$ft/out/sb$n.mp4" -s "$size" -r 10
        refused_naming_line "edit refuses: $script" "sb$n.mp4" "$line"
    done <<'CASES'
2|640x480|card 2\n  text "x" slide-in 1 fade-in 1
2|640x480|card 2\n  text "x" slide-in 1.5 fade-out 1
4|320x240|card 2\n  text "A" size 30\n  text "B" size 30\n  text "C" size 30\n  text "D" size 30
3|320x240|clip A.mp4\n  text "a" band off\n  text "b"
CASES
    echo "$n bad stacks and slide-ins were refused, naming the line"
    printf 'clip A.mp4\n  text "A" size 50\n' | ed too-tall.mp4
    expect_refused "a single banded text too tall for the frame" "its band is too tall"
    assert_absent "a single banded text too tall for the frame" "$ft/out/too-tall.mp4"
    }
    fin_s65() {
    # DEMO-0153 INV-8.
    printf 'card 2 sq.png\n  text "A" at top size 8\n  text "B" at top size 6\n' | ed_ok st3.mp4
    read -r _ _ _ _ wb <<<"$(px find "$ft/out/st3.mp4" 10 '#FFFFFF:40' 0 0 1 .5)"
    read -r _ _ gt _ _ <<<"$(px find "$ft/out/st3.mp4" 10 '#00C000:60')"
    assert_cmp "a card's picture ($gt) starts below its stack at the top ($wb)" "$gt" ">=" "$wb"
    echo "a card's picture was fitted below a stack of two lines"
    }
    fin_s80() {
    # DEMO-0094. Text the renderer could not draw as asked: drawtext breaks a line
    # on four characters, the strip that measures a line was narrower than a wide
    # frame's room, and a path with a quote in it broke the filter graph.
    run card -d 1 -s 320x240 --text Hi --text-size 5 -o "$ft/out/ok.mp4"
    expect_ok "control: a card with a text size"
    run card -d 1 -s 320x240 --text Hi --text-size 0 -o "$ft/out/zero.mp4"
    expect_refused "card --text-size 0" "between 0 and 50"
    local wide c
    wide=$(python3 -c 'print("WMWM " * 150, end="")')
    run card -d 1 -s 1920x1080 --text "${wide:0:20}" --text-size 1 -o "$ft/out/ok.mp4"
    expect_ok "control: a short line at a small size"
    run card -d 1 -s 1920x1080 --text "$wide" --text-size 1 -o "$ft/out/wide.mp4"
    expect_refused "a line wider than a wide frame, at a small size" "pixels wide"
    run caption A.mp4 --text "one two" --to 0.5 -o "$ft/out/ok.mp4"
    expect_ok "control: one line of text"
    for c in '\n' '\r' '\f' '\v'; do
        run caption A.mp4 --text "$(printf 'one%btwo' "$c")" --to 0.5 -o "$ft/out/two.mp4"
        expect_refused "a text with $c in it" "more than one line"
        run thumbnail A.mp4 -t 0.1 --text "$(printf 'one%btwo' "$c")" -o "$ft/out/two.jpg"
        expect_refused "a title with $c in it" "more than one line"
    done
    mkdir -m 700 "$ft/it's"
    XDG_RUNTIME_DIR="$ft/it's" run caption A.mp4 --text "one two" --to 0.5 -o "$ft/out/quote.mp4"
    expect_refused "text with a quote in the state directory's path" "ffmpeg's filters cannot carry"
    echo "a text's size, width and single line are held to, and a path it cannot use is named"
    }
    fin_s81() {
    # DEMO-0094. Without exact=1, crop rounds an odd corner down to the chroma grid
    # on yuv420p, so sheet --region showed a pixel more on the left than was asked.
    ffmpeg -nostdin -v error -f lavfi -i color=black:s=320x240:r=10:d=1 \
        -vf drawbox=x=11:y=11:w=300:h=200:color=white:t=fill \
        -c:v libx264 -qp 0 -pix_fmt yuv420p -y "$ft/box.mp4"
    run sheet box.mp4 --at 0.1 --width 100 --region 11,11,100,100 -o "$ft/out/box.png"
    expect_ok "sheet --region on an odd corner"
    local corner
    corner=$(ffmpeg -nostdin -v error -i "$ft/out/box.png" -vf crop=1:1:0:10,format=gray \
        -f rawvideo - | od -An -tu1 | tr -d ' ')
    [ "${corner:-0}" -gt 200 ] || fail "sheet --region 11,...: its first column is $corner, not the white at x=11"
    echo "sheet cuts the rectangle asked for, on an odd corner too"
    }
    fin_s82() {
    # DEMO-0094. volumedetect reads silence as -91 dB, not as infinity, so a silent
    # music file passed the refusal written for it.
    ffmpeg -nostdin -v error -f lavfi -i anullsrc=d=2:r=48000 -c:a pcm_s16le -y "$ft/silent.wav"
    run trim A.mp4 --to 1 --music silent.wav -o "$ft/out/silent.mp4"
    expect_refused "music with no sound in it" "silent all through"
    assert_absent "silent music leaves nothing" "$ft/out/silent.mp4"
    # A script's music line is refused the same way, naming its line.
    printf 'clip A.mp4 to 1\nmusic silent.wav\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/silent.mp4"
    expect_refused "a script's music with no sound in it" "line 2: silent.wav is silent all through."
    assert_absent "a script's silent music leaves nothing" "$ft/out/silent.mp4"
    echo "music that is silent all through is refused"
    }
    fin_s83() {
    # DEMO-0094. A film is for publishing, and a clip's or a music file's tags and
    # chapters are not what its maker chose to publish.
    printf ';FFMETADATA1\ntitle=PRIVATE-TAG\nlocation=PRIVATE-TAG\n[CHAPTER]\nTIMEBASE=1/1\nSTART=0\nEND=1\ntitle=PRIVATE-TAG\n' \
        > "$ft/tags.txt"
    ffmpeg -nostdin -v error -i "$ft/A.mp4" -i "$ft/tags.txt" -map 0 -map_metadata 1 -map_chapters 1 \
        -c copy -y "$ft/T.mp4"
    ffmpeg -nostdin -v error -f lavfi -i sine=d=2 -i "$ft/tags.txt" -map 0 -map_metadata 1 \
        -c:a aac -y "$ft/M.m4a"
    # Whether a file holds the tag. Read whole first: piped into grep -q, a
    # broken pipe under pipefail could turn "tagged" into "not tagged". A file
    # ffprobe cannot read fails, rather than counting as untagged.
    tagged() {
        local said
        said=$(ffprobe -v error -show_entries format_tags:stream_tags:chapters \
                   -of default=nw=1 "$1") || fail "ffprobe could not read $1"
        grep -q PRIVATE-TAG <<<"$said"
    }
    tagged "$ft/T.mp4" || fail "control: the test clip holds no tags"
    local i film
    printf 'clip T.mp4 from 0 to 1\n' > "$ft/one.txt"
    : > "$ft/many.txt"
    # Four scenes make two pieces (PIECE_SCENES), so a piece's ffmpeg is read too.
    for i in 1 2 3 4; do printf 'clip T.mp4 from 0 to 0.2\n' >> "$ft/many.txt"; done
    ffmpeg -nostdin -v error -i "$ft/T.mp4" -map 0:v -c copy -y "$ft/V.mp4"
    tagged "$ft/V.mp4" || fail "control: the test clip with no sound holds no tags"
    tagged "$ft/M.m4a" || fail "control: the test music holds no tags"
    run trim T.mp4 --to 1 -o "$ft/out/trim.mp4"; expect_ok "trim of a tagged clip"
    run trim V.mp4 --to 1 -o "$ft/out/silent.mp4"; expect_ok "trim of a tagged clip with no sound"
    run caption T.mp4 --text Hi --to 1 -o "$ft/out/caption.mp4"; expect_ok "caption of a tagged clip"
    run edit one.txt -o "$ft/out/one.mp4"; expect_ok "a film of one tagged scene"
    run edit many.txt -o "$ft/out/many.mp4"; expect_ok "a film of tagged scenes, in pieces"
    run trim T.mp4 --to 1 --music M.m4a -o "$ft/out/music.mp4"; expect_ok "a tagged clip under tagged music"
    for film in trim silent caption one many music; do
        ! tagged "$ft/out/$film.mp4" || fail "$film: a source's tags or chapters reached the film"
    done
    echo "no source's tags or chapters reach a film"
    }
    fin_s84() {
    # DEMO-0094. Started with stderr closed, Python's sys.stderr is None, and the
    # first note ended a run that was going well.
    local out
    rc=0
    out=$(cd "$ft" && "$DR" trim A.mp4 --to 0.5 -o "$ft/out/closed.mp4" 2>&-) || rc=$?
    assert_eq "a run with stderr closed: its exit status" 0 "$rc"
    assert_eq "a run with stderr closed: stdout" "$ft/out/closed.mp4" "$out"
    [ -s "$ft/out/closed.mp4" ] || fail "a run with stderr closed wrote no file"
    # The refusal, read through a launcher that keeps stderr closed: a crash also
    # exits non-zero and prints nothing, and it is the regression this guards.
    cat > "$ft/closed.py" <<'CLOSEDPY'
import importlib.machinery, importlib.util, sys
said = open(sys.argv[1], "w", encoding="utf-8")
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[2])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
sys.argv = ["demoreel", *sys.argv[3:]]
try:
    d.main()
except SystemExit as exc:
    said.write(f"exit {exc.code}")
    said.close()
    raise
except BaseException as exc:  # noqa: BLE001 - this is what the check looks for
    said.write(f"crash {type(exc).__name__}: {exc}")
    said.close()
    raise
CLOSEDPY
    rc=0
    out=$(cd "$ft" && python3 closed.py "$ft/closed.said" "$DR" trim nothing.mp4 --to 0.5 \
              -o "$ft/out/none.mp4" 2>&-) || rc=$?
    [ "$rc" -ne 0 ] || fail "a refused run with stderr closed exited 0"
    [ -z "$out" ] || fail "a refused run with stderr closed printed '$out'"
    grep -q '^exit demoreel: .*there is no file' "$ft/closed.said" \
        || fail "a refused run with stderr closed did not end as a refusal: $(cat "$ft/closed.said")"
    echo "stderr closed changes nothing but who can read the notes"
    }
    fin_s85() {
    # DEMO-0094. A signal during the tidying up ended it there, and the working folder
    # stayed in RAM. The stand-in sends one just as that begins.
    cat > "$ft/held.py" <<'HELDPY'
import importlib.machinery, importlib.util, os, signal, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
real = d.shutil.rmtree
def rmtree(*args, **kwargs):
    with open("removed", "a", encoding="utf-8") as said:  # what was made, for the check
        said.write(f"{args[0]}\n")
    os.kill(os.getpid(), signal.SIGTERM)
    real(*args, **kwargs)
d.shutil.rmtree = rmtree
sys.argv = ["demoreel", *sys.argv[2:]]
d.main()
HELDPY
    local cmd
    for cmd in "card -d 1 -s 320x240 -o out/h1.mp4" "thumbnail A.mp4 -t 0.1 -o out/h2.jpg" \
               "sheet A.mp4 --at 0.1 -o out/h3.png"; do
        rc=0
        : > "$ft/removed"
        # shellcheck disable=SC2086  # each case is several words
        ( cd "$ft" && python3 held.py "$DR" $cmd ) >"$fo" 2>"$fe" || rc=$?
        assert_eq "$cmd, with a signal as it tidies up: its exit status" 0 "$rc"
        # Its folder was made where the check below looks, or the check proves nothing.
        grep -q "^$XDG_RUNTIME_DIR/" "$ft/removed" \
            || fail "$cmd: removed no folder under $XDG_RUNTIME_DIR: $(cat "$ft/removed")"
        [ -z "$(find "$XDG_RUNTIME_DIR" -mindepth 2 -maxdepth 2)" ] || {
            find "$XDG_RUNTIME_DIR" -mindepth 2 -maxdepth 2 >&2
            fail "$cmd: a signal as it tidied up left its folder"; }
        [ -z "$(find "$ft/out" -maxdepth 1 -name '.demoreel-*')" ] || fail "$cmd: it left a part"
    done
    echo "a signal during the tidying up does not stop it"
    }
    fin_s86() {
    # DEMO-0094. The state directory is private from the moment it exists: made at the
    # umask's mode and tightened after, others could plant files in the gap.
    mkdir -m 700 "$ft/fresh"
    ( umask 0; XDG_RUNTIME_DIR="$ft/fresh" python3 - "$DR" <<'MODEPY'
import importlib.machinery, importlib.util, os, pathlib, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
real = pathlib.Path.chmod
seen = []
def chmod(self, mode, **kwargs):
    seen.append(os.lstat(self).st_mode & 0o777)
    real(self, mode, **kwargs)
pathlib.Path.chmod = chmod
d.state_dir()
if seen != [0o700]:
    sys.exit(f"the state directory was made with mode {[oct(m) for m in seen]}, not 0o700")
MODEPY
    ) || fail "the state directory was open before it was tightened"
    echo "the state directory is never open, whatever the umask"
    }
    # DEMO-0285. Five flat colours, 320x240 at 10 a second for 10 s, for a split.
    split_colours() {
        local n=0 c
        for c in C00000 00C000 0000C0 C0C000 00C0C0; do
            n=$((n + 1))
            ff -f lavfi -i "color=0x$c:s=320x240:r=10:d=10" "${x264[@]}" "$ft/C$n.mp4"
        done
    }
    # The pixel at x y of a 320x240 film, as `px find` reads it: is it within 60 of
    # that colour? A sixth word of 0 says it must not be.
    split_spot() {  # what file frame x y #RRGGBB [0]
        local box
        box=$(awk -v x="$4" -v y="$5" 'BEGIN { printf "%.6f %.6f %.6f %.6f",
              (x + .5) / 320, (y + .5) / 240, (x + 1.5) / 320, (y + 1.5) / 240 }')
        # shellcheck disable=SC2086  # the box is four words
        assert_eq "$1" "${7:-1}" "$(n_of "$2" "$3" "$6:60" $box)"
    }
    # How many of column x's pixels match, on a 320x240 film. `px` reads a 5-pixel
    # block, and a border is narrower than that.
    split_column() {  # file frame spec x
        local box
        box=$(awk -v x="$4" 'BEGIN { printf "%.6f 0 %.6f 1", (x + .5) / 320, (x + 1.5) / 320 }')
        # shellcheck disable=SC2086  # the box is four words
        n_of "$1" "$2" "$3" $box
    }
    # Two slices of one film show the same brightness at this frame.
    split_agree() {  # what file frame
        local left right
        left=$(px px "$2" "$3" .25 .5 | awk '{ print $1 }')
        right=$(px px "$2" "$3" .75 .5 | awk '{ print $1 }')
        assert_near "$1" "$left" "$right" 6
    }
    fin_s87() {
    # DEMO-0285 INV-1. J.mp4 is R.mp4 with uneven timestamps, and the same rate, count
    # and length. Paired by time, as PTS-STARTPTS pairs them, frames 5, 15 and 25
    # differ by 9 or more.
    local f
    ff -f lavfi -i 'color=black:s=320x240:r=10:d=3,geq=lum=10+8*N:cb=128:cr=128' \
        "${x264[@]}" -bf 0 "$ft/R.mp4"
    ff -i "$ft/R.mp4" -c copy -bsf:v "setts=ts='PTS+mod(N,2)*lt(N,29)*0.06/TB'" "$ft/J.mp4"
    assert_eq "the fixture with uneven timestamps keeps its rate, count and length" \
        '10/1,30
3.000000' "$(ffprobe -v error -select_streams v:0 -show_entries stream=avg_frame_rate,nb_frames:format=duration \
        -of csv=p=0 "$ft/J.mp4")"
    printf 'split\n  slice R.mp4\n  slice J.mp4\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/fr.mp4"; expect_ok "a split of uneven timestamps"
    for f in 5 15 25; do
        split_agree "slices agree at frame $f" "$ft/out/fr.mp4" "$f"
    done
    run edit s.txt -o "$ft/out/fr7.mp4" -r 7; expect_ok "a split at another rate"
    for f in 3 15; do
        split_agree "slices agree at frame $f at 7 a second" "$ft/out/fr7.mp4" "$f"
    done
    # Two time bases: without settb, files of 1/15360 and 1/90000 pair their last
    # frame wrongly. Alternate frames, so a frame off is as far off as can be.
    for f in 15360 90000; do
        ff -f lavfi -i 'color=black:s=320x240:r=70:d=1,geq=lum=if(mod(N\,2)\,200\,40):cb=128:cr=128' \
            "${x264[@]}" -video_track_timescale "$f" "$ft/T$f.mp4"
    done
    printf 'split\n  slice T15360.mp4\n  slice T90000.mp4\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/tb.mp4"; expect_ok "a split of two time bases"
    split_agree "slices of two time bases agree at the last frame" "$ft/out/tb.mp4" 69
    # Two rates a little apart: one seek time for both starts them a frame apart.
    for f in 10 10.009; do
        ff -f lavfi -i "color=black:s=160x120:r=$f,geq=lum=10+8*mod(N\\,30):cb=128:cr=128" \
            "${x264[@]}" -frames:v 1000 "$ft/L$f.mp4"
    done
    printf 'split from 91\n  slice L10.mp4\n  slice L10.009.mp4\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/ls.mp4"; expect_ok "a split of rates a little apart, from 91"
    split_agree "slices of rates a little apart agree at the first frame" "$ft/out/ls.mp4" 0
    echo "a split showed frame N of each slice in frame N of the film"
    }
    fin_s88() {
    # DEMO-0285 INV-2. Each fixture differs from P.mp4 in one property.
    local n=0 name words
    ff -f lavfi -i 'testsrc2=s=320x240:r=10' "${x264[@]}" -frames:v 100 "$ft/P.mp4"
    ff -f lavfi -i 'testsrc2=s=640x480:r=10' "${x264[@]}" -frames:v 100 "$ft/big.mp4"
    ff -f lavfi -i 'testsrc2=s=320x240:r=20' "${x264[@]}" -frames:v 100 "$ft/fast.mp4"
    ff -f lavfi -i 'testsrc2=s=320x240:r=10' "${x264[@]}" -frames:v 99 "$ft/less.mp4"
    ff -i "$ft/P.mp4" -c copy "$ft/P.mkv"
    ff -i "$ft/less.mp4" -c copy "$ft/less.mkv"
    while IFS='|' read -r first name words; do
        n=$((n + 1))
        printf 'split\n  slice %s\n  slice %s\n' "$first" "$name" > "$ft/s.txt"
        : > "$ft/log/ffmpeg.calls"
        FIN_PATH="$ft/shim:$PATH" run edit s.txt -o "$ft/out/d$n.mp4"
        refused_naming_line "a slice differing: $name" "d$n.mp4" 3
        grep -qF "$words" "$fe" || fail "a slice differing: $name: expected: $words"
        grep -qF "$first" "$fe" || fail "a slice differing: $name: the message should name $first"
        grep -qF "$name" "$fe" || fail "a slice differing: $name: the message should name it"
        assert_eq "a slice differing ($name): no encode started" 0 \
            "$(grep -cw 'libx264' "$ft/log/ffmpeg.calls" || true)"
    done <<'CASES'
P.mp4|big.mp4|all one size
P.mp4|fast.mp4|all play at one rate
P.mp4|less.mp4|all hold the same
P.mkv|less.mkv|all last the same
CASES
    printf 'split\n  slice P.mkv\n  slice P.mkv\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/same.mp4"; expect_ok "two slices whose index has no count, of one length"
    echo "a slice differing in size, rate or frame count was refused, naming both files"
    }
    fin_s89() {
    # DEMO-0285 INV-3. Q.mp4 is four stripes across 640: red, green, blue, white.
    local q=$ft/out/q.mp4
    ff -f lavfi -i 'color=0xFF0000:s=640x480:r=10:d=2,drawbox=x=160:y=0:w=160:h=480:color=0x00FF00:t=fill,drawbox=x=320:y=0:w=160:h=480:color=0x0000FF:t=fill,drawbox=x=480:y=0:w=160:h=480:color=0xFFFFFF:t=fill' \
        "${x264[@]}" "$ft/Q.mp4"
    printf 'split show 2\n  slice Q.mp4\n  slice Q.mp4 centre 75\n' > "$ft/s.txt"
    run edit s.txt -o "$q" -s 320x240; expect_ok "a slice centred by default and one at 75"
    split_spot "the middle half: green first" "$q" 5 40 120 '#00FF00'
    split_spot "the middle half: then blue" "$q" 5 120 120 '#0000FF'
    split_spot "centre 75: blue first" "$q" 5 200 120 '#0000FF'
    split_spot "centre 75: then white" "$q" 5 280 120 '#FFFFFF'
    printf 'split show 2\n  slice Q.mp4 centre 0\n  slice Q.mp4 centre 100\n' > "$ft/s.txt"
    run edit s.txt -o "$q" -s 320x240; expect_ok "slices centred past each edge"
    split_spot "centre 0 is held at the edge: red first" "$q" 5 40 120 '#FF0000'
    split_spot "centre 0 is held at the edge: then green" "$q" 5 120 120 '#00FF00'
    split_spot "centre 100 is held at the edge: blue first" "$q" 5 200 120 '#0000FF'
    split_spot "centre 100 is held at the edge: then white" "$q" 5 280 120 '#FFFFFF'
    echo "each slice showed the part its centre names, in the file's pixels"
    }
    fin_s90() {
    # DEMO-0285 INV-4 and INV-5. slice_w is 108 and the end pan 216.
    local r=$ft/out/row.mp4 x
    split_colours
    printf 'split show 3\n  slice C1.mp4\n  slice C2.mp4\n  slice C3.mp4\n  slice C4.mp4\n  slice C5.mp4\n  slide 3 at 2 over 2\n' > "$ft/s.txt"
    run edit s.txt -o "$r"; expect_ok "a split that slides"
    split_spot "still before the slide: the first slice" "$r" 19 54 120 '#C00000'
    split_spot "still before the slide: the third slice" "$r" 19 270 120 '#0000C0'
    # A quarter through, eased to 0.156: the pan is 32, and a linear one 54.
    split_spot "eased a quarter through: x=60 is still the first slice" "$r" 25 60 120 '#C00000'
    split_spot "half way: the second slice" "$r" 30 54 120 '#00C000'
    split_spot "stopped: the third slice first" "$r" 41 54 120 '#0000C0'
    split_spot "stopped: the fourth slice" "$r" 41 162 120 '#C0C000'
    split_spot "stopped: the fifth slice" "$r" 41 270 120 '#00C0C0'
    for x in 107 108; do
        assert_cmp "at rest, column $x of a border is white" \
            "$(split_column "$r" 19 '#FFFFFF:60' "$x")" ">" 230
        assert_cmp "moving, column $x of a border is white" \
            "$(split_column "$r" 30 '#FFFFFF:60' "$x")" ">" 230
    done
    for x in 106 109; do
        assert_cmp "at rest, column $x of a border is dark" \
            "$(split_column "$r" 19 'dark:60' "$x")" ">" 230
    done
    split_spot "at rest, no border on the left edge" "$r" 45 0 120 '#0000C0'
    split_spot "at rest, no border on the right edge" "$r" 45 319 120 '#00C0C0'
    # Half of the border after the last slice shown would be on screen, at x=319.
    printf 'split show 2\n  slice C1.mp4\n  slice C2.mp4\n  slice C3.mp4\n' > "$ft/s.txt"
    run edit s.txt -o "$r"; expect_ok "a split with a border just off the frame"
    for x in 318 319; do
        assert_eq "no white in column $x" 0 "$(split_column "$r" 5 '#FFFFFF:60' "$x")"
        assert_eq "no dark in column $x" 0 "$(split_column "$r" 5 'dark:60' "$x")"
    done
    echo "a split's row stayed still, slid eased, and stopped on a slice, with its borders"
    }
    fin_s91() {
    # DEMO-0285 INV-6. The label sits at about y=17 here, the middle of its box.
    local r=$ft/out/lab.mp4 xs
    split_colours
    printf 'split show 3\n  slice C1.mp4\n  slice C2.mp4\n  slice C3.mp4 label "X"\n  slice C4.mp4\n  slice C5.mp4\n  slide 3 at 2 over 2\n' > "$ft/s.txt"
    run edit s.txt -o "$r"; expect_ok "a slice with a label"
    split_spot "before the slide the label is on the third slice" "$r" 19 270 17 '#0000C0' 0
    split_spot "before the slide the first slice has none" "$r" 19 54 17 '#C00000'
    split_spot "after the slide the label has moved with its slice" "$r" 45 54 17 '#0000C0' 0
    split_spot "after the slide nothing is left where it was" "$r" 45 270 17 '#00C0C0'
    xs=XXXXXXXXXXXXXXXXXXXX
    printf 'split show 3\n  slice C1.mp4 label "%s"\n  slice C2.mp4\n  slice C3.mp4\n' "$xs" > "$ft/s.txt"
    : > "$ft/log/ffmpeg.calls"
    FIN_PATH="$ft/shim:$PATH" run edit s.txt -o "$ft/out/wide.mp4"
    refused_naming_line "a label too wide for its slice" wide.mp4 2
    assert_eq "a label too wide: no encode started" 0 \
        "$(grep -cw 'libx264' "$ft/log/ffmpeg.calls" || true)"
    printf 'split show 3\n  slice C1.mp4 label "%s" size 2\n  slice C2.mp4\n  slice C3.mp4\n' "$xs" > "$ft/s.txt"
    run edit s.txt -o "$ft/out/fits.mp4"; expect_ok "the same label, small enough to fit"
    echo "a label moved with its slice, and one too wide was refused"
    printf 'split to 0.1\n' > "$ft/edge.txt"
    printf '  slice A.mp4\n%.0s' {1..7} >> "$ft/edge.txt"
    printf '  slice A.mp4 label "M" size 9\n' >> "$ft/edge.txt"
    run edit edge.txt -s 196x148 -o "$ft/out/edge.mp4"
    expect_refused "the last slice loses 12 pixels at the frame edge" "its slice has room for 2"
    assert_absent "a label that would be clipped at rest" "$ft/out/edge.mp4"
    }
    fin_s91h() {
    # DEMO-0536. The flat grey clips leave only the boxes dark inside each slice.
    # Drawn twice: where drawtext has no boxw, the boxes are made another way.
    local film real left middle right bounds top bottom
    real=$(command -v ffmpeg)
    mkdir -p "$ft/noboxw"
    cat >"$ft/noboxw/ffmpeg" <<E
#!/bin/sh
case \$* in *filter=drawtext*) "$real" "\$@" | grep -v boxw ;; *) exec "$real" "\$@" ;; esac
E
    chmod +x "$ft/noboxw/ffmpeg"
    heights() {
        px find "$ft/out/$film.mp4" 5 dark:65 "$1" 0 "$2" .22 | awk '{ print $3, $5 }'
    }
    for film in label-height label-noboxw; do
        local PATH=$PATH
        [ "$film" = label-height ] || PATH=$ft/noboxw:$PATH
        ed640 "$film.mp4" <<'E'
split to 1
  slice G.mp4 label "HHHH" size 7
  slice G.mp4 label "gggg" size 7
  slice G.mp4 label "Hi" size 9
E
        expect_ok "a split with three different labels ($film)"
        left=$(heights .02 .31)
        middle=$(heights .36 .64)
        right=$(heights .69 .98)
        for bounds in "$left" "$middle" "$right"; do
            read -r top bottom <<<"$bounds"
            assert_cmp "a split label has a visible box, top and bottom ($film)" "$bottom - $top" '>' .04
        done
        assert_eq "first and second split label box edges ($film)" "$left" "$middle"
        assert_eq "first and third split label box edges ($film)" "$left" "$right"
    done
    echo "all three split label boxes had the same top and bottom edges, with drawtext's boxw and without"
    }
    fin_s92() {
    # DEMO-0285 INV-7. Times are the videos': from 1, so at 3 is 2 s into the film.
    local r=$ft/out/txt.mp4 near far a b w
    split_colours
    ff -f lavfi -i 'sine=frequency=440:duration=1' "$ft/tone.wav"
    cat > "$ft/s.txt" <<'SPLIT'
split show 3 from 1
  slice C1.mp4
  slice C2.mp4
  slice C3.mp4
  slice C4.mp4
  slice C5.mp4
  slide 3 at 2 over 2
  text "T" at top band off colour #FF00FF
  text "B"
  sound tone.wav at 3
SPLIT
    run edit s.txt -o "$r"; expect_ok "a split with a text and a sound"
    near=$(px find "$r" 10 '#FF00FF:60' 0 0 1 .2)
    far=$(px find "$r" 40 '#FF00FF:60' 0 0 1 .2)
    for w in 2 3 4 5; do
        a=$(printf '%s\n' "$near" | awk -v w="$w" '{ print $w }')
        b=$(printf '%s\n' "$far" | awk -v w="$w" '{ print $w }')
        assert_near "a text stays where it is while the row slides (word $w of its box)" "$a" "$b" 0.02
    done
    assert_cmp "a clip's band darkens the first slice" \
        "$(n_of "$r" 10 'dark:20' .168 .977 .172 .982)" ">" 0
    assert_cmp "a clip's band darkens the third slice" \
        "$(n_of "$r" 40 'dark:10' .168 .977 .172 .982)" ">" 0
    grep -qF 'sound tone.wav at 2.000' "$fe" \
        || fail "the plan should print the sound at 2.000: $(cat "$fe")"
    a=$(ffmpeg -nostdin -hide_banner -t 1.9 -i "$r" -map 0:a -af volumedetect -f null - 2>&1 \
        | sed -n 's/.*max_volume: \(.*\) dB/\1/p')
    assert_cmp "the film is silent up to the sound (max dB)" "$a" "<" -60
    b=$(ffmpeg -nostdin -hide_banner -ss 2.1 -t 0.5 -i "$r" -map 0:a -af volumedetect -f null - 2>&1 \
        | sed -n 's/.*max_volume: \(.*\) dB/\1/p')
    assert_cmp "the sound plays at its moment (max dB)" "$b" ">" -40
    echo "a split's text stayed, and its sound landed in the videos' own time"
    }
    fin_s93() {
    # DEMO-0285 INV-8, partial: the trim, the output's -t and hstack each bound the
    # others. Both splits share an ffmpeg, drawn whole over their crossfade.
    local secs
    split_colours
    cat > "$ft/s.txt" <<'SPLIT'
clip A.mp4
split to 3
  slice C1.mp4
  slice C2.mp4
  slice C3.mp4
split to 3 crossfade 0.5
  slice C4.mp4
  slice C5.mp4
clip B.mp4 crossfade 0.5
SPLIT
    rc=0
    ( ulimit -v 5250000; cd "$ft" && four_cores "$DR" edit s.txt -o "$ft/out/end.mp4" -s 320x240 -r 10 ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_ok "a film of cuts, crossfades and two splits, inside 5.25 GB"
    secs=$(sed -n 's/.*, \([0-9.]*\) seconds at 320x240.*/\1/p' "$fe")
    assert_eq "the film's frames are the plan's" \
        "$(awk -v s="$secs" 'BEGIN { printf "%d", s * 10 + .5 }')" "$(v_frames "$ft/out/end.mp4")"
    echo "split scenes ended where the plan says"
    }
    fin_s94() {
    # DEMO-0285 INV-9.
    local worst
    cat > "$ft/weigh.py" <<'WEIGHPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)


def starts(scenes):
    frames = [10] * len(scenes)
    firsts = list(range(0, 10 * len(scenes), 10))
    return [piece[0][0] for piece in d.film_pieces(scenes, frames, firsts, 10)]


def clip():
    return d.Scene("clip", "x")


five = d.Scene("split", "x")
five.slices = [d.Scene("slice", "x") for _ in range(5)]
print(starts([clip(), clip(), five, clip()]), starts([clip() for _ in range(8)]))
WEIGHPY
    assert_eq "a split's weight gives it a piece; eight clips are cut as before" \
        "[0, 2, 3] [0, 3, 6]" "$(python3 "$ft/weigh.py" "$DR")"
    cat > "$ft/onepiece.py" <<'ONEPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.PIECE_SCENES = 1000
sys.argv = ["demoreel", *sys.argv[2:]]
d.main()
ONEPY
    split_colours
    cat > "$ft/s.txt" <<'SPLIT'
clip A.mp4 to 1
clip B.mp4 to 1
split show 2 to 2
  slice C1.mp4
  slice C2.mp4
  slice C3.mp4
  slide 2 at 0.5 over 1
clip A.mp4 to 1 crossfade 0.3
SPLIT
    run edit s.txt -o "$ft/out/sp.mp4" -s 320x240 -r 10; expect_ok "a film with a split, in pieces"
    rc=0
    ( cd "$ft" && python3 onepiece.py "$DR" edit s.txt -o "$ft/out/sp-one.mp4" -s 320x240 -r 10 ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_ok "a film with a split, in one piece"
    assert_eq "a film with a split: frames in pieces and in one" \
        "$(v_frames "$ft/out/sp-one.mp4")" "$(v_frames "$ft/out/sp.mp4")"
    worst=$(ffmpeg -nostdin -v error -i "$ft/out/sp-one.mp4" -i "$ft/out/sp.mp4" \
        -lavfi "[0:v][1:v]psnr=stats_file=$ft/sp.psnr" -f null - \
        && awk '{ split($6, v, ":"); p = v[2] == "inf" ? 99 : v[2] + 0
                  if (NR == 1 || p < m) m = p } END { print m }' "$ft/sp.psnr")
    assert_cmp "a film with a split: its worst frame in pieces against one piece (PSNR dB)" "$worst" ">" 35
    echo "a split took its weight in the pieces, and pieces made the film one ffmpeg would"
    }
    fin_s95() {
    # DEMO-0285 INV-10. A trust boundary: a script names the files.
    local name want
    split_colours
    printf '#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXTINF:6,\n%s\n#EXT-X-ENDLIST\n' "$ft/A.mp4" > "$ft/list.m3u8"
    printf 'split\n  slice list.m3u8\n  slice A.mp4\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/l1.mp4"
    expect_refused "a playlist as the first slice" "does not follow one"
    printf 'split\n  slice A.mp4\n  slice list.m3u8\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/l2.mp4"
    expect_refused "a playlist as a later slice" "does not follow one"
    printf 'split\n  slice C1.mp4\n  slice C2.mp4\n  slice C3.mp4\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/C3.mp4"
    expect_refused "-o naming the third slice" "also a file this command reads"
    # As in fin_s76: odd.mp4 is longer than the short.mp4 a protocol would open.
    ff -i "$ft/A.mp4" -t 1 -c copy "$ft/short.mp4"
    ff -i "$ft/A.mp4" -t 1.5 -c copy "$ft/odd.mp4"
    want=$(v_frames "$ft/odd.mp4")
    [ "$want" != "$(v_frames "$ft/short.mp4")" ] || fail "control: odd.mp4 and short.mp4 have as many frames"
    for name in '12:30:05.mp4' '-report.mp4' 'concat:short.mp4|short.mp4'; do
        cp "$ft/odd.mp4" "$ft/$name"
        printf 'split\n  slice %q\n  slice %q\n' "$name" "$name" > "$ft/s.txt"
        run edit s.txt -o "$ft/out/nm.mp4"; expect_ok "a split of slices named $name"
        assert_eq "the split named $name is that file's frames" "$want" "$(v_frames "$ft/out/nm.mp4")"
    done
    echo "a slice was only ever read as a video, and -o could not be one"
    }
    fin_s96() {
    # DEMO-0285 INV-11.
    local n=0 line script nine
    split_colours
    nine=$(printf '\\n  slice C1.mp4%.0s' 1 2 3 4 5 6 7 8 9)
    while IFS='|' read -r line script; do
        n=$((n + 1))
        printf '%b\n' "${script/NINE/$nine}" > "$ft/sb$n.txt"
        : > "$ft/log/ffmpeg.calls"
        FIN_PATH="$ft/shim:$PATH" run edit "sb$n.txt" -o "$ft/out/sb$n.mp4"
        refused_naming_line "edit refuses: $script" "sb$n.mp4" "$line"
        assert_eq "edit refuses ($script): no encode started" 0 \
            "$(grep -cw 'libx264' "$ft/log/ffmpeg.calls" || true)"
    done <<'CASES'
1|split\n  slice C1.mp4
1|splitNINE
1|split show 0\n  slice C1.mp4\n  slice C2.mp4
1|split show 3\n  slice C1.mp4\n  slice C2.mp4
1|split show 1.5\n  slice C1.mp4\n  slice C2.mp4
2|split\n  slice C1.mp4 centre 101\n  slice C2.mp4
2|split\n  slice\n  slice C2.mp4
1|slice C1.mp4
1|slide 2 at 1
2|card 1\n  slice C1.mp4
2|card 1\n  slide 2 at 1
4|split show 1\n  slice C1.mp4\n  slice C2.mp4\n  slide 2
5|split show 2\n  slice C1.mp4\n  slice C2.mp4\n  slice C3.mp4\n  slide 3 at 1
4|split\n  slice C1.mp4\n  slice C2.mp4\n  slide x at 1
5|split show 1\n  slice C1.mp4\n  slice C2.mp4\n  slice C3.mp4\n  slide 1 at 1
6|split show 1\n  slice C1.mp4\n  slice C2.mp4\n  slice C3.mp4\n  slide 2 at 1 over 2\n  slide 3 at 2
6|split show 1\n  slice C1.mp4\n  slice C2.mp4\n  slice C3.mp4\n  slide 2 at 5\n  slide 3 at 2
4|split show 1\n  slice C1.mp4\n  slice C2.mp4\n  slide 2 at 9.5 over 1
1|split window 50\n  slice C1.mp4\n  slice C2.mp4
1|split speed 2\n  slice C1.mp4\n  slice C2.mp4
4|split\n  slice C1.mp4\n  slice C2.mp4\n  zoom 2
CASES
    echo "$n bad split lines were each refused, naming the line, before any encode"
    local digits
    digits=$(printf '%04500d' 0 | tr 0 9)
    printf 'split show %s\n  slice C1.mp4\n  slice C2.mp4\n' "$digits" > "$ft/large.txt"
    run edit large.txt -o "$ft/out/large.mp4"
    expect_refused "split with a 4500-digit show" "show is how many slices fill the frame"
    printf 'split show 1\n  slice C1.mp4\n  slice C2.mp4\n  slide %s at 1\n' "$digits" > "$ft/large.txt"
    run edit large.txt -o "$ft/out/large.mp4"
    expect_refused "slide with a 4500-digit slice number" "slide takes the number of a slice"
    run edit large.txt -s "${digits}x240" -o "$ft/out/large.mp4"
    expect_refused "--size with a 4500-digit width" "--size takes a width and a height"
    assert_absent "a number too long to convert" "$ft/out/large.mp4"
    }
    # DEMO-0286. Each script on stdin, `line|script`, is refused naming its line,
    # before any encode.
    edit_refuses() {  # what
        local n=0 line script
        while IFS='|' read -r line script; do
            n=$((n + 1))
            printf '%b\n' "$script" > "$ft/rf$n.txt"
            : > "$ft/log/ffmpeg.calls"
            FIN_PATH="$ft/shim:$PATH" run edit "rf$n.txt" -o "$ft/out/rf$n.mp4"
            refused_naming_line "$1: $script" "rf$n.mp4" "$line"
            assert_eq "$1 ($script): no encode started" 0 \
                "$(grep -cw 'libx264' "$ft/log/ffmpeg.calls" || true)"
        done
        echo "$n were each refused, naming the line, before any encode: $1"
    }
    # F.mp4 is flat #808080, 640x480 at 10 a second for 3 s, so only a ring can move
    # a probe on it.
    flat_grey() { ff -f lavfi -i 'color=0x808080:s=640x480:r=10:d=3' "${x264[@]}" "$ft/F.mp4"; }
    blue_at() { px px "$@" | awk '{ print $3 }'; }  # file frame fx fy
    # A ring's line at frame 12 of a ring at 1 s: blue at least 10 below the grey
    # the same probe reads at frame 9, before the moment. With no ring the probe
    # reads the grey exactly. Under a zoom the line read 26.8 below on ffmpeg
    # 6.1.1 and 14.1 below on 9.1, whose colour rounding differs (2026-12-02).
    ring_seen() {  # what file fx fy
        local grey; grey=$(blue_at "$2" 9 "$3" "$4")
        assert_cmp "$1: the ring's line, 10 below the grey ($grey) in blue" \
            "$(blue_at "$2" 12 "$3" "$4")" "<=" "$grey - 10"
    }
    fin_s97() {
    # DEMO-0286 INV-1. Z4.mp4 is four flat quarters: red, green over blue, white.
    local z=$ft/out/z.mp4 f a b w near far
    ff -f lavfi -i 'color=0xFF0000:s=320x240:r=10:d=3,drawbox=x=160:y=0:w=160:h=120:color=0x00FF00:t=fill,drawbox=x=0:y=120:w=160:h=120:color=0x0000FF:t=fill,drawbox=x=160:y=120:w=160:h=120:color=0xFFFFFF:t=fill' \
        "${x264[@]}" "$ft/Z4.mp4"
    printf 'clip Z4.mp4\n  zoom 2 x 0 y 0 from 0 to 1\n  text "X" colour #FF00FF\n' > "$ft/s.txt"
    run edit s.txt -o "$z"; expect_ok "a zoom on a clip with no window"
    assert_colour "before the zoom: the top left quarter" "$z" 0 .25 .25 255 0 0 40
    assert_colour "before the zoom: the top right quarter" "$z" 0 .75 .25 0 255 0 40
    assert_colour "before the zoom: the bottom left quarter" "$z" 0 .25 .75 0 0 255 40
    assert_colour "before the zoom: the bottom right quarter" "$z" 0 .75 .75 255 255 255 40
    for f in ".25 .25" ".75 .25" ".25 .75" ".75 .75"; do
        # shellcheck disable=SC2086  # two fractions
        assert_colour "zoomed in on the top left quarter, at $f" "$z" 15 $f 255 0 0 40
    done
    near=$(px find "$z" 0 '#FF00FF:60')
    far=$(px find "$z" 15 '#FF00FF:60')
    for w in 2 3 4 5; do
        a=$(printf '%s\n' "$near" | awk -v w="$w" '{ print $w }')
        b=$(printf '%s\n' "$far" | awk -v w="$w" '{ print $w }')
        assert_near "the text is outside the zoom (word $w of its box)" "$a" "$b" 0.01
    done
    printf '1|clip Z4.mp4 push 4\n' | edit_refuses "a push with no window"
    echo "a clip with no window zoomed in on its point, under its text"
    }
    fin_s98() {
    # DEMO-0286 INV-2 and INV-3. Centred, as before, the box's middle is 0.5.
    local box p q w a b
    printf 'card 2\n  text "XXXX" x 25 y 75 size 10\n' | ed_ok pl.mp4
    box=$(px bbox "$ft/out/pl.mp4" 5 '#101418')
    assert_near "a text at x 25: its box's middle across ($box)" 0.25 \
        "$(printf '%s\n' "$box" | awk '{ print ($1 + $3) / 2 }')" 0.02
    assert_near "a text at y 75: its box's middle down ($box)" 0.75 \
        "$(printf '%s\n' "$box" | awk '{ print ($2 + $4) / 2 }')" 0.02
    ff -f lavfi -i 'color=0x00C0C0:s=160x120' -frames:v 1 "$ft/P.png"
    printf 'card 2 P.png\n  text "A" at middle colour #FF00FF\n' | ed_ok pa.mp4
    printf 'card 2 P.png\n  text "A" at middle colour #FF00FF\n  text "B" x 50 y 5\n' | ed_ok pb.mp4
    for spec in '#00C0C0:40' '#FF00FF:60'; do
        p=$(px find "$ft/out/pa.mp4" 5 "$spec")
        q=$(px find "$ft/out/pb.mp4" 5 "$spec")
        for w in 2 3 4 5; do
            a=$(printf '%s\n' "$p" | awk -v w="$w" '{ print $w }')
            b=$(printf '%s\n' "$q" | awk -v w="$w" '{ print $w }')
            assert_near "a placed text moves nothing ($spec, word $w of its box)" "$a" "$b" 0.01
        done
    done
    echo "a text sat with its middle at its point, and moved no other line or picture"
    }
    fin_s99() {
    # DEMO-0286 INV-4. The last fits the frame's width, and not at x 1.
    edit_refuses "a bad place for a text" <<'CASES'
2|card 2\n  text "A" x 50
2|card 2\n  text "A" y 50
2|card 2\n  text "A" x 101 y 50
2|card 2\n  text "A" x 50 y 50 at top
2|card 2\n  text "A" x 50 y 50 band on
2|card 2\n  text "WWWWWWWWWW" x 1 y 50 size 6
2|card 2\n  text "            Hi" x 95 y 50 size 6
CASES
    # DEMO-0354. The spaces above draw nothing, yet push the line past the
    # edge; without them the same line fits there.
    printf 'card 2\n  text "Hi" x 95 y 50 size 6\n' | ed_ok pf.mp4
    # Off the frame, x 101 would not fit either: the words show its own check refused it.
    printf 'card 2\n  text "A" x 101 y 50\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/x.mp4"
    expect_refused "a text at x 101" "a percentage of the frame"
    # DEMO-0359. A negative percentage is named as one, not as seconds, and a
    # word that is no number at all is named as wanting a number.
    local script words
    while IFS='|' read -r script words; do
        printf '%b\n' "$script" > "$ft/s.txt"
        run edit s.txt -o "$ft/out/x.mp4"
        expect_refused "edit: $script" "$words"
    done <<'CASES'
card 2\n  text "A" x -5 y 50|a text's x is a percentage of the frame
card 2\n  text "A" size -3|a text's size is a percentage
clip A.mp4\n  zoom 2 x -5|a zoom's x is a percentage
split\n  slice A.mp4 size -1 label "a"\n  slice A.mp4|a text's size is a percentage
card 2\n  text "A" x 50 y abc|y takes a number, not 'abc'
CASES
    }
    fin_s99a() {
    printf 'card 1\n  text "HH" x 50 y 10 size 20\n' | ed_ok plain.mp4
    printf 'card 1\n  text "HH" x 50 y 15 size 20 outline #FF0000\n' | ed_ok inside.mp4
    ed edge.mp4 <<'SCENE'
card 1
  text "HH" x 50 y 10 size 20 outline #FF0000
SCENE
    expect_refused "a placed text whose outline crosses the top edge" "reaches past the frame's edge"
    assert_absent "the outline crosses the top edge" "$ft/out/edge.mp4"
    echo "the outline was counted at the frame edge"
    }
    fin_s100() {
    # DEMO-0286 INV-5. At frame 12, p is 0.4 and 0.64 eased: the diameter is
    # (0.03 + 0.155 * 0.64) * 480, 62 px, so x=351 is on the line.
    local r=$ft/out/ring.mp4
    flat_grey
    printf 'clip F.mp4\n  ring 320 240 at 1\n' > "$ft/s.txt"
    run edit s.txt -o "$r"; expect_ok "a clip with a ring"
    ring_seen "a ring at its moment and point" "$r" 0.5484375 0.5
    assert_colour "before its moment, no ring" "$r" 9 0.5484375 0.5 128 128 128 10
    assert_colour "after its half second, no ring" "$r" 16 0.5484375 0.5 128 128 128 10
    assert_eq "a ring keeps every frame of its clip" 30 "$(v_frames "$r")"
    echo "a ring showed at its point and moment, and went"
    }
    fin_s101() {
    # DEMO-0286 INV-6. Drawn after the scaling, each ring would miss its probe.
    local r=$ft/out/ring.mp4 box fx fy
    flat_grey
    # At twice the clip's size: at its own, the window's line is a pixel and a
    # half wide, and px's 5-pixel probe averages it away.
    printf 'clip F.mp4 window 50\n  ring 320 240 at 1\n' > "$ft/s.txt"
    run edit s.txt -o "$r" -s 1280x960; expect_ok "a ring in a window"
    box=$(px bbox "$r" 12 '#101418')
    fx=$(printf '%s\n' "$box" | awk '{ printf "%.6f", $1 + 351 / 640 * ($3 - $1) }')
    fy=$(printf '%s\n' "$box" | awk '{ printf "%.6f", ($2 + $4) / 2 }')
    ring_seen "a ring in a window, scaled with it" "$r" "$fx" "$fy"
    # zoom 2 on the middle from 0 to 0.5: at frame 12 the view is the middle half,
    # so the ring's 31 px radius is 62 on screen.
    printf 'clip F.mp4\n  zoom 2 from 0 to 0.5\n  ring 320 240 at 1\n' > "$ft/s.txt"
    run edit s.txt -o "$r"; expect_ok "a ring under a zoom"
    ring_seen "a ring under a zoom, zoomed with it" "$r" 0.596875 0.5
    printf 'clip F.mp4 speed 2\n  ring 320 240 at 2\n' > "$ft/s.txt"
    run edit s.txt -o "$r"; expect_ok "a ring on a clip at speed 2"
    ring_seen "a ring at 2 in the file's time is at 1 in the film" "$r" 0.5484375 0.5
    echo "a ring stayed on its point of the picture through a window, a zoom and a speed"
    }
    fin_s102() {
    # DEMO-0286 INV-7.
    flat_grey
    edit_refuses "a bad ring" <<'CASES'
2|clip F.mp4\n  ring 100 100
2|clip F.mp4\n  ring 640
2|clip F.mp4\n  ring big 400 at 1
2|clip F.mp4\n  ring 640 100 at 1
2|clip F.mp4\n  ring 100 480 at 1
2|clip F.mp4\n  ring 100 100 at 5
2|clip F.mp4 from 1\n  ring 100 100 at 0.5
2|clip F.mp4 hold 1\n  ring 100 100 at 3.5
2|clip F.mp4 hold 1\n  ring 100 100 at 2.8
2|card 2\n  ring 100 100 at 1
4|split\n  slice F.mp4\n  slice F.mp4\n  ring 100 100 at 1
CASES
    grep -qF 'ring line belongs to the clip' "$fe" \
        || fail "a ring under a split: the message should name the ring: $(cat "$fe")"
    }
    # Whether frame IDX of FILE is flat by demoreel's own test, frame_is_flat.
    flat_or_not() {  # file idx
        python3 - "$DR" "$1" "$2" <<'FLATPY'
import importlib.machinery, importlib.util, subprocess, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
raw = subprocess.run(["ffmpeg", "-v", "error", "-i", sys.argv[2], "-vf",
                      f"select=eq(n\\,{sys.argv[3]})", "-frames:v", "1", "-f", "rawvideo",
                      "-pix_fmt", "gray", "-"], capture_output=True, check=True,
                     stdin=subprocess.DEVNULL).stdout
if not raw:
    sys.exit("no frame to test")
print("flat" if d.frame_is_flat(raw) else "not flat")
FLATPY
    }
    fin_s103() {
    # DEMO-0286 INV-8 and INV-10. Frames 15 and 60 are 1.5 s apart.
    local name b moved c
    for name in record log grid paper felt; do
        b=$ft/out/bg-$name.mp4
        printf 'card 3 background %s\n' "$name" > "$ft/s.txt"
        run edit s.txt -o "$b" -s 640x400 -r 30; expect_ok "a card on $name"
        assert_eq "$name is not flat" "not flat" "$(flat_or_not "$b" 15)"
        moved=$(px diff "$b" 15 "$b" 60)
        case $name in
            paper | felt) assert_cmp "$name stands still (mean difference)" "$moved" "<" 0.05 ;;
            *) assert_cmp "$name moves (mean difference)" "$moved" ">" 0.2 ;;
        esac
        printf 'clip A.mp4 window 60 background %s\n' "$name" > "$ft/s.txt"
        run edit s.txt -o "$ft/out/win-$name.mp4"; expect_ok "a window on $name"
        assert_eq "a window on $name keeps its clip's frames" 60 "$(v_frames "$ft/out/win-$name.mp4")"
    done
    assert_cmp "paper is light at the top right (luma)" \
        "$(px px "$ft/out/bg-paper.mp4" 15 .95 .05 | awk '{ print 0.299 * $1 + 0.587 * $2 + 0.114 * $3 }')" ">" 200
    c=$(px px "$ft/out/bg-felt.mp4" 15 .5 .5)
    assert_cmp "felt is green in the middle ($c)" \
        "$(printf '%s\n' "$c" | awk '{ print ($2 - $1 >= 30) * ($2 - $3 >= 30) }')" "==" 1
    card cf.mp4 -d 2 --background felt
    c=$(px px "$ft/out/cf.mp4" 5 .5 .5)
    assert_cmp "card --background felt is green in the middle ($c)" \
        "$(printf '%s\n' "$c" | awk '{ print ($2 - $1 >= 30) * ($2 - $3 >= 30) }')" "==" 1
    printf 'card 2 background paper\n  text "HH" size 30\n' | ed_ok tp.mp4
    assert_cmp "a text on paper is near-black (dark pixels in the middle)" \
        "$(n_of "$ft/out/tp.mp4" 5 dark:80 .3 .3 .7 .7)" ">" 200
    printf 'card 2 background felt\n  text "HH" size 30\n' | ed_ok tf.mp4
    assert_cmp "a text on felt is white (light pixels in the middle)" \
        "$(n_of "$ft/out/tf.mp4" 5 light:200 .3 .3 .7 .7)" ">" 200
    echo "each drawn background drew its own picture, moved or stood still, and set its text's colour"
    }
    fin_s104() {
    # DEMO-0286 INV-9.
    local name
    for name in record log grid paper felt; do
        printf 'card 2 background %s\n' "$name" | ed_ok "one-$name.mp4"
        printf 'card 2 background %s\n' "$name" | ed_ok "two-$name.mp4"
        assert_eq "$name makes the same film twice (framemd5)" \
            "$(ffmpeg -nostdin -v error -i "$ft/out/one-$name.mp4" -f framemd5 - | grep -v '^#')" \
            "$(ffmpeg -nostdin -v error -i "$ft/out/two-$name.mp4" -f framemd5 - | grep -v '^#')"
    done
    echo "each drawn background made the same film twice"
    }
    fin_s105() {
    # DEMO-0286 INV-11, partial, as DEMO-0183's INV-6 is: every loop has its trim.
    local secs
    printf 'card 2 background grid\nclip A.mp4 window 80 background record crossfade 0.5\n' > "$ft/s.txt"
    rc=0
    ( ulimit -v 5250000; cd "$ft" && four_cores "$DR" edit s.txt -o "$ft/out/dg.mp4" -s 320x240 -r 10 ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_ok "a film of drawn backgrounds with a crossfade, under a memory limit"
    secs=$(sed -n 's/.*, \([0-9.]*\) seconds at 320x240.*/\1/p' "$fe")
    assert_eq "the film's frames are the plan's" \
        "$(awk -v s="$secs" 'BEGIN { printf "%d", s * 10 + .5 }')" "$(v_frames "$ft/out/dg.mp4")"
    echo "drawn backgrounds ended where the plan says"
    }
    fin_s106() {
    # DEMO-0286 INV-12.
    edit_refuses "a background with no name" <<'CASES'
1|card 2 background stripes
1|clip A.mp4 background record
CASES
    printf 'card 2 background stripes\n' > "$ft/s.txt"
    run edit s.txt -o "$ft/out/st.mp4"
    expect_refused "a background with no name" "record, log, grid, paper, felt"
    }
    fin_s107() {
    # DEMO-0291. concat counted a scene of one frame as lasting nothing, so the
    # clip's first frame landed on it and the film came out a frame short.
    # A card of 0.1 s at A's 10 a second is one frame.
    printf 'card 0.1\nclip A.mp4\n' | ed_ok one-frame.mp4
    assert_eq "a one-frame card, then a clip: every frame" 61 "$(v_frames "$ft/out/one-frame.mp4")"
    # DEMO-0299. A film whole but short said "could not make the film" and an
    # empty line; it names the counts. A stand-in reports one frame fewer.
    cat > "$ft/short.py" <<'SHORTPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
real = d.stored_frames
d.stored_frames = lambda path: real(path) - 1
sys.argv = ["demoreel", *sys.argv[2:]]
d.main()
SHORTPY
    rc=0
    ( cd "$ft" && python3 short.py "$DR" card -d 1 -s 320x240 -r 10 -o "$ft/out/short.mp4" ) \
        >"$fo" 2>"$fe" || rc=$?
    expect_refused "a film one frame short" "frames made: 9; frames planned: 10."
    assert_absent "a film one frame short leaves nothing at -o" "$ft/out/short.mp4"
    echo "a one-frame scene keeps its frame, and a short film names its counts"
    }
    fin_s108() {
    # DEMO-0385. A space draws nothing and takes room, and every centred text
    # is centred on the width that counts it. 120 spaces fit no frame here,
    # though the words alone do.
    local pad
    pad=$(printf '%*s' 120 '')
    edit_refuses "spaces at a stacked text's edges" <<CASES
2|card 2\n  text "${pad}Hi" size 6
2|card 2\n  text "Hi${pad}" size 6 band on
CASES
    grep -qF 'pixels wide' "$fe" || fail "spaces at a text's edge: refused for its width: $(cat "$fe")"
    edit_refuses "spaces at a slice label's edges" <<CASES
2|split\n  slice A.mp4 label "${pad}a"\n  slice A.mp4
CASES
    grep -qF 'pixels wide' "$fe" || fail "spaces at a label's edge: refused for its width: $(cat "$fe")"
    # DEMO-0538. A thumbnail's title is measured as they are.
    local title
    for title in "${pad}Hi" "Hi$pad"; do
        run thumbnail A.mp4 -t 1 --text "$title" -o "$ft/out/pad.jpg"
        expect_refused "a thumbnail's title with 120 spaces at one end" "pixels wide"
        assert_absent "a thumbnail's title with 120 spaces at one end" "$ft/out/pad.jpg"
    done
    # The controls: the same words without the spaces fit.
    run thumbnail A.mp4 -t 1 --text Hi -o "$ft/out/pad.jpg"; expect_ok "a thumbnail's title with no spaces"
    printf 'card 2\n  text "Hi" size 6\n' | ed_ok sp1.mp4
    printf 'split\n  slice A.mp4 label "a"\n  slice A.mp4\n' | ed_ok sp2.mp4
    echo "spaces at the edges of a stacked text, a label and a title were measured with the words"
    }
    fin_s109() {
    # DEMO-0386. ffmpeg is given the rate to three places, and a -t worked out
    # from the float lost a piece's last frame past about 1.5 M frames. The
    # first clip sets the rate; four long cards make two pieces and a join.
    # Nothing is encoded: each call's -t is held against the frames it must
    # keep, at the rate ffmpeg is given, and the join's against the sound.
    ff -f lavfi -i "testsrc2=s=320x240:r=5999/200:d=2" "${x264[@]}" "$ft/R.mp4"
    cat > "$ft/rate.py" <<'RATEPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
import fractions, re
clip, rate = sys.argv[3], fractions.Fraction(sys.argv[4])
open("long.txt", "w").write(f"clip {clip}\n" + "card 13000\n" * 4)
calls = []
def stand_in(cmd, seconds, cap, made_file, frames=None):
    calls.append((cmd[cmd.index("-t") + 1], frames, "copy" in cmd))
    if "copy" in cmd:
        raise SystemExit(0)
d.run_film_ffmpeg = stand_in
total = []
real_note = d.note
def note(message):
    found = re.search(r", ([0-9.]+) seconds at ", message)
    if found:
        total.append(float(found[1]))
    real_note(message)
d.note = note
sys.argv = ["demoreel", "edit", "long.txt", "-o", sys.argv[2]]
try:
    d.main()
except SystemExit as exc:
    if exc.code:
        raise
per = fractions.Fraction(d.rate_text(float(rate)))
# The film's rate is written out more than once, so the text must give itself
# back: 59.9896 became 59.990, and that became 60.
twice = [n for n in range(1, 130_000) if d.rate_text(float(d.rate_text(n / 1000 + 0.0004)))
         != d.rate_text(n / 1000 + 0.0004)]
if twice:
    sys.exit(f"{len(twice)} rates change when written out twice, {twice[0] / 1000 + 0.0004} among them")
if len(calls) < 3 or not total:
    sys.exit(f"expected two pieces, a join and a planned length, got {calls} {total}")
for t, frames, join in calls:
    kept = fractions.Fraction(t) * per
    print(f"-t {t} keeps {float(kept):.3f} frames' time at {per} for {frames} frames")
    # A piece's -t is its frames' own; the join's may run past them, to the sound's end.
    if not frames - 0.75 < kept or (not join and kept >= frames + 1):
        sys.exit(f"-t {t} at {per} frames a second does not keep {frames} frames whole")
    # DEMO-0479: the picture was drawn at 30 and the sound timed at 29.995, so
    # this film's picture ended 8 s before its sound.
    if join and abs(float(frames / per) - total[0]) > 1 / per:
        sys.exit(f"the picture lasts {float(frames / per):.3f} s and the sound {total[0]}")
    if join and float(t) < total[0]:
        sys.exit(f"the join's -t {t} cuts the sound, which lasts {total[0]}")
RATEPY
    local clip
    for clip in "N.mp4 30000/1001" "R.mp4 5999/200"; do
        rc=0
        # shellcheck disable=SC2086 # the name and its rate, two words
        ( cd "$ft" && python3 rate.py "$DR" "$ft/out/long.mp4" $clip ) >"$fo" 2>"$fe" || rc=$?
        expect_ok "a 14-hour film from a clip at ${clip#* }: every -t against its frames and sound"
        cat "$fo"
    done
    }
    fin_s110() {
    # DEMO-0405. An empty font name is refused, not swapped for the default.
    edit_refuses "an empty font name" <<'CASES'
2|card 2\n  text "A" font ""
CASES
    grep -qF 'font takes' "$fe" || fail "an empty font name: the message should say so: $(cat "$fe")"
    # DEMO-0415. A file fc-match names that is not there is said so, not
    # blamed on a character in its path.
    mkdir -p "$ft/fc"
    printf '#!/bin/sh\nprintf "%%s\\n%%s" /no/such/folder/Plain.ttf "Plain Sans"\n' > "$ft/fc/fc-match"
    chmod +x "$ft/fc/fc-match"
    printf 'card 2\n  text "A" font "Plain Sans"\n' > "$ft/s.txt"
    FIN_PATH="$ft/fc:$PATH" run edit s.txt -o "$ft/out/x.mp4"
    expect_refused "a font file fc-match names and that is not there" "/no/such/folder/Plain.ttf"
    if grep -qF 'cannot carry' "$fe"; then
        fail "a missing font file was blamed on its path's characters: $(cat "$fe")"
    fi
    echo "an empty font name and a missing font file were each refused for what they are"
    }
    fin_s111() {
    # DEMO-0406 and DEMO-0407. A film whose sound would fail ffmpeg is refused
    # before its picture is made. The limits are lowered here so a few clips
    # reach them; a stand-in says when an encode would start.
    ff -f lavfi -i "sine=d=3" "$ft/three.wav"
    ff -f lavfi -i "sine=d=1" "$ft/one.wav"
    cat > "$ft/lim.py" <<'LIMPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.SOUND_INPUTS_MOST = 3
d.music_loop_most = lambda: 100000
def stand_in(*args, **kwargs):
    print("ENCODED")
    raise SystemExit(9)
d.run_film_ffmpeg = stand_in
sys.argv = ["demoreel", "edit", sys.argv[2], "-o", sys.argv[3]]
d.main()
LIMPY
    lim() {  # script what [words]
        printf '%b\n' "$1" > "$ft/l.txt"
        rc=0
        ( cd "$ft" && python3 lim.py "$DR" l.txt "$ft/out/l.mp4" ) >"$fo" 2>"$fe" || rc=$?
    }
    lim 'clip A.mp4\nclip A.mp4\nclip A.mp4\nclip A.mp4'
    expect_refused "four clips' sound where three may be mixed" "at most 3"
    grep -q ENCODED "$fo" && fail "four clips' sound: the picture was started before the refusal"
    lim 'clip A.mp4\nclip A.mp4\nclip A.mp4'
    grep -q ENCODED "$fo" || { show_err; fail "control: three clips' sound reaches the encode"; }
    lim 'card 10\nmusic three.wav'
    expect_refused "3 s of music to repeat, where 2.08 s may be held" "repeating holds all of it in memory"
    grep -q ENCODED "$fo" && fail "repeated music: the picture was started before the refusal"
    lim 'card 10\nmusic one.wav'
    grep -q ENCODED "$fo" || { show_err; fail "control: 1 s of music to repeat reaches the encode"; }
    lim 'card 2\nmusic three.wav'
    grep -q ENCODED "$fo" || { show_err; fail "control: music longer than the film is not repeated"; }
    echo "too many sounds and too long a repeat were refused before the picture, and the controls reached it"
    }
    fin_s113() {
    # A recording made on a busy machine has pauses between its frames, and one
    # of an app that draws only on a change has long ones. Each clip is red until
    # its pause and blue after it: cut in the pause, the film is red until then.
    # key.mp4's pause ends on a keyframe, where a seek into the pause lands.
    local file pause from to blue at script
    for file in pause.mp4:20,30 pause.mkv:20,30 key.mp4:50,179; do
        pause=${file#*:}
        ff -f lavfi -i color=red:s=160x120:r=30:d=8 -f lavfi -i color=blue:s=160x120:r=30:d=8 \
            -filter_complex "[0][1]overlay=enable='gt(n,${pause#*,})',select='not(between(n,$pause))'" \
            -fps_mode passthrough -pix_fmt yuv420p "$ft/${file%:*}"
    done
    while read -r file from to blue; do
        printf 'clip %s from %s to %s\n' "$file" "$from" "$to" > "$ft/pause.txt"
        run edit "$ft/pause.txt" -r 30 -o "$ft/out/pause.mp4"
        expect_ok "$file cut from $from to $to, in its pause"
        ff -i "$ft/out/pause.mp4" -vf scale=1:1,format=rgb24 -f rawvideo "$ft/pause.rgb"
        python3 - "$ft/pause.rgb" "$blue" <<'PAUSEPY' || fail "$file cut from $from to $to"
import sys
raw = open(sys.argv[1], "rb").read()
blue = [raw[i + 2] > raw[i] for i in range(0, len(raw), 3)]
first = blue.index(True) if True in blue else -1
want = int(sys.argv[2])
# Allow two frames either way for the change of rate.
if abs(first - want) > 2 or (want < 0 and first != want) or not blue:
    sys.exit(f"of {len(blue)} frames the first blue one is {first}, not {want}")
PAUSEPY
    done <<'PAUSES'
pause.mp4 0.72 2.5 10
pause.mp4 0.9 2.5 5
pause.mp4 0.72 0.95 -1
pause.mkv 0.72 2.5 10
key.mp4 5.5 7 15
PAUSES
    # DEMO-0495. A still taken in the pause is the picture shown then too.
    for file in pause.mp4 pause.mkv; do
        run poster "$file" -t 0.9 -o "$ft/out/pause.png"; expect_ok "a poster in $file's pause"
        assert_eq "a poster in $file's pause is the picture shown then" 1 \
            "$(px px "$ft/out/pause.png" 0 .5 .5 | awk '{ print ($1 > $3) }')"
        run sheet "$file" --at 0.9,2 --columns 2 -o "$ft/out/pause.png"
        expect_ok "a sheet with a time in $file's pause"
        assert_eq "a sheet's frame in $file's pause is the picture shown then" "1 0" \
            "$(for x in .25 .75; do px px "$ft/out/pause.png" 0 "$x" .4; done \
                | awk '{ printf "%s%d", sep, ($1 > $3); sep = " " }')"
    done
    # DEMO-0542. A picture that starts after its file does: before then its first
    # frame stands in, and the time under it is that frame's own. Passed through,
    # or an older ffmpeg fills an .mp4's empty start with copies of that frame.
    for file in late.mp4 late.mkv; do
        ff -itsoffset 1 -f lavfi -i testsrc2=s=320x240:r=10:d=2 -f lavfi -i sine=d=3 \
            -fps_mode passthrough -pix_fmt yuv420p "$ft/$file"
        run sheet "$file" --at 1.02 -o "$ft/out/late-1.png"; expect_ok "a sheet of $file's first frame"
        run sheet "$file" --at 0.4 -o "$ft/out/late-0.png"; expect_ok "a sheet before $file's first frame"
        assert_eq "a sheet before $file's first frame shows that frame and its time" 0.00 \
            "$(px diff "$ft/out/late-0.png" 0 "$ft/out/late-1.png" 0)"
    done
    # Frames far closer together than the file's average: half an average step
    # back from the one on screen is another frame.
    ff -f lavfi -i testsrc2=s=160x120:r=30:d=4 -vf "select='lt(n,30)+not(mod(n,15))'" \
        -fps_mode passthrough -pix_fmt yuv420p "$ft/dense.mp4"
    for at in 0.5 0.97 1.2 1.7; do
        run poster dense.mp4 -t "$at" -o "$ft/out/dense.png"; expect_ok "a still at $at of uneven frames"
        ff -i "$ft/dense.mp4" -vf "select='lte(t,$at+0.0005)'" -fps_mode passthrough -update 1 "$ft/dense.png"
        assert_eq "the still at $at of uneven frames is the one on screen" \
            "$(ffmpeg -v error -i "$ft/dense.png" -pix_fmt rgb24 -f md5 -)" \
            "$(ffmpeg -v error -i "$ft/out/dense.png" -pix_fmt rgb24 -f md5 -)"
    done
    # A phone's clip is stored on its side with a note to turn it.
    ff -f lavfi -i testsrc2=s=320x240:r=30:d=1 -pix_fmt yuv420p "$ft/side.mp4"
    ff -display_rotation 90 -i "$ft/side.mp4" -c copy "$ft/turned.mp4"
    run trim turned.mp4 --to 0.5 -o "$ft/out/turned.mp4"; expect_ok "a turned clip"
    assert_eq "a turned clip keeps its shape" 240,320 "$(ffprobe -v error -select_streams v \
        -show_entries stream=width,height -of csv=p=0 "$ft/out/turned.mp4")"
    # Scenes that ended a hair short of their fade, and a text at a slowed clip's
    # own start: written to three places, that is a little before it.
    for script in 'card 0.51 fade-out 0.51' 'clip side.mp4 from 0.033 to 0.5 speed 0.25\ntext "x" from 0.033'; do
        # shellcheck disable=SC2059  # the script's own line breaks
        printf "$script\n" > "$ft/edge.txt"
        run edit "$ft/edge.txt" -r 30 -o "$ft/out/edge.mp4"; expect_ok "a scene used to its edge: $script"
    done
    # A .mkv gives a stream's own length only in a tag: music shorter than the
    # file's picture is repeated, and slices are compared by their pictures.
    ff -f lavfi -i testsrc2=s=160x120:r=30:d=3 -f lavfi -i sine=d=1 "$ft/tune.mkv"
    ff -f lavfi -i testsrc2=s=160x120:r=30:d=1 -f lavfi -i sine=d=2 "$ft/loud.mkv"
    ff -f lavfi -i testsrc2=s=160x120:r=30:d=1 "$ft/still.mkv"
    printf 'music tune.mkv\ncard 3\n' > "$ft/edge.txt"
    run edit "$ft/edge.txt" -r 30 -o "$ft/out/tune.mp4"; expect_ok "music in a .mkv"
    ff -ss 1.5 -t 0.5 -i "$ft/out/tune.mp4" -map 0:a -ac 1 -f s16le "$ft/tune.raw"
    python3 -c 'import array, sys
heard = array.array("h", open(sys.argv[1], "rb").read())
sys.exit(not heard or max(heard) < 100)' "$ft/tune.raw" || fail "a .mkv's music did not repeat to fill the film"
    printf 'split\n slice loud.mkv\n slice still.mkv\n' > "$ft/edge.txt"
    run edit "$ft/edge.txt" -r 30 -o "$ft/out/loud.mp4"; expect_ok "slices whose sound differs in length"
    # The file says 0.766667 s, a hair past where its 23rd frame ends.
    ff -f lavfi -i testsrc2=s=160x120:r=30:d=1 -frames:v 23 "$ft/hair23.mp4"
    printf 'clip hair23.mp4 from 0.766667\n' > "$ft/edge.txt"
    run edit "$ft/edge.txt" -r 30 -o "$ft/out/end.mp4"
    expect_refused "a clip from its file's very end" "must come before"
    run poster '~no-such-user/x.mp4' -t 0 -o "$ft/out/x.png"
    expect_refused "a name starting with a ~ that is nobody's" "there is no file"
    echo "the picture on screen at the cut is held until the clip's next one"
    }
    fin_s113b() {
    # Frame 100 at 10 s is stored before the white frame 99 at 1.98 s.
    ff -f lavfi -i color=black:s=160x90:r=50:d=2.12 \
        -vf "drawbox=c=white:t=fill:enable='eq(n,99)',setpts='PTS+400*gte(N,100)'" \
        -fps_mode passthrough -c:v libx264 -bf 3 -x264-params b-adapt=0:scenecut=0 "$ft/ahead.mp4"
    run poster ahead.mp4 -t 5 -o "$ft/out/pause.png"; expect_ok "poster in a pause after B-frames"
    assert_colour "last B-frame before the pause" "$ft/out/pause.png" 0 .5 .5 255 255 255 10
    echo "the pause held the last B-frame at 1.98"
    }
    fin_s113a() {
    # One white frame at 1.50 among black ones 0.02 s apart, then an eight-second pause.
    ff -f lavfi -i color=black:s=160x90:r=50:d=2.12 \
        -vf "drawbox=c=white:t=fill:enable='eq(n,75)',setpts='PTS+400*gte(N,100)'" \
        -fps_mode passthrough -bf 0 -c:v libx264 "$ft/uneven.mp4"
    run poster uneven.mp4 -t 1.5 -o "$ft/out/still.png"; expect_ok "poster at 1.5"
    run thumbnail uneven.mp4 -t 1.5 -o "$ft/out/thumb.jpg"; expect_ok "thumbnail at 1.5"
    run sheet uneven.mp4 --at 1.5 --columns 1 -o "$ft/out/sheet.png"; expect_ok "sheet at 1.5"
    local file
    for file in still.png thumb.jpg sheet.png; do
        assert_colour "$file at 1.5" "$ft/out/$file" 0 .5 .3 255 255 255 10
    done
    run trim uneven.mp4 --from 1.5 --to 1.8 -o "$ft/out/cut.mp4"; expect_ok "trim from 1.5"
    assert_colour "first frame of an uneven clip from 1.5" "$ft/out/cut.mp4" 0 .5 .5 255 255 255 10
    echo "the clip, poster, thumbnail and sheet all showed the white frame at 1.5"
    }
    fin_s114() {
    # DEMO-0492. A file's sound may run past its picture, by seconds or by 0.02 of
    # one, and a player shows the last frame then. The picture is red and its last
    # five frames blue, so a film that holds the last frame ends blue.
    local file name seconds script planned
    while read -r name seconds; do
        ff -f lavfi -i color=red:s=160x120:r=30:d=2 -f lavfi -i color=blue:s=160x120:r=30:d=2 \
            -f lavfi -i "sine=duration=$seconds" -filter_complex \
            "[0][1]overlay=enable='gte(n,55)',select='not(between(n,10,${name#*:}))'[v]" \
            -map '[v]' -map 2:a -fps_mode passthrough -pix_fmt yuv420p "$ft/${name%:*}"
    done <<'SHORT'
short.mp4:0 3
short.mkv:0 3
hair.mp4:0 2.03
gap.mp4:49 3
SHORT
    while IFS='|' read -r planned script; do
        # shellcheck disable=SC2059  # the script's own line breaks
        printf "$script\n" > "$ft/short.txt"
        run edit "$ft/short.txt" -r 30 -o "$ft/out/short.mp4"; expect_ok "a short picture: $script"
        ff -i "$ft/out/short.mp4" -vf scale=1:1,format=rgb24 -f rawvideo "$ft/short.rgb"
        python3 - "$ft/short.rgb" "$planned" <<'SHORTPY' || fail "a short picture: $script"
import sys
raw = open(sys.argv[1], "rb").read()
blue = [raw[i + 2] > raw[i] for i in range(0, len(raw), 3)]
frames, held = map(int, sys.argv[2].split())
if abs(len(blue) - frames) > 1 or abs(sum(blue) - held) > 2 or not blue[-1]:
    sys.exit(f"{len(blue)} frames, {sum(blue)} of them blue, not {frames} and {held}")
SHORTPY
    done <<'SCRIPTS'
75 35|clip short.mp4 from 0.5
76 36|clip short.mkv from 0.5
46 6|clip hair.mp4 from 0.5
75 35|clip gap.mp4 from 0.5
15 15|clip short.mp4 from 2.5
15 15|clip gap.mp4 from 2.5
68 48|clip short.mp4 from 0.5 speed 2 hold 1
90 35|split\n slice short.mp4\n slice short.mp4
90 45|split\n slice gap.mp4\n slice gap.mp4
15 15|split from 2.5\n slice short.mp4\n slice short.mp4
15 15|split from 2.5\n slice gap.mp4\n slice gap.mp4
SCRIPTS
    for file in short.mp4 short.mkv; do
        run poster "$file" -t 2.8 -o "$ft/out/short.png"; expect_ok "the picture $file shows at 2.8"
        assert_eq "the picture $file shows at 2.8 is its last" 1 "$(px px "$ft/out/short.png" 0 .5 .5 \
            | awk '{ print ($3 > $1) }')"
    done
    ff -f lavfi -i 'color=blue:s=320x240:r=30:d=0.033' -f lavfi -i 'sine=duration=5' \
        "${x264[@]}" -c:a aac "$ft/one-picture.mp4"
    assert_eq "the split fixture has just one frame" 1 "$(v_frames "$ft/one-picture.mp4")"
    printf 'split from 2 to 4\n  slice one-picture.mp4\n  slice one-picture.mp4\n' > "$ft/one-picture.txt"
    run edit one-picture.txt -r 30 -o "$ft/out/one-picture.mp4"
    expect_ok "a split cut past both slices' only frame"
    assert_len "both slices hold their only frame through the cut" "$ft/out/one-picture.mp4" 61 30
    assert_colour "the last split frame holds the blue picture" "$ft/out/one-picture.mp4" 60 .25 .5 0 0 255 10
    # A file cut off early holds less than it states, and is still said to fail.
    ff -f lavfi -i testsrc2=s=320x240:r=30:d=2 -f lavfi -i sine=duration=3 \
        -vf "select='not(between(n,10,20))'" -fps_mode passthrough -pix_fmt yuv420p \
        -movflags +faststart "$ft/whole.mp4"
    head -c "$(($(stat -c %s "$ft/whole.mp4") / 2))" "$ft/whole.mp4" > "$ft/cutoff.mp4"
    for script in 'clip cutoff.mp4 from 0.5' 'clip cutoff.mp4 from 2.5'; do
        echo "$script" > "$ft/short.txt"
        run edit "$ft/short.txt" -r 30 -o "$ft/out/cutoff.mp4"
        expect_refused "a file cut off early: $script" "could not make the film"
    done
    echo "the last picture is held while the file's sound runs on"
    }
    fin_s112() {
    # DEMO-0408. sheet says why it failed: no text drawing, or a slow last step.
    SHIM_MODE=nodraw FIN_PATH="$ft/shim:$PATH" run sheet A.mp4 --every 2 -o "$ft/out/nd.png"
    expect_refused "sheet with no drawtext" "cannot draw text"
    assert_absent "sheet with no drawtext" "$ft/out/nd.png"
    mkdir -m 700 "$ft/run:1"
    XDG_RUNTIME_DIR="$ft/run:1" run sheet A.mp4 --at 1 -o "$ft/out/colon.png"
    expect_ok "sheet with a colon in XDG_RUNTIME_DIR"
    cat > "$ft/slow.py" <<'SLOWPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
import subprocess
real = subprocess.run
def slow(cmd, *args, **kwargs):
    if any("tile=" in str(word) for word in cmd):
        raise subprocess.TimeoutExpired(cmd, kwargs.get("timeout"))
    return real(cmd, *args, **kwargs)
d.subprocess.run = slow
sys.argv = ["demoreel", "sheet", "A.mp4", "--every", "2", "-o", sys.argv[2]]
d.main()
SLOWPY
    rc=0
    ( cd "$ft" && python3 slow.py "$DR" "$ft/out/slow.png" ) >"$fo" 2>"$fe" || rc=$?
    expect_refused "sheet whose last step times out" "took over"
    assert_absent "sheet whose last step times out" "$ft/out/slow.png"
    echo "sheet named a missing drawtext and a step that ran out of time"
    }
    fin_step "the checks' own comparisons refuse a measurement that came back empty or as words" fin_s0
    # The slowest check, in its two halves, goes first, so it cannot start late
    # and set the batch's end.
    fin_step "a file name is a name, on every input" fin_s76
    fin_step "a file name is a name, to every command" fin_s76b
    fin_step "trim keeps the frames from --from to --to, the last one included" fin_s1
    fin_step "every video a command writes is H.264, yuv420p, index first, with its clips' sound" fin_s2
    fin_step "-o may not be an input, and must end in .mp4" fin_s3
    fin_step "a time past the end is an error; the file's own length is not" fin_s4
    fin_step "a failed command leaves nothing at -o, and a file already there as it was" fin_s5
    fin_step "motion prints the report README shows" fin_s6
    fin_step "motion --region looks at one rectangle and refuses one that does not fit" fin_s6r
    fin_step "motion's last change and still lines agree with where the clip goes still" fin_s7
    fin_step "motion --json is the same report as one JSON object" fin_s8
    fin_step "motion writes no file and changes nothing" fin_s9
    fin_step "a --to set to motion's last change ends the clip on the last new picture" fin_s10
    fin_step "poster saves the frame on screen at -t, as .png or .jpg" fin_s11
    fin_step "poster refuses other endings and a time past the end" fin_s12
    fin_step "thumbnail cuts the frame to 16:9 at 1280x720, with a title if asked" fin_s11t
    fin_step "thumbnail refuses other endings, a late time, bad titles and over 2 MB" fin_s12t
    fin_step "sheet lays out the frames asked for, each over its own time" fin_s11s
    fin_step "sheet refuses bad times, too many frames and bad sizes" fin_s12s
    fin_step "a tiny sheet interval is refused with the frame limit" fin_s12a
    fin_step "sheet with neither --every nor --at spreads 12 frames, or takes all of fewer" fin_s12n
    fin_step "without -o, a command names its file and writes nothing over" fin_no_output
    fin_step "join adds the lengths, less the overlap at each crossfade" fin_s13
    fin_step "join gives the first clip's size and rate, and refuses another shape" fin_s14
    fin_step "non-square pixels keep their displayed shape" fin_s14a
    fin_step "card: size, rate and length come from -d, --like, -s and -r" fin_s15
    fin_step "card: background colour, and text in the middle or near the top" fin_s16
    fin_step "card: a picture is scaled to fit, centred, never enlarged, never stretched" fin_s17
    fin_step "card: an animated picture plays at its own speed and starts again" fin_s18
    fin_step "a 16-bit animated PNG counts its decoded bytes toward the limit" fin_s18a
    fin_step "card: text too wide for the frame is refused" fin_s19
    fin_step "caption shows text only inside its from/to window" fin_s20
    fin_step "caption refuses a --from before any --text" fin_s21
    fin_step "fade-in, fade-out and fade-at change the brightness where README says" fin_s22
    fin_step "edit makes the film in order, from a file or from standard input" fin_s23
    fin_step "edit's film size and rate: the first clip's, or -s and -r, or 1600x1000 at 30" fin_s24
    fin_step "edit checks every line before it makes anything, and names the bad one" fin_s25
    fin_step "edit: crossfade on a scene overlaps it with the one before, by a fade or a named transition" fin_s26
    fin_step "a shortcut and the script it stands for agree" fin_s27
    fin_step "check reports the finishing commands and their text, without changing its exit status" fin_s28
    fin_step "text colour: the text is drawn in it, and white on a band without it" fin_s29
    fin_step "text outline and shadow: a line round the letters, a shadow below and to the right" fin_s30
    fin_step "text outline counts toward the too-wide refusal" fin_s31
    fin_step "text fade-in and fade-out: fainter at the ends of its window" fin_s32
    fin_step "a fading or sliding text's band goes with it, or is refused without boxw" fin_s32b
    fin_step "text fades longer than the text shows are refused" fin_s33
    fin_step "text band on and off" fin_s34
    fin_step "text at top, middle or bottom, with and without a band" fin_s35
    fin_step "card picture is fitted between a text at the top and one at the bottom" fin_s36
    fin_step "text font: a family the machine has draws differently; a missing one, a general name and a bad path are refused" fin_s37
    fin_step "text font: missing characters use a covering font, or are refused" fin_s37g
    fin_step "text words with a bad value are refused, name their line and leave nothing at -o" fin_s38
    fin_step "caption and card do not take the script-only text words" fin_s39
    fin_step "a time motion prints picks the frame it was printed for, at 30 a second" fin_s40
    fin_step "motion keeps thousandths past 1000 seconds on ffmpeg 6.1" fin_s40a
    fin_step "with no clip's sound and no music, a film has no sound track; join --no-sound writes none" fin_s41
    fin_step "a clip's sound stays in step through cuts, cards and crossfades" fin_s42
    fin_step "a scene's fades fade its sound" fin_s43
    fin_step "scene fades that round to zero leave its picture and sound alone" fin_s43a
    fin_step "sound off and volume change one clip's sound" fin_s44
    fin_step "music averages the level asked, or takes it as a gain" fin_s45
    fin_step "music repeats to fill the film and fades in and out" fin_s46
    fin_step "a level line changes the music for its stretch" fin_s47
    fin_step "music is kept off full scale, and a clipping film gets a note" fin_s48
    fin_step "float music above full scale is measured before lowering it" fin_s48a
    fin_step "edit refuses a bad music, level, sound or volume word" fin_s49
    fin_step "a shortcut's music is the script's music" fin_s50
    fin_step "music under a long and a short film both end" fin_s51
    fin_step "a clip's speed and hold play and keep the frames asked for" fin_s52
    fin_step "a hold fills the planned frames at a different film rate" fin_s52a
    fin_step "reveal grows and fades in a card's picture" fin_s53
    fin_step "reveal fades in slow GIFs at the film's rate" fin_s53a
    fin_step "a clip in a window is fitted into the room, any shape" fin_s54
    fin_step "a window has rounded corners and a shadow" fin_s55
    fin_step "edit refuses a bad window or a clip's background" fin_s56
    fin_step "a windowed scene ends where the plan says" fin_s57
    fin_step "a gradient background is darkened, moves, and is the same every run" fin_s58
    fin_step "push grows a window, and zoom eases in on a point" fin_s59
    fin_step "edit refuses a bad push or zoom" fin_s60
    fin_step "texts on screen together are stacked in order and stay put" fin_s61
    fin_step "texts at different places show together" fin_s62
    fin_step "slide-in rises into place and fades in" fin_s63
    fin_step "edit refuses a bad stack or slide-in" fin_s64
    fin_step "a card's picture fits below a stack" fin_s65
    fin_step "a sound line plays its file at its moment, at its volume" fin_s66
    fin_step "a sound at 50 minutes plays on time without buffering the gap" fin_s66a
    fin_step "edit refuses a bad sound line" fin_s67
    fin_step "a film's ffmpeg is held to the memory it uses, not the address space it reserves" fin_s68
    fin_step "a long windowed film fits in 5.25 GB, and pieces make the film one ffmpeg would" fin_s69
    fin_step "long picture and sound graphs fit on the command line" fin_s69g
    fin_step "a piece gets time for the frames drawn before its crossfade" fin_s69a
    fin_step "edit's script is never written over, and a folder that cannot be made is said in words" fin_s70
    fin_step "a part file is this run's own, and the finished file takes the caller's mode" fin_s71
    fin_step "a file name, a script line or a program's words reach the terminal as text, and forge no line" fin_s72
    fin_step "a file name that is not UTF-8 makes a film, a note and its exact path" fin_s73
    fin_step "a tag or a file name is never read as a measurement" fin_s74
    fin_step "a program's output is bounded in memory, and every read of a file is under the memory cap" fin_s75
    fin_step "edit reads at most 1 MB of script, and a text is measured under the memory cap" fin_s75b
    fin_step "a file that points at other files is refused, on every input" fin_s77
    fin_step "a film has a longest length and a highest rate, and leaves the disk some room" fin_s78
    fin_step "a stream with no size, and a clip too narrow for its window, are refused in words" fin_s79
    fin_step "a text's size, width and single line are held to, and a path it cannot use is named" fin_s80
    fin_step "sheet cuts the rectangle asked for, on an odd corner too" fin_s81
    fin_step "music that is silent all through is refused" fin_s82
    fin_step "no source's tags or chapters reach a film" fin_s83
    fin_step "a run with stderr closed goes on as usual" fin_s84
    fin_step "a signal during the tidying up does not stop it" fin_s85
    fin_step "the state directory is never open, whatever the umask" fin_s86
    fin_step "a split scene is frame for frame" fin_s87
    fin_step "a split refuses slices that differ" fin_s88
    fin_step "a slice shows the part its centre names" fin_s89
    fin_step "a split's row slides, eased, with its borders" fin_s90
    fin_step "a slice's label moves with it" fin_s91
    fin_step "all label boxes in a split have the same height" fin_s91h
    fin_step "a split's text stays and its sound lands" fin_s92
    fin_step "a split scene ends where the plan says" fin_s93
    fin_step "a split takes its weight in the pieces" fin_s94
    fin_step "a slice is read as a video and only as one" fin_s95
    fin_step "edit refuses a bad split" fin_s96
    fin_step "a clip with no window can zoom" fin_s97
    fin_step "a text can sit at any point" fin_s98
    fin_step "edit refuses a bad place for a text" fin_s99
    fin_step "a placed text's outline must fit inside the frame" fin_s99a
    fin_step "a ring shows where and when it is told" fin_s100
    fin_step "a ring stays on its point of the picture" fin_s101
    fin_step "edit refuses a bad ring" fin_s102
    fin_step "each drawn background draws itself" fin_s103
    fin_step "a drawn background makes the same film twice" fin_s104
    fin_step "a drawn background ends where the plan says" fin_s105
    fin_step "edit refuses a background it has no name for" fin_s106
    fin_step "a one-frame scene keeps its frame, and a short film says so" fin_s107
    fin_step "spaces at a text's edges count on every centred text" fin_s108
    fin_step "a film's -t keeps its last frame and its sound, at 30000/1001 and at 29.995" fin_s109
    fin_step "an empty font name and a missing font file are refused for what they are" fin_s110
    fin_step "too many sounds and too long a repeat are refused before the picture" fin_s111
    fin_step "sheet names a missing drawtext and a slow last step" fin_s112
    fin_step "a clip cut in a pause holds the picture shown then" fin_s113
    fin_step "a pause holds the last B-frame even when the next picture is stored ahead" fin_s113b
    fin_step "an uneven clip starts with the same picture as a still at that time" fin_s113a
    fin_step "a clip whose sound outlasts its picture holds the last one" fin_s114
    fin_run
    [ "$fin_failed" -eq 0 ] || { echo "$fin_failed finishing check(s) failed" >&2; exit 1; }
}

# The checks of the release chain and the shells' completions (DEMO-0094). One
# definition, run by the full gate and alone by `./ci.sh --release-chain`. They
# need no display and no network: every outside program is a stand-in or a
# scratch repository under $tmp, so none of them can reach a real remote.
#
# A scratch repository is not the commit a workflow is running on, so nothing of
# GitHub's reaches it unless a check sets it on purpose. GITHUB_SHA reaching one
# made --verify-release refuse for another reason, on GitHub alone. So every run
# sets GitHub's variables to values that would mislead, here too, and chain_run
# removes them: a check that reads one fails on this machine as well.
chain_checks() {
    local name
    local -A github=()
    for name in $(compgen -e | grep '^GITHUB_' || true); do
        github[$name]=${!name}
    done
    export GITHUB_ACTIONS=true GITHUB_REF=refs/heads/not-a-release GITHUB_REF_NAME=not-a-release \
        GITHUB_REPOSITORY=nobody/nothing GITHUB_SHA=0000000000000000000000000000000000000000
    chain_run
    unset GITHUB_ACTIONS GITHUB_REF GITHUB_REF_NAME GITHUB_REPOSITORY GITHUB_SHA
    for name in "${!github[@]}"; do
        export "$name=${github[$name]}"
    done
}
chain_run() {
    local name ct="$tmp/chain"
    for name in $(compgen -e | grep '^GITHUB_' || true); do
        unset "$name"
    done
    mkdir -p "$ct"
    chain_tab_checks "$ct/tab"
    chain_install_checks "$ct/install"
    if ! command -v git >/dev/null || ! command -v ssh-keygen >/dev/null; then
        step "the release chain's scratch repositories"
        skipped "they need git and ssh-keygen, so their checks did not run"
        return 0
    fi
    chain_stand_ins "$ct/bin"
    mkdir -p "$ct/gh"
    # For these calls only: no git setting of this machine reaches the scratch
    # repositories, and the stand-in comes first on PATH.
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PATH="$ct/bin:$PATH" GH_STUB="$ct/gh" \
        chain_tag_checks "$ct/tag"
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PATH="$ct/bin:$PATH" GH_STUB="$ct/gh" \
        OSC_STUB="$ct/osc" chain_obs_checks "$ct/tag"
    PATH="$ct/bin:$PATH" GH_STUB="$ct/gh" chain_attach_checks "$ct/attach" "$ct/tag/repo"
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PATH="$ct/bin:$PATH" GH_STUB="$ct/gh" \
        chain_hook_checks "$ct/hook"
}

# An install from source that fails part way leaves nothing --uninstall misses
# (DEMO-0410). A stand-in install stops while writing the manual page.
chain_install_checks() {
    local at=$1 src=$1/src prefix=$1/prefix rc=0 left real_install
    step "an install from source that fails part way is undone by --uninstall"
    mkdir -p "$src/packaging" "$prefix"
    cp packaging/install.sh "$src/packaging/"
    printf 'script\n' > "$src/demoreel"
    printf 'page\n' > "$src/demoreel.1"
    mkdir "$1/bin"
    cat > "$1/bin/install" <<'INSTALLSTUB'
#!/usr/bin/env bash
if [[ ${2##*/} == demoreel.1 ]]; then
    mkdir -p "$(dirname "$3")"
    printf 'partial page\n' > "$3"
    exit 1
fi
exec "$REAL_INSTALL" "$@"
INSTALLSTUB
    chmod +x "$1/bin/install"
    real_install=$(command -v install)
    PATH="$1/bin:$PATH" REAL_INSTALL="$real_install" PREFIX=$prefix \
        "$src/packaging/install.sh" >/dev/null 2>&1 || rc=$?
    if [ "$rc" = 0 ] || [ ! -f "$prefix/share/man/man1/demoreel.1" ]; then
        echo "FAIL: the broken install did not leave a partial manual page (exit $rc)" >&2; exit 1
    fi
    PREFIX=$prefix "$src/packaging/install.sh" --uninstall || {
        echo "FAIL: --uninstall failed after a failed install" >&2; exit 1; }
    left=$(cd "$prefix" && find . -mindepth 1 | sort)
    [ -z "$left" ] || {
        echo "FAIL: --uninstall left what the failed install made:" >&2; echo "$left" >&2; exit 1; }
    # A list that cannot be written, as on a full disk, leaves the last one, and
    # the install says so.
    mkdir -p "$src/completions" "$src/data" "$src/po"
    cp completions/* "$src/completions/"
    cp data/io.github.milnet01.demoreel.* "$src/data/"
    printf 'po\n' > "$src/po/af.po"
    PREFIX=$prefix "$src/packaging/install.sh" || { echo "FAIL: a whole install failed" >&2; exit 1; }
    cp "$prefix/share/demoreel/installed" "$1/installed"
    mkdir "$prefix/share/demoreel/installed.new"
    rc=0
    left=$(PREFIX=$prefix "$src/packaging/install.sh" 2>&1) || rc=$?
    [ "$rc" != 0 ] && [[ $left == *"could not write"* ]] \
        && cmp -s "$1/installed" "$prefix/share/demoreel/installed" || {
        echo "FAIL: an install list that could not be written was lost or not reported: exit $rc: $left" >&2
        exit 1; }
    PREFIX=$prefix "$src/packaging/install.sh" --uninstall
    left=$(cd "$prefix" && find . -mindepth 1 | sort)
    [ -z "$left" ] || { echo "FAIL: --uninstall left files behind the kept list:" >&2; echo "$left" >&2; exit 1; }
    # Installed again over a whole one, stopping part way: what the first placed
    # and the second never reached is still --uninstall's to remove.
    PREFIX=$prefix "$src/packaging/install.sh" || { echo "FAIL: a whole install failed" >&2; exit 1; }
    rm "$src/completions/demoreel.fish"
    rc=0
    PREFIX=$prefix "$src/packaging/install.sh" >/dev/null 2>&1 || rc=$?
    [ "$rc" != 0 ] || { echo "FAIL: an install with a file missing did not stop" >&2; exit 1; }
    PREFIX=$prefix "$src/packaging/install.sh" --uninstall
    left=$(cd "$prefix" && find . -mindepth 1 | sort)
    [ -z "$left" ] || {
        echo "FAIL: --uninstall left files of an install a failed one went over:" >&2; echo "$left" >&2; exit 1; }
    echo "a failed install left nothing behind its --uninstall"
}

# A stand-in gh, so no check here can reach GitHub. It answers from GH_STUB:
# keys holds the account's published signing keys, assets/ the release's files,
# and built_from the commit a build record was made from.
chain_stand_ins() {
    mkdir -p "$1"
    cat > "$1/gh" <<'GHSTUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_STUB/calls"
case "$1 $2" in
"api --method")
    [ "$*" = "api --method GET repos/example/repo/actions/workflows/ci.yml/runs -f branch=main -f event=push -f status=success -F per_page=100" ] || exit 1
    cat "$GH_STUB/runs" ;;
"api users/milnet01/ssh_signing_keys")
    while IFS= read -r key; do
        printf 'milnet01@users.noreply.github.com namespaces="git" %s\n' "$key"
    done < "$GH_STUB/keys" ;;
"release download")
    tag=$3; shift 3
    while [ $# -gt 0 ]; do
        case $1 in
        --dir) dir=$2; shift ;;
        --pattern) patterns+=("$2"); shift ;;
        esac
        shift
    done
    mkdir -p "$dir"
    if [ "${GH_STUB_EDIT_RECIPE:-}" = 1 ]; then
        printf '\n# edited during download\n' >> packaging/demoreel.spec
    fi
    if [ "${#patterns[@]}" = 0 ]; then
        cp "$GH_STUB"/assets/* "$dir/"
    else
        for p in "${patterns[@]}"; do cp "$GH_STUB/assets/$p" "$dir/"; done
    fi ;;
"attestation verify")
    case " $* " in
    *" --source-digest $(cat "$GH_STUB/built_from") "*) ;;
    *) echo "stand-in gh: no build record from that commit" >&2; exit 1 ;;
    esac ;;
"release view")
    ls "$GH_STUB/page" ;;
"release upload")
    shift 3
    while [ $# -gt 0 ]; do
        case $1 in
        --clobber) ;;
        --repo) shift ;;
        *)
            [ ! -e "$GH_STUB/fail_at" ] || [ "${1##*/}" != "$(cat "$GH_STUB/fail_at")" ] || {
                echo "stand-in gh: the upload of ${1##*/} failed" >&2; exit 1; }
            cp "$1" "$GH_STUB/page/" ;;
        esac
        shift
    done ;;
*) echo "stand-in gh: not expected: $*" >&2; exit 1 ;;
esac
GHSTUB
    # A stand-in osc: nothing here may reach OBS. It keeps a checkout on disk and
    # says what was in it when it was committed.
    cat > "$1/osc" <<'OSCSTUB'
#!/usr/bin/env bash
shift 2  # -A api
printf '%s\n' "$*" >> "$OSC_STUB/calls"
case $1 in
results) cat "$OSC_STUB/results" ;;
buildlog) echo "stand-in osc: no log" >&2; exit 1 ;;
checkout)
    mkdir -p "$2/$3/.osc"
    printf old > "$2/$3/demoreel-rpmlintrc"
    printf old > "$2/$3/demoreel-0.0.1.tar.gz" ;;
commit) ls > "$OSC_STUB/committed"; cp demoreel.spec "$OSC_STUB/spec" ;;
update|addremove) ;;
*) echo "stand-in osc: not expected: $*" >&2; exit 1 ;;
esac
OSCSTUB
    # A stand-in podman for --obs-check: it starts no container, and keeps each
    # call and the script the container would have run.
    cat > "$1/podman" <<'PODMANSTUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$OSC_STUB/podman"
for arg in "$@"; do
    case $arg in *:/w:*) cp "${arg%%:*}/test.sh" "$OSC_STUB/test.sh" ;; esac
done
echo "stand-in podman: nothing ran"
PODMANSTUB
    chmod +x "$1/gh" "$1/osc" "$1/podman"
}

# A scratch repository holding this tree's script, recipes and gate, with a
# throwaway key its release-signers lists, and a bare origin on disk.
chain_repo() {  # folder
    mkdir -p "$1/repo"
    ssh-keygen -q -t ed25519 -N '' -C 'throwaway' -f "$1/key"
    git init -q --bare "$1/origin.git"
    cp -R ci.sh demoreel packaging "$1/repo/"
    printf 'milnet01@users.noreply.github.com namespaces="git" %s\n' "$(cat "$1/key.pub")" \
        > "$1/repo/packaging/release-signers"
    (
        cd "$1/repo"
        git init -q
        git config user.name chain
        git config user.email chain@example.invalid
        git config gpg.format ssh
        git config user.signingkey "$1/key.pub"
        git remote add origin "$1/origin.git"
        git add -A
        git commit -qm start
    )
}

chain_set_version() {  # folder version: a commit whose demoreel is that version
    ( cd "$1/repo" \
        && sed -i "s/^__version__ = .*/__version__ = \"$2\"/" demoreel \
        && git add demoreel && git commit -qm "$2" --allow-empty )
}

chain_expect_refusal() {  # what, the words expected, then the command run in repo
    local what=$1 words=$2 out rc=0
    shift 2
    out=$(cd "${repo:-.}" && "$@" 2>&1) || rc=$?
    if [ "$rc" = 0 ] || ! grep -qF -- "$words" <<<"$out"; then
        echo "FAIL: $what: expected a refusal naming \"$words\", got exit $rc:" >&2
        echo "$out" >&2
        exit 1
    fi
    echo "refused: $what"
}

chain_tag_checks() {
    local at=$1 repo=$1/repo old new
    step "a release tag must be signed, and be the tag and version it says"
    chain_repo "$at"
    ssh-keygen -q -t ed25519 -N '' -C 'stranger' -f "$at/stranger"
    cut -d' ' -f1,2 "$at/key.pub" > "$GH_STUB/keys"
    old=1.0.0 new=1.1.0
    (
        cd "$repo"
        chain_set_version "$at" "$old"
        git tag -s -m "$old" "v$old"
        # What an unsigned tag looks like (DEMO-0084 INV-1).
        git tag -a -m unsigned v9.9.9
        # Signed and correctly named, on a tree of another version.
        git tag -s -m wrong v1.0.9
        chain_set_version "$at" "$new"
        # An old signed object at a new name, the tree being of that version.
        git tag -s -m old-name v1.1.8
        git update-ref "refs/tags/v$new" "$(git rev-parse v1.1.8)"
        git tag -d v1.1.8 >/dev/null
        chain_set_version "$at" 1.2.0
        # As long as a tag that carries its changelog can be, and longer than a pipe
        # holds: a reader that stopped early would end git with an error.
        { echo good; echo; seq 1 40000; } > "$at/long"
        git tag -s -F "$at/long" v1.2.0
    )
    (cd "$repo" && ./ci.sh --verify-tag v1.2.0) >/dev/null || {
        echo "FAIL: a good tag with a long message was refused" >&2; exit 1; }
    (cd "$repo" && ./ci.sh --verify-tag "v$old") >/dev/null || {
        echo "FAIL: a good tag was refused, so the refusals below prove nothing" >&2; exit 1; }
    chain_expect_refusal "an unsigned tag" "is not signed" ./ci.sh --verify-tag v9.9.9
    chain_expect_refusal "an old signed object at a new name" "says it is the tag" \
        ./ci.sh --verify-tag "v$new"
    chain_expect_refusal "a signed tag on a tree of another version" "__version__" \
        ./ci.sh --verify-tag v1.0.9
    # DEMO-0095. Signed, named and versioned right, but by a key the signers
    # file does not list. Made on a branch of its own and removed, so the
    # steps below see the history they expect.
    (
        cd "$repo"
        git checkout -q -b stranger
        chain_set_version "$at" 1.3.0
        git -c user.signingkey="$at/stranger.pub" tag -s -m stranger v1.3.0
    )
    chain_expect_refusal "a tag signed by a key packaging/release-signers does not list" \
        "is not signed by a key in packaging/release-signers" ./ci.sh --verify-tag v1.3.0
    # The stand-in keyring vouches for both formats, so accepting either means
    # Git was allowed to ask it.
    printf '#!/bin/sh\ncat >/dev/null\nprintf "\\n[GNUPG:] %%s\\n" NEWSIG "GOODSIG 0123456789ABCDEF x" "VALIDSIG 0123456789ABCDEF0123456789ABCDEF01234567 2026-01-01 0 0 4 0 1 10 00 0123456789ABCDEF0123456789ABCDEF01234567" "TRUST_ULTIMATE 0 pgp"\n' > "$at/gpg-yes"
    chmod +x "$at/gpg-yes"
    local format program block
    chain_set_version "$at" 1.3.1
    for format in PGP x509; do
        case $format in
            PGP) program=gpg.program block='PGP SIGNATURE' ;;
            x509) program=gpg.x509.program block='SIGNED MESSAGE' ;;
        esac
        (
            cd "$repo"
            git config "$program" "$at/gpg-yes"
            printf 'object %s\ntype commit\ntag v1.3.1\ntagger x <x@example.invalid> 0 +0000\n\nm\n-----BEGIN %s-----\n\nx\n-----END %s-----\n' \
                "$(git rev-parse HEAD)" "$block" "$block" | git hash-object -t tag -w --stdin > "$at/signed-tag"
            git update-ref refs/tags/v1.3.1 "$(cat "$at/signed-tag")"
            git verify-tag v1.3.1 2>/dev/null
        ) || { echo "FAIL: the $format stand-in keyring did not vouch, so the next refusal proves nothing" >&2; exit 1; }
        chain_expect_refusal "a tag a $format keyring vouches for" \
            "is not signed by a key in packaging/release-signers" ./ci.sh --verify-tag v1.3.1
        (cd "$repo" && git config --unset "$program" && git tag -d v1.3.1 >/dev/null)
    done
    (
        cd "$repo"
        git checkout -q -
        git tag -d v1.3.0 >/dev/null
        git branch -q -D stranger
    )

    step "the release job builds the signed tag's tree, and no other"
    (
        cd "$repo"
        git push -q origin HEAD:refs/heads/main refs/tags/v1.2.0
        git checkout -q --detach v1.2.0
    )
    (cd "$repo" && GITHUB_SHA=$(git rev-parse HEAD) ./ci.sh --verify-release v1.2.0) >/dev/null || {
        echo "FAIL: the signed tag's own tree was refused" >&2; exit 1; }
    chain_expect_refusal "a run started from another commit" "this run started from" \
        env GITHUB_SHA=0000000000000000000000000000000000000000 ./ci.sh --verify-release v1.2.0
    (cd "$repo" && git checkout -q --detach HEAD~1)
    chain_expect_refusal "a tree other than the tag's, as a branch of its name gives" \
        "the tree checked out is" ./ci.sh --verify-release v1.2.0
    (cd "$repo" && git checkout -q --detach v1.2.0 && echo changed >> packaging/PKGBUILD)
    chain_expect_refusal "a tree changed since the tag" "differs from" ./ci.sh --verify-release v1.2.0
    (cd "$repo" && git checkout -q -- packaging/PKGBUILD)
    cut -d' ' -f1,2 "$at/stranger.pub" > "$GH_STUB/keys"
    chain_expect_refusal "a key the account does not publish" "not signed by a key the GitHub" \
        ./ci.sh --verify-release v1.2.0
    cut -d' ' -f1,2 "$at/key.pub" > "$GH_STUB/keys"

    step "--release-check ties the files to the signed commit, and keeps the local tag"
    mkdir -p "$GH_STUB/assets"
    printf 'pretend package\n' > "$GH_STUB/assets/PKGBUILD"
    (cd "$GH_STUB/assets" && sha256sum PKGBUILD > SHA256SUMS)
    (cd "$repo" && git rev-parse 'v1.2.0^{commit}') > "$GH_STUB/built_from"
    (cd "$repo" && ./ci.sh --release-check v1.2.0) >/dev/null || {
        echo "FAIL: a good release was refused" >&2; exit 1; }
    local tag_before out
    tag_before=$(git -C "$repo" rev-parse refs/tags/v1.2.0)
    git -C "$repo" update-ref -d refs/tags/v1.2.0
    out=$(cd "$repo" && ./ci.sh --release-check v1.2.0 2>&1)
    grep -qF 'this clone has no local v1.2.0 tag' <<<"$out" || {
        echo "FAIL: --release-check did not report the missing local tag: $out" >&2; exit 1; }
    git -C "$repo" update-ref refs/tags/v1.2.0 "$tag_before"
    [ -z "$(cd "$repo" && git for-each-ref refs/demoreel-release-check)" ] || {
        echo "FAIL: --release-check left its scratch ref behind" >&2; exit 1; }
    # Built while the tag stood on another commit, and moved back since.
    (cd "$repo" && git rev-parse HEAD~1) > "$GH_STUB/built_from"
    chain_expect_refusal "files built from another commit than the signed one" \
        "has no build record" ./ci.sh --release-check v1.2.0
    (cd "$repo" && git rev-parse 'v1.2.0^{commit}') > "$GH_STUB/built_from"
    # The tag moved on GitHub. The clone's copy is the evidence, and must survive.
    local own moved
    own=$(cd "$repo" && git rev-parse v1.2.0)
    (
        cd "$repo"
        git tag -s -f -m moved v1.2.0 HEAD~1 >/dev/null
        git push -q -f origin refs/tags/v1.2.0
        git update-ref refs/tags/v1.2.0 "$own"
    )
    chain_expect_refusal "a tag moved on the remote" "has moved" ./ci.sh --release-check v1.2.0
    moved=$(cd "$repo" && git rev-parse v1.2.0)
    [ "$moved" = "$own" ] || {
        echo "FAIL: --release-check overwrote the clone's own tag" >&2; exit 1; }
    echo "the clone's own tag was left as it was"
}

# The two OBS scripts as far as a stand-in osc, in the repository the tag checks
# left at the signed tag v1.2.0.
chain_obs_checks() {
    local at=$1 repo=$1/repo stub=$OSC_STUB stage=$1/from status_rc out
    step "nothing reaches OBS without a signed tag and a build record from its commit"
    mkdir -p "$stub" "$stage"
    (cd "$repo" && git rev-parse 'v1.2.0^{commit}') > "$GH_STUB/built_from"
    rm -rf "$GH_STUB/assets"
    mkdir -p "$GH_STUB/assets"
    printf 'pretend tarball\n' > "$GH_STUB/assets/demoreel-1.2.0.tar.gz"
    printf "sha256sums=('%s')\n" "$(sha256sum < "$GH_STUB/assets/demoreel-1.2.0.tar.gz" | cut -d' ' -f1)" \
        > "$GH_STUB/assets/PKGBUILD"
    cp "$GH_STUB/assets/demoreel-1.2.0.tar.gz" "$GH_STUB/assets/PKGBUILD" "$stage/"
    (cd "$repo" && git rev-parse HEAD~1) > "$GH_STUB/built_from"
    export OBS_WORKDIR=$at/work
    chain_expect_refusal "files with no build record from the signed commit" \
        "has no build record" packaging/obs/obs-submit.sh
    chain_expect_refusal "a folder's files with no build record" \
        "has no build record" packaging/obs/obs-submit.sh --from "$stage"
    [ ! -e "$stub/calls" ] || { echo "FAIL: osc was called anyway:" >&2; cat "$stub/calls" >&2; exit 1; }
    (cd "$repo" && git rev-parse 'v1.2.0^{commit}') > "$GH_STUB/built_from"
    (
        cd "$repo"
        git tag -d v1.2.0 >/dev/null
        git tag -a -m unsigned v1.2.0
    )
    chain_expect_refusal "an unsigned tag" "did not pass" packaging/obs/obs-submit.sh
    [ ! -e "$stub/calls" ] || { echo "FAIL: osc was called anyway:" >&2; cat "$stub/calls" >&2; exit 1; }
    (
        cd "$repo"
        git tag -d v1.2.0 >/dev/null
        git tag -s -m signed v1.2.0
    )
    # With no gh, the script says gh is missing, not that the release lacks
    # its files (DEMO-0409). The PATH is this one less every folder holding a
    # gh, whose other programs are linked into one folder in its place.
    local no_gh=$at/no-gh dir path_without_gh=''
    mkdir -p "$no_gh"
    while read -r dir; do
        [ -n "$dir" ] || continue
        if [ -e "$dir/gh" ]; then
            find "$dir" -maxdepth 1 ! -name gh ! -path "$dir" -exec ln -sfn -t "$no_gh" {} + 2>/dev/null || true
        else
            path_without_gh=$dir:$path_without_gh
        fi
    done < <(tr ':' '\n' <<<"$PATH" | tac)
    path_without_gh=$no_gh:$path_without_gh
    if PATH=$path_without_gh command -v gh >/dev/null; then
        echo "FAIL: the PATH without gh still finds one" >&2; exit 1
    fi
    chain_expect_refusal "a submit with no gh" "gh is not installed" \
        env PATH="$path_without_gh" packaging/obs/obs-submit.sh
    [ ! -e "$stub/calls" ] || { echo "FAIL: osc was called anyway:" >&2; cat "$stub/calls" >&2; exit 1; }
    (cd "$repo" && GH_STUB_EDIT_RECIPE=1 packaging/obs/obs-submit.sh) >/dev/null 2>&1 || {
        echo "FAIL: a good release was refused" >&2; exit 1; }
    (
        cd "$repo"
        { printf '%%define ver 1.2.0\n'; git show v1.2.0:packaging/demoreel.spec; } \
            | diff - "$stub/spec"
    ) || { echo "FAIL: OBS staged a recipe that differs from the tag" >&2; exit 1; }
    git -C "$repo" restore packaging/demoreel.spec
    grep -qx 'demoreel-1.2.0.tar.gz' "$stub/committed" || {
        echo "FAIL: the release's tarball was not committed:" >&2; cat "$stub/committed" >&2; exit 1; }
    ! grep -qE 'demoreel-0.0.1|demoreel-rpmlintrc' "$stub/committed" || {
        echo "FAIL: a file the release does not have stayed on OBS:" >&2; cat "$stub/committed" >&2; exit 1; }
    # Trying the staging on files no release has yet sends nothing.
    rm -f "$stub/calls"
    out=$(cd "$repo" && packaging/obs/obs-submit.sh --dry-run --from "$stage" 2>&1)
    grep -q 'no build record was checked' <<<"$out" || {
        echo "FAIL: --dry-run --from did not say what it skipped:" >&2; echo "$out" >&2; exit 1; }
    [ ! -e "$stub/calls" ] || { echo "FAIL: a dry run called osc" >&2; exit 1; }
    echo "a good release was committed, without what it no longer has"

    step "obs-status names every target that did not build"
    export POLL_SECS=0 MAX_POLLS=1
    local targets_all repo_a repo_b
    targets_all=$(awk '$1 !~ /^(#|$)/ { print $1 }' "$repo/packaging/obs/targets")
    repo_a=$(sed -n 1p <<<"$targets_all")
    repo_b=$(sed -n 2p <<<"$targets_all")
    chain_results() {  # the status of the first target, of the second, of the rest
        local i=0 t status
        while read -r t; do
            i=$((i + 1))
            status=$3; [ "$i" = 1 ] && status=$1; [ "$i" = 2 ] && status=$2
            [ "$status" = none ] || printf '%s x86_64 demoreel %s\n' "$t" "$status"
        done <<<"$targets_all" > "$stub/results"
    }
    chain_results succeeded succeeded succeeded
    (cd "$repo" && packaging/obs/obs-status.sh) >/dev/null || {
        echo "FAIL: every target built, and obs-status failed" >&2; exit 1; }
    chain_results unresolvable broken succeeded
    status_rc=0
    out=$(cd "$repo" && packaging/obs/obs-status.sh 2>&1) || status_rc=$?
    [ "$status_rc" != 0 ] && grep -qF "$repo_a (" <<<"$out" && grep -qF "$repo_b (" <<<"$out" || {
        echo "FAIL: a target with no log should not hide the next: exit $status_rc:" >&2
        echo "$out" >&2; exit 1; }
    chain_results none succeeded succeeded
    chain_expect_refusal "a target OBS does not list" "lists no build for it" packaging/obs/obs-status.sh
    chain_results excluded succeeded succeeded
    chain_expect_refusal "a target OBS excluded" "$repo_a (excluded)" packaging/obs/obs-status.sh
    echo "obs-status named each, and passed only when all built"
    unset OBS_WORKDIR POLL_SECS MAX_POLLS

    step "obs-setup changes OBS only when asked to, and with every target"
    : > "$stub/calls"
    chain_expect_refusal "an argument obs-setup does not take" "usage:" packaging/obs/obs-setup.sh --help
    cp "$repo/packaging/obs/targets" "$at/targets.kept"
    rm "$repo/packaging/obs/targets"
    chain_expect_refusal "no targets file" "targets" packaging/obs/obs-setup.sh
    echo '# none' > "$repo/packaging/obs/targets"
    chain_expect_refusal "a targets file with no target" "lists no target" packaging/obs/obs-setup.sh
    cp "$at/targets.kept" "$repo/packaging/obs/targets"
    [ ! -s "$stub/calls" ] || { echo "FAIL: osc was called anyway:" >&2; cat "$stub/calls" >&2; exit 1; }

    step "--obs-check tests the project obs-env.sh names"
    mkdir "$stub/queue"
    cat > "$stub/queue/quiet-machine" <<'QUEUE'
#!/bin/sh
[ "$1" = tasks ] && printf '%s\n' "$2" >> "$OSC_STUB/tasks"
QUEUE
    chmod +x "$stub/queue/quiet-machine"
    out=$(cd "$repo" && env -u DEMOREEL_GATE_COUNTED PATH="$stub/queue:$PATH" \
        OBS_PROJECT=home:someone:trial ./ci.sh --obs-check 2>&1) || {
        echo "FAIL: --obs-check did not run against the stand-ins:" >&2; echo "$out" >&2; exit 1; }
    local url=https://download.opensuse.org/repositories/home:/someone:/trial/
    [ "$(grep -cF -- "OBS_URL=$url" "$stub/podman")" = "$(wc -l <<<"$targets_all")" ] \
        && ! grep -qE 'home:/?milnet' "$stub/podman" || {
        echo "FAIL: --obs-check did not test OBS_PROJECT's repositories:" >&2
        head -1 "$stub/podman" >&2; exit 1; }
    ! grep -nE 'home[:_]milnet' "$stub/test.sh" >&2 || {
        echo "FAIL: the containers' script names a project of its own" >&2; exit 1; }
    local total queue expected target
    total=$(wc -l <<<"$targets_all")
    queue=$(cat "$stub/tasks" 2>/dev/null || true)
    expected=$({ echo "$total"; for target in $targets_all; do echo +1; done; })
    [ "$queue" = "$expected" ] || {
        echo "FAIL: --obs-check should report $total tasks and $total completions; got: ${queue:-<nothing>}" >&2
        exit 1; }
    echo "every container was pointed at home:someone:trial"
}

# The hook in .githooks, from a scratch clone against a scratch bare remote, with
# a gate script that writes down what it was asked to do. Its first checks are
# the mode decision itself, in this very ci.sh.
chain_hook_checks() {
    local at=$1 hook=$PWD/.githooks/pre-push repo=$1/repo gate_log=$1/gate.log base out rc
    # The hook keeps its worktrees and its list of passed commits there.
    local -x XDG_CACHE_HOME=$1/cache
    step "a rename to documentation is not a documentation-only change"
    mkdir -p "$repo/.githooks"
    git init -q --bare "$at/origin.git"
    cp ci.sh "$repo/ci.sh.real"
    cp demoreel "$repo/demoreel"
    (
        cd "$repo"
        git init -q
        git config user.name chain
        git config user.email chain@example.invalid
        git remote add origin "$at/origin.git"
        mkdir packaging
        echo code > packaging/install.sh
        echo words > notes.md
        mv ci.sh.real ci.sh
        git add -A
        git commit -qm start
        git mv packaging/install.sh packaging/install.md
        git commit -qm rename
        echo more >> notes.md
        git add notes.md
        git commit -qm notes
    )
    out=$(printf 'README.md\ndemoreel' | "$gate_self" --docs-mode)
    [ -z "$out" ] || { echo "FAIL: an unterminated code path chose \"$out\"" >&2; exit 1; }
    out=$(cd "$repo" && ./ci.sh --docs-mode-between HEAD~2 HEAD~1)
    [ -z "$out" ] || { echo "FAIL: a rename to .md chose \"$out\", not the full gate" >&2; exit 1; }
    out=$(cd "$repo" && ./ci.sh --docs-mode-between HEAD~1 HEAD)
    [ "$out" = --docs ] || { echo "FAIL: a change to notes.md chose \"$out\", not --docs" >&2; exit 1; }
    out=$(cd "$repo" && ./ci.sh --docs-mode-between HEAD~1 no-such-commit)
    [ -z "$out" ] || { echo "FAIL: a range it could not read chose \"$out\"" >&2; exit 1; }
    # A hook run from a linked worktree hands its GIT_DIR down to the gate.
    git init -q "$at/elsewhere"
    out=$(cd "$repo" && GIT_DIR=$at/elsewhere/.git ./ci.sh --docs-mode-between HEAD~1 HEAD)
    [ "$out" = --docs ] || { echo "FAIL: GIT_DIR sent ci.sh to another repository: \"$out\"" >&2; exit 1; }
    # What ci.yml asks from the event GitHub describes. HEAD~1 to HEAD
    # is documentation alone, so any other answer comes from the event. The base
    # that belongs to the other event is one that would give the other answer.
    local notes start unrelated
    notes=$(git -C "$repo" rev-parse HEAD) start=$(git -C "$repo" rev-parse HEAD~2)
    chain_github_mode() {  # event, base, head
        local pr=$2 before=$2 other=$start
        [ "$2" = "$notes~1" ] || other="$notes~1"
        if [ "$1" = pull_request ]; then before=$other; else pr=$other; fi
        (cd "$repo" && EVENT_NAME=$1 PR_BASE_SHA=$pr PUSH_BEFORE_SHA=$before HEAD_SHA=$3 \
            GH_TOKEN=${4-stub} GITHUB_REPOSITORY=example/repo GITHUB_REF_NAME=main \
            ./ci.sh --github-mode 2>"$at/mode.err")
    }
    out=$(chain_github_mode pull_request "$notes~1" "$notes")
    [ "$out" = --docs ] || { echo "FAIL: a pull request of documentation chose \"$out\"" >&2; exit 1; }
    out=$(chain_github_mode pull_request "$start" "$notes")
    [ -z "$out" ] || { echo "FAIL: a pull request with code in it chose \"$out\"" >&2; exit 1; }
    out=$(chain_github_mode pull_request 0000000000000000000000000000000000000000 "$notes")
    [ -z "$out" ] || { echo "FAIL: a pull request with no base chose \"$out\"" >&2; exit 1; }
    chain_passing_runs() {
        local sha comma=''
        printf '{"workflow_runs":['
        for sha in "$@"; do
            printf '%s{"head_sha":"%s","head_branch":"main","event":"push","status":"completed","conclusion":"success"}' "$comma" "$sha"
            comma=,
        done
        printf ']}\n'
    }
    chain_passing_runs "$start" > "$GH_STUB/runs"
    out=$(chain_github_mode push "$notes~1" "$notes")
    [ -z "$out" ] || { echo "FAIL: documentation after a cancelled code push chose '$out'" >&2; exit 1; }
    unrelated=$(git -C "$repo" commit-tree "$start^{tree}" -m unrelated)
    chain_passing_runs "$unrelated" "$(git -C "$repo" rev-parse "$notes~1")" "$start" > "$GH_STUB/runs"
    out=$(chain_github_mode push "$start" "$notes")
    [ "$out" = --docs ] || { echo "FAIL: documentation after a passing code push chose '$out'" >&2; exit 1; }
    local problem token
    for problem in unrelated missing empty junk failed no-token; do
        token=stub
        case $problem in
            unrelated) chain_passing_runs "$unrelated" > "$GH_STUB/runs" ;;
            missing) chain_passing_runs 0000000000000000000000000000000000000000 > "$GH_STUB/runs" ;;
            empty) chain_passing_runs > "$GH_STUB/runs" ;;
            junk) echo unexpected > "$GH_STUB/runs" ;;
            failed) rm "$GH_STUB/runs" ;;
            no-token)
                token=''
                chain_passing_runs "$(git -C "$repo" rev-parse "$notes~1")" > "$GH_STUB/runs" ;;
        esac
        out=$(chain_github_mode push "$notes~1" "$notes" "$token")
        if [ -n "$out" ] || ! grep -qF 'so the full gate runs' "$at/mode.err"; then
            echo "FAIL: GitHub mode with $problem chose '$out' or did not say why" >&2; exit 1
        fi
    done
    out=$(chain_github_mode workflow_dispatch "$notes~1" "$notes")
    [ -z "$out" ] || { echo "FAIL: a run started by hand chose \"$out\"" >&2; exit 1; }
    echo "a push covers code since the last passing run, and doubt gets the full gate"

    step "the pre-push hook answers for the pushed commits, not the working tree"
    rm -rf "$repo" "$at/origin.git"
    mkdir -p "$repo/.githooks"
    git init -q --bare "$at/origin.git"
    cp "$hook" "$repo/.githooks/pre-push"
    chmod +x "$repo/.githooks/pre-push"
    # The gate here writes down each run. Its --docs-mode counts .md alone,
    # unless the DOCS_ANY line says otherwise.
    cat > "$repo/ci.sh" <<'FAKEGATE'
#!/usr/bin/env bash
cd "$(dirname "$0")" || exit 1
DOCS_ANY=false
if [ "${1:-}" = --docs-mode ]; then
    paths=$(cat)
    if $DOCS_ANY || ! grep -qvE '\.md$|^$' <<<"$paths"; then echo --docs; fi
    exit 0
fi
printf '%s %s\n' "${1:-full}" "$(git rev-parse HEAD)" >> "$GATE_LOG"
[ ! -e fail-the-gate ]
FAKEGATE
    chmod +x "$repo/ci.sh"
    (
        cd "$repo"
        git init -q -b main
        git config user.name chain
        git config user.email chain@example.invalid
        git config core.hooksPath .githooks
        git remote add origin "$at/origin.git"
        echo code > code.sh
        echo words > notes.md
        git add -A
        git commit -qm start
        git push -q --no-verify origin main
    )
    chain_commit() {  # file: one commit changing it, on the current branch
        (cd "$repo" && echo more >> "$1" && git add "$1" && git commit -qm "$1")
    }
    # Every push scans through a stand-in that says what it was asked and
    # answers, never the machine's own gitleaks (DEMO-0439).
    cat > "$at/gitleaks" <<'FAKESCAN'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GATE_LOG.scan"
# As gitleaks does, an ignore file in the folder it scans silences what it
# finds. The folder it runs in counts too, so moving the hook's arguments
# cannot leave the ignore-file case testing nothing.
[ -e "${*: -1}/.gitleaksignore" ] || [ -e .gitleaksignore ] && exit 0
exit "${SCAN_RC:-0}"
FAKESCAN
    chmod +x "$at/gitleaks"
    chain_scans() { { cat "$gate_log.scan" 2>/dev/null || true; } | wc -l; }
    chain_push() {  # git push's arguments after origin; sets out and rc
        rc=0
        scans=$(chain_scans)
        out=$(cd "$repo" && PATH="$at:$PATH" GATE_LOG=$gate_log git push origin "$@" 2>&1) || rc=$?
    }
    chain_gate_ran() {  # what, the mode expected: the push passed, gated at the tip
        local tip want
        tip=$(cd "$repo" && git rev-parse HEAD)
        want="$2 $tip"
        [ "$rc" = 0 ] && [ "$(tail -1 "$gate_log" 2>/dev/null)" = "$want" ] || {
            echo "FAIL: $1: wanted exit 0 and \"$want\", got exit $rc and \"$(tail -1 "$gate_log" 2>/dev/null)\":" >&2
            echo "$out" >&2; exit 1; }
        echo "gated: $1"
    }
    chain_commit code.sh
    chain_push main
    chain_gate_ran "a code push" full
    [ -s "$gate_log.scan" ] || {
        echo "FAIL: the first push did not scan through the stand-in: $out" >&2; exit 1; }
    chain_commit notes.md
    chain_push main
    chain_gate_ran "a documentation push" --docs
    chain_commit code.sh
    chmod -x "$repo/ci.sh"
    chain_push main
    chain_gate_ran "ci.sh not executable in the working tree only" full
    chmod +x "$repo/ci.sh"
    chain_commit code.sh
    rm "$repo/ci.sh"
    chain_push main
    chain_gate_ran "ci.sh deleted from the working tree only" full
    (cd "$repo" && git checkout -q -- ci.sh)
    chain_commit code.sh
    sed -i 's/^DOCS_ANY=false/DOCS_ANY=true/' "$repo/ci.sh"
    chain_push main
    chain_gate_ran "an uncommitted edit calling everything documentation" full
    (cd "$repo" && git checkout -q -- ci.sh && git mv code.sh code.md && git commit -qm rename)
    chain_push main
    chain_gate_ran "a rename to .md on a branch the remote has" full
    (cd "$repo" && echo code > more.sh && git add more.sh && git commit -qm more)
    chain_push main
    chain_gate_ran "a new file of code" full
    (cd "$repo" && git checkout -q -b renamed && git mv more.sh more.md && git commit -qm rename)
    chain_push renamed
    chain_gate_ran "a rename to .md on a branch new to the remote" full
    # A merge's own edits count, though the commit log shows none by default.
    (
        cd "$repo"
        git checkout -q -b side
        echo side >> notes.md
        git add notes.md
        git commit -qm side
        git checkout -q renamed
        git checkout -q -b merged
        git merge -q --no-ff --no-commit side >/dev/null
        echo edit >> code.md
        echo edit > other.sh
        git add -A
        git commit -qm merged
    )
    chain_push merged
    chain_gate_ran "a merge carrying its own edits, on a new branch" full
    (cd "$repo" && git checkout -q main)

    # From a linked worktree git exports GIT_DIR, and the gate must not read it.
    (cd "$repo" && git worktree add -q -b linked "$at/linked" && cd "$at/linked" \
        && echo linked >> notes.md && git add notes.md && git commit -qm linked)
    chain_commit code.sh
    rc=0
    out=$(cd "$at/linked" && PATH="$at:$PATH" GATE_LOG=$gate_log git push origin main 2>&1) || rc=$?
    chain_gate_ran "a push from a linked worktree of another branch" full

    # DEMO-0486. A commit that passed is not gated again: for a branch and a tag
    # pushed together, or for a tag pushed after it. One that never ran is.
    chain_gated() {  # what, how many gate runs the push should have made
        [ "$rc" = 0 ] && [ "$(($(wc -l < "$gate_log") - base))" = "$2" ] || {
            echo "FAIL: $1: wanted exit 0 and $2 gate runs, got exit $rc and $(($(wc -l < "$gate_log") - base)):" >&2
            echo "$out" >&2; exit 1; }
        # A push spared the gate may go to another remote, so it is still scanned.
        [ "$(chain_scans)" -gt "$scans" ] || {
            echo "FAIL: $1: the push was not scanned for secrets" >&2; exit 1; }
        echo "gate runs, $2: $1"
    }
    chain_commit code.sh
    (cd "$repo" && git tag -a -m together together)
    base=$(wc -l < "$gate_log")
    chain_push main together
    chain_gated "a branch and an annotated tag at one commit" 1
    (cd "$repo" && git tag later)
    base=$(wc -l < "$gate_log")
    chain_push later
    chain_gated "a tag alone on a commit that passed" 0
    chain_commit notes.md
    chain_push main
    (cd "$repo" && git tag words)
    base=$(wc -l < "$gate_log")
    chain_push words
    chain_gated "a tag alone on a commit that passed as documentation" 0
    chain_commit code.sh
    (cd "$repo" && git push -q --no-verify origin main && git tag unproven)
    base=$(wc -l < "$gate_log")
    chain_push unproven
    chain_gated "a tag alone on a commit pushed with no gate" 1
    chain_commit code.sh
    (cd "$repo" && git push -q --no-verify origin main)
    chain_commit notes.md
    chain_push main
    (cd "$repo" && git tag words-over-unproven)
    base=$(wc -l < "$gate_log")
    chain_push words-over-unproven
    chain_gated "a tag alone on documentation over code pushed with no gate" 1
    # Code on one branch gives each branch of the push the full gate, and so
    # does a branch whose commit on the remote is not here.
    chain_both_full() {  # what: the last push gated two tips, both in full
        chain_gated "$1" 2
        [ "$(tail -2 "$gate_log" | grep -c '^full ')" = 2 ] || {
            echo "FAIL: $1: not both in full: $(tail -2 "$gate_log")" >&2; exit 1; }
    }
    (cd "$repo" && git checkout -q -b two-code)
    chain_commit code.sh
    (cd "$repo" && git checkout -q -b two-words main)
    chain_commit notes.md
    base=$(wc -l < "$gate_log")
    chain_push two-code two-words
    chain_both_full "code on one branch and documentation on another, pushed together"
    local unknown
    unknown=$(git -C "$at/origin.git" -c user.name=x -c user.email=x@example.invalid \
        commit-tree -m unknown "main^{tree}")
    git -C "$at/origin.git" update-ref refs/heads/unknown "$unknown"
    (cd "$repo" && git checkout -q -b unknown)
    chain_commit notes.md
    (cd "$repo" && git checkout -q -b words-too)
    chain_commit notes.md
    base=$(wc -l < "$gate_log")
    chain_push +unknown words-too
    chain_both_full "a branch over a commit that is not here, with documentation beside it"
    (cd "$repo" && git checkout -q main)
    chain_commit code.sh
    (cd "$repo" && git push -q --no-verify origin main)
    chain_commit notes.md
    (cd "$repo" && git tag words-first)
    chain_push words-first
    chain_gate_ran "a tag whose own commit is documentation, over ungated code" full
    # What another remote has is new to this one, and a merge's own edits are
    # scanned.
    (cd "$repo" && git update-ref refs/remotes/other/x HEAD && git checkout -q -b elsewhere)
    chain_push elsewhere
    [ "$rc" = 0 ] && grep -q -- '--diff-merges=remerge .*--remotes=origin' <<<"$(tail -1 "$gate_log.scan")" || {
        echo "FAIL: a new branch was not scanned for what this remote lacks: $(tail -1 "$gate_log.scan")" >&2
        exit 1; }
    (cd "$repo" && git update-ref -d refs/remotes/other/x && git checkout -q main)

    # What must stop a push, and what must not.
    (cd "$repo" && touch fail-the-gate && git add fail-the-gate && git commit -qm fail)
    chain_push main
    [ "$rc" != 0 ] && grep -q 'gate FAILED' <<<"$out" || {
        echo "FAIL: a gate that failed at the tip let the push through: $out" >&2; exit 1; }
    # The same commit again: a failure must not be written down as a pass.
    base=$(wc -l < "$gate_log")
    chain_push main
    [ "$rc" != 0 ] && [ "$(wc -l < "$gate_log")" = "$((base + 1))" ] || {
        echo "FAIL: a commit whose gate failed was let through the second time: exit $rc: $out" >&2; exit 1; }
    (cd "$repo" && git rm -q fail-the-gate && git update-index --chmod=-x ci.sh && git commit -qm noexec)
    chain_push main
    [ "$rc" != 0 ] && grep -q 'gate FAILED' <<<"$out" || {
        echo "FAIL: a committed ci.sh that cannot run let the push through: $out" >&2; exit 1; }
    (cd "$repo" && git update-index --chmod=+x ci.sh && git checkout -q -- ci.sh && git commit -qm exec)
    base=$(wc -l < "$gate_log")
    (cd "$repo" && git rm -q ci.sh && git commit -qm gone)
    chain_push main
    [ "$rc" = 0 ] && grep -q 'no ci.sh at' <<<"$out" && [ "$(wc -l < "$gate_log")" = "$base" ] || {
        echo "FAIL: a tip with no ci.sh should pass, saying so: exit $rc: $out" >&2; exit 1; }
    echo "stopped: a failing gate and a ci.sh that cannot run; passed: a tip with no ci.sh"

    # The secret scan, through the stand-in.
    (cd "$repo" && git revert --no-edit HEAD >/dev/null)
    rm -f "$gate_log.scan"
    chain_commit code.md
    rc=0
    out=$(cd "$repo" && PATH="$at:$PATH" SCAN_RC=1 GATE_LOG=$gate_log git push origin main 2>&1) || rc=$?
    [ "$rc" != 0 ] && grep -q 'secret scan' <<<"$out" && grep -q -- '--log-opts' "$gate_log.scan" || {
        echo "FAIL: a scan that found something let the push through: exit $rc: $out" >&2; exit 1; }
    # DEMO-0377: the scan's settings are the pushed commits', so an
    # uncommitted ignore file cannot silence it.
    echo 'planted' > "$repo/.gitleaksignore"
    rc=0
    out=$(cd "$repo" && PATH="$at:$PATH" SCAN_RC=1 GATE_LOG=$gate_log git push origin main 2>&1) || rc=$?
    rm "$repo/.gitleaksignore"
    [ "$rc" != 0 ] && grep -q 'secret scan' <<<"$out" || {
        echo "FAIL: an uncommitted .gitleaksignore silenced the scan: exit $rc: $out" >&2; exit 1; }
    rm -f "$gate_log.scan"
    out=$(cd "$repo" && PATH="$at:$PATH" GATE_LOG=$gate_log git push origin main 2>&1) || {
        echo "FAIL: a clean scan stopped the push: $out" >&2; exit 1; }
    grep -q -- '--log-opts' "$gate_log.scan" 2>/dev/null || {
        echo "FAIL: a clean push went through without the scan running: $out" >&2; exit 1; }
    echo "the pushed commits are scanned for secrets with their own settings, and a finding stops the push"

    # A git with no --diff-merges=remerge. The hook is run by
    # itself: git push puts its own git ahead of any stand-in on a hook's PATH.
    mkdir -p "$at/old-git"
    { printf '#!/usr/bin/env bash\ncase " $* " in *" --diff-merges=remerge "*) exit 128 ;; esac\n'
      printf 'exec %q "$@"\n' "$(command -v git)"; } > "$at/old-git/git"
    chmod +x "$at/old-git/git"
    out=$(cd "$repo" && printf 'refs/heads/main %s refs/heads/main %040d\n' "$(git rev-parse HEAD)" 0 \
        | PATH="$at/old-git:$at:$PATH" GATE_LOG=$gate_log .githooks/pre-push origin "$at/origin.git" 2>&1) || {
        echo "FAIL: an old git stopped the push: $out" >&2; exit 1; }
    grep -q 'this git is too old' <<<"$out" && ! grep -q remerge <<<"$(tail -1 "$gate_log.scan")" || {
        echo "FAIL: a git too old to scan a merge was not said so: $out" >&2; exit 1; }
    echo "a git too old to scan a merge is said so"
}

# Attaching the files to a release: all of a set or a set marked unfinished,
# whatever a run dies on.
chain_attach_checks() {
    local files=$1/files page=$GH_STUB/page calls
    step "a release's files arrive with SHA256SUMS last, and a whole set is not replaced"
    mkdir -p "$files" "$page"
    printf 'one\n' > "$files/demoreel_1-1_all.deb"
    printf 'two\n' > "$files/PKGBUILD"
    printf 'three\n' > "$files/demoreel-1.tar.gz"
    (cd "$files" && sha256sum demoreel_1-1_all.deb PKGBUILD demoreel-1.tar.gz > SHA256SUMS)
    chain_expect_refusal "a release without an RPM" "expected the four files for" \
        ./ci.sh --release-ready v1 "$files"
    printf 'four\n' > "$files/demoreel-1-1.noarch.rpm"
    (cd "$files" && sha256sum demoreel_1-1_all.deb PKGBUILD demoreel-1.tar.gz demoreel-1-1.noarch.rpm > SHA256SUMS)
    chain_expect_refusal "files for another release" "expected the four files for" \
        ./ci.sh --release-attach v2 "$files"
    [ -z "$(ls -A "$page")" ] || { echo "FAIL: files for another release were uploaded" >&2; exit 1; }
    : > "$GH_STUB/calls"
    ./ci.sh --release-attach v1 "$files" >/dev/null
    [ -e "$page/SHA256SUMS" ] && [ -e "$page/PKGBUILD" ] && [ -e "$page/demoreel_1-1_all.deb" ] || {
        echo "FAIL: not every file reached the release: $(ls "$page")" >&2; exit 1; }
    calls=$(grep '^release upload' "$GH_STUB/calls")
    # Alone: the last call names no other file, and the files went in a call
    # before it (DEMO-0095: one call carrying all of them passed).
    grep -q SHA256SUMS <<<"$(tail -1 <<<"$calls")" \
        && ! grep -qE 'PKGBUILD|\.deb' <<<"$(tail -1 <<<"$calls")" \
        && grep -q PKGBUILD <<<"$(head -n -1 <<<"$calls")" \
        && ! grep -q SHA256SUMS <<<"$(head -n -1 <<<"$calls")" || {
        echo "FAIL: SHA256SUMS did not go last and alone:" >&2; echo "$calls" >&2; exit 1; }
    chain_expect_refusal "a release that already has a whole set" "already has a whole set" \
        ./ci.sh --release-ready v1 "$files"
    chain_expect_refusal "attaching over a whole set" "already has a whole set" \
        ./ci.sh --release-attach v1 "$files"
    # A run dying part-way leaves no sums on the page, and the next one finishes.
    rm "${page:?}"/*
    echo SHA256SUMS > "$GH_STUB/fail_at"
    chain_expect_refusal "an upload that fails on the sums" "the upload of SHA256SUMS failed" \
        ./ci.sh --release-attach v1 "$files"
    [ ! -e "$page/SHA256SUMS" ] && [ -e "$page/PKGBUILD" ] || {
        echo "FAIL: a failed run should leave the files and no sums: $(ls "$page")" >&2; exit 1; }
    rm "$GH_STUB/fail_at"
    printf 'from the run that failed\n' > "$page/PKGBUILD"
    ./ci.sh --release-attach v1 "$files" >/dev/null
    [ "$(cat "$page/PKGBUILD")" = two ] && [ -e "$page/SHA256SUMS" ] || {
        echo "FAIL: a re-run did not finish the set" >&2; exit 1; }
    # Deleting the sums is how a whole set is replaced.
    rm "$page/SHA256SUMS"
    ./ci.sh --release-ready v1 "$files" >/dev/null || {
        echo "FAIL: a set with its sums deleted was refused" >&2; exit 1; }
    echo damaged >> "$files/PKGBUILD"
    chain_expect_refusal "files that fail their sums" "fail their SHA256SUMS" \
        ./ci.sh --release-ready v1 "$files"
    # A line that is no checksum is not passed over.
    (cd "$files" && sha256sum demoreel_1-1_all.deb demoreel-1.tar.gz demoreel-1-1.noarch.rpm > SHA256SUMS \
        && echo "short  PKGBUILD" >> SHA256SUMS)
    chain_expect_refusal "sums with a line that checks nothing" "fail their SHA256SUMS" \
        ./ci.sh --release-ready v1 "$files"
    echo "SHA256SUMS last, a whole set refused, and a re-run recovers"

    step "a release is built in images pinned by digest, and the gate in floating ones"
    local distro floating pinned
    for distro in debian ubuntu fedora opensuse arch; do
        floating=$(pkg_image '' "$distro")
        pinned=$(pkg_image release "$distro")
        [[ $pinned =~ ^${floating%:*}@sha256:[0-9a-f]{64}$ ]] && [[ $floating != *@* ]] || {
            echo "FAIL: $distro: floating $floating, pinned $pinned" >&2; exit 1; }
    done
    echo "every distro has a digest, in the image's own repository"

    step "pinned release images past their age draw a note"
    (
        scratch=$1/images
        mkdir -p "$scratch/packaging"
        cp ci.sh demoreel "$scratch/"
        printf '# refreshed %s\n' "$(date -d '40 days ago' +%F)" > "$scratch/packaging/release-images"
        grep -q 'days old' <<<"$("$scratch/ci.sh" --release-images-note)" || {
            echo "FAIL: pins forty days old drew no note" >&2; exit 1; }
        printf '# refreshed %s\n' "$(date +%F)" > "$scratch/packaging/release-images"
        [ -z "$("$scratch/ci.sh" --release-images-note)" ] || {
            echo "FAIL: pins made today drew a note" >&2; exit 1; }
        local dated
        for dated in '' '# refreshed 2026-13-45'; do
            printf '%s\nubuntu:24.04@sha256:0\n' "$dated" > "$scratch/packaging/release-images"
            grep -q 'no date' <<<"$("$scratch/ci.sh" --release-images-note)" || {
                echo "FAIL: pins with ${dated:-no date line} drew no note" >&2; exit 1; }
        done
    )
    echo "pins past their age draw a note, and new ones none"

    step "refreshing release pins distinguishes a single image from a registry error"
    (
        scratch=$1/refresh
        mkdir -p "$scratch/packaging" "$scratch/bin"
        cp ci.sh "$scratch/"
        printf 'kept\n' > "$scratch/packaging/release-images"
        cat > "$scratch/bin/podman" <<'IMAGESTUB'
#!/usr/bin/env bash
case "$1 $2" in
'pull --quiet') ;;
'image inspect') case $4 in
    *RepoDigests*) printf 'example.invalid/image@sha256:%064d\n' 1 ;;
    *Digest*) printf 'sha256:%064d\n' 2 ;;
    *) exit 2 ;;
    esac ;;
'manifest inspect') case $PIN_SCENARIO in
    list) echo '{"manifests": []}' ;;
    single) echo "Error: $3 is not a multi-architecture image (manifest type application/vnd.oci.image.manifest.v1+json)" >&2; exit 125 ;;
    registry) echo "Error: registry returned 429" >&2; exit 125 ;;
    esac ;;
*) exit 2 ;;
esac
IMAGESTUB
        chmod +x "$scratch/bin/podman"
        if out=$(PATH="$scratch/bin:$PATH" PIN_SCENARIO=registry "$scratch/ci.sh" --release-images 2>&1) \
            || [[ $out != *'registry returned 429'* ]] \
            || ! grep -qx kept "$scratch/packaging/release-images"; then
            echo "FAIL: registry failure did not keep the existing pins: $out" >&2; exit 1
        fi
        out=$(PATH="$scratch/bin:$PATH" PIN_SCENARIO=single "$scratch/ci.sh" --release-images 2>&1)
        grep -qF 'no manifest list' <<<"$out" || {
            echo "FAIL: a single image did not draw a note: $out" >&2; exit 1; }
        grep -qxF "$(printf 'debian sha256:%064d' 2)" "$scratch/packaging/release-images" || {
            echo "FAIL: the single-image digest was not pinned" >&2; exit 1; }
        out=$(PATH="$scratch/bin:$PATH" PIN_SCENARIO=list "$scratch/ci.sh" --release-images 2>&1)
        ! grep -qF 'no manifest list' <<<"$out" || {
            echo "FAIL: a manifest list drew the single-image note: $out" >&2; exit 1; }
        grep -qxF "$(printf 'debian sha256:%064d' 1)" "$scratch/packaging/release-images" || {
            echo "FAIL: the manifest list digest was not pinned" >&2; exit 1; }
    )

    step "a package changed after its build is refused"
    # What decides that the tested files are the attached ones: it must refuse.
    local hashed
    printf 'built\n' > "$1/file"
    hashed=$(cd "$1" && sha256sum file)
    same_as_built "$1" "$hashed" 2>/dev/null || { echo "FAIL: an unchanged file was refused" >&2; exit 1; }
    printf 'changed\n' > "$1/file"
    ! same_as_built "$1" "$hashed" >/dev/null 2>&1 || { echo "FAIL: a changed file passed" >&2; exit 1; }
    local build_bin=$1/build-bin input out
    mkdir "$build_bin"
    cat > "$build_bin/podman" <<'BUILDSTUB'
#!/usr/bin/env bash
if [ "$1" = run ]; then
    for arg in "$@"; do
        case $arg in *:/w:*) work=${arg%%:*} ;; esac
    done
    if [ "${*: -2:1}" = build ]; then
        case ${*: -3:1} in
        debian) touch "$work/demoreel_${*: -1}-1_all.deb"; printf '\n' >> "$work/$CHANGED_INPUT" ;;
        fedora) touch "$work/demoreel-${*: -1}-1.noarch.rpm" ;;
        esac
    fi
fi
BUILDSTUB
    chmod +x "$build_bin/podman"
    for input in test.sh deps-debian; do
        if out=$(cd "$2" && PATH="$build_bin:$PATH" XDG_CACHE_HOME="$1/cache" CHANGED_INPUT="$input" \
            ./ci.sh --packages 2>&1) || [[ $out != *"$input: FAILED"* || $out == *"debian test"* ]]; then
            echo "FAIL: changed package input $input did not stop the gate before testing: $out" >&2; exit 1
        fi
    done
    echo "a file changed after its build is refused"

    step "openSUSE's install keeps signature checks on"
    # Anywhere in its code, comments aside: a definition split over lines carried
    # the flag on its second, and a comment names the flag to say why it is not used.
    local container_code
    container_code=$(sed -E 's/(^|[[:space:]])#.*//' <<<"$(pkg_container_script)")
    ! grep -Eq -- '--no-gpg-checks|gpgcheck *= *(0|off|false|no)' <<<"$container_code" || {
        echo "FAIL: openSUSE's install turns off signature checks for its repositories" >&2; exit 1; }
    echo "openSUSE's install keeps signature checks on for its repositories"

    step "openSUSE's repositories are read again while a mirror is mid-update"
    # A stand-in zypper that fails its first refreshes, as a half-updated mirror did.
    local zr=$1/zypper rc
    mkdir -p "$zr"
    cat > "$zr/zypper" <<'ZYPPERSTUB'
#!/usr/bin/env bash
n=$(( $(cat "$ZR/count" 2>/dev/null || echo 0) + 1 ))
echo "$n" > "$ZR/count"
printf 'zypper %s\n' "$*" >> "$ZR/calls"
[ "$n" -gt "$ZR_FAILS" ]
ZYPPERSTUB
    # A stand-in curl answers with the list of snapshots, or as ZR_LIST says.
    cat > "$zr/curl" <<'CURLSTUB'
#!/usr/bin/env bash
printf 'curl %s\n' "$*" >> "$ZR/calls"
printf '%b' "$ZR_LIST"
CURLSTUB
    cat > "$zr/sleep" <<'SLEEPSTUB'
#!/bin/sh
printf 'sleep %s\n' "$*" >> "$ZR/calls"
SLEEPSTUB
    chmod +x "$zr/zypper" "$zr/curl" "$zr/sleep"
    # This shell has both functions already, so they go first: what is run below
    # is only what the container's script holds.
    local held
    held=$(pkg_container_script | sed -n '/^zypper_[a-z]* ()/,/^}/p')
    unset -f zypper_refresh zypper_snapshot
    eval "$held"
    local case fails list want_rc want_url want_calls base=https://download.opensuse.org
    for case in "1|20261221\n20261220\n|0|$base/tumbleweed/repo/oss/" \
                "2|20261221\n20261220\n|0|$base/history/20261221/tumbleweed/repo/oss/" \
                "2|<html>\n|0|$base/tumbleweed/repo/oss/" \
                "9|20261221\n|1|$base/history/20261221/tumbleweed/repo/oss/"; do
        IFS='|' read -r fails list want_rc want_url <<<"$case"
        rm -f "$zr/count"
        printf '[repo-oss]\nbaseurl=http://download.opensuse.org/tumbleweed/repo/oss/\n' > "$zr/oss.repo"
        printf '[repo-update]\nbaseurl=http://download.opensuse.org/update/tumbleweed/\n' > "$zr/update.repo"
        rc=0; (unset ZYPPER_RETRY_WAIT
               PATH="$zr:$PATH" ZR=$zr ZR_FAILS=$fails ZR_LIST=$list ZYPPER_REPOS=$zr \
               zypper_refresh) 2>/dev/null || rc=$?
        [ "$rc" = "$want_rc" ] && [ "$(cat "$zr/count")" = $((fails < 3 ? fails + 1 : 3)) ] \
            && grep -qxF "baseurl=$want_url" "$zr/oss.repo" \
            && grep -qxF "baseurl=$base/update/tumbleweed/" "$zr/update.repo" || {
            echo "FAIL: $fails failed refreshes, list '$list': exit $rc after" \
                 "$(cat "$zr/count") tries, reading $(tail -n1 "$zr/oss.repo")" >&2; exit 1; }
        want_calls=$'zypper -q -n refresh\nsleep 120\nzypper -q -n refresh'
        if [ "$fails" -gt 1 ]; then
            want_calls+=$'\n'"curl -fsSL -m 60 $base/history/list"
            if [[ $list == '<html>'* ]]; then
                want_calls+=$'\nsleep 120'
            fi
            want_calls+=$'\nzypper -q -n refresh'
        fi
        diff -u <(printf '%s\n' "$want_calls") "$zr/calls" >&2 || {
            echo "FAIL: $fails failed refreshes, list '$list': wrong waits or snapshot lookup" >&2; exit 1; }
        rm "$zr/calls"
    done
    echo "a refresh is asked three times, the third from a dated snapshot, and three failures stop the container"

    step "the release workflow holds its shape"
    # A workflow runs only on GitHub, so this reads it. It proves the lines are
    # there and in order, and nothing about how GitHub runs them.
    python3 - <<'WORKFLOWPY'
import pathlib, re, sys
text = pathlib.Path(".github/workflows/release.yml").read_text(encoding="utf-8")
head, _, body = text.partition("\njobs:\n")
jobs = dict(zip(*[iter(re.split(r"^  ([a-z-]+):\n", body, flags=re.M)[1:])] * 2))
build, release = jobs.get("build", ""), jobs.get("release", "")
bad = []
def need(ok, what):
    if not ok:
        bad.append(what)
def in_order(job, name, *words):
    at = [job.find(w) for w in words]
    need(-1 not in at and at == sorted(at), f"{name} should hold {words} in that order")
need("cancel-in-progress: false" in head and "group: release-${{" in head,
     "the workflow should have a concurrency group per release, never cancelled")
need("ref: refs/tags/${{ github.event.release.tag_name }}" in build,
     "the build job should check out the tag by its full name")
in_order(build, "build", "--verify-release", "--packages --out", "actions/upload-artifact")
need("needs: build" in release, "the release job should need the build job")
in_order(release, "release", "ref: ${{ github.sha }}", "actions/download-artifact",
         "--release-ready", "actions/attest", "--release-attach")
for line in re.findall(r"^ *(?:- )?run: *(.*)", release, flags=re.M):
    need(line.startswith("./ci.sh --release-"),
         f"a step holding the release job's grants runs something else: {line}")
need("continue-on-error" not in text, "no step here may continue on error")
ci = pathlib.Path(".github/workflows/ci.yml").read_text(encoding="utf-8")
ci_head = ci.partition("\njobs:\n")[0]
need("github.event.repository.default_branch) && github.sha" in ci_head,
     "FAIL: default-branch commits share a CI concurrency group")
gate = pathlib.Path("ci.sh").read_text(encoding="utf-8")
need("if $DOCS_ONLY; then\n    gate_finish 'documentation checks passed'" in gate,
     "FAIL: the documentation gate does not count skipped checks on exit")
mode_job, _, gate_jobs = ci.partition("\n  ci:\n")
need(ci.count("$(./ci.sh --github-mode)") == 1 and "$(./ci.sh --github-mode)" in mode_job
     and "git diff" not in ci and "actions: read" in mode_job and "actions:" not in gate_jobs,
     "ci.yml should decide the mode once with ./ci.sh --github-mode and scope its Actions grant")
need(re.findall(r"^    needs: (.*)$", ci, flags=re.M) == ["mode", "mode"],
     "ci.yml's jobs should run beside each other (DEMO-0485)")
need(gate_jobs.count("    if: ${{ !cancelled() }}\n") == 2,
     "both gate jobs should still run if the mode job fails")
need("continue-on-error" not in ci, "no step of ci.yml may continue on error")
gate_step = ci.partition("- name: Run the gate\n")[2].partition("\n\n")[0]
need(re.search(r'^        run: \./ci\.sh "\$MODE"$', gate_step, flags=re.M)
     and re.search(r"^          MODE: \$\{\{ needs\.mode\.outputs\.mode \}\}$", gate_step, flags=re.M)
     and not re.search(r"^ *(?:- )?if:", gate_step, flags=re.M),
     "ci.yml's gate step should always run ./ci.sh in the mode that was decided")
need(re.search(r"^        run: \./ci\.sh --packages$", ci, flags=re.M),
     "ci.yml's packages job should run ./ci.sh --packages")
need(ci.count("if: needs.mode.outputs.mode != '--docs'") == 2,
     "the packages job should build nothing on a documentation-only change")
for path in pathlib.Path(".github/workflows").glob("*.yml"):
    for line in path.read_text(encoding="utf-8").splitlines():
        m = re.match(r"\s*(?:- )?uses: (\S+)", line)
        if m:
            need(re.fullmatch(r"[^@]+@[0-9a-f]{40}", m[1]), f"not pinned by commit: {line.strip()}")
for line in bad:
    print(line, file=sys.stderr)
sys.exit(1 if bad else 0)
WORKFLOWPY
    echo "the release workflow's lines are there and in order"
}

# Tab on `demoreel stop`, asked of each installed shell from a folder someone
# else filled. The run names are the state files', and those are text a shell
# must never expand.
chain_tab_checks() {
    local at=$1 shell canary=$1/ran offered_names bad=0 run_pid path_without_demoreel
    step "Tab on stop runs nothing from the folder it is pressed in, or from a run's name"
    mkdir -p "$at/folder" "$at/bin" "$at/xdg"
    # A copy, so that bytecode written beside the script can be seen here.
    cp demoreel "$at/bin/demoreel"
    cp -R completions "$at/folder/"
    for module in argparse importlib json; do
        printf 'open("%s", "a").write("planted %s\\n")\n' "$canary" "$module" \
            > "$at/folder/$module.py"
    done
    # A script of that name in the folder, for someone who types ./demoreel.
    printf '#!/usr/bin/env python3\nopen("%s", "a").write("the folder'"'"'s demoreel\\n")\n' \
        "$canary" > "$at/folder/demoreel"
    chmod +x "$at/folder/demoreel"
    # Long enough for every shell's turn on a busy machine; killed at the end.
    sleep 1800 &
    run_pid=$!
    XDG_RUNTIME_DIR="$at/xdg" python3 - "$run_pid" "$canary" <<'CHAINPY'
import importlib.machinery, importlib.util, json, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
pid, canary = int(sys.argv[1]), sys.argv[2]
names = ["chainlive", f"$(echo name >> {canary})", f"`echo name >> {canary}`",
         f"(echo name >> {canary})", f"a;echo name >> {canary}"]
for i, name in enumerate(names):
    (demoreel.state_dir() / f"run{i}.json").write_text(json.dumps(
        {"name": name, "pid": pid, "starttime": demoreel.proc_starttime(pid)}))
CHAINPY
    write_zcomp
    # PATH less every folder holding a demoreel, such as ~/.local/bin here.
    # A folder dropped so may hold the shells too, as /usr/bin would, so
    # what the cases run is linked in first.
    mkdir -p "$at/tools"
    for tool in bash zsh fish python3 cut timeout; do
        command -v "$tool" >/dev/null && ln -sf "$(command -v "$tool")" "$at/tools/$tool"
    done
    mkdir "$at/folder/interpreter"
    ln -s "$(command -v python3)" "$at/folder/interpreter/python3"
    path_without_demoreel=$at/tools:$(tr ':' '\n' <<<"$PATH" | while read -r dir; do
        [ -e "$dir/demoreel" ] || printf '%s\n' "$dir"; done | paste -sd:)
    for shell in bash zsh fish; do
        command -v "$shell" >/dev/null || { skipped "$shell is not installed"; continue; }
        rm -f "$canary"
        offered_names=$(cd "$at/folder" && XDG_RUNTIME_DIR="$at/xdg" PATH="$at/bin:$PATH" \
            offered "$shell" "demoreel stop " </dev/null)
        # The control: the completion did read the runs, or nothing here is tested.
        grep -q chainlive <<<"$offered_names" || {
            echo "$shell did not offer the live run, so this check tested nothing:" >&2
            echo "$offered_names" >&2; bad=1; }
        [ ! -e "$canary" ] || {
            echo "$shell's Tab on stop ran something it should only have read:" >&2
            cat "$canary" >&2; bad=1; }
        [ ! -e "$at/bin/__pycache__" ] || {
            echo "$shell's Tab on stop wrote bytecode beside the script" >&2
            rm -rf "$at/bin/__pycache__"; bad=1; }
        # DEMO-0543: stop as another command's value is not the stop command.
        not_stop=$(XDG_RUNTIME_DIR="$at/xdg" PATH="$at/bin:$PATH" \
            offered "$shell" "demoreel record -n stop " </dev/null) || true
        ! grep -q chainlive <<<"$not_stop" || {
            echo "$shell offered running names after \"record -n stop\"" >&2; bad=1; }
        rm -rf "$at/bin/__pycache__"
        # bash inserts a reply as typed text, so each name must come back quoted.
        if [ "$shell" = bash ]; then
            grep -qxF -- "$(printf '%q' "a;echo name >> $canary")" <<<"$offered_names" || {
                echo "bash offered a run's name unquoted, so Enter would run it:" >&2
                echo "$offered_names" >&2; bad=1; }
        fi
        offered_names=$(cd "$at/folder" && XDG_RUNTIME_DIR="$at/xdg" PATH="interpreter:$at/bin:$PATH" \
            offered "$shell" "demoreel stop " </dev/null)
        ! grep -q chainlive <<<"$offered_names" || {
            echo "FAIL: $shell's Tab on stop used a relative python3" >&2; bad=1; }
        # DEMO-0373. A relative PATH entry names the folder's demoreel as
        # ./demoreel, which is a path the completion must not open.
        rm -f "$canary"
        (cd "$at/folder" && XDG_RUNTIME_DIR="$at/xdg" PATH=".:$at/bin:$PATH" \
            offered "$shell" "demoreel stop " </dev/null) >/dev/null
        [ ! -e "$canary" ] || {
            echo "$shell's Tab on stop, with . on PATH, ran the folder's script:" >&2
            cat "$canary" >&2; bad=1; }
        rm -f "$canary"
        (cd "$at/folder" && XDG_RUNTIME_DIR="$at/xdg" offered "$shell" "./demoreel stop " \
            </dev/null) >/dev/null
        # The control: the completion answers for ./demoreel at all, or the case
        # above tested nothing (DEMO-0095).
        offered_names=$(cd "$at/folder" && offered "$shell" "./demoreel " </dev/null)
        grep -qx record <<<"$offered_names" || {
            echo "$shell offered no commands after ./demoreel, so that case tested nothing:" >&2
            echo "$offered_names" >&2; bad=1; }
        [ ! -e "$canary" ] || {
            echo "$shell's Tab on ./demoreel stop ran the folder's script" >&2; bad=1; }
        # DEMO-0095. With demoreel on no PATH entry, or a bash function by that
        # name, the bare name is all the shell has; opened, it is the folder's.
        # The control: the shell answers on this PATH at all, and the case
        # itself exits 0, or a shell that was never found passes it (DEMO-0420).
        rm -f "$canary"
        offered_names=$(cd "$at/folder" && PATH="$path_without_demoreel" \
            offered "$shell" "demoreel " </dev/null) || true
        grep -qx record <<<"$offered_names" || {
            echo "$shell offered no commands with demoreel off PATH, so that case tested nothing:" >&2
            echo "$offered_names" >&2; bad=1; }
        # shellcheck disable=SC2317,SC2329  # exported, for the shell under test to find
        (cd "$at/folder" && demoreel() { :; } && export -f demoreel &&
            XDG_RUNTIME_DIR="$at/xdg" PATH="$path_without_demoreel" \
            offered "$shell" "demoreel stop " </dev/null) >/dev/null || {
            echo "$shell's Tab on stop, with demoreel off PATH or a function, failed" >&2
            bad=1; }
        [ ! -e "$canary" ] || {
            echo "$shell's Tab on stop, with demoreel off PATH or a function, ran the folder's script" >&2
            bad=1; }
        [ "$bad" = 0 ] && echo "$shell: Tab on stop read the runs and ran nothing"
    done
    kill "$run_pid" 2>/dev/null || true
    wait "$run_pid" 2>/dev/null || true
    [ "$bad" = 0 ] || exit 1
}

if [ "${1:-}" = "--release-chain" ]; then
    tmp=$(mktemp -d)
    # Ends the stand-in run a failed check leaves, as the full gate's cleanup does.
    trap 'stop_children; rm -rf "$tmp"' EXIT
    chain_checks
    gate_finish 'release chain checks passed'
    exit 0
fi

step_body=
if [ "${1:-}" = "--step" ]; then
    if [ "$#" != 2 ] || [ -z "${2:-}" ]; then
        echo 'usage: ./ci.sh --step "TITLE"' >&2
        exit 2
    fi
    # Only gate text becomes shell code. A # end step before shared work
    # keeps it out of the preceding check.
    step_body=$(python3 - "$gate_self" "$2" <<'STEPPY'
import difflib, pathlib, re, sys
source = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
query = sys.argv[2]
steps = list(re.finditer(r'^ *(?:if sound_|fin_)?step "([^"$\n]+)"(.*)$', source, re.M))
titles = [step[1] for step in steps]
# "parse" is also part of "every --help example parses".
matches = [step for step in steps if step[1] == query] or [step for step in steps if query in step[1]]
if len(matches) != 1:
    if matches:
        print(f"Ambiguous step {query!r}. Matches:", file=sys.stderr)
        choices = [step[1] for step in matches]
    else:
        print(f"Unknown step {query!r}. Closest titles:", file=sys.stderr)
        choices = difflib.get_close_matches(query, titles, cutoff=0)
    for title in choices:
        print("  " + title, file=sys.stderr)
    sys.exit(2)
step = matches[0]
if step[2].startswith(" fin_"):
    print(step[2].strip())
    sys.exit()
if step[0].startswith(" "):
    mode = "--finishing" if step.start() < source.index("\nchain_checks()") else "--release-chain"
    print(f"Run ./ci.sh {mode} for {query!r}", file=sys.stderr)
    sys.exit(2)
following = steps.index(step) + 1
end = steps[following].start() if following < len(steps) else len(source)
body = source[step.start():end].split("\n# end step\n")[0]
header, _, rest = body.partition("\n")
if rest.startswith("# run with "):
    print(rest.splitlines()[0][2:], file=sys.stderr)
    sys.exit(2)
if not re.search(r'^[ \t]*[^#\s]', rest, re.M):
    sys.exit(f"No body for {header}")
if rest.startswith("# needs "):
    before = source[:step.start()]
    for name in rest.splitlines()[0].split()[2:]:
        marker = f"\n# setup {name}\n"
        if before.count(marker) != 1:
            sys.exit(f"Missing or duplicate setup {name!r} for {header}")
        setup, stop, _ = before.split(marker)[1].partition("\n# end setup\n")
        if not stop or not setup.strip() or "\n# setup " in setup:
            sys.exit(f"Invalid setup {name!r} for {header}")
        print(setup)
print(body)
STEPPY
    )
    : "${step_body:?--step found no code to run}"
    if [[ $step_body == fin_* ]]; then
        set -- --finishing "$step_body"
        FINISHING_ONLY=true
    fi
fi

if $FINISHING_ONLY; then
    if [ "$#" -gt 2 ]; then
        echo "usage: ./ci.sh --finishing [name]" >&2
        exit 2
    fi
    if [ "$#" = 2 ]; then
        # Read the same registrations fin_step uses, before making any fixtures.
        fin_candidates=$(sed -nE 's/^    fin_step ".*" (fin_[a-z0-9_]+)$/\1/p' "$gate_self")
        if [[ ! $2 =~ ^fin_[a-z0-9_]+$ ]] || ! grep -qxF -- "$2" <<<"$fin_candidates"; then
            printf 'Unknown finishing check %q. Closest names:\n' "$2" >&2
            python3 -c 'import difflib, sys
for name in difflib.get_close_matches(sys.argv[1], sys.stdin.read().splitlines(), cutoff=0):
    print("  " + name)' "$2" <<<"$fin_candidates" >&2
            exit 2
        fi
    fi
    for prog in ffmpeg ffprobe python3; do
        command -v "$prog" >/dev/null || { echo "missing: $prog" >&2; exit 1; }
    done
    tmp=$(mktemp -d)
    trap 'stop_children; rm -rf "$tmp"' EXIT
    if [ "$#" = 2 ]; then
        trap 'exit 129' HUP
        trap 'exit 130' INT
        trap 'exit 143' TERM
        gate_total=1
    else
        gate_total=$(sed -n '/^finishing_checks()/,/^}/p' "$gate_self" | tasks_in)
    fi
    tasks "$gate_total"
    finishing_checks "${2:-}"
    gate_finish 'finishing checks passed'
    exit 0
fi

tmp=$(mktemp -d)
if ! $DOCS_ONLY && [ -z "$step_body" ]; then
    gate_total=$(tasks_in < "$gate_self")
    tasks "$gate_total"
fi

# This gate's runs, and no one else's: the pid keeps a second gate, or another
# session's -n gateway, out of the names, the locks and the sweep below.
export GATE_RUN="gate$$-"

# One teardown for the whole gate, not one per step.
#
# A -d 0 recording never ends by itself, so a step that fails between starting
# one and stopping it leaves the recorder alive. The next run then refuses that
# name, and the failure it reports is the leftover rather than the defect --
# measured during development, at a cost of two cycles to recognise. Per-step
# cleanup does not cover it: the branch most likely to fire is the assertion
# that gives up on finding the run, and that is before the step's own stop.
#
# demoreel handles SIGTERM by finishing the video and running its own cleanup,
# so a leftover ends the same way `demoreel stop` would end it -- including the
# window before the run has written its state file, where stopping it by name
# cannot work. stop_children gives each one a bounded chance at its own teardown,
# which is what takes its Xvfb down with it.
cleanup() {
    stop_children
    # Then sweep. A recorder signalled before it installed its handlers dies
    # without tearing anything down, and a leaked Xvfb holds its display number
    # and poisons the pool for later runs.
    #
    # Match on the auth file, which carries the run's name, and only for this
    # gate's own prefix. Two sessions may record at once, or run this gate, or
    # name a run gateway, so killing every Xvfb this user owns would end someone
    # else's recording. Never widen this to the process name.
    for xv in $(pgrep -u "$(id -u)" -x Xvfb 2>/dev/null); do
        if grep -q "demoreel-$(id -u)/$GATE_RUN" < <(tr '\0' ' ' < "/proc/$xv/cmdline" 2>/dev/null); then
            kill "$xv" 2>/dev/null || true
            # A step may have stopped this server, and a signal waits on that.
            kill -CONT "$xv" 2>/dev/null || true
        fi
    done
    # Every run leaves its files, and with the pid in their names they would pile up.
    [ -z "${statedir:-}" ] || rm -rf "${statedir:?}/$GATE_RUN"*
    # The step that runs under logind's folder leaves its files there, which is
    # not $statedir where the gate's own XDG_RUNTIME_DIR is another folder.
    [ -z "${GATE_RUN:-}" ] || rm -rf "/run/user/$(id -u)/demoreel-$(id -u)/$GATE_RUN"*
    for said in "$tmp"/real-shot-*.err; do
        if [ -e "$said" ] && grep -q 'display log is kept in' "$said"; then
            remove_kept_shot_folder "$said" "$statedir" || true
        fi
    done
    # An interrupted Ubuntu leg leaves its container running. Stopped by name:
    # the container outlives the podman client.
    [ -z "${parity_name:-}" ] || podman rm -f -t 0 "$parity_name" >/dev/null 2>&1 || true
    [ -z "${parity_pid:-}" ] || [ -e "$tmp/parity.rc" ] || kill -- "-$parity_pid" 2>/dev/null || true
    # So does an interrupted packages step, which numbers its own by this gate.
    ! command -v podman >/dev/null \
        || podman ps -aq --filter "name=^demoreel-pkg-$$-" 2>/dev/null \
            | xargs -r podman rm -f -t 0 >/dev/null 2>&1 || true
    rm -rf "$tmp"
}
trap cleanup EXIT
if [ -n "$step_body" ]; then
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    gate_total=1
    tasks "$gate_total"
    printf '%s\n' "$step_body" >"$tmp/step.sh"
    set --
    # ShellCheck already sees these lines in place in this file.
    # shellcheck source=/dev/null
    source "$tmp/step.sh"
    gate_finish 'all checks passed'
    exit 0
fi

# The Ubuntu leg: this whole gate again, in $PARITY_IMAGE, on four cores and in
# 16 GB, as on GitHub's runner for a public repository. x264 sizes its threads
# from the cores it may use, and a memory limit that passed here once failed
# there (DEMO-0094): each differed. It runs the files as they are here -- tracked and new,
# not ignored -- which is what the checks here run. PID 1 in it is bash, which
# ignores TERM, so podman would wait on it for as long as it runs (measured): -k
# stops the client, and cleanup removes the container, which outlives it. A
# tracked file deleted from this tree has nothing to send.
parity_run() {  # the cores it runs on; writes parity.log and parity.rc
    local rc=0
    # shellcheck disable=SC2016  # the container's bash expands it
    git ls-files -coz --exclude-standard \
        | while IFS= read -r -d '' name; do
              if [ -e "$name" ] || [ -L "$name" ]; then printf '%s\0' "$name"; fi
          done \
        | tar --null -T - -cf - \
        | timeout -k 30 900 podman run --rm -i --name "$parity_name" --memory 16g \
            -e DEMOREEL_PARITY_INSIDE=1 -e "DEMOREEL_PARITY_CPUS=$1" "$PARITY_IMAGE" \
            bash -c 'mkdir w && tar -xf - -C w && cd w && taskset -c "$DEMOREEL_PARITY_CPUS" ./ci.sh' \
        > "$tmp/parity.log" 2>&1 || rc=$?
    echo "$rc" > "$tmp/parity.rc"
}
# With eight cores or more, it starts now, on the last four, and this gate moves
# to the others, so neither slows the other's timed checks (DEMO-0358). It is a
# disowned job of its own group: fin_run's bare wait and its count of jobs never
# see it, and cleanup stops it by group and by container. Its step reads it
# before the packages step, never beside it: their containers' load failed its
# timed checks on three runs, and the same tree then passed it alone (DEMO-0282).
# With fewer cores it runs in its step, after the packages, on cores 0-3.
parity_name=''; parity_pid=''; parity_early=''
cores=$(nproc)
if ! $DOCS_ONLY && [ -z "${GITHUB_ACTIONS:-}" ] && [ -z "${DEMOREEL_PARITY_INSIDE:-}" ] \
        && command -v podman >/dev/null && podman image exists "$PARITY_IMAGE" \
        && [ "$cores" -ge 8 ] && [ "$cores" = "$(nproc --all)" ]; then
    parity_name=demoreel-parity-$$
    parity_early=$SECONDS
    set -m
    parity_run "$((cores - 4))-$((cores - 1))" </dev/null &
    parity_pid=$!
    set +m
    disown "$parity_pid"
    taskset -cp "0-$((cores - 5))" $$ >/dev/null
fi

step "the last line counts what skipped, in words that read"
for count in "1:1 part" "2:2 parts"; do
    case $(skipped_line "${count%%:*}") in
        "all checks passed; ${count#*:} SKIPPED, "*) ;;
        *) echo "the last line for ${count%%:*} skip reads: $(skipped_line "${count%%:*}")" >&2; exit 1 ;;
    esac
done
echo "one part, or several parts"

step "gate wiring"
# Runs in BOTH modes, and before the --docs exit on purpose: this is the check
# that catches the local glob having drifted, and the glob is what decides which
# mode we are in. Behind that exit it could never fire in the mode it guards.
configured=$(git config --get ants.gate.docsGlob 2>/dev/null || true)
if [ -n "$configured" ] && [ "$configured" != "$DOCS_GLOB" ]; then
    echo "ants.gate.docsGlob is '$configured' but ci.sh says '$DOCS_GLOB'" >&2
    echo "re-run: git config ants.gate.docsGlob \"\$(./ci.sh --docs-glob)\"" >&2
    exit 1
fi
if [ -z "$configured" ]; then
    echo "docs glob: ants.gate.docsGlob is not set here, so nothing was compared"
else
    echo "docs glob: ants.gate.docsGlob matches ci.sh: $DOCS_GLOB"
fi

step "an unknown mode is refused, naming the modes, before any step runs"
# Before DEMO-0369, ./ci.sh --help ran the full gate.
for bad in --help --doc docs; do
    rc=0; out=$(DEMOREEL_MODE_PROBE=1 timeout -k 2s 5s "$gate_self" "$bad" 2>"$tmp/mode.err") || rc=$?
    [ "$rc" = 2 ] && [ -z "$out" ] && grep -qx -- '  --finishing' "$tmp/mode.err" \
        && grep -qx -- '  --step' "$tmp/mode.err" || {
        echo "FAIL: ./ci.sh $bad: expected exit 2, no step and the list of modes; got exit $rc:" >&2
        cat "$tmp/mode.err" >&2; exit 1; }
done
# Run from the folder above, by a relative path: the list is read from the
# script itself, which $0 no longer named after the cd.
here=${PWD##*/}
mkdir -p "$tmp/cdpath/$here"
rc=0; out=$(cd .. && CDPATH="$tmp/cdpath" DEMOREEL_MODE_PROBE=1 \
    timeout -k 2s 5s "$here/${gate_self##*/}" --help 2>"$tmp/mode.err") || rc=$?
[ "$rc" = 2 ] && grep -qx -- '  --finishing' "$tmp/mode.err" || {
    echo "FAIL: ci.sh run by a relative path from the folder above did not list the modes:" >&2
    cat "$tmp/mode.err" >&2; exit 1; }
echo "--help, --doc and docs are each refused with the list of modes, from here or above"

step "--perf judges CPU and memory at 1.5 times the baseline, and never wall time"
perf_t="$tmp/perf"
mkdir "$perf_t"
perf_rows() {  # the file's name, then its rows
    local out=$perf_t/$1; shift
    { echo '# machine: same'; printf 'case\twall_s\tcpu_s\tpeak_mb\n'; printf '%s\n' "$@"; } >"$out"
}
perf_rows base $'trim\t1\t10\t100' $'join\t1\t10\t100' $'gone\t1\t1\t1'
# At the limit passes; a wall time 50 times over does not count; a new case is
# named, and so is one no longer measured.
perf_rows even $'trim\t50\t15\t150' $'join\t1\t10\t100' $'new\t1\t1\t1'
perf_rows cpu $'trim\t1\t15.1\t100' $'join\t1\t10\t100'
perf_rows mem $'trim\t1\t10\t100' $'join\t1\t10\t151'
perf_out=$("$gate_self" --perf-compare "$perf_t/base" "$perf_t/even") || {
    echo "--perf failed a run at the limit:" >&2; echo "$perf_out" >&2; exit 1; }
case $perf_out in *"new "*"no baseline"*"not measured: gone"*) ;;
    *) echo "--perf did not name the new and the unmeasured case:" >&2
       echo "$perf_out" >&2; exit 1 ;;
esac
for perf_case in "cpu:OVER: trim: CPU time" "mem:OVER: join: peak memory"; do
    if perf_out=$("$gate_self" --perf-compare "$perf_t/base" "$perf_t/${perf_case%%:*}"); then
        echo "--perf passed ${perf_case%%:*} over the limit:" >&2; echo "$perf_out" >&2; exit 1
    fi
    case $perf_out in *"${perf_case#*:}"*) ;;
        *) echo "--perf did not name ${perf_case#*:}:" >&2; echo "$perf_out" >&2; exit 1 ;;
    esac
done
(
    cd "$perf_t"
    python3 - "$gate_self" <<'PERFWINDOW'
import os, pathlib, re, signal, subprocess, sys, time
from unittest.mock import Mock, patch

source = pathlib.Path(sys.argv[1]).read_text()
exec(re.search(r"^def window_once\(\):.*?(?=^def first_line)", source, re.M | re.S)[0])
work, DR = os.getcwd(), sys.executable
start = subprocess.Popen

def popen(args, **kwargs):
    if args[0] == "Xvfb":
        os.write(kwargs["pass_fds"][0], b"99\n")
        return Mock()
    child = start([DR, "-c", "raise SystemExit('window startup failed')"], **kwargs)
    os.waitid(os.P_PID, child.pid, os.WEXITED | os.WNOWAIT)
    return child

with patch.object(subprocess, "Popen", popen):
    try:
        window_once()
    except (SystemExit, ChildProcessError) as error:
        if "window startup failed" not in str(error):
            sys.exit(f"FAIL: --perf hid the window's startup error: {type(error).__name__}: {error}")
    else:
        sys.exit("FAIL: --perf accepted a window that crashed at startup")
PERFWINDOW
)
mkdir "$perf_t/bin" "$perf_t/scratch"
cat > "$perf_t/bin/python3" <<'PERFINT'
#!/usr/bin/env bash
kill -INT "$PPID" "$$"
PERFINT
chmod +x "$perf_t/bin/python3"
for mode in --perf --perf-baseline; do
    rc=0
    PATH="$perf_t/bin:$PATH" TMPDIR="$perf_t/scratch" "$gate_self" "$mode" || rc=$?
    if [ "$rc" != 130 ] || [ -n "$(ls -A "$perf_t/scratch")" ]; then
        echo "FAIL: interrupted $mode left temporary files or exited with $rc" >&2; exit 1
    fi
done
echo "--perf passed at the limit and failed just over it, on each of the two figures"

step "--perf's baseline has a figure for every command that does work"
# stop only signals a run that is already going.
# From a here-string: piped, sed's q left --help writing to a closed pipe.
perf_cmds=$(sed -n 's/.*{\(record,.*\)}.*/\1/p;T;q' <<<"$(./demoreel --help)")
[ -n "$perf_cmds" ] || { echo "could not read the commands from --help" >&2; exit 1; }
for perf_cmd in ${perf_cmds//,/ }; do
    [ "$perf_cmd" = stop ] || grep -q "^$perf_cmd"$'\t' "$PERF_BASELINE" || {
        echo "$PERF_BASELINE has no row for $perf_cmd: add a case to perf_measure," >&2
        echo "then run ./ci.sh --perf-baseline" >&2; exit 1; }
done
echo "every command but stop has a row: $perf_cmds"

step "--summary names the step that failed, not the last one"
# The finishing checks print every step, so a failed one sits mid-log with a
# passing one after it (DEMO-0216).
sum=$("$gate_self" --summary /dev/stdin <<'EOF'
=== a check that failed ===
FAIL: the made-up failure
this check failed
=== a check after it, which passed ===
all good
1 finishing check(s) failed
EOF
)
case $sum in
    *"failed:"*"the made-up failure"*) ;;
    *) echo "--summary did not name the failed step:" >&2; echo "$sum" >&2; exit 1 ;;
esac
case $sum in *"all good"*) echo "--summary showed the passing step too:" >&2
    echo "$sum" >&2; exit 1 ;; esac
echo "--summary named the failed step and left the passing one out"
sum=$("$gate_self" --summary /dev/stdin <<'EOF'
=== the Ubuntu leg ===
the gate failed on ubuntu:24.04 (exit 1); its output:
=== all checks passed ===
cleanup: something went wrong after that
EOF
)
case $sum in *"the gate failed on ubuntu:24.04"*"stopped in:"*"something went wrong"*) ;;
    *) echo "--summary called a failed Ubuntu leg a pass:" >&2; echo "$sum" >&2; exit 1 ;; esac

step "--summary lists the parts that skipped"
# A skip is not a pass, and the gate's last line sends the reader here for them.
sum=$("$gate_self" --summary /dev/stdin <<'EOF'
=== a step with a part it could not run ===
skipped: the made-up part
=== all checks passed; 1 part SKIPPED, which ./ci.sh --summary lists ===
EOF
)
want=$(printf '%s\n' "skipped:" "  === a step with a part it could not run ===: skipped: the made-up part")
case $sum in
    *"$want"*) ;;
    *) echo "--summary did not list the skipped part:" >&2; echo "$sum" >&2; exit 1 ;;
esac
case $sum in *"SKIPPED, which"*"SKIPPED, which"*)
    echo "--summary listed the last line as a skip:" >&2; echo "$sum" >&2; exit 1 ;; esac
echo "--summary listed the part that did not run under its step"

step "--summary ranks the steps by time"
# DEMO-0277. The slow step is listed first, and a check that ran beside the
# others is kept out of the main list, whose times do not overlap.
sum=$("$gate_self" --summary /dev/stdin <<'EOF'
=== quick ===
took 2.5s: quick
=== slow ===
took 31.0s: slow
=== side ===
took 40.0s, beside the others: side
=== all checks passed ===
EOF
)
want=$(printf '%s\n' "slowest steps:" "     31.0s  slow" "      2.5s  quick" \
    "slowest finishing checks (these run side by side):" "     40.0s  side")
case $sum in
    *"$want"*) ;;
    *) echo "--summary did not rank the steps:" >&2; echo "$sum" >&2; exit 1 ;;
esac
case $sum in *"last line: === all checks passed ==="*) ;;
    *) echo "--summary took a time line for the last line:" >&2
       echo "$sum" >&2; exit 1 ;;
esac
echo "--summary listed the slow step first and the side-by-side check apart"

step "documented flags exist"
# Also runs in both modes. README.md is this project's design contract, so a
# flag it documents and the tool does not accept is a defect in the contract --
# and a commit that breaks it necessarily touches code, which is exactly the
# push a documentation-only check would never see.
# setup help
help=$(set -e  # or only the last page's status would count
      ./demoreel record --help; ./demoreel shot --help; ./demoreel stop --help
      ./demoreel check --help; ./demoreel window --help
      for sub in edit trim caption join card motion poster thumbnail sheet; do
          ./demoreel "$sub" --help
      done
      ./demoreel --help)
# end setup
undocumented=0
# shellcheck disable=SC2016  # the backticks are the README text searched for
for flag in $(grep -oE '`-{1,2}[a-z-]+`' README.md | tr -d '`' | sort -u); do
    # Flags belonging to other programs the caller invokes THROUGH demoreel:
    # flatpak's sockets, and the -geometry demoreel forwards to Xwayland.
    case "$flag" in --socket|--nosocket|--filesystem|-geometry) continue ;; esac
    # And zypper's, which README § Install's openSUSE package line needs.
    case "$flag" in --allow-unsigned-rpm) continue ;; esac
    # A here-string, not a pipe: grep -q stops reading at its first match,
    # the writer then dies of SIGPIPE, and pipefail reports that as a miss.
    # A longer help text is all it takes to hit it. Bounded as a word, or -o
    # would be found inside --output (DEMO-0095).
    if ! grep -qE -- "(^|[^A-Za-z0-9_-])$flag([^A-Za-z0-9_-]|\$)" <<<"$help"; then
        echo "README documents $flag, which demoreel does not accept" >&2
        undocumented=$((undocumented + 1))
    fi
done
[ "$undocumented" -eq 0 ] || exit 1
echo "every flag README documents is one demoreel accepts"

# DEMO-0044. And the other direction, which is where the drift actually was:
# six long forms were accepted and written down nowhere. The command line is a
# protected surface (docs/standards/versioning-overrides.md), so a spelling
# nobody documented is still one a caller's script can depend on, and still a
# break to remove -- a break nobody could have seen coming from the contract.
#
# -h and --help are argparse's own, added to every parser whether we ask or not.
unmentioned=0
for flag in $(printf '%s' "$help" | grep -oE '(^|[ ,])--?[a-z][a-z-]+' \
              | tr -d ' ,' | sort -u); do
    case "$flag" in -h|--help) continue ;; esac
    # Not grep -F: a bare `-o` matches inside a word, so the check would pass
    # on any README that happens to contain "read-only".
    grep -qE -- "(^|[^A-Za-z0-9_-])$flag([^A-Za-z0-9_-]|\$)" README.md || {
        echo "demoreel accepts $flag, which README.md never mentions" >&2
        unmentioned=$((unmentioned + 1))
    }
done
[ "$unmentioned" -eq 0 ] || exit 1
echo "every flag demoreel accepts is one README mentions"

step "every default --help names is the one the option has"
# DEMO-0460. A help line's "(default: ...)" is typed beside default=, so the
# two can drift; and record's and shot's -a help list the step forms from
# ACTION_FORMS, which must name the same verbs ACTION_EXAMPLES does.
LC_ALL=C LANGUAGE='' python3 - <<'DEFAULTSPY' || exit 1
import argparse, importlib.machinery, importlib.util, re, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
wrong, seen = [], 0
parser = d.build_parser()
subs = [a for a in parser._actions if isinstance(a, argparse._SubParsersAction)]
for name, sub in [("", parser)] + [kv for s in subs for kv in s.choices.items()]:
    for action in sub._actions:
        named = re.search(r"\(default: ([^)]*)\)", action.help or "")
        if not named or action.default in (None, False, [], argparse.SUPPRESS):
            continue
        seen += 1
        value = action.default
        value = f"{value:g}" if isinstance(value, float) else str(value)
        if not re.match(re.escape(value) + r"\b(?!\.[0-9])", named.group(1)):
            wrong.append(f"{name} {action.option_strings}: help says "
                         f"{named.group(1)!r}, default is {action.default!r}")
if set(d.ACTION_FORMS) != set(d.ACTION_EXAMPLES):
    wrong.append(f"ACTION_FORMS names {sorted(d.ACTION_FORMS)}, "
                 f"ACTION_EXAMPLES {sorted(d.ACTION_EXAMPLES)}")
if seen < 10:
    wrong.append(f"only {seen} defaults found in --help; the parser walk is broken")
if wrong:
    sys.exit("\n".join(wrong))
print(f"{seen} defaults in --help match their options; the step forms match")
DEFAULTSPY

step "every --help example parses"
# DEMO-0050. The examples at the end of --help are what a first-time user
# copies, so each one must be a command demoreel accepts: parsed by the tool's
# own parser, with every -a step read the way a run reads it. This also covers
# the check above, which takes its list of accepted flags from the same help
# text: a flag an example uses cannot be one the parser has dropped.
#
# DEMO-0060 INV-17: the pages are printed again by a copy under the
# pseudo-locale, and every example must come out byte for byte the same. A
# command put inside a translated message would be translated with it.
ex_tmp="$tmp/examples"
mkdir "$ex_tmp"
pseudo_copy "$ex_tmp" zz
PSEUDO_COPY="$ex_tmp/demoreel" python3 - <<'EXAMPLESPY'
import importlib.machinery, importlib.util, os, shlex, subprocess, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
pseudo = {k: v for k, v in os.environ.items() if k not in ("LC_ALL", "LC_MESSAGES")}
pseudo.update(LANGUAGE="zz", LANG="de_DE.UTF-8")

def examples_on(script, page, env=None):
    text = subprocess.run([script, *page], capture_output=True, env=env,
                          text=True, check=True).stdout
    examples, lines = [], iter(text.splitlines())
    for line in lines:
        line = line.strip()
        if not line.startswith("demoreel "):
            continue
        while line.endswith("\\"):
            line = line[:-1] + " " + next(lines).strip()
        examples.append(line)
    return text, examples

bad = 0
for page in (["--help"], ["record", "--help"]):
    text, examples = examples_on("./demoreel", page)
    translated, again = examples_on(os.environ["PSEUDO_COPY"], page, pseudo)
    if "\u27e6" not in translated:
        print(f"demoreel {' '.join(page)} was not translated under the "
              "pseudo-locale, so INV-17 compared nothing", file=sys.stderr)
        bad += 1
    elif again != examples:
        print(f"demoreel {' '.join(page)}: an example differs under the "
              f"pseudo-locale:\n  {examples}\n  {again}", file=sys.stderr)
        bad += 1
    if not examples:
        print(f"demoreel {' '.join(page)} shows no examples", file=sys.stderr)
        bad += 1
    for example in examples:
        try:
            argv = shlex.split(example)[1:]
            if argv[-1:] == ["&"]:
                argv.pop()
            args = demoreel.build_parser().parse_args(argv)
            if args.cmd in ("record", "shot") and not [
                    c for c in args.command if c != "--"]:
                sys.exit("it names no app to run")
            for step in getattr(args, "action", []):
                demoreel.parse_step(step)
        except (SystemExit, ValueError) as e:
            # argparse prints its own reason and exits with a number, and shlex
            # says what it could not split.
            code = getattr(e, "code", str(e))
            why = code if isinstance(code, str) else "argparse says why above"
            print(f"this --help example does not parse: {example}\n  {why}",
                  file=sys.stderr)
            bad += 1
    print(f"demoreel {' '.join(page)}: {len(examples)} examples")
sys.exit(1 if bad else 0)
EXAMPLESPY
echo "every example --help shows is one demoreel accepts, in every language"

step "README's install lines are the ones demoreel check prints"
# DEMO-0058. The package names have one home, PACKAGES in demoreel, which
# `demoreel check` reads to name what is missing. README § Install shows them
# too, so hold each of its lines to that table: per distro, the default
# backend's packages, the four more --gpu needs, and pactl's for sound.
python3 - <<'INSTALLPY'
import importlib.machinery, importlib.util, re, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
readme = open("README.md", encoding="utf-8").read().splitlines()
default = demoreel.required_programs(False, True)
gpu = [p for p in demoreel.required_programs(True, True) if p not in default]
bad = 0
made = set()
for family, (command, names) in demoreel.PACKAGES.items():
    for programs in (default, gpu, ["pactl"]):
        line = " ".join([command, *dict.fromkeys(
            names[p] for p in programs if p in names)])
        made.add(line)
        if line not in readme:
            print(f"README.md § Install lacks this line: {line}", file=sys.stderr)
            bad += 1
# And the other way (DEMO-0095): a README line installing plain package names
# with one of the table's commands is one the table makes, so a stale name kept
# beside the new line is caught. A file, a URL or an option is another matter,
# and so is demoreel itself, which README installs from the Build Service.
commands = {command for command, _ in demoreel.PACKAGES.values()}
plain = re.compile(r"[A-Za-z0-9][A-Za-z0-9+_.-]*")
for line in readme:
    for command in commands:
        words = line[len(command) + 1:].split() if line.startswith(command + " ") else []
        if words and words != ["demoreel"] and all(plain.fullmatch(w) for w in words) \
                and line not in made:
            print(f"README.md installs what the package table does not: {line}",
                  file=sys.stderr)
            bad += 1
sys.exit(1 if bad else 0)
INSTALLPY
echo "every install line in README matches the package table"

step "the man page names everything demoreel accepts"
# needs help
# DEMO-0057. Held to the same rule as README above: every option, subcommand
# and step demoreel accepts appears in demoreel.1, so one added to the tool and
# forgotten there fails here. roff writes a hyphen as \-, hence the sed. And it
# must render without a groff warning, where groff is installed to say.
man_text=$(sed 's/\\-/-/g' demoreel.1)
man_missing=0
for word in $(printf '%s' "$help" | grep -oE '(^|[ ,])--?[a-z][a-z-]+' \
              | tr -d ' ,' | sort -u) \
            $(python3 -c 'import importlib.machinery as m, importlib.util as u
l = m.SourceFileLoader("demoreel", "./demoreel")
d = u.module_from_spec(u.spec_from_loader("demoreel", l)); l.exec_module(d)
import argparse
sub = next(a for a in d.build_parser()._actions
           if isinstance(a, argparse._SubParsersAction))
print(*sub.choices, *d.ACTION_EXAMPLES)'); do
    # A here-string, as in the flags step: a pipe into grep -q can fail on
    # SIGPIPE under pipefail after grep has already matched.
    grep -qE -- "(^|[^A-Za-z0-9_-])$word([^A-Za-z0-9_-]|\$)" <<<"$man_text" || {
        echo "demoreel accepts $word, which demoreel.1 never mentions" >&2
        man_missing=$((man_missing + 1))
    }
done
[ "$man_missing" -eq 0 ] || exit 1
if command -v groff >/dev/null; then
    warnings=$(groff -man -ww -z demoreel.1 2>&1)
    [ -z "$warnings" ] || { echo "groff warns about demoreel.1:" >&2
                            echo "$warnings" >&2; exit 1; }
    echo "demoreel.1 names every option, command and step, and renders cleanly"
else
    echo "demoreel.1 names every option, command and step"
    skipped "no groff, so demoreel.1 was not rendered"
fi

step "README's language list matches po/"
# DEMO-0067: one place says which languages exist and which are drafts. A
# catalog added, removed or confirmed without the list following would make
# that place wrong, so the list is checked against each catalog's header.
python3 - <<'LANGLISTPY'
import pathlib, re, sys
text = pathlib.Path("README.md").read_text(encoding="utf-8")
section = re.search(r"^## Languages\n(.*?)(?=^## )", text, re.M | re.S)
rows = re.findall(r"^\|[^|\n]+\| `([A-Za-z_@]+)` \| (draft|reviewed|confirmed) \|$",
                  section[1] if section else "", re.M)
listed = dict(rows)
actual = {}
for path in sorted(pathlib.Path("po").glob("*.po")):
    header = path.read_text(encoding="utf-8").split("\n\n", 1)[0]
    marked = re.search(r'"X-Demoreel-Review: (reviewed|confirmed) [0-9a-f]{16}\\n"',
                       header)
    actual[path.stem] = marked[1] if marked else "draft"
bad = [f"po/{code}.po is {state}, but README lists it as {listed.get(code, 'missing')}"
       for code, state in actual.items() if listed.get(code) != state]
bad += [f"README lists {code}, but po/{code}.po does not exist"
        for code in listed if code not in actual]
if len(rows) != len(listed):
    bad.append("README lists a language more than once")
for line in bad:
    print(line, file=sys.stderr)
sys.exit(1 if bad else 0)
LANGLISTPY
echo "every catalog in po/ is in README's language list, in the state its header says"

step "each language's quick-start page has README's commands"
# DEMO-0066. docs/quickstart/<code>.md is README from § Install up to § Taking
# a picture, translated. Only its prose and the `#` lines inside its sh blocks
# are translated, so with those lines removed its blocks equal README's, and
# running README's quick start proves every page. One page per catalog, each
# linked from README's top by the name README § Languages gives it.
python3 - <<'QUICKSTARTPY'
import pathlib, re, sys
def blocks(text):
    return [[line for line in block.split("\n") if not line.lstrip().startswith("#")]
            for block in re.findall(r"^```sh\n(.*?)^```$", text, re.M | re.S)]
readme = pathlib.Path("README.md").read_text(encoding="utf-8")
part = re.search(r"^## Install\n(.*?)^## Taking a picture\n", readme, re.M | re.S)
want = blocks(part[1]) if part else []
if not want:
    sys.exit("README has no sh blocks from § Install to § Taking a picture, "
             "so it was not read right")
top = readme.split("\n## ", 1)[0]
languages = re.search(r"^## Languages\n(.*?)(?=^## )", readme, re.M | re.S)
names = {code: name.split(" — ")[-1] for name, code in re.findall(
    r"^\| ([^|\n]+?) \| `([A-Za-z_@]+)` \| (?:draft|reviewed|confirmed) \|$",
    languages[1] if languages else "", re.M)}
catalogs = {p.stem for p in pathlib.Path("po").glob("*.po")}
pages = {p.stem: p for p in pathlib.Path("docs/quickstart").glob("*.md")}
bad = [f"po/{code}.po has no page at docs/quickstart/{code}.md"
       for code in sorted(catalogs - pages.keys())]
bad += [f"docs/quickstart/{code}.md has no catalog at po/{code}.po"
        for code in sorted(pages.keys() - catalogs)]
for code in sorted(catalogs & pages.keys()):
    got = blocks(pages[code].read_text(encoding="utf-8"))
    if got != want:
        n = next((i for i, (g, w) in enumerate(zip(got, want)) if g != w),
                 min(len(got), len(want)))
        bad.append(f"docs/quickstart/{code}.md: sh block {n + 1} differs from "
                   f"README's, beyond its # lines ({len(got)} blocks, README has {len(want)})")
    link = f"[{names.get(code, '?')}](docs/quickstart/{code}.md)"
    if link not in top:
        bad.append(f"README's top, above its first heading, lacks the link {link}")
for line in bad:
    print(line, file=sys.stderr)
sys.exit(1 if bad else 0)
QUICKSTARTPY
echo "every catalog has a quick-start page, linked from README, with README's commands"

step "documents are readable"
for f in README.md CLAUDE.md ROADMAP.md CHANGELOG.md SECURITY.md CONTRIBUTING.md \
         docs/standards/README.md docs/standards/versioning-overrides.md; do
    [ -s "$f" ] || { echo "missing or empty: $f" >&2; exit 1; }
    python3 -c "import sys; open(sys.argv[1], encoding='utf-8').read()" "$f"
done
echo "all present and valid UTF-8"

if $DOCS_ONLY; then
    gate_finish 'documentation checks passed'
    exit 0
fi

step "required programs"
missing=()
for prog in ruff shellcheck python3 ffmpeg Xvfb xauth xdotool dbus-daemon xclock xterm xprop; do
    command -v "$prog" >/dev/null || missing+=("$prog")
done
if [ ${#missing[@]} -gt 0 ]; then
    echo "missing: ${missing[*]}" >&2
    echo "xclock comes from x11-apps, xterm from its own package and xprop" >&2
    echo "from x11-utils; the gate uses them to build its targets. shellcheck" >&2
    echo "checks the gate's own scripts. The rest are named in README.md." >&2
    exit 1
fi
actual=$(ruff --version | awk '{print $2}')
if [ "$actual" != "$RUFF_VERSION" ]; then
    echo "ruff $actual is installed but this gate is pinned to $RUFF_VERSION" >&2
    echo "a different linter version is drift: install $RUFF_VERSION, or change" >&2
    echo "RUFF_VERSION in ci.sh and the two will move together." >&2
    exit 1
fi
echo "ruff $actual (pinned)"

step "lint"
# The tree AND the source file by name. `ruff check .` alone selects nothing
# here: the file is called `demoreel` with no extension, and ruff's default
# include list is *.py -- so for the whole history before this line the gate
# reported "All checks passed!" about a config file. Naming the tree as well
# keeps any *.py added later covered without a second edit.
ruff check . demoreel
# Prove ruff opened the source rather than trusting that it did. Without this
# the hollow gate is one rename away from coming back, and it comes back green.
selected=$(ruff check --show-files . demoreel)
if [[ $'\n'$selected$'\n' != *$'\n'$PWD/demoreel$'\n'* ]]; then
    echo "ruff did not select demoreel, so the lint step checked nothing." >&2
    echo "it selected:" >&2
    printf '%s\n' "$selected" >&2
    exit 1
fi
echo "ruff analysed demoreel"

step "shellcheck"
# DEMO-0280. The gate's own script, the pre-push hook and packaging's scripts.
# A finding that is deliberate is disabled on its line, with the reason.
# PKGBUILD is left out: makepkg reads it, and shellcheck has no dialect for it.
# SC2015 is off for the whole run. Checks here are written `test && test || {
# fail; }`, where the block is meant to run when any test fails. The 0.9
# release Ubuntu ships flags lines of that shape that 0.11 accepts.
# ShellCheck 0.12's data-flow analysis took 2.6 GB on ci.sh (measured
# 2026-12-07); without it, 0.25 GB. Older releases lack the option.
shell_scripts=(ci.sh .githooks/pre-push packaging/install.sh packaging/obs/*.sh
               completions/demoreel.bash)
shellcheck_flags=(-x --exclude=SC2015)
if grep -q -- --extended-analysis <<<"$(shellcheck --help 2>&1)"; then
    shellcheck_flags+=(--extended-analysis=false)
fi
shellcheck "${shellcheck_flags[@]}" "${shell_scripts[@]}"
echo "shellcheck passed ${shell_scripts[*]}"

step "parse"
python3 -c 'import ast, pathlib; ast.parse(pathlib.Path("demoreel").read_text())'
echo "demoreel parses"

step "every recording in this gate names its run"
# DEMO-0114. A run left at the default name collides with any other session
# recording under it, and the gate then fails for a reason that is not ours.
# Continuation lines are joined, so a -n on the next line still counts. Any
# path to the script counts, quoted or not: "$OLDPWD/demoreel" once slipped
# past a check that knew only ./demoreel, and collided with another session.
# A call through a variable counts too: "$dr_path" record (DEMO-0433).
default_name_check() {  # file: fails, naming each line that records unnamed
python3 - "$1" <<'EOF'
import re, sys
text = re.sub(r"\\\n", " ", open(sys.argv[1]).read())
bad = [line.strip() for line in text.splitlines()
       # Split in two so this line does not match itself.
       if re.search(r'(/demoreel"?|\$\{?[A-Za-z_]\w*\}?"?)' r" record\b(?! --help)", line)
       and not line.lstrip().startswith("#")
       and not re.search(r" (-n |--name[ =])", line)]
# And the list form Python steps pass to subprocess (DEMO-0095): it needs "-n",
# and the gate's own prefix, or --perf's name, which no gate run uses.
bad += [line.strip() for line in text.splitlines()
        if re.search(r'(\[|, )"record", "', line) and '"--help"' not in line
        and not line.lstrip().startswith("#")
        and not ('"-n"' in line and ("GATE_RUN" in line or '"perf"' in line))]
for line in bad:
    print(f"records under the default name: {line[:100]}", file=sys.stderr)
sys.exit(1 if bad else 0)
EOF
}
# Each form must be found, even when the others still match.
# shellcheck disable=SC2016  # the variable is the text the check reads
printf '%s%s\n' '"$dr_path"' ' record -o x.mp4 -- app' \
    './demoreel' ' record -o x.mp4 -- app' '["record",' ' "-o", "x.mp4", "--", "app"]' > "$tmp/unnamed.sh"
rc=0; unnamed=$(default_name_check "$tmp/unnamed.sh" 2>&1) || rc=$?
if [ "$rc" != 1 ] || [ "$unnamed" != "$(sed 's/^/records under the default name: /' "$tmp/unnamed.sh")" ]; then
    echo "FAIL: the check did not report all three unnamed recordings (exit $rc):" >&2
    echo "$unnamed" >&2; exit 1
fi
default_name_check ci.sh
echo "no recording here uses the default name"

step "smoke: record an app and prove it reached the frame"
# The check that matters. A valid video file proves nothing on its own -- a
# black recording passes every other test, so sample a frame and measure it.

# Where a run keeps its files, from demoreel itself: it is not only the variable.
# setup recording
statedir=$(python3 -c '
import importlib.machinery as m, importlib.util as u
loader = m.SourceFileLoader("demoreel", "./demoreel")
d = u.module_from_spec(u.spec_from_loader("demoreel", loader))
loader.exec_module(d)
print(d.state_dir())')

# A failed shot keeps its folder in the state directory, so a shot here runs with
# a state directory under $tmp, and the folder goes with $tmp however the gate
# ends. Only a step needing the real sound server may not (real_shot_err).
aside_xdg="$tmp/shots-aside"
mkdir -m 700 "$aside_xdg"
aside_state="$aside_xdg/demoreel-$(id -u)"
shot_aside() { XDG_RUNTIME_DIR="$aside_xdg" ./demoreel shot "$@"; }

# A failed shot says where its folder is, on stderr. The path comes from the code
# under test, so it is used only if it is a shot's folder directly under the state
# directory given, and an empty or wrong one fails the step.
kept_shot_folder() {  # the file holding the shot's stderr, the state directory
    local kept state=$2
    kept=$(sed -n 's/.*display log is kept in //p' "$1")
    case $kept in
        "$state"/shot-*) ;;
        *) echo "a failed shot named '$kept' as its folder, not a shot-* folder in $state" >&2
           return 1 ;;
    esac
    case ${kept#"$state"/} in
        */* | *$'\n'*)
            echo "a failed shot named '$kept', which is not directly in $state" >&2
            return 1 ;;
    esac
    if [ ! -d "$kept" ] || [ -L "$kept" ]; then
        echo "a failed shot named '$kept', which is not a folder" >&2
        return 1
    fi
    printf '%s\n' "$kept"
}
remove_kept_shot_folder() {  # as kept_shot_folder
    local kept
    kept=$(kept_shot_folder "$1" "$2") || return 1
    rm -rf -- "$kept"
}
# Where a shot on the real state directory puts its stderr. cleanup removes the
# folder each of these names, after stop_children has ended any still running.
real_shot_err() { printf '%s\n' "$tmp/real-shot-$1.err"; }

# Whether a server this run name started is still running. Matched on the auth
# file, which carries the name, so another session's display is never counted.
server_left() {
    local server
    for server in $(pgrep -u "$(id -u)" -x Xvfb 2>/dev/null || true); do
        grep -q "/$1\." < <(tr '\0' ' ' <"/proc/$server/cmdline" 2>/dev/null) && return 0
    done
    return 1
}

# One definition of "sample a frame and prove something was drawn in it", used
# by every step that records something: this smoke test, the --gpu backend and
# the real Flatpak target. The threshold and its comparator still live in
# demoreel; this decides which frame to look at and what to say when it is flat.
assert_frame_drawn() {
    local video=$1 frame=$2 what=$3
    ffmpeg -v error -i "$video" -vf "select=eq(n\\,$frame)" -vframes 1 \
        "$tmp/sample.png" -y
    python3 - "$tmp/sample.png" "$what" <<'PY'
import importlib.machinery, importlib.util, subprocess, sys

# Ask the tool rather than restating its test. The threshold and its comparator
# both live in demoreel, so there is nothing here to keep in step -- the same
# answer this project reached for `ci.sh --ruff-version` and `--docs-glob`,
# pointing the other way. demoreel has no .py extension, so it is loaded by
# path; everything at its module level is imports and constants, and main() is
# behind an __name__ guard, so importing it runs nothing.
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)

raw = subprocess.run(
    ["ffmpeg", "-v", "error", "-i", sys.argv[1], "-f", "rawvideo", "-pix_fmt", "gray", "-"],
    capture_output=True, check=True).stdout
if not raw:
    sys.exit("could not decode the sampled frame")
print(f"dominant grey level: {demoreel.dominant_fraction(raw):.4f}"
      f" (blank above {demoreel.BLANK_THRESHOLD})")
if demoreel.frame_is_flat(raw):
    sys.exit(f"the frame is a flat colour -- {sys.argv[2]}")
PY
}
# end setup

out=$(./demoreel record -n "${GATE_RUN}main" -o "$tmp/smoke.mp4" -d 5 -s 640x480 -- xclock)
[ -s "$out" ] || { echo "no video written" >&2; exit 1; }
echo "wrote $out"

# -d means what it says (DEMO-0012). Blind sleeps and a sample taken while
# still recording made -d 5 a 6.17 second video. Counted from the first
# frame, it measures 5.03 to 5.16 idle or with two cores loaded (DEMO-0169).
# The 0.5 upper bound is room for that remainder, not for the old overshoot.
length=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out")
python3 -c 'import sys; n = float(sys.argv[1]); sys.exit(not 5.0 <= n <= 5.5)' "$length" || {
    echo "-d 5 produced a ${length}s video" >&2; exit 1; }
echo "-d 5 produced ${length}s"

assert_frame_drawn "$out" 60 "the app never reached the recording"
echo "the app is in the frame"

# DEMO-0106 INV-1: sound goes into a video only when the caller asks for it.
audio_streams=$(ffprobe -v error -select_streams a -show_entries stream=index \
    -of csv=p=0 "$out")
[ -z "$audio_streams" ] || {
    echo "a run without --audio wrote a sound track" >&2; exit 1; }
echo "and no sound track, since --audio was not given"

step "smoke: a blank recording is refused"
# needs recording
# The counterpart to the step above. That one proves a good recording succeeds;
# nothing proved a bad one fails. The behaviour is protected by
# docs/standards/versioning-overrides.md, and CLAUDE.md says not to downgrade it
# to a warning -- someone could, and the gate would have stayed green.
#
# The app maps a window and then kills it while the shell that owns it stays
# alive. That leaves the display blank with the run still going, which is the
# branch that fails; a run whose app exits first skips the check by design.
#
# The kill comes AFTER the halfway sample and before the end, so this is the
# end-of-run check alone. With -d 6 the halfway look is 3 s after recording
# begins and the end 6 s after, so the kill is timed from the run's own state
# file saying it records, at 4.5 s: timed from the shell's start, a slow window
# search moved the halfway look past it. The run writes "recording": false
# before it starts the app, so an earlier run's file is never read.
set +e
# shellcheck disable=SC2016  # $! and $p belong to the inner sh, not to us
blank_out=$(./demoreel record -n "${GATE_RUN}main" -o "$tmp/blank.mp4" -d 6 -s 640x480 \
    -- sh -c 'xclock & p=$!
              until grep -q "\"recording\": true" "$1" 2>/dev/null; do sleep 0.05; done
              sleep 4.5; kill $p; sleep 10' sh "$statedir/${GATE_RUN}main.json" 2>"$tmp/blank.err")
blank_status=$?
set -e
[ "$blank_status" -ne 0 ] || { echo "a blank recording exited 0" >&2; exit 1; }
# The reason matters: a run that failed for some other cause is not this check
# passing. Any exit is non-zero, but only one of them is the guard firing.
grep -q 'was blank at the end' "$tmp/blank.err" || {
    echo "the run failed, but not on the end-of-run blank check:" >&2
    cat "$tmp/blank.err" >&2
    exit 1
}
[ -z "$blank_out" ] || { echo "a failed run printed '$blank_out' on stdout" >&2; exit 1; }
# Protected by the versioning overrides: the video already written stays.
[ -s "$tmp/blank.mp4" ] || { echo "the partial video was not left on disk" >&2; exit 1; }
echo "a blank recording exits non-zero, prints no path, and leaves its file"

step "record --audio bounds the raw picture queue and keeps the sound queue"
python3 - "$tmp/queue.log" <<'QUEUEPY'
import importlib.machinery, importlib.util, sys
from unittest.mock import Mock
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
# ffmpeg 6.1.1 takes the option before an input, 9.1 refuses it there.
d.subprocess.run = Mock(return_value=Mock(stdout="-thread_queue_size <int> from the demuxer"))
d.subprocess.Popen = Mock(side_effect=InterruptedError)
for width, height in ((1600, 1000), (3840, 2160)):
    try:
        d.start_ffmpeg({}, ":private", width, height, 30, "part", sys.argv[1], False, "monitor")
    except InterruptedError:
        d.subprocess.Popen.call_args.kwargs["stderr"].close()
    cmd = d.subprocess.Popen.call_args.args[0]
    picture, sound = [int(cmd[i+1]) for i, word in enumerate(cmd) if word == "-thread_queue_size"]
    size = picture * width * height * 4
    assert 0 < size <= 256 * 1024**2 and sound == 1024, f"{width}x{height}: {size} bytes, sound {sound}"
print("queues: at most 256 MiB of pictures and 1024 sound packets")
QUEUEPY

step "no sound server: record goes on, record --audio stops"
# needs recording
# DEMO-0106 INV-7. Every run gives its app a private sound output. Where none
# can be made, a run without --audio goes on with a note, since a run that is
# not recording sound loses nothing but quiet; a run with --audio stops before
# the app starts. Both sound servers are pointed at nothing, so this runs on
# every machine, one with no pactl included.
# setup nosound
nosound=(env PULSE_SERVER=unix:/nonexistent PIPEWIRE_REMOTE="$tmp/no-pipewire")
# end setup
"${nosound[@]}" ./demoreel record -n "${GATE_RUN}nosound" -o "$tmp/nosound.mp4" -d 2 \
    -s 640x480 -- xclock >/dev/null 2>"$tmp/nosound.err" || {
    echo "a run without --audio failed for want of a sound server:" >&2
    cat "$tmp/nosound.err" >&2; exit 1; }
grep -q "no private sound output could be made" "$tmp/nosound.err" || {
    echo "a run with no private sound output said nothing about it:" >&2
    cat "$tmp/nosound.err" >&2; exit 1; }
set +e
"${nosound[@]}" ./demoreel record --audio -n "${GATE_RUN}nosound" -o "$tmp/nosound-audio.mp4" \
    -d 2 -s 640x480 -- touch "$tmp/nosound-app-ran" >/dev/null 2>"$tmp/nosound-audio.err"
nosound_status=$?
set -e
# Where pactl is missing, --audio is refused for that before any sound server
# is asked, which is the same promise.
[ "$nosound_status" -ne 0 ] && [ ! -e "$tmp/nosound-app-ran" ] \
    && grep -Eq -- "--audio needs a private sound output|missing required program\(s\): pactl" \
        "$tmp/nosound-audio.err" || {
    echo "record --audio with no sound server exited $nosound_status," \
         "app started: $([ -e "$tmp/nosound-app-ran" ] && echo yes || echo no):" >&2
    cat "$tmp/nosound-audio.err" >&2; exit 1; }
echo "without a sound server, record goes on with a note and record --audio stops"

# end step
# setup sound
# The rest of DEMO-0106's checks need a sound server and the programs that
# play into it. Where one is missing each step says so and skips, as the --gpu
# steps do. A skip is not a pass.
sound_missing=()
for prog in pactl paplay aplay pw-play pacat xterm; do
    command -v "$prog" >/dev/null || sound_missing+=("$prog")
done
python3 -c 'import tkinter' 2>/dev/null || sound_missing+=("python3's tkinter")
if [ ${#sound_missing[@]} -gt 0 ]; then
    sound_skip="this machine has no ${sound_missing[*]}"
elif ! pactl info >/dev/null 2>&1; then
    sound_skip="no sound server answers pactl"
else
    sound_skip=""
fi
sound_step() {
    step "$1"
    [ -z "$sound_skip" ] || { skipped "$sound_skip"; return 1; }
}
# The sinks a demoreel process loaded and still has, one name per line.
run_sinks() {
    pactl list short sinks \
        | awk -v p="demoreel-$(id -u)-ns$(stat -L -c %i /proc/self/ns/pid)-$1-" 'index($2, p) == 1 {print $2}'
}
# end setup
# setup wait
# Wait until the run named $1, with pid $2, is recording. The pid matters:
# every run leaves its state file behind, so the last run's says "recording"
# before this one has started.
wait_recording() {
    for _ in $(seq 1 200); do
        python3 -c 'import json, sys
entry = json.load(open(sys.argv[1]))
sys.exit(not (entry["pid"] == int(sys.argv[2]) and entry["recording"]))' \
            "$statedir/$1.json" "$2" 2>/dev/null && return 0
        sleep 0.1
    done
    echo "the run named $1 never started recording" >&2
    return 1
}
# Wait for a run to say it is recording. Its own start-up limits decide when it
# has failed: a busy machine took over ten seconds here (2026-12-27).
wait_said_recording() {  # the run's stderr, its pid
    for _ in $(seq 1 600); do
        # sed, not grep: see the cookie step -- grep's exit 1 kills a pipefail run.
        [ -z "$(sed -n '/recording :/p' "$1")" ] || return 0
        kill -0 "$2" 2>/dev/null || return 0
        sleep 0.1
    done
}
# end setup
# setup tones
# The loudest moment of a video's sound, in dB.
loudest() {
    ffmpeg -nostdin -hide_banner -i "$1" -map 0:a -af volumedetect -f null - 2>&1 \
        | sed -n 's/.*max_volume: \(.*\) dB/\1/p'
}
# The app for the sound checks: a shell that writes its process group to a
# file, then plays one tone through each way an app can reach the server --
# PulseAudio, ALSA, and native PipeWire -- with silence between them.
ffmpeg -v error -f lavfi -i "sine=frequency=880:duration=1" -ar 48000 -ac 2 \
    -y "$tmp/tone.wav"
# It plays only on the run's own output. A run without --audio goes on when none
# can be made, and then these tones would reach the speakers, with the watcher below
# only finding out afterwards. Both variables, for the reason in .claude/rules/traps.md.
cat >"$tmp/tones.sh" <<'SH'
#!/bin/sh
for out in "$PULSE_SINK" "$PIPEWIRE_NODE"; do
    case $out in
        "demoreel-$(id -u)-"*) ;;
        *) : >"$1.refused"; exit 3 ;;
    esac
done
echo $$ >"$1"
# With a run's state file, the first tone waits until the run records, so it
# cannot fall before the recording or within silencedetect's 0.1 s of its
# start. Without one (a shot), the old guess of 2 s.
if [ -n "${3:-}" ]; then
    i=0
    until grep -q '"recording": true' "$3" 2>/dev/null || [ $i -ge 400 ]; do
        sleep 0.05; i=$((i + 1))
    done
    sleep 0.5
else
    sleep 2
fi
paplay "$2"
sleep 0.5
aplay -q "$2"
sleep 0.5
pw-play "$2"
sleep 60
SH
chmod +x "$tmp/tones.sh"
# Watch a run's sink inputs while it lasts: every stream from the app's
# process group must be on the run's own sink, and each player must be seen.
cat >"$tmp/watch-sinks.py" <<'PY'
import json, os, subprocess, sys, time
run, pidfile = int(sys.argv[1]), sys.argv[2]
prefix = f"demoreel-{os.getuid()}-ns{os.stat('/proc/self/ns/pid').st_ino}-{run}-"
ours, seen, wrong = None, set(), set()
# A stream between connecting and being routed, or after it lets go, is
# listed on PulseAudio's "no sink" index, PA_INVALID_INDEX. It plays nowhere,
# so it is not a stream on another sink; counting it failed a push's gate.
NO_SINK = 2**32 - 1

def running(pid):
    try:
        return open(f"/proc/{pid}/stat").read().rsplit(")", 1)[1].split()[0] != "Z"
    except OSError:
        return False

while running(run):
    for line in subprocess.run(["pactl", "list", "short", "sinks"], capture_output=True,
                               text=True).stdout.splitlines():
        fields = line.split("\t")
        if len(fields) > 1 and fields[1].startswith(prefix):
            ours = int(fields[0])
    try:
        group = int(open(pidfile).read())
    except (OSError, ValueError):
        group = None
    if group:
        listing = subprocess.run(["pactl", "-f", "json", "list", "sink-inputs"],
                                 capture_output=True, text=True).stdout
        for stream in json.loads(listing or "[]"):
            props = stream["properties"]
            try:
                if os.getpgid(int(props.get("application.process.id", ""))) != group:
                    continue
            except (ValueError, OSError):
                continue
            seen.add(props.get("application.process.binary"))
            if stream["sink"] not in (ours, NO_SINK):
                wrong.add((props.get("application.process.binary"), stream["sink"]))
    time.sleep(0.1)
print(f"the app's streams came from {sorted(seen)}, on sink {ours}")
if wrong:
    sys.exit(f"streams on another sink than the run's ({ours}): {sorted(wrong)}")
if seen != {"pacat", "aplay", "pw-cat"}:
    sys.exit(f"expected a stream from paplay, aplay and pw-play, saw {sorted(seen)}")
PY
# end setup

if sound_step "the test tones play only on a run's private output"; then
# needs recording nosound sound tones
    # A run with none, with the players stood in for, so a failure here is silent
    # too. The run with one is the next step, which fails without its three tones.
    mkdir "$tmp/noplay"
    for player in paplay aplay pw-play; do
        printf '#!/bin/sh\n: >"%s"\n' "$tmp/noplay/played" >"$tmp/noplay/$player"
        chmod +x "$tmp/noplay/$player"
    done
    # Each variable alone, the other unset: either one missing lets a tone out.
    for one in PULSE_SINK PIPEWIRE_NODE; do
        env -u PULSE_SINK -u PIPEWIRE_NODE "${nosound[@]}" "$one=demoreel-$(id -u)-x" \
            XDG_RUNTIME_DIR="$aside_xdg" PATH="$tmp/noplay:$PATH" ./demoreel shot \
            -o "$tmp/guard.png" -s 320x240 --startup-timeout 3 -a "wait 3" \
            -- xterm -e "$tmp/tones.sh" "$tmp/guard.pid" "$tmp/tone.wav" >/dev/null 2>&1 || true
        [ -e "$tmp/guard.pid.refused" ] || { echo "with $one alone the tone script never ran, or was not stopped" >&2; exit 1; }
        [ ! -e "$tmp/guard.pid" ] && [ ! -e "$tmp/noplay/played" ] || {
            echo "with $one alone the tone script went on past the guard" >&2; exit 1; }
        rm "$tmp/guard.pid.refused"
    done
    echo "with no private output the tone script stops before any player"
fi

if sound_step "--audio records the app's sound, whichever way it plays"; then
# needs recording sound tones
    # DEMO-0106 INV-2, INV-6 and INV-9. Three players, one per way to the
    # server, so a missing variable silences one tone: without PIPEWIRE_NODE,
    # aplay's goes to the speakers.
    ./demoreel record --audio -n "${GATE_RUN}sound" -o "$tmp/sound.mp4" -d 8 -s 640x480 \
        -- xterm -e "$tmp/tones.sh" "$tmp/tones.pid" "$tmp/tone.wav" \
        "$statedir/${GATE_RUN}sound.json" >/dev/null &
    sound_run=$!
    python3 "$tmp/watch-sinks.py" "$sound_run" "$tmp/tones.pid"
    wait "$sound_run" || { echo "the --audio run failed" >&2; exit 1; }
    python3 - "$tmp/sound.mp4" <<'PY'
import json, re, subprocess, sys
streams = json.loads(subprocess.run(
    ["ffprobe", "-v", "error", "-show_entries",
     "stream=codec_type,codec_name,sample_rate,channels,start_time,duration",
     "-of", "json", sys.argv[1]], capture_output=True, text=True, check=True).stdout)["streams"]
audio = [s for s in streams if s["codec_type"] == "audio"]
video = [s for s in streams if s["codec_type"] == "video"]
assert len(audio) == 1, f"{len(audio)} audio streams"
a, v = audio[0], video[0]
assert (a["codec_name"], a["sample_rate"], a["channels"]) == ("aac", "48000", 2), a
end = {s["codec_type"]: float(s["start_time"]) + float(s["duration"]) for s in (a, v)}
assert abs(end["audio"] - end["video"]) <= 0.1, f"sound ends at {end['audio']:.3f}s, picture at {end['video']:.3f}s"
print(f"one AAC 48 kHz stereo track, ending {abs(end['audio'] - end['video']) * 1000:.0f} ms from the picture")
# Each tone starts after silence, so each is an end of silence. silencedetect
# also ends a silence at the end of the file, which is not a tone.
log = subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-i", sys.argv[1], "-map", "0:a",
                      "-af", "silencedetect=n=-40dB:d=0.2", "-f", "null", "-"],
                     capture_output=True, text=True).stderr
tones = [float(t) for t in re.findall(r"silence_end: ([\d.]+)", log)
         if float(t) < end["audio"] - 0.1]
assert len(tones) == 3, f"{len(tones)} tones at {tones}, not one from each of the three players"
print(f"three tones, at {', '.join(f'{t:.1f}s' for t in tones)}")
PY
    [ -z "$(run_sinks "$sound_run")" ] || {
        echo "the --audio run left its sink loaded" >&2; exit 1; }
    echo "all three ways to play reach the run's own sink"
fi

if sound_step "a shot's app plays only on the shot's own output, whichever way it plays"; then
# needs recording sound tones
    # A shot gives its app the same private output. The wait keeps the app up
    # while it plays all three tones.
    ./demoreel shot -o "$tmp/sound.png" -s 640x480 -a "wait 7" \
        -- xterm -e "$tmp/tones.sh" "$tmp/shot-tones.pid" "$tmp/tone.wav" \
        >/dev/null 2>"$(real_shot_err tones)" &
    shot_run=$!
    python3 "$tmp/watch-sinks.py" "$shot_run" "$tmp/shot-tones.pid"
    wait "$shot_run" || { echo "the shot failed:" >&2; cat "$(real_shot_err tones)" >&2; exit 1; }
    [ -z "$(run_sinks "$shot_run")" ] || { echo "the shot left its sink loaded" >&2; exit 1; }
    echo "all three ways to play reach the shot's own sink"
fi

if sound_step "two --audio runs never hear each other"; then
# needs recording sound tones
    # DEMO-0106 INV-3. Started together, one playing and one silent. With one
    # name for every run's sink the second load fails its uniqueness check.
    ./demoreel record --audio -n "${GATE_RUN}sound-a" -o "$tmp/sound-a.mp4" -d 8 -s 640x480 \
        -- xterm -e "$tmp/tones.sh" "$tmp/tones-a.pid" "$tmp/tone.wav" >/dev/null &
    run_a=$!
    ./demoreel record --audio -n "${GATE_RUN}sound-b" -o "$tmp/sound-b.mp4" -d 8 -s 640x480 \
        -- xclock >/dev/null 2>"$tmp/sound-b.err" &
    run_b=$!
    wait "$run_a" || { echo "the playing run failed" >&2; exit 1; }
    wait "$run_b" || { echo "the silent run failed:" >&2; cat "$tmp/sound-b.err" >&2; exit 1; }
    level_a=$(loudest "$tmp/sound-a.mp4")
    level_b=$(loudest "$tmp/sound-b.mp4")
    python3 -c 'import sys; a, b = map(float, sys.argv[1:]); sys.exit(not (a > -40 and b <= -60))' \
        "$level_a" "$level_b" || {
        echo "the playing run peaked at $level_a dB, the silent one at $level_b dB" >&2
        exit 1; }
    grep -q "the sound track is silent" "$tmp/sound-b.err" || {
        echo "the silent run did not say its track was silent:" >&2
        cat "$tmp/sound-b.err" >&2; exit 1; }
    echo "the playing run peaked at $level_a dB; the silent one heard nothing ($level_b dB)"
fi

if sound_step "no run leaves a sound output behind"; then
# needs recording sound wait
    # DEMO-0106 INV-4. A finished run and a shot are checked in the step
    # above; here, a launch that fails, `stop`, Ctrl+C, SIGTERM and SIGHUP.
    ./demoreel record -n "${GATE_RUN}sound-fail" -o "$tmp/sound-fail.mp4" -d 2 \
        -- "$tmp/no-such-app" >/dev/null 2>&1 &
    leak_run=$!
    if wait "$leak_run"; then echo "a run of a missing app succeeded" >&2; exit 1; fi
    [ -z "$(run_sinks "$leak_run")" ] || {
        echo "a launch that failed left its sink loaded" >&2; exit 1; }
    for how in stop INT TERM HUP; do
        ./demoreel record -n "${GATE_RUN}sound-end" -o "$tmp/sound-end.mp4" -d 0 -s 640x480 \
            -- xclock >/dev/null 2>&1 &
        leak_run=$!
        wait_recording "${GATE_RUN}sound-end" "$leak_run"
        if [ "$how" = stop ]; then
            ./demoreel stop "${GATE_RUN}sound-end" >/dev/null
        else
            kill -"$how" "$leak_run"
        fi
        wait "$leak_run" || true  # how it exits is other steps' business
        [ -z "$(run_sinks "$leak_run")" ] || {
            echo "a run ended by $how left its sink loaded" >&2; exit 1; }
    done
    # SIGKILL runs no cleanup at all, so the sink stays until the next run
    # sweeps it. The killed run's display and recorder are ended by hand.
    ./demoreel record -n "${GATE_RUN}sound-kill" -o "$tmp/sound-killed.mp4" -d 0 -s 640x480 \
        -- xclock >/dev/null 2>&1 &
    leak_run=$!
    wait_recording "${GATE_RUN}sound-kill" "$leak_run"
    kill -KILL "$leak_run"
    wait "$leak_run" 2>/dev/null || true
    [ -n "$(run_sinks "$leak_run")" ] || {
        echo "a SIGKILLed run's sink was gone at once, so nothing tests the sweep" >&2
        exit 1; }
    pkill -f -- "-y $tmp/\.demoreel-part-" || true
    for xv in $(pgrep -u "$(id -u)" -x Xvfb); do
        if grep -q "demoreel-$(id -u)/${GATE_RUN}sound-kill" < <(tr '\0' ' ' <"/proc/$xv/cmdline" 2>/dev/null); then
            kill "$xv" || true
        fi
    done
    ./demoreel shot -o "$tmp/sound-sweep.png" -s 320x240 -- xclock \
        >/dev/null 2>"$(real_shot_err sweep)" || {
        echo "the shot after a killed run failed:" >&2; cat "$(real_shot_err sweep)" >&2; exit 1; }
    [ -z "$(run_sinks "$leak_run")" ] || {
        echo "the next run did not unload a SIGKILLed run's sink" >&2; exit 1; }
    echo "no exit leaves a sink behind, and the next run sweeps a killed run's"
fi

if sound_step "record --audio finds the sound server with no XDG_RUNTIME_DIR"; then
# needs recording sound
    # DEMO-0478. cron, and SSH without PAM, have no such variable.
    if [ -S "/run/user/$(id -u)/pulse/native" ]; then
        # shellcheck disable=SC2016  # the app's own shell expands it
        env -u XDG_RUNTIME_DIR -u PULSE_SERVER ./demoreel record --audio -n "${GATE_RUN}cron" \
            -o "$tmp/cron.mp4" -d 2 -s 320x240 -- \
            sh -c 'echo "${XDG_RUNTIME_DIR-unset}" >"$0"; exec xclock' "$tmp/cron.dir" \
            >/dev/null 2>"$tmp/cron.err" || {
            echo "--audio failed without XDG_RUNTIME_DIR:" >&2; cat "$tmp/cron.err" >&2; exit 1; }
        [ "$(cat "$tmp/cron.dir")" = "/run/user/$(id -u)" ] || {
            echo "the app was given XDG_RUNTIME_DIR=$(cat "$tmp/cron.dir")" >&2; exit 1; }
        echo "recorded, and the app was told where the sound server is"
    else
        skipped "no sound server socket in /run/user/$(id -u)"
    fi
fi

if sound_step "--audio keeps sound and picture in step"; then
# needs recording sound
    # DEMO-0106 INV-5. The app flashes its window white and beeps, four times.
    # On a busy machine its own beep comes up to 155 ms after its flash
    # (measured 2026-12-22), so it notes when each really happened: the flash
    # once the X server has drawn it, the beep as heard on the run's own
    # output. The video must keep the gap the app noted. The flashes are not a
    # whole number of frames apart, so they fall at different points of a
    # frame. They start 1 s after the state file says the run records: 2 s
    # after the app started could fall before a slow recorder's first frame
    # (DEMO-0366).
    cat >"$tmp/flash.py" <<'PY'
import array, json, math, os, struct, subprocess, sys, threading, time, tkinter
RATE, CHUNK = 48000, 480  # 10 ms of stereo 16-bit samples per write
player = subprocess.Popen(["pacat", "--raw", "--format=s16le", f"--rate={RATE}",
                           "--channels=2", "--latency-msec=10"], stdin=subprocess.PIPE)
listener = subprocess.Popen(["parec", "-d", os.environ["PULSE_SINK"] + ".monitor", "--raw",
                             "--format=s16le", f"--rate={RATE}", "--channels=1",
                             "--latency-msec=5"], stdout=subprocess.PIPE)
beep = b"".join(struct.pack("<hh", v, v) for v in (
    int(12000 * math.sin(2 * math.pi * 1000 * n / RATE)) for n in range(RATE * 3 // 10)))
silence = bytes(CHUNK * 4)
pending = []
noted = {"flashes": [], "beeps": []}

def note(kind, when):
    noted[kind].append(when)
    with open(sys.argv[2], "w") as out:
        json.dump(noted, out)

def feed():
    start, sent = time.monotonic(), 0
    while True:
        data = pending.pop(0) if pending else silence
        player.stdin.write(data)
        player.stdin.flush()
        sent += len(data) // 4
        time.sleep(max(0.0, start + sent / RATE - time.monotonic() - 0.02))

def listen():
    # A read can come late but never early, so the earliest gives the time of
    # the first sample, and the count of samples gives every other.
    heard, first, quiet = 0, math.inf, RATE
    while data := listener.stdout.read(CHUNK):
        first = min(first, time.time() - (heard + len(data) // 2) / RATE)
        for sample in array.array("h", data):
            if abs(sample) > 120:  # silencedetect's -40 dB, near enough
                if quiet > RATE // 10:
                    note("beeps", first + heard / RATE)
                quiet = 0
            else:
                quiet += 1
            heard += 1

threading.Thread(target=feed, daemon=True).start()
threading.Thread(target=listen, daemon=True).start()
root = tkinter.Tk()
root.title("flash")
root.configure(background="black")
root.geometry("640x480")
tkinter.Label(root, text="sound and picture in step", fg="grey", bg="black").pack()

def flash():
    root.configure(background="white")
    root.update()
    root.winfo_pointerxy()  # answered once the X server has drawn the white
    note("flashes", time.time())
    pending.extend(beep[i:i + CHUNK * 4] for i in range(0, len(beep), CHUNK * 4))
    root.after(300, lambda: root.configure(background="black"))
    if len(noted["flashes"]) < 4:
        root.after(1010, flash)

def when_recording():
    try:
        recording = '"recording": true' in open(sys.argv[1]).read()
    except OSError:
        recording = False
    root.after(1000, flash) if recording else root.after(50, when_recording)

when_recording()
root.mainloop()
PY
    ./demoreel record --audio -n "${GATE_RUN}sound-sync" -o "$tmp/sync.mp4" -d 6 -s 640x480 \
        -- python3 "$tmp/flash.py" "$statedir/${GATE_RUN}sound-sync.json" "$tmp/sync.json" >/dev/null
    python3 - "$tmp/sync.mp4" "$tmp/sync.json" <<'PY'
import json, re, statistics, subprocess, sys
video = sys.argv[1]
noted = json.load(open(sys.argv[2]))

def said(*args):
    return subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-i", video, *args,
                           "-f", "null", "-"], capture_output=True, text=True).stderr

flashes, when, white = [], None, False
for line in said("-map", "0:v", "-vf",
                 "signalstats,metadata=print:key=lavfi.signalstats.YAVG").splitlines():
    found = re.search(r"pts_time:([\d.]+)", line)
    if found:
        when = float(found[1])
    found = re.search(r"YAVG=([\d.]+)", line)
    if found:
        if float(found[1]) > 128 and not white:
            flashes.append(when)
        white = float(found[1]) > 128
beeps = [float(at) for at in re.findall(
    r"silence_end: ([\d.]+)", said("-map", "0:a", "-af", "silencedetect=n=-40dB:d=0.1"))][:4]
if not len(flashes) == len(beeps) == len(noted["flashes"]) == len(noted["beeps"]) == 4:
    sys.exit(f"four flashes and beeps were due: the video has {flashes} and {beeps}, "
             f"the app noted {noted}")
off = [(beep - flash - (true_beep - true_flash)) * 1000 for flash, beep, true_flash, true_beep
       in zip(flashes, beeps, noted["flashes"], noted["beeps"])]
late = ", ".join(f"{ms:.0f}" for ms in off)
print(f"the sound is {late} ms after the picture")
if abs(statistics.mean(off)) > 40:
    sys.exit(f"sound and picture are {abs(statistics.mean(off)):.0f} ms apart")
# Allow more than the measured Xvfb spread (4 to 47 ms) and a frame's rounding.
spread = max(off) - min(off)
if spread > 100:
    sys.exit(f"sound and picture offsets span {spread:.0f} ms (limit 100 ms)")
print(f"sound and picture offsets span {spread:.0f} ms (within 100 ms)")
PY
fi

step "a recording blank until its second half is refused"
# needs recording
# DEMO-0008. The end sample alone passed an app that drew only in the final
# moments, handing back a video mostly empty. The window goes away 1s after
# the state file says the run records, and comes back at 7s; with -d 8 the
# halfway look lands about 4s in, and the end about 8s in with the clock drawn
# again -- so only the halfway sample can fail this run. Counted from the
# fixture's own start, a slow window search or recorder moved both (DEMO-0366).
# 0.1.1 returns it with exit 0.
set +e
# shellcheck disable=SC2016  # $!, $p and $1 belong to the inner sh, not to us
late_out=$(./demoreel record -n "${GATE_RUN}main" -o "$tmp/late.mp4" -d 8 -s 640x480 \
    -- sh -c 'xclock & p=$!
        until grep -q "\"recording\": true" "$1" 2>/dev/null; do sleep 0.05; done
        sleep 1; kill $p; sleep 6; exec xclock' sh "$statedir/${GATE_RUN}main.json" \
    2>"$tmp/late.err")
late_status=$?
set -e
[ "$late_status" -ne 0 ] || { echo "a recording blank until its second half exited 0" >&2; exit 1; }
grep -q 'was blank halfway' "$tmp/late.err" || {
    echo "the run failed, but not on the halfway blank check:" >&2
    cat "$tmp/late.err" >&2
    exit 1
}
[ -z "$late_out" ] || { echo "a failed run printed '$late_out' on stdout" >&2; exit 1; }
echo "a recording blank at halfway fails there"

step "the blank check says when it could not look"
# needs recording
# DEMO-0033. A failed sample used to read as "not blank", which is the success
# path, so the guard passed everything the moment its own measurement broke.
# The realistic way it breaks is the run's environment losing the display's
# cookie, so that is the case exercised: a real, empty display, sampled once
# with the cookie and once without. The first must be blank; the second must
# raise rather than answer.
python3 - <<'SAMPLEPY'
import importlib.machinery, importlib.util, os

loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)

# The gate's prefix on the name puts it in the teardown's Xvfb sweep.
displaylog = demoreel.state_dir() / f"{os.environ['GATE_RUN']}sample.display.log"
proc, display, auth = demoreel.start_xvfb(320, 240, os.environ['GATE_RUN'] + "sample", displaylog)
try:
    env = dict(os.environ, DISPLAY=display, XAUTHORITY=str(auth))
    if demoreel.display_is_blank(env, display, 320, 240) is not True:
        raise SystemExit("an empty display did not measure as blank")
    try:
        demoreel.display_is_blank(dict(env, XAUTHORITY="/dev/null"),
                                  display, 320, 240)
    except demoreel.SampleError as exc:
        print(f"could not tell, and said why: {str(exc).splitlines()[0]}")
    else:
        raise SystemExit("a display it could not sample was given a verdict")
finally:
    proc.kill()
    proc.wait()
    auth.unlink(missing_ok=True)
    displaylog.unlink(missing_ok=True)
SAMPLEPY

step "a run whose file is in place says where it is, whatever comes after"
# needs recording
# DEMO-0387: saving the run's state at the very end failed with a traceback and
# no path, though the video was at -o. DEMO-0395: a stop while shot moved its
# picture to -o failed the run with the picture there. Each is a stand-in here:
# the state save fails, and the stop is sent as the picture is moved.
cat > "$tmp/placed.py" <<'PLACEDPY'
import importlib.machinery, importlib.util, os, signal, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
real_write, real_replace = d.write_state, d.os.replace
def write_state(statefile, entry):
    if entry.get("result") == "ok":
        raise OSError(28, "No space left on device")
    real_write(statefile, entry)
def replace(src, dst, *args, **kwargs):
    if str(dst).endswith("placed.png"):
        open(f"{dst}.stopped", "w").close()
        os.kill(os.getpid(), signal.SIGINT)
    real_replace(src, dst, *args, **kwargs)
d.write_state, d.os.replace = write_state, replace
sys.argv = ["demoreel", *sys.argv[1:]]
d.main()
PLACEDPY
rc=0
out=$(python3 "$tmp/placed.py" record -n "${GATE_RUN}main" -o "$tmp/placed.mp4" -d 2 \
          -s 640x480 -- xterm 2>"$tmp/placed.err") || rc=$?
[ "$rc" -eq 0 ] && [ "$out" = "$tmp/placed.mp4" ] && [ -s "$tmp/placed.mp4" ] || {
    echo "a recording whose last state save failed exited $rc and printed '$out':" >&2
    cat "$tmp/placed.err" >&2
    exit 1
}
grep -q "No space left" "$tmp/placed.err" || {
    echo "a recording whose last state save failed did not say why:" >&2
    cat "$tmp/placed.err" >&2
    exit 1
}
rc=0
out=$(XDG_RUNTIME_DIR="$aside_xdg" python3 "$tmp/placed.py" shot -o "$tmp/placed.png" \
          -s 640x480 -- xterm 2>"$tmp/placed-shot.err") || rc=$?
[ -e "$tmp/placed.png.stopped" ] || {
    echo "shot moved its picture some other way, so no stop was sent during the move" >&2; exit 1; }
[ "$rc" -eq 0 ] && [ "$out" = "$tmp/placed.png" ] && [ -s "$tmp/placed.png" ] || {
    echo "a shot stopped as its picture was moved exited $rc and printed '$out'," >&2
    echo "with the picture $( [ -e "$tmp/placed.png" ] && echo at || echo not at ) -o:" >&2
    cat "$tmp/placed-shot.err" >&2
    exit 1
}
echo "a run whose file is in place prints its path, after a failed state save or a stop"

step "scripted actions reach the app"
# needs recording
# The sharpest gap the gate had: a scripted click or keystroke that quietly
# stops landing still produces a valid-looking video of an app sitting there
# doing nothing. That is the same silent failure the blank check exists to
# catch, one level up, and no video inspection finds it.
#
# xterm runs a shell that reads one line and writes it to a file, so the app
# itself reports what arrived. wait, type and key are all exercised; move and
# click are not, because neither xclock nor xterm reports a click anywhere this
# script can read.
# The text carries both quote marks, an apostrophe and a double space, because
# `type` types the rest of its step exactly. Splitting it like a shell command
# dropped the quotes, collapsed the spaces and died on the apostrophe
# (DEMO-0101).
typed="it's \"quoted\" 'twice'  here, über"
# The shell also names the window holding the keyboard. xterm takes keys
# without focus, but a winit app takes none (DEMO-0206). Unfocused, X answers
# PointerRoot, which has no name.
# LC_ALL=C, as a cron job may have it: xdotool gets a UTF-8 locale all the same
# (DEMO-0551). The terminal has one too, or it could not take the letter in.
LC_ALL=C ./demoreel record -n "${GATE_RUN}main" -o "$tmp/actions.mp4" -d 12 -s 640x480 \
    -a 'wait 2' -a "type $typed" -a 'key Return' \
    -- env LC_ALL=C.UTF-8 xterm -u8 -e sh -c "read line; printf '%s' \"\$line\" > $tmp/typed.txt;
        xdotool getwindowfocus getwindowname > $tmp/focus.txt 2>/dev/null" >/dev/null
got=$(cat "$tmp/typed.txt" 2>/dev/null || true)
[ "$got" = "$typed" ] || {
    echo "the app received '$got', not '$typed' -- scripted actions did not land" >&2
    exit 1
}
[ -s "$tmp/focus.txt" ] || {
    echo "the app's window did not have the keyboard -- fill_frame no longer focuses it" >&2
    exit 1
}
echo "wait, type and key all reached the app, and its window had the keyboard"

step "the app gets an empty WAYLAND_DISPLAY, no WAYLAND_SOCKET and an x11 session"
# needs recording
# DEMO-0281. Empty, not unset: unset sends libwayland to the real desktop's
# wayland-0. Empty, not a made-up name: winit takes any name as Wayland and
# never falls back. And no WAYLAND_SOCKET, which libwayland reads first.
# DEMO-0283: XDG_SESSION_TYPE=wayland made Chromium pick Wayland and exit.
env WAYLAND_SOCKET=3 XDG_SESSION_TYPE=wayland ./demoreel record -n "${GATE_RUN}main" \
    -o "$tmp/wayland.mp4" -d 2 -s 640x480 -- sh -c \
    "printf '[%s][%s][%s]' \"\${WAYLAND_DISPLAY-unset}\" \
        \"\${WAYLAND_SOCKET-unset}\" \"\${XDG_SESSION_TYPE-unset}\" \
        > $tmp/wayland.txt; exec xterm" \
    >/dev/null
got=$(cat "$tmp/wayland.txt" 2>/dev/null || true)
[ "$got" = "[][unset][x11]" ] || {
    echo "the app got WAYLAND_DISPLAY, WAYLAND_SOCKET and XDG_SESSION_TYPE as $got, not [][unset][x11]" >&2
    exit 1
}
echo "the app got an empty WAYLAND_DISPLAY, no WAYLAND_SOCKET and an x11 session"

step "the app gets a private session D-Bus and no system D-Bus, unless --desktop-bus"
# needs recording
# DEMO-0371. A KDE file dialog listed the user's real drives in a recording:
# it read them from UDisks on the system bus, and a GTK app reaches them
# through the desktop's session services. Stand-in addresses for the
# caller's buses make the check the same where no desktop runs.
bus_app="a=\${DBUS_SESSION_BUS_ADDRESS-unset}; p=\${a#unix:path=}; p=\${p%%,*}
    [ -S \"\$p\" ] && live=live || live=dead
    printf '%s\n%s\n%s\n%s\n' \"\$a\" \"\$p\" \"\$live\" \"\${DBUS_SYSTEM_BUS_ADDRESS-unset}\" \
        > \"\$BUS_OUT\"; exec xterm"
caller_session="unix:path=$tmp/caller-session.bus"
caller_system="unix:path=$tmp/caller-system.bus"
env DBUS_SESSION_BUS_ADDRESS="$caller_session" DBUS_SYSTEM_BUS_ADDRESS="$caller_system" \
    BUS_OUT="$tmp/bus.txt" ./demoreel record -n "${GATE_RUN}main" -o "$tmp/bus.mp4" \
    -d 2 -s 640x480 -- sh -c "$bus_app" >/dev/null
{ read -r got_session; read -r got_socket; read -r got_live; read -r got_system; } \
    < "$tmp/bus.txt" || true
case $got_session in
    unix:path=/*) ;;
    *) echo "the app's session bus was '$got_session', not a private unix:path= address" >&2
       exit 1 ;;
esac
[ "$got_session" != "$caller_session" ] && [ "$got_live" = live ] || {
    echo "the app's session bus was '$got_session' ($got_live), not a private one of its own" >&2
    exit 1
}
[ ! -e "$got_socket" ] || {
    echo "the private session bus $got_socket outlived the run" >&2
    exit 1
}
case $got_system in
    "$caller_system"|*system_bus_socket*)
        echo "the app could reach the system bus: DBUS_SYSTEM_BUS_ADDRESS was '$got_system'" >&2
        exit 1 ;;
    unix:path=/*) ;;
    *) echo "the app's system bus was '$got_system', expected a unix:path= address" >&2
       exit 1 ;;
esac
[ ! -e "${got_system#unix:path=}" ] || {
    echo "the app's system bus address $got_system leads somewhere" >&2
    exit 1
}
env DBUS_SESSION_BUS_ADDRESS="$caller_session" DBUS_SYSTEM_BUS_ADDRESS="$caller_system" \
    BUS_OUT="$tmp/bus.txt" ./demoreel record -n "${GATE_RUN}main" -o "$tmp/bus.mp4" \
    -d 2 -s 640x480 --desktop-bus -- sh -c "$bus_app" >/dev/null
{ read -r got_session; read -r _; read -r _; read -r got_system; } < "$tmp/bus.txt" || true
[ "$got_session" = "$caller_session" ] && [ "$got_system" = "$caller_system" ] || {
    echo "--desktop-bus gave the app '$got_session' and '$got_system', not the caller's buses" >&2
    exit 1
}
echo "the app had a private session bus, ended with the run, and no system bus; --desktop-bus gave both back"

step "a long XDG_RUNTIME_DIR still gets the app a private session D-Bus"
# DEMO-0477. The bus's socket was always in the state directory, and dbus-daemon
# refuses a path past 99 bytes, so every record and shot failed at the start.
long="$tmp/$(printf 'r%.0s' {1..90})"
mkdir -m 700 "$long"
XDG_RUNTIME_DIR="$long" ./demoreel shot -o "$tmp/longbus.png" -s 320x240 -- \
    sh -c "echo \"\$DBUS_SESSION_BUS_ADDRESS\" >'$tmp/longbus.addr'; exec xclock" >/dev/null 2>"$tmp/longbus.err" || {
    echo "a shot failed under a long XDG_RUNTIME_DIR:" >&2; cat "$tmp/longbus.err" >&2; exit 1; }
sock=$(sed 's/^unix:path=//; s/,.*//' "$tmp/longbus.addr")
[ -n "$sock" ] && [ ! -e "$(dirname "$sock")" ] || {
    echo "the bus's own folder was left behind: '$sock'" >&2; exit 1; }
echo "the bus was at $sock, and its folder went with the run"

step "--cursor draws an arrow over an app that sets no pointer"
# DEMO-0480. A display's root window starts with X's bare cross, and a widget
# that sets no pointer shows the root's. An arrow's hot spot is its tip, so it
# draws nothing up and left of the pointer; the cross is centred there. One
# picture, of the corner the clock's face leaves blank: its hands move between
# two. No theme of the desktop's, whose arrow may be any size or colour.
mkdir -p "$tmp/notheme"
XCURSOR_PATH="$tmp/notheme" ./demoreel shot --cursor -a 'move 20 20' \
    -o "$tmp/arrow.png" -s 320x240 -- xclock >/dev/null
ffmpeg -v error -y -i "$tmp/arrow.png" -f rawvideo -pix_fmt gray "$tmp/arrow.raw"
python3 - "$tmp/arrow.raw" <<'ARROWPY'
import sys
seen = open(sys.argv[1], "rb").read()
# From 3, past the window's own edge, to where the face begins.
drawn = [(x, y) for y in range(3, 42) for x in range(3, 45) if seen[y * 320 + x] < 128]
before = [p for p in drawn if p[0] < 17 or p[1] < 17]
if len(drawn) < 20:
    sys.exit(f"the pointer was not drawn: {len(drawn)} dark pixels in the corner")
if before:
    sys.exit(f"the pointer is not an arrow: {len(before)} of its {len(drawn)} pixels are before its tip")
print(f"an arrow of {len(drawn)} pixels, none before its tip")
ARROWPY

step "--steps reaches the app and keeps typed text off the command line"
# needs recording
# DEMO-0025. -a puts typed text in demoreel's own command line, which any
# local user can read for the whole run. --steps reads the same steps from a
# file or stdin, so the text should arrive and never be in the process list.
# The comment and the blank line are skipped, as in an edit script.
secret="steps-canary-$$"
printf 'wait 2\n# a comment\n\ntype %s\nkey Return\n' "$secret" |
    ./demoreel record -n "${GATE_RUN}main" -o "$tmp/steps.mp4" -d 8 -s 640x480 --steps - \
    -- xterm -e sh -c "read line; printf '%s' \"\$line\" > $tmp/steps.txt" \
    >/dev/null &
pid=$!
# Read the command line for as long as the run lasts, not once at a guess:
# the app exits after Return, which ends the run, and how soon that is
# depends on the machine.
args=""
while kill -0 "$pid" 2>/dev/null; do
    args+=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
    sleep 0.2
done
wait "$pid"
[ -n "$args" ] || { echo "could not read demoreel's command line" >&2; exit 1; }
case $args in *"$secret"*)
    echo "the typed text is in demoreel's command line: $args" >&2; exit 1 ;;
esac
got=$(cat "$tmp/steps.txt" 2>/dev/null || true)
[ "$got" = "$secret" ] || {
    echo "the app received '$got', not '$secret' -- --steps did not land" >&2
    exit 1
}
echo "--steps typed its text, and the text was not in the process list"

step "--steps reads a bounded file"
# needs recording
# DEMO-0476. The file or standard input was read whole, so /dev/zero took
# memory until it ran out.
for from in /dev/zero -; do
    rc=0
    ( ulimit -v 2000000; timeout --foreground 30 ./demoreel record -n "${GATE_RUN}zero" \
        -o "$tmp/zero.mp4" --steps "$from" -- xclock ) \
        < <(head -c 3000000 /dev/zero) >/dev/null 2>"$tmp/zero.err" || rc=$?
    [ "$rc" = 1 ] && grep -q "could not read the steps file $from: File too large" "$tmp/zero.err" || {
        echo "--steps $from ended with exit $rc, not a refusal of its size:" >&2
        tail -3 "$tmp/zero.err" >&2; exit 1; }
done
echo "an endless file and 3 MB on standard input were refused"

rc=0
./demoreel record -n "${GATE_RUN}closed" --steps - -o "$tmp/closed.mp4" -- xclock <&- > /dev/null 2>"$tmp/closed.err" || rc=$?
if [ "$rc" != 1 ] || ! grep -qF 'could not read the steps file -' "$tmp/closed.err"; then
    echo "--steps - with stdin closed exited $rc: $(cat "$tmp/closed.err")" >&2
    exit 1
fi

python3 - "$tmp" <<'STEPSLINESPY'
import runpy, sys
from pathlib import Path
d = runpy.run_path("demoreel")
steps = Path(sys.argv[1], "lines.steps")
text = "one\u2028two\x85three\ffour"
steps.write_bytes(f"# a comment\r\n\r\ntype {text}\r\nkey Return\n".encode())
got = d["read_steps"](str(steps))
assert got == [f"type {text}", "key Return"], f"--steps split or changed typed text: {got!r}"
STEPSLINESPY

step "a window title that is not UTF-8 does not end the run"
# needs recording
# DEMO-0094. xdotool prints a title as its bytes, and a Latin-1 WM_NAME failed
# to decode as text, which ended the run in a traceback (measured: getwindowname
# printed 0xE9). The title decides only "named or not", so it need not decode.
python3 - <<'TITLEPY'
import importlib.machinery, importlib.util, os, subprocess, time
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
log = d.state_dir() / f"{os.environ['GATE_RUN']}title.display.log"
proc, display, auth = d.start_xvfb(320, 240, os.environ['GATE_RUN'] + "title", log)
env = dict(os.environ, DISPLAY=display, XAUTHORITY=str(auth))
app = subprocess.Popen(["xclock", "-title", "plain"], env=env, stderr=subprocess.DEVNULL)
try:
    window = d.poll(lambda: d.named_windows(env), 15)
    assert window, "the fixture's window never appeared"
    subprocess.run([b"xdotool", b"set_window", b"--name", b"caf\xe9", window[0].encode()],
                   env=env, check=True)
    raw = subprocess.run(["xdotool", "getwindowname", window[0]], env=env,
                         capture_output=True, check=True).stdout
    assert b"\xe9" in raw, f"the fixture did not set a Latin-1 title: {raw!r}"
    try:
        found = d.named_windows(env)
    except UnicodeDecodeError as exc:
        raise SystemExit(f"a Latin-1 title ended the run: {exc}") from None
    assert found == window, (found, window)
finally:
    app.kill()
    app.wait()
    proc.kill()
    proc.wait()
    auth.unlink(missing_ok=True)
    log.unlink(missing_ok=True)
print("a window with a Latin-1 title is found")
TITLEPY

step "an app that forks and exits 0 is waited for, and one that just exits is not"
# needs recording
# DEMO-0351. Kate 23.08 (Ubuntu 24.04) forks: its first process exits 0 and a
# child in the same group draws the window. That is not a hand-over to another
# desktop, so the run waits for the window as it would for the app itself.
shot_aside -s 320x240 -o "$tmp/forked.png" -- sh -c 'sleep 0.5; xclock & exit 0' \
    >/dev/null 2>"$tmp/forked.err" || {
    echo "an app that forked and exited 0 was not waited for:" >&2
    cat "$tmp/forked.err" >&2; exit 1; }
[ -s "$tmp/forked.png" ] || { echo "the forked app's picture was not written" >&2; exit 1; }
# The control: an app that exits 0 and leaves nothing is still told so at once.
started=$SECONDS
if shot_aside -s 320x240 -o "$tmp/gone.png" -- true >/dev/null 2>"$tmp/gone.err"; then
    echo "an app that exited at once made a picture" >&2; exit 1
fi
grep -q 'the app exited immediately (status 0)' "$tmp/gone.err" \
    && [ $((SECONDS - started)) -lt 8 ] || {
    echo "an app that exited at once was not told so promptly:" >&2
    cat "$tmp/gone.err" >&2; exit 1; }
# Its recording lasts as long as asked, and ends when its window goes, though a
# helper it started lives on.
while read -r name least most seconds app; do
    ./demoreel record -n "${GATE_RUN}main" -o "$tmp/fork-$name.mp4" -d "$seconds" -s 640x480 \
        -- sh -c "$app" >/dev/null 2>"$tmp/forked.err" || {
        echo "a forked app ($name) was not recorded:" >&2; cat "$tmp/forked.err" >&2; exit 1; }
    ran=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$tmp/fork-$name.mp4")
    awk -v ran="$ran" -v least="$least" -v most="$most" 'BEGIN { exit !(ran >= least && ran <= most) }' || {
        echo "a forked app ($name) was recorded for $ran s, not $least to $most:" >&2
        cat "$tmp/forked.err" >&2; exit 1; }
done <<'FORKED'
stays 2.5 3.5 3 sleep 0.5; xclock & exit 0
leaves 0.5 16 20 (timeout 3 xclock; sleep 60) & exit 0
FORKED
echo "a forked app was waited for and recorded, and an app that left nothing was told so"

step "a run's end survives a full disk, a big take and a second Ctrl+C"
python3 - "$tmp" <<'ENDPY'
import os, pathlib, signal, subprocess, sys, types
import importlib.machinery, importlib.util
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
# A log whose last words do not fit must not end the teardown part way.
full = open("/dev/full", "wb")
full.write(b"x")
d.close_log(full)
proc = subprocess.Popen(["sh", "-c", "head -c 1000000 /dev/zero"], stdout=subprocess.PIPE)
copied = d.CopiedLog(proc, open("/dev/full", "wb"))
assert proc.wait(timeout=20) == 0
copied.close()
# The recorder writes the whole file again to finish it, so a big one gets longer.
part = pathlib.Path(sys.argv[1], "big.part")
with open(part, "wb") as big:
    big.truncate(100 * d.SLOWEST_COPY)
waits = []
recorder = types.SimpleNamespace(args=["wf-recorder"], poll=lambda: None, send_signal=lambda _: None,
                                 wait=lambda timeout: waits.append(timeout))
d.stop_recorder(recorder, part)
part.unlink()
assert waits == [115], waits
d.stop_recorder(recorder, part)
assert waits == [115, 15], waits
# A terminal's Ctrl+C goes to the whole group. What reads a finished take back
# must not be in it.
groups = []
real = subprocess.run
def spy(argv, **kwargs):
    groups.append((argv[0], bool(kwargs.get("start_new_session"))))
    return real(["false"], capture_output=True, timeout=5)
d.subprocess.run = spy
d.stream_length(part, "v:0")
d.video_error(part)
d.subprocess.run = real
assert len(groups) >= 2 and all(own for _, own in groups), groups
# Python 3.14 colours help on a terminal, and demoreel shows the codes as text.
assert d.build_parser().color is False
print("a full disk, a big take and Ctrl+C each leave the run's end whole")
ENDPY

step "a long type step is given time for its pace, and its text stays off the process list"
# DEMO-0094. A type step was allowed 50 ms a character and typed at 60, so text
# over about 1000 characters ended the run with "stopped answering" while it was
# typing happily (measured: 1100 characters, 65 s). Read from the call itself.
# DEMO-0018: the text reaches xdotool on stdin, never in its arguments, which
# any local user can read while it types (DEMO-0380).
python3 - <<'TYPEPY'
import importlib.machinery, importlib.util, subprocess, types
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
calls = []
def spy(argv, **kwargs):
    calls.append((argv, kwargs["timeout"], kwargs.get("input")))
    # Bytes, as the real call returns: xdotool's output is decoded by the caller.
    return types.SimpleNamespace(returncode=0, stderr=b"", stdout=b"")
d.subprocess = types.SimpleNamespace(run=spy, TimeoutExpired=subprocess.TimeoutExpired)
d.run_action("type " + "x" * 5000, {})
if b"".join(given for _, _, given in calls) != b"x" * 5000:
    raise SystemExit("the type step did not send all 5000 characters on stdin")
for argv, timeout, given in calls:
    if any("xxxx" in str(arg) for arg in argv) or argv[-2:] != ["--file", "-"]:
        raise SystemExit(f"the typed text is not on stdin alone: argv {[str(arg)[:12] for arg in argv]}")
    delay = int(argv[argv.index("--delay") + 1]) / 1000
    if timeout < len(given) * delay:
        raise SystemExit(f"{len(given)} characters at {delay}s each are allowed only {timeout}s")
calls.clear()
def stopping(argv, **kwargs):
    d._stop.set()
    return spy(argv, **kwargs)
d.subprocess.run = stopping
d.run_action("type " + "x" * 500, {})
sent = [len(given) for _, _, given in calls]
if len(sent) != 1 or not 0 < sent[0] * delay <= 0.5:
    raise SystemExit(f"stop during typing let {sent} characters through at {delay}s each")
print("all 5000 characters reach stdin at their pace, and a stop cuts typing short")
TYPEPY

step "a window titled only by _NET_WM_NAME is found"
# needs recording
# DEMO-0043. The window search read only the old WM_NAME, so an app setting
# nothing but _NET_WM_NAME -- vkcube is one -- was never found: every run
# waited out the startup timeout and recorded the window unresized. This
# builds such a window without needing Vulkan: an xterm with an empty title,
# whose own shell then sets _NET_WM_NAME. 0.1.1 says "no window appeared".
# A run that missed the window also waits out --startup-timeout, so the time
# says so too, whatever the message's words.
netwm_started=$SECONDS
# shellcheck disable=SC2016  # $WINDOWID belongs to xterm's shell, not to us
./demoreel record -n "${GATE_RUN}main" -o "$tmp/netwm.mp4" -d 2 -s 640x480 --startup-timeout 12 \
    -- xterm -T '' -e sh -c \
    'xprop -id "$WINDOWID" -f _NET_WM_NAME 8u -set _NET_WM_NAME gatewin; sleep 30' \
    >/dev/null 2>"$tmp/netwm.err"
netwm_took=$((SECONDS - netwm_started))
if grep -q 'no window appeared' "$tmp/netwm.err"; then
    echo "a window titled only by _NET_WM_NAME was not found" >&2
    exit 1
fi
[ "$netwm_took" -lt 12 ] || {
    echo "a -d 2 run took ${netwm_took}s, so it waited out --startup-timeout 12 for the window:" >&2
    cat "$tmp/netwm.err" >&2; exit 1; }
echo "found the window by its _NET_WM_NAME title"
if grep -q 'resized its window' "$tmp/netwm.err"; then
    echo "a window that kept its size was reported as resized" >&2
    exit 1
fi

step "an app that resizes itself after demoreel sizes it is warned about"
# needs recording
# DEMO-0099. The window is sized once, before recording; an app that then
# picks its own size records cropped or off to one side, the picture is not
# flat, and every check passed. This xterm keeps shrinking itself, as Vestige
# did. 0.2.1 records it without a word.
# shellcheck disable=SC2016  # $WINDOWID belongs to xterm's shell, not to us
./demoreel record -n "${GATE_RUN}main" -o "$tmp/resized.mp4" -d 2 -s 640x480 -- xterm -e sh -c \
    'while :; do sleep 0.3; xdotool windowsize "$WINDOWID" 300 200; done' \
    >/dev/null 2>"$tmp/resized.err"
if ! grep -q 'resized its window to 300x200' "$tmp/resized.err"; then
    echo "a window that resized itself was not reported:" >&2
    cat "$tmp/resized.err" >&2
    exit 1
fi
echo "the self-resized window was reported, with the size to record at"

step "an app that resizes itself once is put back to the frame size"
# needs recording
# DEMO-0121. Seen at halfway, the size is put back once while recording. This
# xterm shrinks itself once and then keeps the size it is given, as Vestige
# did, so the run says it was put back and gives no warning at the end. The
# xterm above, which keeps shrinking itself, still gets the warning. It
# shrinks 1 s after the state file says the run records, so demoreel has sized
# it first however slow the start was (DEMO-0366).
# shellcheck disable=SC2016  # $WINDOWID and $1 belong to xterm's shell, not to us
./demoreel record -n "${GATE_RUN}main" -o "$tmp/putback.mp4" -d 4 -s 640x480 -- xterm -e sh -c \
    'until grep -q "\"recording\": true" "$1" 2>/dev/null; do sleep 0.05; done
     sleep 1; xdotool windowsize "$WINDOWID" 300 200; exec sleep 60' \
    sh "$statedir/${GATE_RUN}main.json" >/dev/null 2>"$tmp/putback.err"
if ! grep -q 'demoreel put it back to fill the 640x480 frame' "$tmp/putback.err" \
   || grep -q 'resized its window to' "$tmp/putback.err"; then
    echo "a window that resized itself once was not put back:" >&2
    cat "$tmp/putback.err" >&2
    exit 1
fi
echo "the window was put back to the frame size, and nothing more was said"

step "the stutter measure tells a stuttering video from a smooth one"
# DEMO-0109. On --gpu a busy 3D app records as runs of repeated frames, and
# changed_share is what notices. Two made-up videos pin it without a card: a
# moving pattern made at 3 frames a second and stored at 30, and the same
# pattern at a full 30. The note's own threshold decides both, so this checks
# the measure and the line together rather than restating either. testsrc2,
# not testsrc: testsrc's smooth movement is a faint gradient, which the test
# notices only as it adds up (DEMO-0134), and scores 39% where testsrc2's
# shapes with edges score 100%.
ffmpeg -v error -f lavfi -i testsrc2=size=320x240:rate=3 -t 12 -r 30 \
    -c:v libx264 -pix_fmt yuv420p -y "$tmp/stutter.mp4"
ffmpeg -v error -f lavfi -i testsrc2=size=320x240:rate=30 -t 12 \
    -c:v libx264 -pix_fmt yuv420p -y "$tmp/smooth.mp4"
python3 - "$tmp/stutter.mp4" "$tmp/smooth.mp4" <<'CHANGEDPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
stutter = demoreel.changed_share(sys.argv[1], 30)
smooth = demoreel.changed_share(sys.argv[2], 30)
print(f"stuttering video {stutter}, smooth video {smooth}, "
      f"note below {demoreel.CHANGED_NOTE_BELOW}")
if stutter is None or smooth is None:
    sys.exit("the measure could not read one of the videos")
if not stutter < demoreel.CHANGED_NOTE_BELOW <= smooth:
    sys.exit("the measure does not separate a stuttering video from a smooth one")
CHANGEDPY
echo "the stutter measure separates the two"
# DEMO-0541. A terminal's Ctrl+C goes to the whole group, and must not cost the
# note: each stand-in sends one there before it does its work. dash takes no
# `--` after `kill -INT`, only after `-s INT`.
mkdir -p "$tmp/changedint"
for t in ffmpeg ffprobe; do
    # shellcheck disable=SC2016  # written into a script, which expands it
    printf '#!/bin/sh\nkill -s INT -- "-$GROUP"\nsleep 0.2\nexec %s "$@"\n' "$(command -v "$t")" \
        >"$tmp/changedint/$t"
    chmod +x "$tmp/changedint/$t"
done
PATH="$tmp/changedint:$PATH" setsid --wait python3 - "$tmp/stutter.mp4" <<'CHANGEDINTPY'
import importlib.machinery, importlib.util, os, signal, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
sent = []
signal.signal(signal.SIGINT, lambda *_: sent.append(1))
os.environ["GROUP"] = str(os.getpgrp())
share = demoreel.changed_share(sys.argv[1], 30)
if share is None or len(sent) != 2:
    sys.exit(f"a Ctrl+C ended the measure: it gave {share}, after {len(sent)} of 2")
CHANGEDINTPY
echo "a Ctrl+C does not end the measure"

# end step
# setup gpu
# The busiest card's load in percent, where the driver reports one (amdgpu
# does). Nothing where none does.
gpu_load() {
    cat /sys/class/drm/card*/device/gpu_busy_percent 2>/dev/null | sort -n | tail -n 1 || true
}
# True while another program keeps the card near full load. Asked when no run of
# ours is on it, over a second, since the figure jumps about.
gpu_card_busy() {
    local load
    for _ in 1 2 3 4 5; do
        load=$(gpu_load)
        [ "${load:-0}" -lt 90 ] || return 0
        sleep 0.2
    done
    return 1
}
# True when the run that wrote this file ended on the private display or its
# recorder not answering in time, and the card is busy, which can cause that.
gpu_stalled() {  # ERRFILE
    grep -qE 'stopped answering|Alt could not be set|GPU display did not (start|lock)|wf-recorder could not start' "$1" \
        && gpu_card_busy
}
# DEMO-0496. Run a command that records on --gpu, its messages into ERRFILE, and
# hand back its exit status. A run that stalled on a busy card is made again, up
# to three in all; on a free card it fails at once, and so does a command with
# no --gpu among its arguments. gpu_elapsed is the last try's seconds.
gpu_run() {  # ERRFILE COMMAND...
    local err=$1 try status started; shift
    for try in 1 2 3; do
        status=0; started=$SECONDS
        "$@" >/dev/null 2>"$err" || status=$?
        gpu_elapsed=$((SECONDS - started))
        case " $* " in *" --gpu "*) ;; *) return "$status" ;; esac
        if [ "$status" = 0 ] || [ "$try" = 3 ] || ! gpu_stalled "$err"; then
            return "$status"
        fi
        echo "try $try of 3: the display did not answer in time, and the card is busy elsewhere"
    done
}
# end setup

step "a --gpu run that stalls is made again only while the card is busy"
# needs gpu
# Stand-ins for the card's load and for demoreel, so this needs no card.
python3 - "$tmp" <<'GPUREPORTPY'
import os, runpy, sys
from pathlib import Path
from unittest.mock import patch
top = Path(sys.argv[1])
bindir = top / "gpu-report"
bindir.mkdir()
for name, source in {
    "cage": (f"#!{sys.executable}\nimport os, stat, sys\n"
             "assert stat.S_ISFIFO(os.fstat(1).st_mode), 'cage stdout is not the report pipe'\n"
             "os.execvpe(sys.argv[2], sys.argv[2:], dict(os.environ, WAYLAND_DISPLAY='wayland-test'))\n"),
    "wlr-randr": "#!/bin/sh\necho resize\n",
    "Xwayland": (f"#!{sys.executable}\nimport os, sys\n"
                 "fd = int(sys.argv[sys.argv.index('-displayfd') + 1])\n"
                 "assert fd >= 10, fd\n"
                 "print('Xwayland noise', flush=True)\n"
                 "os.write(fd, b'42\\n')\n"),
}.items():
    (bindir / name).write_text(source)
    (bindir / name).chmod(0o755)
start = runpy.run_path("demoreel")["start_gpu_display"]
log = top / "gpu-report.log"
fds = [os.open(os.devnull, os.O_RDONLY) for _ in range(10)]
try:
    with patch.dict(os.environ, PATH=f"{bindir}:{os.environ['PATH']}"), patch.dict(
            start.__globals__, new_auth_file=lambda _: "", lock_display=lambda *a, **kw: None):
        try:
            proc, display, _, wayland = start(320, 240, top / "gpu", log)
        except SystemExit as exc:
            raise AssertionError(f"GPU startup with high descriptors: {log.read_text()}") from exc
        assert proc.wait(timeout=10) == 0, log.read_text()
        assert (display, wayland) == (":42", "wayland-test"), (display, wayland, log.read_text())
finally:
    for fd in fds:
        os.close(fd)
GPUREPORTPY
gpu_tries() {  # LOAD GOOD_TRY MESSAGE [FLAG]: prints the exit status and the tries made
    (
        card=$1 good=$2 message=$3; shift 3
        gpu_load() { echo "$card"; }
        : >"$tmp/gputries"
        # shellcheck disable=SC2317,SC2329  # gpu_run calls it by name
        stand_in() {
            echo x >>"$tmp/gputries"
            [ "$(wc -l <"$tmp/gputries")" -lt "$good" ] || return 0
            echo "$message" >&2; return 7
        }
        status=0
        gpu_run "$tmp/gputries.err" stand_in "$@" >/dev/null || status=$?
        echo "$status after $(wc -l <"$tmp/gputries")"
    )
}
gpu_hung="demoreel: the private display :5 stopped answering: \`xdotool search\` did not return within 10s."
while IFS='|' read -r want load good message flag; do
    got=$(gpu_tries "$load" "$good" "$message" ${flag:+"$flag"})
    [ "$got" = "$want" ] || {
        echo "card at '$load'%, good on try $good, '$message' $flag: got $got, not $want" >&2; exit 1; }
done <<TRIES
0 after 2|99|2|$gpu_hung|--gpu
7 after 3|99|9|$gpu_hung|--gpu
7 after 1|20|2|$gpu_hung|--gpu
7 after 1||2|$gpu_hung|--gpu
7 after 1|99|2|demoreel: the app exited with status 3|--gpu
7 after 1|99|2|$gpu_hung|
TRIES
# The words gpu_stalled looks for are in a message a run ends on, and it finds them.
for words in 'stopped answering' 'GPU display did not start' 'GPU display did not lock' 'wf-recorder could not start'; do
    grep -qE "die\\(tr\\(\"[^\"]*$words" demoreel || {
        echo "demoreel no longer ends on '$words', which gpu_stalled looks for" >&2; exit 1; }
    echo "demoreel: $words" >"$tmp/gpustalled.err"
    # shellcheck disable=SC2317,SC2329  # gpu_stalled calls it by name
    (gpu_card_busy() { :; }; gpu_stalled "$tmp/gpustalled.err") || {
        echo "gpu_stalled does not know '$words'" >&2; exit 1; }
done
echo "again on a busy card, at most 3 times; once on a free card, on another failure and without --gpu"

step "the --gpu checks read the frame on screen at one frame a second"
ffmpeg -nostdin -v error -f lavfi -i testsrc2=s=64x48:r=1:d=4 \
    -vf 'drawbox=color=black:t=fill:enable=lt(n\,3)' -c:v libx264 -threads 1 -y "$tmp/slow.mp4"
python3 - "$tmp/slow.mp4" <<'SLOWPY'
import importlib.machinery, importlib.util, sys, types
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
video = Path(sys.argv[1])
checks = d.Checks()
# At 3.6 no later frame starts, and the one on screen is the last.
checks.sampled = [("halfway", 3.6), ("at the end", None)]
args = types.SimpleNamespace(gpu=True, framerate=1)
fault = d.video_fault(args, video, video, None, 64, 48, checks)
assert fault is None, fault(video.name)
print("one fps: the last frame alone is drawn and passes, on screen halfway or at the end")
SLOWPY

step "the --gpu backend records an app that needs the card"
# needs recording gpu
# DEMO-0006. Xvfb has no DRI, so a GPU app records black on it whatever flags it
# is given; --gpu puts a real Xwayland on a headless cage compositor instead.
# The gate had never recorded on that backend at all, so a regression there
# reached a user before any check saw it, and the only cover was recording
# vkcube by hand and looking at the frame.
#
# It runs where the machine can reach a card and skips where it cannot: an
# ordinary GitHub runner has neither cage nor wf-recorder installed and no render
# node to open. A skip prints why. It is not a pass, and it is not a licence to
# change this path without recording on it.
# setup card
gpu_missing=()
gpu_ready=0
for prog in cage Xwayland wlr-randr wf-recorder vkcube; do
    command -v "$prog" >/dev/null || gpu_missing+=("$prog")
done
if [ ${#gpu_missing[@]} -gt 0 ]; then
    skipped "this machine has no ${gpu_missing[*]}"
elif ! compgen -G '/dev/dri/renderD*' >/dev/null; then
    skipped "no render node under /dev/dri, so there is no card to reach"
# DEMO-0171. The programs can all be there and still not record: wf-recorder
# loads its own libavcodec, which may lack libx264 when ffmpeg's has it. check
# decides that, and its exit status speaks only for the default backend.
elif ./demoreel check >/dev/null 2>"$tmp/gpu-check.err"
     grep -q -- '--gpu: NOT READY' "$tmp/gpu-check.err"; then
    skipped "demoreel check says --gpu is not ready:"
    cat "$tmp/gpu-check.err"
else
    gpu_ready=1
fi
# end setup
if [ "$gpu_ready" = 1 ]; then
    # The words looked for below are the note's own.
    grep -qE 'note\(tr\("[^"]*frames in the middle' demoreel || {
        echo "demoreel's stutter note no longer says 'frames in the middle'" >&2; exit 1; }
    # vkcube moves every frame and is light, so its video must not draw the
    # stutter note (DEMO-0109). A note here means the measure calls a smooth
    # video stuttering, and would cry wolf on every --gpu run. Another program's
    # burst of work can stutter vkcube for real, and the note is then right, so a
    # note is recorded again: a wrong measure draws it every time (DEMO-0494).
    for gpu_try in 1 2 3; do
        # The load just before the run. Unknown reads as 0.
        gpu_busy=$(gpu_load)
        gpu_run "$tmp/gpu.err" \
            ./demoreel record --gpu -n "${GATE_RUN}gpu" -o "$tmp/gpu.mp4" -d 3 -s 640x480 \
            -- vkcube || { cat "$tmp/gpu.err" >&2; exit 1; }
        grep -q "frames in the middle" "$tmp/gpu.err" || break
        # A card kept near full load stutters vkcube each time (DEMO-0366).
        if [ "${gpu_busy:-0}" -ge 90 ]; then
            skipped "the card was ${gpu_busy}% busy, so a stutter note on vkcube proves nothing"
            break
        fi
        echo "try $gpu_try of 3: a smooth vkcube recording drew the stutter note"
        [ "$gpu_try" -lt 3 ] || {
            cat "$tmp/gpu.err" >&2
            echo "a smooth vkcube recording drew the stutter note 3 times" >&2; exit 1; }
    done
    [ -s "$tmp/gpu.mp4" ] || {
        echo "no video written on the --gpu backend" >&2; exit 1; }
    # A shaded cube is not one colour; a display with nothing on it is. This is
    # the check the backend exists for -- an Xvfb recording of vkcube is a valid
    # file, exit 0 and a black picture.
    assert_frame_drawn "$tmp/gpu.mp4" 30 "vkcube never reached the frame on --gpu"
    # And the run has to have FOUND the window rather than waited out the
    # startup timeout, which is what DEMO-0043 did on this exact app: the
    # recording succeeded, took 24 seconds instead of 4, and framed the window
    # at its own size. Measured after that fix, a -d 3 run of vkcube takes about
    # 4 seconds; the bound separates that from a 20 second timeout without
    # pinning the setup cost. A card busy elsewhere takes as long (DEMO-0496).
    if [ "$gpu_elapsed" -lt 12 ]; then
        echo "vkcube is in the frame, and the window was found in ${gpu_elapsed}s"
    elif [ "${gpu_busy:-0}" -ge 90 ] || gpu_card_busy; then
        skipped "the card is busy elsewhere, so a -d 3 --gpu run taking ${gpu_elapsed}s proves nothing"
    else
        echo "a -d 3 --gpu run took ${gpu_elapsed}s, which is startup-timeout" >&2
        echo "shaped: the window search is probably not finding vkcube." >&2
        exit 1
    fi
    # DEMO-0111. record --gpu records the compositor's picture, which never has
    # the pointer in it, so --cursor must be refused rather than ignored.
    if ./demoreel record --gpu --cursor -n "${GATE_RUN}gpu" -o "$tmp/gpucur.mp4" -d 1 \
            -- vkcube >/dev/null 2>"$tmp/gpucur.err"; then
        echo "record --gpu --cursor recorded instead of refusing" >&2; exit 1
    fi
    grep -q "not available with record --gpu" "$tmp/gpucur.err" || {
        cat "$tmp/gpucur.err" >&2
        echo "record --gpu --cursor failed without saying why" >&2; exit 1; }
    echo "record --gpu refuses --cursor"
    # DEMO-0550. Xwayland stopped acting on a Shift or Ctrl that xdotool presses,
    # so typed capitals came out small and Ctrl+A came out as "a". The terminal
    # writes down the bytes it is sent. Every character on the keyboard, because
    # some stand on two keys and only one of them needs Shift. Then letters with
    # no key: Ü is one the server pairs with its small form, and Ł is not. xdotool
    # reads those only in a UTF-8 locale, which the gate does not run in.
    gpu_typed=$(printf '%b' "$(printf '\\%03o' $(seq 33 126))")ÜüŁ
    # shellcheck disable=SC2016  # the app's own shell reads these
    gpu_run "$tmp/gpukeys.err" env LC_ALL=C.UTF-8 ./demoreel shot --gpu -o "$tmp/gpukeys.png" \
        -a 'wait 1' -a "type $gpu_typed" -a 'key ctrl+a shift+Tab b' -a 'hold shift+c 0.05' \
        -a 'type d' -a 'wait 1' -- xterm -u8 -e sh -c 'stty raw -echo; exec cat >"$1"' sh "$tmp/gpukeys.txt" \
        >/dev/null || { cat "$tmp/gpukeys.err" >&2; exit 1; }
    printf '%s\001\033[ZbCd' "$gpu_typed" >"$tmp/gpukeys.want"
    cmp "$tmp/gpukeys.want" "$tmp/gpukeys.txt" || {
        echo "keys pressed on --gpu did not arrive as pressed. Wanted, then got:" >&2
        cat -v "$tmp/gpukeys.want" >&2; echo >&2; cat -v "$tmp/gpukeys.txt" >&2; exit 1; }
    echo "every character, and Ctrl, Shift and a held Shift, arrive on --gpu as pressed"
    # DEMO-0390. From cron or SSH there is no XDG_RUNTIME_DIR. demoreel finds
    # logind's folder for its own files, and cage and wf-recorder must be told
    # it too: without it wlroots has nowhere to make its socket.
    if [ -d "/run/user/$(id -u)" ] && [ -O "/run/user/$(id -u)" ]; then
        gpu_run "$tmp/gpunorun.err" env -u XDG_RUNTIME_DIR ./demoreel record --gpu -n "${GATE_RUN}gpu" \
            -o "$tmp/gpunorun.mp4" -d 2 -s 320x240 -- vkcube || {
            cat "$tmp/gpunorun.err" >&2
            echo "record --gpu failed with XDG_RUNTIME_DIR unset" >&2; exit 1; }
        assert_frame_drawn "$tmp/gpunorun.mp4" 15 "vkcube never reached the frame on --gpu with XDG_RUNTIME_DIR unset"
        echo "record --gpu records with XDG_RUNTIME_DIR unset"
    else
        skipped "this machine has no /run/user folder of the caller's, so --gpu without XDG_RUNTIME_DIR did not run"
    fi
    # DEMO-0110. A blank --gpu run was told to "record it with --gpu instead".
    # Its advice must fit the backend that ran.
    if gpu_run "$tmp/gpublank.err" \
            ./demoreel record --gpu -n "${GATE_RUN}gpu" -o "$tmp/gpublank.mp4" -d 2 \
            -s 320x240 --startup-timeout 1 -- sleep 10; then
        echo "a blank --gpu recording was accepted" >&2; exit 1
    fi
    if grep -q "record it with --gpu instead" "$tmp/gpublank.err" \
            || ! grep -q -- "--settle waits" "$tmp/gpublank.err"; then
        cat "$tmp/gpublank.err" >&2
        echo "a blank --gpu run was given the Xvfb advice" >&2; exit 1
    fi
    echo "a blank --gpu run gets advice for --gpu"
fi

step "the pointer starts in the corner, not over the app"
# needs recording
# DEMO-0103. A fresh display puts the pointer at the centre, where it lights
# up whatever the app draws under it before any step runs, drawn or not. The
# app itself reads where the pointer is as it starts. Xvfb once reset on its
# last client leaving, which put a parked pointer straight back.
./demoreel record -n "${GATE_RUN}main" -o "$tmp/pointer.mp4" -d 2 -s 400x300 \
    -- sh -c "xdotool getmouselocation --shell > $tmp/pointer.txt; exec xterm -e sleep 10" >/dev/null
where=$(grep -E '^[XY]=' "$tmp/pointer.txt" 2>/dev/null | tr '\n' ' ')
[ "$where" = "X=399 Y=299 " ] || {
    echo "the pointer started at '$where', not in the bottom-right corner" >&2
    exit 1
}
echo "the pointer started in the corner"

step "a blank sample of an app that is closing is not a blank recording"
# Its window goes before its process, so a sample can fall between the two.
python3 - <<'CLOSINGPY'
import importlib.machinery, importlib.util, os, signal, subprocess
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.display_is_blank = lambda *_: True
d.CLOSING_GRACE = 1
closing, staying = subprocess.Popen(["sleep", "0.2"]), subprocess.Popen(["sleep", "30"])
gone = d.Checks()
gone.sample("at the end", None, closing, None, None, 1, 1)
assert gone.blank is None and gone.sampled == [], (gone.blank, gone.sampled)
stays = d.Checks()
stays.sample("at the end", None, staying, None, None, 1, 1)
staying.kill()
staying.wait()
assert stays.blank == "at the end" and stays.sampled == [("at the end", None)], stays.blank
# An app that forked is closed once its window has gone, not once its first
# process has. A named window means it is there.
windows = [("0x1", "app")]
d.named_windows = lambda env: windows
forked = subprocess.Popen(["sh", "-c", "sleep 30 & exit 0"], start_new_session=True)
forked.wait()
assert not d.app_has_closed(forked, None, "0x1") and not d.app_has_closed(forked, None, None)
windows = []
assert d.app_has_closed(forked, None, "0x1") and not d.app_has_closed(forked, None, None)
os.killpg(forked.pid, signal.SIGKILL)
print("the closing app passed, and the one still running on a blank display failed")
CLOSINGPY

step "--cursor draws the pointer, and the default leaves it out"
# needs recording
# Two recordings of the same static app, one with --cursor and one without.
# Only a VISIBLE change counts: a pixel whose grey level moved by more than
# NOISE. The pointer is a small input change, and x264 may answer it by
# shifting its quantisation across the whole frame by a few levels. Ubuntu's
# ffmpeg 6.1 at four threads moved 6557 bytes that way, 28 of them by more
# than 16 -- the pointer (DEMO-0073).
# Both runs move it to the middle first: it starts parked in the bottom-right
# corner (DEMO-0103), where most of it is off the picture.
#
# xterm running `sleep`, not xclock: a clock has a moving second hand, and a
# test that compares two frames cannot tell a moving hand from a drawn pointer.
# The sleep outlasts any start-up under load, and the run's end kills it.
#
# The upper bound earns its place. "The frames differ" alone would pass if the
# two recordings differed for any unrelated reason; a pointer is a small local
# change, so a large difference means something else moved and the test has
# stopped measuring what it claims to.
./demoreel record -n "${GATE_RUN}main" -o "$tmp/nocursor.mp4" -d 3 -s 400x300 -a 'move 200 150' \
    -- xterm -e sleep 60 >/dev/null
./demoreel record -n "${GATE_RUN}main" -o "$tmp/cursor.mp4" -d 3 -s 400x300 --cursor -a 'move 200 150' \
    -- xterm -e sleep 60 >/dev/null
for f in nocursor cursor; do
    ffmpeg -v error -i "$tmp/$f.mp4" -vf 'select=eq(n\,30)' -vframes 1 \
        -f rawvideo -pix_fmt gray "$tmp/$f.raw" -y
done
python3 - "$tmp/nocursor.raw" "$tmp/cursor.raw" <<'CURSORPY'
import pathlib, sys
off = pathlib.Path(sys.argv[1]).read_bytes()
on = pathlib.Path(sys.argv[2]).read_bytes()
if not off or len(off) != len(on):
    sys.exit(f"could not compare the frames ({len(off)} and {len(on)} bytes)")
NOISE = 16
differing = sum(1 for a, b in zip(off, on) if abs(a - b) > NOISE)
share = differing / len(off)
print(f"--cursor visibly changed {differing} of {len(off)} bytes ({share * 100:.3f}%)")
if differing == 0:
    sys.exit("--cursor changed nothing -- the pointer was not drawn")
if share > 0.01:
    sys.exit("the frames differ too much to attribute to a pointer")
print("--cursor draws the pointer, and the default leaves it out")
CURSORPY

step "--settle waits for the app's first picture"
# needs recording
# DEMO-0030. The fixture is an xterm painted one colour -- background, text
# and cursor all black, the cursor hidden -- which measures flat, and which
# prints rows of white after a few seconds. An ordinary xterm is no use here:
# its cursor alone keeps it under the blank threshold. So without --settle the
# halfway sample finds the display blank and the run fails; with it the
# recording starts once the rows are drawn, and its first frame shows them.
# shellcheck disable=SC2016  # $i belongs to the inner sh, not to us
late_app=(xterm -bg black -fg black -cr black -b 0 -e sh -c
    'printf "\033[?25l"; sleep 4; i=0; while [ $i -lt 30 ]; do printf "\033[47m%80s\033[0m\n" " "; i=$((i+1)); done; sleep 60')
# Without --settle the rows come 2 s after the run's state file says it records,
# past the halfway look at 1.5 s, however long the window search took. (With
# --settle the run records only once they are drawn, so that run keeps the
# fixed wait above.) The run writes "recording": false before the app starts.
# shellcheck disable=SC2016  # $1 and $i belong to the inner sh, not to us
unsettled_app=(xterm -bg black -fg black -cr black -b 0 -e sh -c
    'printf "\033[?25l"; until grep -q "\"recording\": true" "$1" 2>/dev/null; do sleep 0.05; done
     sleep 2; i=0; while [ $i -lt 30 ]; do printf "\033[47m%80s\033[0m\n" " "; i=$((i+1)); done; sleep 60'
    sh "$statedir/${GATE_RUN}main.json")
if ./demoreel record -n "${GATE_RUN}main" -o "$tmp/unsettled.mp4" -d 3 -s 640x480 \
        -- "${unsettled_app[@]}" >/dev/null 2>"$tmp/unsettled.err"; then
    echo "the fixture was drawn before the halfway sample, so it cannot test --settle" >&2
    exit 1
fi
# And it failed for that reason, not another (DEMO-0095).
grep -q 'was blank halfway' "$tmp/unsettled.err" || {
    echo "the run without --settle failed, but not as blank halfway:" >&2
    cat "$tmp/unsettled.err" >&2; exit 1; }
out=$(./demoreel record -n "${GATE_RUN}main" -o "$tmp/settled.mp4" -d 2 -s 640x480 --settle 20 \
    -- "${late_app[@]}")
assert_frame_drawn "$out" 0 "--settle started recording before the app drew"
echo "without --settle the run failed blank; with it the first frame is drawn"

step "an app that makes the display chatter does not freeze it"
# needs recording
# DEMO-0049. Xvfb's stderr was a pipe demoreel stopped reading after startup.
# Each keymap an app loads makes the server write xkbcomp's warnings there,
# and once the pipe filled the server blocked mid-write: the display froze,
# and so did demoreel, with no timeout reaching it. GIMP hit this in this gate.
# Sixty keymap loads fill the pipe several times over. A load that fails ends
# the app, so a run that passes made all sixty.
if ! command -v setxkbmap >/dev/null; then
    skipped "no setxkbmap, so no app made the display chatter"
else
    # shellcheck disable=SC2016  # $i belongs to the inner sh, not to us
    timeout 60 ./demoreel record -o "$tmp/chatter.mp4" -d 1 -s 320x240 \
        -n "${GATE_RUN}chatter" -- sh -c \
        'i=0; while [ $i -lt 60 ]; do setxkbmap us || exit 7; i=$((i+1)); done; exec xclock' \
        >/dev/null 2>"$tmp/chatter.err" || {
        echo "a run whose app loads many keymaps froze or failed (exit $?):" >&2
        cat "$tmp/chatter.err" >&2
        exit 1; }
    echo "sixty keymap loads, and the display kept answering"
fi

step "a display that stops answering fails the run instead of hanging it"
# needs recording wait
# DEMO-0079. Nothing bounded a single xdotool or frame-sample call, so a
# display that froze for any other reason hung the run with no timeout. This
# freezes the Xvfb with SIGSTOP once recording starts; the next call at the
# halfway point has to give up and fail the run. 0.2.1 hangs until `timeout`.
./demoreel record -o "$tmp/frozen.mp4" -d 6 -s 320x240 -n "${GATE_RUN}frozen" \
    -- xclock >/dev/null 2>"$tmp/frozen.err" &
frozen_run=$!
# SIGSTOP must land once it records; a run not there yet fails here.
wait_recording "${GATE_RUN}frozen" "$frozen_run" || {
    kill "$frozen_run" 2>/dev/null || true
    cat "$tmp/frozen.err" >&2; exit 1; }
frozen_xvfb=$(pgrep -P "$frozen_run" -x Xvfb)
kill -STOP "$frozen_xvfb"
frozen_at=$SECONDS
rc=0
timeout 60 tail --pid="$frozen_run" -f /dev/null || rc=$?
frozen_took=$((SECONDS - frozen_at))
kill -CONT "$frozen_xvfb" 2>/dev/null || true
if [ "$rc" -ne 0 ]; then
    kill "$frozen_run" 2>/dev/null || true
    echo "a run on a frozen display was still hanging after 60s" >&2
    exit 1
fi
if wait "$frozen_run"; then
    echo "a run on a frozen display reported success" >&2
    exit 1
fi
grep -q 'stopped answering' "$tmp/frozen.err" || {
    echo "a run on a frozen display failed without saying the display stopped:" >&2
    cat "$tmp/frozen.err" >&2; exit 1; }
# DEMO-0078. Giving up takes the halfway wait and one call's timeout, about
# 13s. The recorder and the display are then ended at once: both wait on the
# frozen display, and stopping them gracefully ran out 25s more of timeouts
# for a video the run does not return. 25s is the old total's margin, not the
# new one's.
[ "$frozen_took" -le 25 ] || {
    echo "a run on a frozen display took ${frozen_took}s to give up" >&2; exit 1; }
echo "the frozen display was given up on in ${frozen_took}s, and the run failed saying why"

step "stop ends a run started with -d 0"
# needs recording
# record -d 0 runs until told to stop, and stop is the only way to end it. It
# is documented, and nothing proved either half worked.
./demoreel record -o "$tmp/stopped.mp4" -d 0 -n "${GATE_RUN}stop" -s 640x480 \
    --app-log "$tmp/app.log" -- xclock >/dev/null 2>&1 &
recorder=$!
# Straight after launching it, with no retry. DEMO-0034: a run used to be
# unreachable until it was already recording, so this line said "no recording
# named gatestop" while the run carried on. stop now finds a starting run and
# waits for it to record.
stopped=$(./demoreel stop "${GATE_RUN}stop") || {
    echo "stop could not find a run launched just before it" >&2; exit 1; }
[ "$stopped" = "$tmp/stopped.mp4" ] || {
    echo "stop printed '$stopped', not the output path" >&2; exit 1; }
# Before waiting on the recorder: the path stop prints must already be a
# finished video. It used to print as soon as it signalled, while ffmpeg was
# still writing the file (DEMO-0047).
ffprobe -v error "$tmp/stopped.mp4" || {
    echo "stop returned before the video was finished" >&2; exit 1; }
wait "$recorder" || { echo "the stopped run exited non-zero" >&2; exit 1; }
[ -s "$tmp/stopped.mp4" ] || { echo "stop left no video" >&2; exit 1; }
# --app-log rode along: same run, and it is documented too.
[ -f "$tmp/app.log" ] || { echo "--app-log wrote no file" >&2; exit 1; }
echo "stop ended the run, and --app-log wrote its file"

step "record --events: one JSON event per line"
# needs recording
# DEMO-0086 INV-2 to INV-5. A program driving a run, such as `demoreel window`,
# reads these lines and nothing else: one that is not an event, a missing last
# event, or a text that differs from stderr misleads it.
pseudo_copy "$tmp/events-zz" zz
python3 - "$tmp" "$tmp/events-zz/demoreel" <<'EVENTSPY'
import json, os, subprocess, sys, time

tmp, pseudo_demoreel = sys.argv[1:]
run = os.environ["GATE_RUN"] + "events"
names = {"note", "recording", "step", "time", "finishing", "done", "error"}
pseudo_env = {k: v for k, v in os.environ.items() if k not in ("LC_ALL", "LC_MESSAGES")}
pseudo_env.update(LANGUAGE="zz", LANG="de_DE.UTF-8")


def events(stdout, what):
    """Every stdout line as an event, or the step fails naming the line."""
    out = []
    for line in stdout.splitlines():
        try:
            event = json.loads(line)
        except ValueError:
            raise SystemExit(f"{what}: a stdout line is not JSON: {line!r}")
        if not isinstance(event, dict) or event.get("event") not in names:
            raise SystemExit(f"{what}: a stdout line is not one of the events: {line!r}")
        out.append(event)
    if not out:
        raise SystemExit(f"{what}: no events on stdout")
    return out


def record(args, demoreel="./demoreel", env=None):
    done = subprocess.run([demoreel, "record", "-n", os.environ["GATE_RUN"] + "events",
                           *args], capture_output=True, text=True,
                          errors="surrogateescape", env=env, timeout=120)
    return done.returncode, done.stdout, done.stderr


def same_as_stderr(evs, stderr, what):
    """INV-3: each note or error text is a stderr line's, after `demoreel: `."""
    for event in evs:
        if event["event"] in ("note", "error") and f"demoreel: {event['text']}\n" not in stderr:
            raise SystemExit(f"{what}: the {event['event']} {event['text']!r} is not on "
                             f"stderr:\n{stderr}")


def counted_down(evs, seconds, what):
    """INV-5: `left` whole numbers from N down to 1, never rising."""
    left = [e["left"] for e in evs if e["event"] == "time"]
    if not left or any(not isinstance(n, int) or not 1 <= n <= seconds for n in left) \
            or left != sorted(left, reverse=True):
        raise SystemExit(f"{what}: time events {left}, not whole numbers from {seconds} "
                         "down to 1")


# A run that succeeds, in English: its last event is done, with the path.
video = f"{tmp}/events.mp4"
args = ["-d", "2", "-s", "320x240", "-o", video, "--app-log", f"{tmp}/events-app.log",
        "--events", "--", "xclock"]
status, out, err = record(args)
english = events(out, "a 2-second run")
if status != 0 or english[-1] != {"event": "done", "path": video} or not os.path.isfile(video):
    raise SystemExit(f"a 2-second run: exit {status}, last event {english[-1]}")
if [e["event"] for e in english].count("recording") != 1:
    raise SystemExit(f"a 2-second run: not one recording event: {english}")
same_as_stderr(english, err, "a 2-second run")
counted_down(english, 2, "a 2-second run")

# DEMO-0372: each step says when it started, from the video's first frame, and a
# type step never says what it types.
steps_video = f"{tmp}/events-steps.mp4"
status, out, err = record(["-d", "1", "-s", "320x240", "-o", steps_video, "--app-log",
                           f"{tmp}/events-app.log", "-a", "wait 1.5", "-a", "move 10 10",
                           "-a", "type hunter2", "--events", "--", "xclock"])
stepped = events(out, "a run with steps")
steps = [e for e in stepped if e["event"] == "step"]
if status != 0 or [(s["number"], s["text"]) for s in steps] != [
        (1, "wait 1.5"), (2, "move 10 10"), (3, "type")]:
    raise SystemExit(f"a run with steps: exit {status}, step events {steps}\n{err}")
if "hunter2" in out:
    raise SystemExit(f"a type step's text is in the events: {out}")
length = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                               "-of", "csv=p=0", steps_video], capture_output=True,
                              text=True, check=True).stdout)
at = [s["at"] for s in steps]
# The countdown is 1 s from the last step's end, so that step's moment is held
# to the video itself, and not only to demoreel's own clock.
if not (0 <= at[0] < 1 and at[1] - at[0] >= 1.5 and at[1] <= at[2]
        and -0.1 <= length - 1 - at[2] < 1.5):
    raise SystemExit(f"a run with steps: they started at {at} in a video of {length} s")

# INV-4: under the pseudo-locale only `text` changes, and the texts did change.
os.unlink(video)
status, out, err = record(args, pseudo_demoreel, pseudo_env)
translated = events(out, "the pseudo-locale run")
notes = [e["text"] for e in translated if "text" in e]
if status != 0 or not notes or not all(t.startswith("⟦") for t in notes):
    raise SystemExit(f"the pseudo-locale run: exit {status}, texts {notes}, so it "
                     "compared nothing translated")
def fixed(evs):
    return [{k: v for k, v in e.items() if k != "text"} for e in evs if e["event"] != "time"]
if fixed(translated) != fixed(english):
    raise SystemExit(f"an event changed with the language:\n  C {fixed(english)}\n  "
                     f"zz {fixed(translated)}")

# A run that fails: its last event is error, its text is stderr's, and stderr is
# the same with and without --events.
missing = ["-d", "2", "-s", "320x240", "-o", f"{tmp}/events-missing.mp4", "--",
           "demoreel-gate-no-such-command"]
status, out, err = record(["--events", *missing])
failed = events(out, "a missing command")
plain_status, plain_out, plain_err = record(missing)
if status == 0 or failed[-1]["event"] != "error":
    raise SystemExit(f"a missing command: exit {status}, last event {failed[-1]}")
if not err.endswith(f"demoreel: {failed[-1]['text']}\n"):
    raise SystemExit(f"the error event's text is not stderr's last message:\n"
                     f"  {failed[-1]['text']!r}\n  {err!r}")
same_as_stderr(failed, err, "a missing command")
if (plain_status, plain_out, plain_err) != (status, "", err):
    raise SystemExit(f"--events changed stderr or the exit:\n  without: {plain_status} "
                     f"{plain_err!r}\n  with: {status} {err!r}")

# INV-5 for a -d 0 run, which counts up and is ended by `stop`.
video0 = f"{tmp}/events0.mp4"
run0 = subprocess.Popen(["./demoreel", "record", "-n", os.environ["GATE_RUN"] + "events",
                         "-d", "0", "-s", "320x240",
                         "-o", video0, "--app-log", f"{tmp}/events-app.log", "--events",
                         "--", "xclock"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                        text=True)
first = run0.stdout.readline()
while first and '"recording"' not in first:
    first = run0.stdout.readline()
time.sleep(2)
stopped = subprocess.run(["./demoreel", "stop", run], capture_output=True, text=True)
out, _ = run0.communicate(timeout=60)
up = events(first + out, "a -d 0 run")
elapsed = [e["elapsed"] for e in up if e["event"] == "time"]
if stopped.returncode != 0 or run0.returncode != 0 or up[-1] != {"event": "done", "path": video0}:
    raise SystemExit(f"a -d 0 run: stop {stopped.returncode}, run {run0.returncode}, "
                     f"last event {up[-1]}")
if len(elapsed) < 2 or any(not isinstance(n, int) for n in elapsed) \
        or elapsed != sorted(elapsed):
    raise SystemExit(f"a -d 0 run: time events {elapsed}, not whole numbers counting up")
print("each stdout line is an event, the last is done or error, texts are stderr's,\n"
      "only text changes with the language, and time counts the right way")
EVENTSPY

step "record --events: a run outlives its parent"
# needs recording
# DEMO-0086 INV-10. When the program reading the events dies, the run must
# finish its video, as on a closed terminal: the kernel sends it SIGHUP. Without
# that a -d 0 run records until someone runs `demoreel stop`.
orphan_events="$tmp/orphan.events"
: >"$orphan_events"
sh -c '"$1" record --events -d 0 -n "$2" -s 320x240 -o "$3" --app-log "$4" -- xclock \
        2>/dev/null | while IFS= read -r line; do printf "%s\n" "$line" >>"$5"; done' \
    sh ./demoreel "${GATE_RUN}orphan" "$tmp/orphan.mp4" "$tmp/orphan-app.log" \
    "$orphan_events" &
driver=$!
for _ in $(seq 300); do
    grep -q '"recording"' "$orphan_events" && break
    sleep 0.1
done
grep -q '"recording"' "$orphan_events" || {
    ./demoreel stop "${GATE_RUN}orphan" >/dev/null 2>&1
    echo "the run never sent its recording event" >&2; exit 1; }
orphan_state="$statedir/${GATE_RUN}orphan.json"
orphan_pid=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["pid"])' \
    "$orphan_state")
kill -KILL "$driver"
wait "$driver" 2>/dev/null || true
for _ in $(seq 100); do
    kill -0 "$orphan_pid" 2>/dev/null || break
    sleep 0.1
done
if kill -0 "$orphan_pid" 2>/dev/null; then
    ./demoreel stop "${GATE_RUN}orphan" >/dev/null 2>&1
    echo "the run was still recording 10 seconds after its parent died" >&2; exit 1
fi
python3 -c 'import json, sys; sys.exit(json.load(open(sys.argv[1])).get("result") != "ok")' \
    "$orphan_state" || {
    echo "the run whose parent died did not end ok: $(cat "$orphan_state")" >&2; exit 1; }
[ -n "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$tmp/orphan.mp4")" ] || {
    echo "the run whose parent died left no playable video" >&2; exit 1; }
echo "a run whose parent was killed finished its video"

step "record --events: a run whose reader goes finishes its video"
# needs recording
# emit(). The reader closes its end while the run's parent lives on, so no
# SIGHUP comes: the next event's write fails, and that alone must end the run
# as a stop would. A -d 0 run otherwise records until someone runs stop.
gone_events="$tmp/gone.events"
sh -c '"$1" record --events -d 0 -n "$2" -s 320x240 -o "$3" -- xclock 2>/dev/null |
        while IFS= read -r line; do
            printf "%s\n" "$line" >>"$4"
            case $line in *\"recording\"*) exit 0 ;; esac
        done' \
    sh ./demoreel "${GATE_RUN}gone" "$tmp/gone.mp4" "$gone_events" &
gone_driver=$!
gone_state="$statedir/${GATE_RUN}gone.json"
for _ in $(seq 300); do
    grep -q '"recording"' "$gone_events" 2>/dev/null && break
    sleep 0.1
done
grep -q '"recording"' "$gone_events" || {
    ./demoreel stop "${GATE_RUN}gone" >/dev/null 2>&1 || true
    echo "the reader never saw the recording event" >&2; exit 1; }
gone_pid=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["pid"])' \
    "$gone_state")
for _ in $(seq 300); do
    kill -0 "$gone_pid" 2>/dev/null || break
    sleep 0.1
done
if kill -0 "$gone_pid" 2>/dev/null; then
    ./demoreel stop "${GATE_RUN}gone" >/dev/null 2>&1 || true
    wait "$gone_driver" || true
    echo "the run was still recording 30 seconds after its reader went:" >&2
    cat "$gone_events" >&2; exit 1
fi
wait "$gone_driver" || true
python3 -c 'import json, sys; sys.exit(json.load(open(sys.argv[1])).get("result") != "ok")' \
    "$gone_state" || {
    echo "the run whose reader went did not end ok: $(cat "$gone_state")" >&2; exit 1; }
[ -n "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$tmp/gone.mp4")" ] || {
    echo "the run whose reader went left no playable video" >&2; exit 1; }
echo "a run whose reader went finished its video"

step "the window: the command line runs without PySide6"
# needs recording
# DEMO-0086 INV-1. PySide6 is the window's alone: every other command runs
# where it cannot be imported. A folder on PYTHONPATH stands in for a PySide6
# that is missing or broken.
mkdir -p "$tmp/no-pyside/PySide6"
echo 'raise ImportError("hidden by the gate")' >"$tmp/no-pyside/PySide6/__init__.py"
PYTHONPATH="$tmp/no-pyside" ./demoreel --help >/dev/null || {
    echo "demoreel --help failed where PySide6 cannot be imported" >&2; exit 1; }
PYTHONPATH="$tmp/no-pyside" ./demoreel record -n "${GATE_RUN}nopyside" -d 2 -s 320x240 \
    -o "$tmp/nopyside.mp4" --app-log "$tmp/nopyside-app.log" -- xclock >/dev/null 2>&1 || {
    echo "record failed where PySide6 cannot be imported" >&2; exit 1; }
window_status=0
PYTHONPATH="$tmp/no-pyside" ./demoreel window 2>"$tmp/nopyside.err" || window_status=$?
if [ "$window_status" != 1 ] || ! grep -q PySide6 "$tmp/nopyside.err"; then
    echo "window without PySide6: exit $window_status, stderr: $(cat "$tmp/nopyside.err")" >&2
    exit 1
fi
# DEMO-0091: and the command that installs it on this distro, where
# install_hint knows one.
pyside_hint=$(python3 - <<'EOF'
import importlib.machinery, importlib.util
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
print(d.install_hint(["PySide6"]).strip())
EOF
)
if [ -n "$pyside_hint" ] && ! grep -qF -- "$pyside_hint" "$tmp/nopyside.err"; then
    echo "window without PySide6 does not say: $pyside_hint" >&2
    echo "it said: $(cat "$tmp/nopyside.err")" >&2
    exit 1
fi
echo "every command but window runs without PySide6, and window names what it needs"

# end step
# setup walk
# The window's functions, for the walks below: those named window_* and
# desktop_*, exec_to_argv and cmd_window (DEMO-0086 INV-6, INV-13). A walk that
# finds none of them would pass everything, so it fails instead.
WINDOW_FUNCTIONS_PY='
import ast, sys
tree = ast.parse(open("demoreel").read())
window_functions = [n for n in tree.body if isinstance(n, ast.FunctionDef)
                    and (n.name.startswith(("window_", "desktop_"))
                         or n.name in ("cmd_window", "exec_to_argv"))]
if not {"cmd_window", "window_class", "window_apps", "exec_to_argv"} <= {
        f.name for f in window_functions}:
    raise SystemExit("the walk did not find the window'"'"'s functions")
'
# end setup

step "the window: no shell"
# needs walk
# DEMO-0086 INV-6 and INV-13. The window runs every child as an argument list,
# never through a shell, and nothing on its thread waits on a child or a file.
# Partial: a string run by another route, or a slow call by another name,
# escapes the walk.
python3 - <<EOF
$WINDOW_FUNCTIONS_PY
WAITS = {"wait", "communicate", "waitForFinished", "waitForReadyRead",
         "waitForStarted", "waitForBytesWritten"}
SHELLS = {"sh", "/bin/sh", "bash", "/bin/bash", "-c"}
bad = []
for function in window_functions:
    for node in ast.walk(function):
        where = f"{function.name}, line {getattr(node, 'lineno', '?')}"
        if isinstance(node, ast.keyword) and node.arg == "shell":
            bad.append(f"{where}: shell=")
        elif isinstance(node, ast.Name) and node.id == "subprocess":
            bad.append(f"{where}: subprocess, which waits or can take a shell")
        elif isinstance(node, ast.Attribute) and (
                node.attr in WAITS | {"system", "popen", "startCommand"}
                or (node.attr.startswith(("spawn", "exec")) and isinstance(node.value, ast.Name)
                    and node.value.id == "os")):
            bad.append(f"{where}: .{node.attr}")
        elif isinstance(node, ast.Constant) and node.value in SHELLS:
            bad.append(f"{where}: {node.value!r}")
for line in bad:
    print(line, file=sys.stderr)
raise SystemExit(1 if bad else 0)
EOF
echo "the window starts no shell and waits on nothing"

step "the window: no quoting of its own"
# needs walk
# DEMO-0086 INV-7. The window quotes and splits a command only with shlex's
# defaults; "the window: commands survive the text field" runs the round trip.
python3 - <<EOF
import sys
$WINDOW_FUNCTIONS_PY
bad = []
for function in window_functions:
    for node in ast.walk(function):
        if isinstance(node, ast.keyword) and node.arg == "posix":
            bad.append(f"{function.name}: shlex with posix=")
        elif (isinstance(node, ast.Attribute) and node.attr == "join"
              and isinstance(node.value, ast.Constant) and node.value.value == " "):
            bad.append(f'{function.name}: " ".join')
for line in bad:
    print(f"does not survive the text field: {line}", file=sys.stderr)
raise SystemExit(1 if bad else 0)
EOF
echo "the window quotes and splits only with shlex's defaults"

step "the window: desktop entries"
# DEMO-0086 INV-8. An Exec value is quoted by the Desktop Entry
# Specification's rules, not a shell's: string escapes first, then quotes, then
# field codes. An invalid one is not listed.
python3 - <<'EOF'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
rows = [
    ("flatpak run --branch=stable org.x.App %U", ["flatpak", "run", "--branch=stable", "org.x.App"]),
    ('"/opt/My App/app" --new', ["/opt/My App/app", "--new"]),
    ('app "a\\\\\\\\b"', ["app", "a\\b"]),
    ('app "cost \\\\$5"', ["app", "cost $5"]),
    ("app 100%%", ["app", "100%"]),
    ('app "%f"', None),
    ("app %z", None),
    ('app "open', None),
    ("app a;b", None),
    ("%U", None),
]
bad = [f"{value!r} gave {d.exec_to_argv(value)!r}, not {want!r}"
       for value, want in rows if d.exec_to_argv(value) != want]
for line in bad:
    print(line, file=sys.stderr)
sys.exit(1 if bad else 0)
EOF
echo "each Exec value gives the argv the specification says"

step "the window: reading the menus"
# DEMO-0401, DEMO-0402, DEMO-0404. Only a regular file is read as an entry, so
# a pipe named .desktop cannot hang the list. A relative folder in
# XDG_DATA_HOME or XDG_DATA_DIRS is ignored, as the XDG Base Directory
# Specification says. A name is looked up in the Desktop Entry
# Specification's order: lang_COUNTRY@MODIFIER, lang_COUNTRY, lang@MODIFIER,
# lang.
rm -rf "$tmp/menus"
mkdir -p "$tmp/menus"
python3 - "$tmp/menus" <<'EOF'
import importlib.machinery, importlib.util, os, signal, sys
loader = importlib.machinery.SourceFileLoader("demoreel", os.path.abspath("./demoreel"))
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
root = sys.argv[1]


def entry(folder, name, *lines):
    os.makedirs(os.path.join(folder, "applications"), exist_ok=True)
    with open(os.path.join(folder, "applications", name), "w", encoding="utf-8") as f:
        f.write("[Desktop Entry]\nType=Application\n" + "".join(f"{line}\n" for line in lines))


home, share, piped, kinds = (os.path.join(root, name)
                             for name in ("home", "share", "piped", "kinds"))
entry(home, "named.desktop", "Exec=named", "Name=English", "Name[de]=Deutsch",
      "Name[de@euro]=Euro", "Name[de_AT]=Österreich")
entry(share, "plain.desktop", "Exec=plain", "Name=Plain")
entry(piped, "after.desktop", "Exec=after", "Name=After")
# DEMO-0501: a terminal program has no window to record, and an app starts in
# the folder its entry names.
entry(kinds, "terminal.desktop", "Exec=top", "Name=Terminal", "Terminal=true")
entry(kinds, "placed.desktop", "Exec=./game --new", "Name=Placed", "Path=/opt/My Game")
entry(kinds, "equals.desktop", "Exec=./game=demo --new", "Name=Equals", "Path=/opt/My Game")
entry(kinds, "colour.desktop", "Exec=colour", "Name=Color", "Name[en_GB]=Colour",
      "Path=relative", "Terminal=false")
os.mkfifo(os.path.join(piped, "applications", "a-pipe.desktop"))
os.chdir(root)
entry("relative", "stray.desktop", "Exec=stray", "Name=Stray")
os.environ["HOME"] = os.path.join(root, "nohome")
rows = [
    ({"LC_ALL": "de_AT.UTF-8@euro"}, ["Plain", "Österreich"]),
    ({"LC_ALL": "de_DE.UTF-8@euro"}, ["Euro", "Plain"]),
    ({"LC_ALL": "C.UTF-8", "LANGUAGE": "de_AT"}, ["English", "Plain"]),
    ({"XDG_DATA_DIRS": f"relative:{share}"}, ["English", "Plain"]),
    ({"XDG_DATA_HOME": "relative"}, ["Plain"]),
    ({"XDG_DATA_HOME": piped}, ["After", "Plain"]),
    ({"LC_ALL": "en_GB.UTF-8", "XDG_DATA_HOME": kinds}, ["Colour", "Equals", "Placed", "Plain"]),
]
bad = []


class Hung(BaseException):
    """Not an OSError, which the reader would take as an unreadable file."""


def hung(*_):
    raise Hung


signal.signal(signal.SIGALRM, hung)
for env, want in rows:
    env = {"XDG_DATA_HOME": home, "XDG_DATA_DIRS": share, "LC_ALL": "C.UTF-8", **env}
    signal.alarm(10)
    try:
        got = sorted(name for name, _ in d.window_apps(env))
    except Hung:
        got = "nothing: it hung"
    signal.alarm(0)
    if got != want:
        bad.append(f"under {env} the list holds {got}, not {want}")
apps = dict(d.window_apps({"XDG_DATA_HOME": kinds, "XDG_DATA_DIRS": share, "LC_ALL": "C.UTF-8"}))
for name, want in (("Placed", ["env", "-C", "/opt/My Game", "./game", "--new"]),
                   ("Equals", ["./game=demo", "--new"]),
                   ("Color", ["colour"])):
    if apps.get(name) != want:
        bad.append(f"{name} runs {apps.get(name)}, not {want}")
for line in bad:
    print(line, file=sys.stderr)
sys.exit(1 if bad else 0)
EOF
echo "a pipe hangs nothing, a relative folder is not read, and names follow the"
echo "Desktop Entry Specification's order"

# end step
# setup window
# The window built offscreen, its event loop replaced by checks: one of names,
# pseudo, rtl, remembers, steps, focus or clicks (DEMO-0086 INV-9, INV-11,
# INV-12 and INV-14 to INV-16, DEMO-0088), or one of the failures' modes.
cat >"$tmp/window_check.py" <<'EOF'
import importlib.machinery, importlib.util, json, os, shlex, sys, time

demoreel, mode = sys.argv[1:]
loader = importlib.machinery.SourceFileLoader("demoreel", demoreel)
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.use_languages(d.chosen_languages(os.environ))
from PySide6 import QtCore, QtGui, QtWidgets

bad = []


def settle(until, seconds=20):
    end = time.monotonic() + seconds
    while not until() and time.monotonic() < end:
        QtWidgets.QApplication.processEvents()
        time.sleep(0.02)
    QtWidgets.QApplication.processEvents()


def owner(widget):
    """A spin box's or an editable list's own line edit is that control."""
    parent = widget.parentWidget()
    return parent if parent is not None and parent.focusProxy() is widget else widget


def controls(window, enabled=True):
    """Each control Tab can stop on: visible, taking Tab focus, and enabled
    unless asked for every one."""
    return [owner(w) for w in window.findChildren(QtWidgets.QWidget)
            if w.isVisibleTo(window) and (w.isEnabled() or not enabled)
            and w.focusProxy() is None and w.focusPolicy() & QtCore.Qt.FocusPolicy.TabFocus]


def name_of(widget):
    """The name a screen reader is given: the widget's own, or its buddy label's."""
    face = QtGui.QAccessible.queryAccessibleInterface(widget)
    return face.text(QtGui.QAccessible.Text.Name) if face else ""


def check_names(window):
    window.command.setText("xclock")  # so Record and Copy join the chain
    add_step(window, "wait 2")  # so the steps' own controls do
    QtWidgets.QApplication.processEvents()
    # A disabled control is named too: a screen reader reads it.
    bad.extend(f"no accessible name: {type(w).__name__}" for w in controls(window, False)
               if not name_of(w).strip())
    found = controls(window)
    if len(found) < 12:
        bad.append(f"only {len(found)} controls found, so this checked too little")
    seen, widget = [], found[0]
    for _ in range(1000):
        control = owner(widget.focusProxy() or widget)
        if control in found and control not in seen:
            seen.append(control)
        widget = widget.nextInFocusChain()
        if widget is found[0]:
            break
    else:
        bad.append("the Tab chain never comes back to the first control")
    missing = [f"{type(w).__name__} {name_of(w)!r}" for w in found if w not in seen]
    if missing:
        bad.append(f"Tab never reaches: {missing}")
    parser = d.window_record_parser()
    want = {name: parser.get_default(name) for name in ("size", "duration", "gpu", "cursor", "audio")}
    have = {"size": window.size_box.currentText(),
            "duration": 0 if window.until_stopped.isChecked() else window.length.value(),
            "gpu": window.gpu.isChecked(), "cursor": window.pointer_box.isChecked(),
            "audio": window.audio.isChecked()}
    if have != want:
        bad.append(f"the form starts at {have}, and record's defaults are {want}")
    check_plain(window)


def check_plain(window):
    """A label showing run text draws it as it is: one holding an app's or a
    file's name that looks like HTML is not drawn as HTML (DEMO-0379)."""
    labels = [(name, w) for name, w in vars(window).items() if isinstance(w, QtWidgets.QLabel)]
    if len(labels) < 4:
        bad.append(f"only {len(labels)} labels found, so this checked too little")
    for name, label in labels:
        label.setText("<b>x</b>")
        marked = label.sizeHint().width()
        label.setText("x")
        if marked <= label.sizeHint().width() * 3:
            bad.append(f"the label {name} draws <b>x</b> as HTML")
        label.setText("")


def check_pseudo(window):
    window.report("")  # its texts are the window's children too
    texts = [w.text() for w in window.findChildren(QtWidgets.QLabel)]
    # Qt's own buttons, such as Close, come from Qt's translations (§ 4.7).
    standard = {b for box in window.findChildren(QtWidgets.QDialogButtonBox) for b in box.buttons()
                if box.standardButton(b) != QtWidgets.QDialogButtonBox.StandardButton.NoButton}
    texts += [w.text() for w in window.findChildren(QtWidgets.QAbstractButton)
              if w not in standard]
    texts += [window.apps.item(i).text() for i in range(window.apps.count())
              if window.apps.item(i).data(QtCore.Qt.ItemDataRole.UserRole) is None]
    texts += [window.error.accessibleName(), *window.said.values()]
    texts = [t for t in texts if t]
    if len(texts) < 15:
        bad.append(f"only {len(texts)} texts found, so this checked too little")
    # A form label ends in a colon Qt adds where the style asks for one.
    bad.extend(f"not translated: {t!r}" for t in texts
               if not (t.startswith("⟦") and t.removesuffix(":").endswith("⟧")))


def check_remembers(window):
    window.command.setText("xclock -digital")
    window.pick_program()
    settle(lambda: window.findChild(QtWidgets.QFileDialog) is not None, 5)
    dialog = window.findChild(QtWidgets.QFileDialog)
    if dialog is None:
        bad.append("the program-file dialog did not open")
        return
    dialog.reject()
    QtCore.QCoreApplication.sendPostedEvents(None, QtCore.QEvent.Type.DeferredDelete)
    settle(lambda: window.findChild(QtWidgets.QFileDialog) is None, 5)


def run_with(window, standin):
    """Record with a stand-in for demoreel, and give back what it was handed."""
    window.script = standin
    got = standin + ".got"
    if os.path.exists(got):
        os.remove(got)
    window.start_run()
    settle(lambda: window.record_child is None)
    if not os.path.exists(got):
        bad.append(f"the stand-in never ran; the window said {window.error.toPlainText()!r}")
        return None
    with open(got, encoding="utf-8") as f:
        return json.load(f)


def add_step(window, example):
    """Add a step as the menu of Add a step does."""
    action = next((a for a in window.add_step.menu().actions() if a.text() == example), None)
    if action is None:
        raise SystemExit(f"Add a step offers no {example!r}")
    action.trigger()


def check_clicks(window):
    """DEMO-0264, INV-16: each common task takes no more clicks than its
    target, each on a control in view, and none needs the form scrolled."""
    if window.minimumSizeHint().height() > 400:
        bad.append(f"the window cannot be made shorter than {window.minimumSizeHint().height()}")
    clicks = []

    def click(widget, at=None):
        at = widget.rect().center() if at is None else at
        settle(widget.isEnabled, 5)
        if not (widget.isEnabled() and widget.visibleRegion().contains(at)):
            bad.append(f"click {len(clicks) + 1} is on a control not in view, or disabled: "
                       f"{type(widget).__name__} {getattr(widget, 'text', str)()!r}")
        for kind, held in ((QtCore.QEvent.Type.MouseButtonPress, QtCore.Qt.MouseButton.LeftButton),
                           (QtCore.QEvent.Type.MouseButtonRelease, QtCore.Qt.MouseButton.NoButton)):
            QtWidgets.QApplication.sendEvent(widget, QtGui.QMouseEvent(
                kind, QtCore.QPointF(at), QtCore.QPointF(widget.mapToGlobal(at)),
                QtCore.Qt.MouseButton.LeftButton, held, QtCore.Qt.KeyboardModifier.NoModifier))
        clicks.append(widget)
        if window.area.verticalScrollBar().value():
            bad.append(f"the form was scrolled at click {len(clicks)}")

    def key(code, text="", held=QtCore.Qt.KeyboardModifier.NoModifier):
        for kind in (QtCore.QEvent.Type.KeyPress, QtCore.QEvent.Type.KeyRelease):
            QtWidgets.QApplication.sendEvent(QtWidgets.QApplication.focusWidget(),
                                             QtGui.QKeyEvent(kind, code, held, text))

    def task(name, target):
        if len(clicks) > target:
            bad.append(f"{name} took {len(clicks)} clicks; its target is {target}")
        clicks.clear()

    opened = []
    QtGui.QDesktopServices.openUrl = lambda url: opened.append(url.toLocalFile())
    window.script = os.environ["STANDIN_STOPS"]
    window.activateWindow()
    settle(window.isActiveWindow, 5)
    if QtWidgets.QApplication.focusWidget() is not window.search:
        bad.append("the window does not open ready to type an application's name")

    def finish(press):
        """From Record on: Record, Stop, Open the video."""
        opened.clear()
        press(window.record)
        settle(lambda: window.status.text() == "on", 10)  # the stand-in's note
        press(window.stop)
        settle(lambda: window.record_child is None, 10)
        press(window.open_video_button)
        if opened != ["/nowhere.mp4"]:
            bad.append(f"the video was not recorded and opened; the window says "
                       f"{window.status.text()!r} {window.error.toPlainText()!r}")

    # An installed application, by mouse.
    row = window.apps.visualItemRect(window.apps.item(1)).center()
    click(window.apps.viewport(), row)
    if window.command.text() != "true beta":
        bad.append(f"one click on an application gave the command {window.command.text()!r}")
    finish(click)
    task("recording an installed application, and opening the video", 4)
    click(window.record)
    task("recording it again", 1)
    settle(lambda: window.status.text() == "on", 10)
    window.stop_run()
    settle(lambda: window.record_child is None, 10)

    # The same by keyboard alone, with no Tab.
    window.command.clear()
    window.search.setFocus()
    for letter in "zeb":
        key(0, letter)
    key(QtCore.Qt.Key.Key_Return, "\r")
    if window.command.text() != "true Zebra":
        bad.append(f"Enter in the search gave the command {window.command.text()!r}")

    def space(widget):
        if QtWidgets.QApplication.focusWidget() is not widget:
            bad.append(f"focus is not on {widget.text()!r} when it is the next to press")
        key(QtCore.Qt.Key.Key_Space, " ")

    finish(space)
    window.search.clear()
    if window.command.text() != "true Zebra":
        bad.append("clearing the search changed the command")
    # Enter in the list, the keypad's too, uses the selected application.
    for code, held in ((QtCore.Qt.Key.Key_Return, QtCore.Qt.KeyboardModifier.NoModifier),
                       (QtCore.Qt.Key.Key_Enter, QtCore.Qt.KeyboardModifier.KeypadModifier)):
        window.command.clear()
        window.apps.setFocus()
        window.apps.setCurrentRow(1)
        key(code, "\r", held)
        if window.command.text() != "true beta" or not window.record.hasFocus():
            bad.append(f"{code} in the list gave the command {window.command.text()!r}, "
                       f"with focus on Record: {window.record.hasFocus()}")

    # A scripted step: the button, then an example in its menu.
    menu = window.add_step.menu()
    picked = []
    deadline = time.monotonic() + 5

    def pick():
        if not menu.isVisible():
            if time.monotonic() < deadline:
                QtCore.QTimer.singleShot(20, pick)
            else:
                bad.append("the Add a step menu never became visible")
                menu.close()
            return
        picked.append(True)
        at = menu.actionGeometry(menu.actions()[0]).center()
        QtWidgets.QApplication.sendEvent(menu, QtGui.QMouseEvent(
            QtCore.QEvent.Type.MouseMove, QtCore.QPointF(at), QtCore.QPointF(menu.mapToGlobal(at)),
            QtCore.Qt.MouseButton.NoButton, QtCore.Qt.MouseButton.NoButton,
            QtCore.Qt.KeyboardModifier.NoModifier))
        click(menu, at)
        menu.close()

    menu.aboutToShow.connect(lambda: QtCore.QTimer.singleShot(0, pick))
    click(window.add_step)
    settle(lambda: bool(picked), 5)
    if window.step_list() != ["wait 2"]:
        bad.append(f"two clicks on Add a step gave the steps {window.step_list()}")
    task("adding a step", 2)
    # In a short window its field is scrolled to.
    window.remove_step.click()
    if QtWidgets.QApplication.focusWidget() is not window.add_step:
        bad.append("removing the last step did not leave focus on Add a step")
    window.resize(window.width(), window.minimumSizeHint().height())
    settle(lambda: False, 0.3)
    add_step(window, "wait 2")
    settle(lambda: not window.step.visibleRegion().isEmpty(), 5)
    if window.step.visibleRegion().isEmpty():
        bad.append("in a short window, the field of a step just added is out of view")
    if window.record.visibleRegion().isEmpty() or window.stop.visibleRegion().isEmpty():
        bad.append("in a short window, Record or Stop is out of view")


def check_steps(window):
    """DEMO-0088: the steps list makes the -a steps the command line takes,
    and Record hands them over on standard input."""
    window.command.setText("xclock")
    add_step(window, "type some text")
    window.step.setText("type it's  \"$HOME\" `x`")
    add_step(window, "key Return")
    window.step_up.click()
    window.steps.setCurrentRow(0)
    add_step(window, "key Return")
    window.step.setText("wait 1")
    want = ["key Return", "wait 1", "type it's  \"$HOME\" `x`"]
    if window.step_list() != want:
        bad.append(f"the list holds {window.step_list()}, not {want}")
    said = shlex.split(window.equivalent.text())
    if said[said.index("--") - 6:said.index("--")] != [
            "-a", want[0], "-a", want[1], "-a", want[2]]:
        bad.append(f"the equivalent command does not end its options with the steps: {said}")
    for wrong in ("wait soon", "type one two"):
        window.step.setText(wrong)
        QtWidgets.QApplication.processEvents()
        if window.record.isEnabled() or not window.step_problem.isVisibleTo(window):
            bad.append(f"Record stays enabled, with nothing said, on the step {wrong!r}")
    window.step.setText("wait 1")
    if not window.record.isEnabled():
        bad.append(f"Record stays disabled once the step is mended: {window.step_problem.text()!r}")
    standin = os.environ["STANDIN"]
    got = run_with(window, standin)
    if got and (got["argv"][-4:] != ["--steps", "-", "--", "xclock"]
                or got["stdin"] != "".join(f"{step}\n" for step in want)):
        bad.append(f"the run was handed {got}, not --steps - and the steps {want}")
    window.steps.setCurrentRow(0)
    window.remove_step.click()
    if (window.step.text(), window.step_up.isEnabled(), window.step_down.isEnabled()) != (
            want[1], False, True):
        bad.append(f"with the first step removed, the new first is not the one shown, "
                   f"movable down and not up: {window.step.text()!r}")
    while window.steps.count():
        window.remove_step.click()
    got = run_with(window, standin)
    if got and ("--steps" in got["argv"] or got["stdin"]):
        bad.append(f"with no steps, the run was still handed {got}")
    for letter in ("a", "b"):
        add_step(window, "type some text")
        window.step.setText("type " + letter * 20000)
    expected = shlex.join(["demoreel", "record", *window.options(),
                           "-a", "type " + "a" * 20000, "-a", "type " + "b" * 20000,
                           "--", "xclock"])
    window.copy.click()
    for what, actual in (("shown", window.equivalent.text()),
                         ("copied", QtGui.QGuiApplication.clipboard().text())):
        if actual != expected:
            bad.append(f"the command {what} has {len(actual)} characters, expected {len(expected)}")


def check_focus(window):
    """DEMO-0090: from Record, focus goes to Stop, then to Open the video or
    to the error, and to no other control on the way (INV-15)."""
    window.activateWindow()
    settle(window.isActiveWindow, 5)
    if not window.isActiveWindow():
        bad.append("the window never became active, so focus could not be followed")
        return
    window.command.setText("xclock")
    went = []
    QtWidgets.QApplication.instance().focusChanged.connect(
        lambda _old, new: new is not None and went.append(new))
    for standin, last in ((os.environ["STANDIN"], window.open_video_button),
                          (os.environ["STANDIN_FAILS"], window.error)):
        window.record.setFocus()
        settle(window.record.hasFocus, 5)
        went.clear()
        run_with(window, standin)
        if went != [window.stop, last]:
            bad.append(f"from Record, focus went to {[name_of(w) for w in went]}, "
                       f"not to Stop and then {name_of(last)!r}")
    # DEMO-0501: a move that ends at the top or the bottom disables its own
    # button. Focus goes to the list, not on to a button or the folder field,
    # where the next Space would undo the move or replace the folder.
    add_step(window, "wait 2")
    add_step(window, "key Return")
    for button, want in ((window.step_up, 0), (window.step_down, 1)):
        button.setFocus()
        settle(button.hasFocus, 5)
        went.clear()
        button.click()
        settle(lambda: False, 0.2)
        if window.steps.currentRow() != want or went != [window.steps]:
            bad.append(f"after {button.text()!r}, row {window.steps.currentRow()} is chosen and "
                       f"focus went to {[name_of(w) for w in went]}, not to the list")


def check_described(window):
    """What a screen reader is told beside each field's name: which application
    the search found, and why the form cannot record. Said once typing pauses."""
    def told(field, want, after):
        settle(lambda: field.accessibleDescription() == want, 5)
        if field.accessibleDescription() != want:
            bad.append(f"{after}, {name_of(field)!r} is described as "
                       f"{field.accessibleDescription()!r}, not {want!r}")

    told(window.command, window.needs_app.text(), "with no application chosen")
    for text, want in (("zeb", "Zebra"), ("zebx", "No application matches."), ("", "")):
        window.search.setText(text)
        told(window.search, want, f"with {text!r} searched")
    window.command.setText('xclock "')
    told(window.command, window.command_problem.text(), "with an open quote")
    window.command.setText("xclock")
    told(window.command, "", "with the command mended")
    window.folder.setText("/no/such/folder")
    told(window.folder, "This is not a folder.", "with a folder that is not there")
    add_step(window, "wait 2")
    told(window.step, "", "with a step just added")
    window.step.setText("wait x")
    if window.step.accessibleDescription():
        bad.append("a step half typed is called wrong before typing pauses")
    told(window.step, window.step_problem.text(), "with a step record refuses")
    if not window.step.accessibleDescription():
        bad.append("a step record refuses has nothing said of it")
    add_step(window, "wait 2")
    told(window.steps, window.step_problem.text(), "with a good step chosen beside a refused one")
    told(window.step, "", "with a good step chosen beside a refused one")
    window.steps.setCurrentRow(0)
    told(window.step, window.step_problem.text(), "back on the refused step")
    window.steps.setCurrentRow(1)
    window.step.setText("")  # does nothing, so it is not one of the steps
    window.step_up.click()
    told(window.step, "", "with an emptied step before the refused one")
    window.steps.setCurrentRow(1)
    told(window.step, window.step_problem.text(), "on the refused step after an emptied one")
    for shown, name in ((window.apps, "Installed applications:"), (window.steps, "Scripted steps:")):
        if shown.accessibleName() != name:
            bad.append(f"the list {name!r} has only a label, which Orca does not read")


def check_report(window):
    """DEMO-0276, INV-18: an idea or a problem opens an email or a GitHub issue
    holding what the dialog shows, only on its button, and the home folder is
    not named."""
    import urllib.parse
    opened = []
    QtGui.QDesktopServices.openUrl = lambda url: opened.append(url.toEncoded().data().decode())

    def dialog():
        settle(lambda: window.findChild(QtWidgets.QDialog) is not None, 5)
        found = window.findChild(QtWidgets.QDialog)
        words, details = found.findChildren(QtWidgets.QPlainTextEdit)
        email, issue = (next(b for b in found.findChildren(QtWidgets.QPushButton) if to in b.text())
                        for to in ("email", "GitHub"))
        return found, words, details, email, issue

    def says(found, text):
        return any(text in w.text() for w in found.findChildren(QtWidgets.QLabel))

    def gone():
        QtCore.QCoreApplication.sendPostedEvents(None, QtCore.QEvent.Type.DeferredDelete)
        settle(lambda: window.findChild(QtWidgets.QDialog) is None, 5)
        return window.findChild(QtWidgets.QDialog) is None

    window.suggest.click()
    found, words, details, email, issue = dialog()
    bad.extend(f"no accessible name in the report: {type(w).__name__}"
               for w in controls(found, False) if not name_of(w).strip())
    if details.toPlainText().split("\n")[0] != f"demoreel {d.__version__}":
        bad.append(f"the details do not name the version: {details.toPlainText()!r}")
    bad.extend(f"the report cuts off the text {w.text()!r}"
               for w in found.findChildren(QtWidgets.QLabel)
               if w.height() < w.heightForWidth(w.width()))
    for send, seen in ((email, "sees your email address"), (issue, "your username")):
        if not says(found, seen) or seen not in send.accessibleDescription():
            bad.append(f"{send.text()!r} does not say who sees what")
    seen = "Opening the page gives GitHub the text"
    if not says(found, seen) or seen not in issue.accessibleDescription():
        bad.append("the report does not say GitHub gets the text when the page opens")
    if email.isEnabled() or issue.isEnabled():
        bad.append("an empty idea can be sent")
    words.setPlainText("x" * d.NEW_ISSUE_MOST)
    if email.isEnabled() or issue.isEnabled():
        bad.append("an idea too long for a link can be sent")
    # DEMO-0501: said on the field being typed in, not in a label alone.
    settle(lambda: words.accessibleDescription() != "", 5)
    if "too long" not in words.accessibleDescription():
        bad.append(f"a screen reader is told {words.accessibleDescription()!r} of an idea too long")
    words.setPlainText("a\n" * (d.NEW_ISSUE_MOST // 5))  # too long as an email alone
    if email.isEnabled():
        bad.append("an idea whose line breaks make its email too long can be sent")
    words.setPlainText("  A shorter & better idea?\nWith a #second line, é.\n")
    settle(lambda: words.accessibleDescription() == "", 5)
    if words.accessibleDescription():
        bad.append("an idea cut short enough is still called too long")
    found.reject()
    if opened or not gone():
        bad.append(f"Close sent something, or left the dialog: {opened}")
    # A failed run offers the report, with its error.
    window.command.setText("xclock")
    if window.report_error_button.isVisibleTo(window):
        bad.append("Report this problem is offered before any")
    run_with(window, os.environ["STANDIN_FAILS"])
    if not window.report_error_button.isVisibleTo(window):
        bad.append("a failed run does not offer to report it")
    home = os.path.expanduser("~")
    # Long, and ending in a colour code and a right-to-left mark no one could see.
    window.error.setPlainText("映画" * 100000 + f"\ncould not write {home}/Videos/a.mp4, "
                              f"nor {home}x/b, nor {home}-old\n"
                              + chr(0x1b) + "[31m" + chr(0x202e) + f"red in {home}")
    shown = window.error.toPlainText()
    for error in ("\n" * 50000 + "the end", shown):
        window.error.setPlainText(error)
        window.report_error_button.click()
        found, words, details, email, issue = dialog()
        words.setPlainText("It failed.")
        if not (email.isEnabled() and issue.isEnabled()):
            bad.append("a very long error cannot be sent until it is cut by hand")
        if error != shown:
            found.reject()
            gone()
    if not details.toPlainText().endswith(
            f"\ncould not write ~/Videos/a.mp4, nor {home}x/b, nor {home}-old\n"
            + chr(92) + "x1b[31m" + chr(92) + "u202e" + "red in ~"):
        bad.append(f"the error came through as {details.toPlainText()[-300:]!r}")
    words.setPlainText("  A shorter & better idea?\nWith a #second line, é.\n")
    description = "only this\n~~~~\n~~~~~\n@somebody"
    details.setPlainText(description)
    for send, address in ((email, "ant.schemel@gmail.com"), (issue, d.NEW_ISSUE)):
        send.click()
        if window.findChild(QtWidgets.QDialog) is None or not says(found, address):
            bad.append(f"where {send.text()!r} opened nothing, the words are lost or no address given")
    found.reject()
    if len(opened) != 2 or not gone():
        bad.append(f"the two buttons opened {opened}, or the dialog did not close")
    first = "A shorter & better idea?"
    for link, to, holds in (
            (opened[0], "mailto:ant.schemel@gmail.com", {
                "subject": f"demoreel: {first}",
                "body": f"{first}\r\nWith a #second line, é.\r\n\r\n"
                        + description.replace("\n", "\r\n")}),
            (opened[-1], d.NEW_ISSUE, {
                "title": first,
                "body": f"{first}\nWith a #second line, é.\n\n~~~~~~\n{description}\n~~~~~~\n"})):
        parts = urllib.parse.urlsplit(link)
        asked = dict(urllib.parse.parse_qsl(parts.query, strict_parsing=True))
        if (parts._replace(query="").geturl(), asked) != (to, holds):
            bad.append(f"what is sent would hold {asked} at {link}")
        if "+" in parts.query:
            bad.append(f"a mail program shows this link's spaces as +: {link}")
        if QtCore.QUrl.fromEncoded(link.encode()).toEncoded().data().decode() != link:
            bad.append(f"Qt changes the link on its way out: {link}")


def check_stop_fails(window):
    """DEMO-0384: a stop child that cannot start leaves Stop, and closing the
    window, working."""
    window.command.setText("xclock")
    window.script = os.environ["STANDIN_LONG"]
    window.start_run()
    settle(lambda: window.record_child is not None
           and window.record_child.state() == QtCore.QProcess.ProcessState.Running, 5)
    made = window.child

    def broken(args):
        process = made(args)
        process.setProgram(os.environ["STANDIN_LONG"] + ".missing")
        return process

    window.child = broken
    window.close()
    settle(lambda: window.stop_child is None, 5)
    if window.stop_child is not None or window.closing:
        bad.append("a stop that could not start left the window waiting on it")
    elif "No such file" not in window.status.text():
        bad.append(f"a stop that could not start was not reported: {window.status.text()!r}")
    window.child = made
    window.stop_run()
    if window.stop_child is None:
        bad.append("after a stop that could not start, Stop does nothing")
    settle(lambda: window.stop_child is None, 5)
    open(window.script + ".refuses", "w").close()
    d.WINDOW_STOP_RETRY_MS = 60000
    window.close()
    if "before the window closes" not in window.status.text():
        bad.append(f"closing during a run says {window.status.text()!r}")
    # Whichever ends last closes the window: the run, where a stop has failed and
    # waits to be sent again, or the stop.
    settle(lambda: window.stop_child is None, 10)
    window.record_child.kill()
    settle(lambda: window.record_child is None, 10)
    if window.isVisible():
        bad.append("a window closed during its run stayed open once the run had ended")
    os.remove(window.script + ".refuses")
    window.closing = False
    window.show()
    window.start_run()
    settle(lambda: window.record_child is not None
           and window.record_child.state() == QtCore.QProcess.ProcessState.Running, 5)
    window.close()
    window.record_child.kill()
    settle(lambda: window.record_child is None and window.stop_child is None, 10)
    if window.isVisible():
        bad.append("a window closed during its run stayed open once the stop had returned")

    from unittest.mock import Mock, patch
    for when in ("before scheduling", "after scheduling"):
        with patch.multiple(window, record_child=object(), stop_child=None, closing=False,
                            run_name="first", child=Mock()):
            with patch.object(QtCore.QTimer, "singleShot") as timer:
                window.stop_run()
                finished = window.stop_child.finished.connect.call_args.args[0]
                if when == "before scheduling":
                    window.run_name = "second"
                finished(1, QtCore.QProcess.ExitStatus.NormalExit)
                window.run_name = "second"
                if timer.called:
                    timer.call_args.args[1]()
                if window.child.call_count != 1:
                    bad.append(f"a failed Stop targeted the next run when it changed {when}")


def check_crash(window):
    """DEMO-0414: a record child that crashed is said to have, with no exit
    status, which means nothing after a crash."""
    # What a run says as it goes, each in its own words.
    for event, text in (({"event": "time", "left": 3}, "recording, 3s left"),
                        ({"event": "time", "elapsed": 65}, "recording for 1:05"),
                        ({"event": "finishing"}, "Finishing the video…")):
        window.on_event(event["event"], event)
        if window.status.text() != text:
            bad.append(f"on {event} the window says {window.status.text()!r}")
    window.command.setText("xclock")
    run_with(window, os.environ["STANDIN_CRASH"])
    text = window.error.toPlainText()
    if "exit status" in text or "crash" not in text or "last words" not in text:
        bad.append(f"after a crash the window says {text!r}")


def check_folder(window):
    """DEMO-0403, INV-13: the folder is judged off the window's thread, and
    Record follows what it found."""
    import threading
    if looked_early:
        bad.append(f"a folder was looked at before the window showed: {looked_early}")
    # The Videos folder this check names is not there, so home takes its place.
    home = os.path.expanduser("~")
    settle(lambda: window.folder.text() == home, 5)
    if window.folder.text() != home:
        bad.append(f"with no Videos folder, the video goes in {window.folder.text()!r}, not {home!r}")
    # And where home itself is no folder, the window says so.
    window.folder_default = window.folder_looking = home
    window.folder_found(home, False)
    if window.folder_problem.text() != "This is not a folder.":
        bad.append("Record waits on a home folder that is not there, and says nothing")
    settle(lambda: not window.folder_problem.isVisibleTo(window), 10)
    window.command.setText("xclock")
    on_main = []

    def spy(function):
        def spied(*args, **kwargs):
            if threading.current_thread() is threading.main_thread():
                on_main.append(function.__name__)
            return function(*args, **kwargs)
        return spied

    real = os.stat, os.path.isdir, os.path.exists, os.access, os.scandir, os.listdir
    os.stat, os.path.isdir, os.path.exists, os.access, os.scandir, os.listdir = map(spy, real)
    try:
        here = os.path.dirname(os.environ["STANDIN"])
        for folder, works in ((os.path.join(here, "missing"), False), (here, True)):
            window.folder.setText(folder)
            settle(lambda: window.record.isEnabled() == works
                   and window.folder_problem.isVisibleTo(window) != works, 5)
            if window.record.isEnabled() != works:
                bad.append(f"Record is {'dis' if works else 'en'}abled for the folder {folder}")
    finally:
        os.stat, os.path.isdir, os.path.exists, os.access, os.scandir, os.listdir = real
    if on_main:
        bad.append(f"the folder was looked at on the window's thread: {sorted(set(on_main))}")
    # Record waits while a look is out, and a folder typed meanwhile is looked
    # at once that look answers.
    gate, isdir = threading.Event(), os.path.isdir

    def slow(path):
        gate.wait(10)
        return isdir(path)

    os.path.isdir = slow
    try:
        window.folder.setText(os.path.join(here, "also-missing"))
        QtWidgets.QApplication.processEvents()
        window.folder.setText(os.path.dirname(here))
        QtWidgets.QApplication.processEvents()
        if window.record.isEnabled():
            bad.append("Record is enabled before the folder has been looked at")
        gate.set()
        settle(window.record.isEnabled, 5)
        if not window.record.isEnabled():
            bad.append("a folder typed while a look was out was never looked at")
    finally:
        gate.set()
        os.path.isdir = isdir
    # DEMO-0501: a look that never answers says what Record waits for, and
    # holds up no other folder.
    stuck, held = os.path.join(here, "stuck"), threading.Event()
    answers, looks = [], []

    def stuck_isdir(path):
        looks.append(path)
        if path == stuck:
            held.wait(30)
            return False
        return isdir(path)

    def answered(path, _):
        answers.append(path)

    window.folder_checked.connect(answered, QtCore.Qt.ConnectionType.QueuedConnection)
    os.path.isdir = stuck_isdir
    try:
        window.folder.setText(stuck)
        settle(lambda: window.folder_problem.text() != "", 5)
        if window.folder_problem.text() != "Checking the folder…":
            bad.append(f"a folder that does not answer is explained as "
                       f"{window.folder_problem.text()!r}")
        window.folder.setText(here)
        settle(window.record.isEnabled, 5)
        if not window.record.isEnabled():
            bad.append("a folder that never answers keeps the next one from being looked at")
        # An earlier refusal may already have scheduled a retry.
        window.folder_again.stop()
        seen = looks.count(here)
        held.set()
        settle(lambda: stuck in answers, 5)
        if stuck not in answers:
            bad.append("the held folder look did not answer")
        elif (not window.record.isEnabled() or window.folder_problem.text()
              or window.folder_looking is not None or window.folder_again.isActive()
              or looks.count(here) != seen):
            bad.append("a late answer from the stuck folder changed the current folder's check")
    finally:
        held.set()
        os.path.isdir = isdir
        window.folder_checked.disconnect(answered)
    # DEMO-0501: a folder made after it was refused is found without typing.
    late = os.path.join(here, "made-late")
    window.folder.setText(late)
    settle(lambda: window.folder_problem.text() == "This is not a folder.", 5)
    os.mkdir(late)
    settle(window.record.isEnabled, 10)
    if not window.record.isEnabled():
        bad.append("a folder made after it was refused is still refused")
    os.rmdir(late)


def check_argv(window):
    """DEMO-0086 INV-7: an installed app or a chosen file goes into the text
    field, and the command Record runs is the argv it was, whatever it holds."""
    argvs = [["/opt/My App/app", "two words"], ['say "hi"', "it's"], ["$HOME", "a\\b"],
             ["line\nbreak", "tab\there"], ["a;b", "&&", "|", "`x`"], ["", "-x", "--"]]
    for argv in argvs:
        item = QtWidgets.QListWidgetItem("an app")
        item.setData(QtCore.Qt.ItemDataRole.UserRole, argv)
        window.use_app(item)
        got, problem = window.app_argv()
        if got != argv:
            bad.append(f"the app {argv} came back from the text field as {got} ({problem})")
    for path in ("/opt/My App/app", "it's \"here\"", "$HOME;`x`"):
        window.pick_program()
        settle(lambda: window.findChild(QtWidgets.QFileDialog) is not None, 5)
        dialog = window.findChild(QtWidgets.QFileDialog)
        if dialog is None:
            bad.append("the program-file dialog did not open")
            return
        dialog.fileSelected.emit(path)
        dialog.reject()
        QtCore.QCoreApplication.sendPostedEvents(None, QtCore.QEvent.Type.DeferredDelete)
        settle(lambda: window.findChild(QtWidgets.QFileDialog) is None, 5)
        got, problem = window.app_argv()
        if got != [path]:
            bad.append(f"the chosen file {path!r} came back from the text field as {got} ({problem})")


def check_apps(window):
    """DEMO-0404: the list is in the language's order, not by code point."""
    names = [window.apps.item(row).text() for row in range(window.apps.count())]
    if names != ["Äpfel", "beta", "Zebra"]:
        bad.append(f"the list runs {names}, not Äpfel, beta, Zebra")


def check(*_):
    window = next(w for w in QtWidgets.QApplication.topLevelWidgets() if hasattr(w, "said"))
    if mode.startswith("SIG"):
        import signal
        ran.append(mode)

        def expired():
            bad.append(f"{mode} did not close the window")
            QtWidgets.QApplication.quit()

        QtCore.QTimer.singleShot(5000, expired)
        QtCore.QTimer.singleShot(0, lambda: os.kill(os.getpid(), signal.Signals[mode]))
        return real_exec()
    if mode == "folder":
        os.stat, os.path.isdir, os.path.exists, QtCore.QDir.exists = early_functions
    settle(window.apps.isEnabled)
    if mode == "names":
        check_names(window)
    elif mode == "pseudo":
        check_pseudo(window)
    elif mode == "rtl" and window.layoutDirection() != QtCore.Qt.LayoutDirection.RightToLeft:
        bad.append(f"the layout runs {window.layoutDirection()} under a right-to-left catalog")
    elif mode == "remembers":
        check_remembers(window)
    elif mode == "steps":
        check_steps(window)
    elif mode == "focus":
        check_focus(window)
    elif mode == "clicks":
        check_clicks(window)
    elif mode == "report":
        check_report(window)
    elif mode == "described":
        check_described(window)
    elif mode == "stopfails":
        check_stop_fails(window)
    elif mode == "crash":
        check_crash(window)
    elif mode == "folder":
        check_folder(window)
    elif mode == "apps":
        check_apps(window)
    elif mode == "argv":
        check_argv(window)
    elif mode != "rtl":
        raise SystemExit(f"no check of the window is named {mode}")
    ran.append(mode)
    window.close()
    return 0


looked_early = []
if mode == "folder":  # DEMO-0501: on a sleeping drive, a look here delays the window
    import threading
    videos = QtCore.QStandardPaths.writableLocation(QtCore.QStandardPaths.StandardLocation.MoviesLocation)
    folders = {videos, os.path.expanduser("~")} - {""}
    early_functions = os.stat, os.path.isdir, os.path.exists, QtCore.QDir.exists

    def early_spy(function):
        def spied(path, *args, **kwargs):
            if isinstance(path, QtCore.QDir):
                folder = path.filePath(args[0]) if args else path.path()
            else:
                folder = os.fsdecode(path) if not isinstance(path, int) else ""
            if folder in folders and threading.current_thread() is threading.main_thread():
                looked_early.append((function.__name__, folder))
            return function(path, *args, **kwargs)
        return spied

    os.stat, os.path.isdir, os.path.exists, QtCore.QDir.exists = map(early_spy, early_functions)
ran = []


def slot_raised(*error):
    """Qt prints an exception raised in a slot and carries on."""
    sys.__excepthook__(*error)
    bad.append(f"an exception: {error[1]!r}")


sys.excepthook = slot_raised
real_exec = QtWidgets.QApplication.exec
QtWidgets.QApplication.exec = check
try:
    d.cmd_window(None)
except SystemExit as exc:  # cmd_window may end on one, and that is no verdict
    if exc.code not in (None, 0):
        bad.append(exc.code)
if not ran:
    bad.append(f"the {mode} check did not run to its end")
for line in bad:
    print(line, file=sys.stderr)
sys.exit(1 if bad else 0)
EOF
# Qt warns on stderr under the gate's LC_ALL=C; C.UTF-8 is English too.
window_check() {  # MODE DEMOREEL [ENV...]
    local mode=$1 script=$2
    shift 2
    env QT_QPA_PLATFORM=offscreen "$@" python3 "$tmp/window_check.py" "$script" "$mode"
}
if python3 -c 'import PySide6.QtWidgets' 2>/dev/null; then
    have_pyside=1
else
    have_pyside=
fi
# end setup

step "the window: its menu entry"
# DEMO-0091. The entry install.sh places opens the window under the icon
# placed beside it, and the window names that entry as its own, which is how a
# Wayland taskbar finds the icon.
app_id=io.github.milnet01.demoreel
if command -v desktop-file-validate >/dev/null; then
    desktop-file-validate "data/$app_id.desktop" || exit 1
else
    skipped "the menu entry's validation: no desktop-file-validate"
fi
grep -qx 'Exec=demoreel window' "data/$app_id.desktop" \
    || { echo "the menu entry does not run demoreel window" >&2; exit 1; }
grep -qx "Icon=$app_id" "data/$app_id.desktop" \
    || { echo "the menu entry does not name the icon $app_id" >&2; exit 1; }
python3 -c 'import sys, xml.etree.ElementTree as e; e.parse(sys.argv[1])' "data/$app_id.svg" \
    || { echo "the icon is not well-formed SVG" >&2; exit 1; }
grep -qF "setDesktopFileName(\"$app_id\")" demoreel \
    || { echo "the window does not name $app_id as its desktop entry" >&2; exit 1; }
echo "the menu entry opens the window, and both name $app_id"

step "the window: remembers nothing"
# needs walk window
# DEMO-0086 INV-9. A settings file is the config file README rules out. A Qt
# file dialog writes one as it closes, so the window points Qt's settings at a
# folder it removes; that is the one place QSettings may be named.
python3 - <<EOF
$WINDOW_FUNCTIONS_PY
parents = {child: node for node in ast.walk(tree) for child in ast.iter_child_nodes(node)}
bad = [node.lineno for node in ast.walk(tree)
       if isinstance(node, ast.Attribute) and node.attr == "QSettings"
       and not (isinstance(parents.get(node), ast.Attribute)
                and parents[node].attr in ("setPath", "Format", "Scope"))]
bad += [n.lineno for n in ast.walk(tree) if isinstance(n, ast.Name) and n.id == "QSettings"]
if bad:
    raise SystemExit(f"QSettings is used other than to move its path, on lines {bad}")
EOF
if [ -n "$have_pyside" ]; then
    mkdir -p "$tmp/window-config" "$tmp/window-data"
    window_check remembers ./demoreel LC_ALL=C.UTF-8 XDG_CONFIG_HOME="$tmp/window-config" \
        XDG_DATA_HOME="$tmp/window-data"
    left=$(find "$tmp/window-config" "$tmp/window-data" -mindepth 1)
    [ -z "$left" ] || { echo "the window left files behind: $left" >&2; exit 1; }
    for sig in SIGINT SIGTERM SIGHUP; do
        mkdir -p "$tmp/window-$sig"
        status=0
        window_check "$sig" ./demoreel LC_ALL=C.UTF-8 TMPDIR="$tmp/window-$sig" || status=$?
        left=$(find "$tmp/window-$sig" -maxdepth 1 -name 'demoreel-window-*')
        if [ "$status" -ne 0 ] || [ -n "$left" ]; then
            echo "the window on $sig exited $status and left '${left##*/}'" >&2
            exit 1
        fi
    done
    echo "the window, a changed field and a cancelled file dialog wrote nothing"
else
    skipped "PySide6 cannot be imported, so the window was not built to see what it writes"
fi

step "the window: every control is named and reachable"
# needs window
# DEMO-0086 INV-11, INV-12 and INV-14: a name for a screen reader on every
# control, a Tab chain through all of them, every text translated, right to
# left under such a catalog, and the form starting at record's defaults.
if [ -n "$have_pyside" ]; then
    window_check names ./demoreel LC_ALL=C.UTF-8
    pseudo_copy "$tmp/window-zz" zz
    pseudo_copy "$tmp/window-he" he
    window_check pseudo "$tmp/window-zz/demoreel" "${PSEUDO_ENV[@]}"
    window_check rtl "$tmp/window-he/demoreel" "${PSEUDO_ENV[@]/LANGUAGE=zz/LANGUAGE=he}"
    echo "every control is named and reachable, translated, right to left in Hebrew,"
    echo "and the form starts at record's defaults"
else
    skipped "PySide6 cannot be imported, so the window's controls were not checked"
fi

step "the window: commands survive the text field"
# needs window
# DEMO-0086 INV-7, through the window's own use_app, its file dialog and
# app_argv, which is what Record runs.
if [ -n "$have_pyside" ]; then
    window_check argv ./demoreel LC_ALL=C.UTF-8
    echo "every argv comes back from the text field as it went in"
else
    skipped "PySide6 cannot be imported, so no command went through the text field"
fi

step "the window: scripted steps"
# needs window
# DEMO-0088. A step is checked as record would read it: parse_step's own
# refusal, without its prefix, and a step --steps would read as two lines is
# refused, whatever character breaks it.
python3 - <<'EOF'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
rows = [("wait 2", None), ("click 400 300 right", None), ("type it's \"$HOME\"  x", None),
        ("click here", "cannot read the step"), ("jump 2", "unknown action"),
        ("type \udcff", "not UTF-8")]
rows += [(f"type one{c}two", "line break") for c in "\n\r\x0b\x0c\x1c\x1d\x1e\x85  "]
rows += [("type one\n", "line break")]
bad = []
for step, want in rows:
    got = d.window_step_problem(step)
    if (got is None) != (want is None) or (want and want not in got) or (
            got and got.startswith("demoreel:")):
        bad.append(f"{step!r} gave {got!r}, not one saying {want!r}")
for line in bad:
    print(line, file=sys.stderr)
sys.exit(1 if bad else 0)
EOF
# The window, with a stand-in for demoreel that writes down what it was handed.
if [ -n "$have_pyside" ]; then
# setup standin
    cat >"$tmp/standin.py" <<'EOF'
import json, sys
with open(sys.argv[0] + ".got", "w", encoding="utf-8") as f:
    json.dump({"argv": sys.argv[1:], "stdin": sys.stdin.buffer.read().decode("utf-8")}, f)
print(json.dumps({"event": "done", "path": "/nowhere.mp4"}), flush=True)
EOF
# end setup
    window_check steps ./demoreel LC_ALL=C.UTF-8 STANDIN="$tmp/standin.py"
    echo "each step is checked as record reads it, the command shows it as -a,"
    echo "and Record hands the steps over on standard input"
else
    echo "each step is checked as record reads it"
    skipped "PySide6 cannot be imported, so the window's steps list was not built"
fi

step "the window: focus follows the run"
# needs window standin
# DEMO-0090, DEMO-0086 INV-15: a control disabled while it holds focus hands
# focus to the first field, which a screen reader names and the magnifier
# jumps to. The announcements and a real screen reader stay a check by hand.
if [ -n "$have_pyside" ]; then
# setup failure
    cat >"$tmp/standin-fails.py" <<'EOF'
import json, sys
with open(sys.argv[0] + ".got", "w", encoding="utf-8") as f:
    json.dump({"argv": sys.argv[1:], "stdin": sys.stdin.buffer.read().decode("utf-8")}, f)
print(json.dumps({"event": "error", "text": "it failed"}), flush=True)
sys.exit(1)
EOF
# end setup
    window_check focus ./demoreel LC_ALL=C.UTF-8 STANDIN="$tmp/standin.py" \
        STANDIN_FAILS="$tmp/standin-fails.py"
    echo "from Record, focus goes to Stop, then to Open the video or to the error"
else
    skipped "PySide6 cannot be imported, so the window was not built to follow its focus"
fi

step "the window: clicks for each common task"
# needs window
# DEMO-0264, DEMO-0086 INV-16. Counted with mouse events sent to the window, on
# a stand-in that records until it is told to stop.
if [ -n "$have_pyside" ]; then
    cat >"$tmp/standin-stops.py" <<'EOF'
import json, os, sys, time
flag = sys.argv[0] + ".stop"
if sys.argv[1:2] == ["stop"]:
    open(flag, "w").close()
    sys.exit()
print(json.dumps({"event": "note", "text": "on"}), flush=True)
for _ in range(300):
    if os.path.exists(flag):
        break
    time.sleep(0.05)
os.remove(flag)
print(json.dumps({"event": "done", "path": "/nowhere.mp4"}), flush=True)
EOF
# setup applications
    rm -rf "$tmp/apps-clicks"
    mkdir -p "$tmp/apps-clicks/applications"
    for name in Alpha beta Zebra; do
        printf '[Desktop Entry]\nType=Application\nExec=true %s\nName=%s\n' "$name" "$name" \
            >"$tmp/apps-clicks/applications/$name.desktop"
    done
# end setup
    window_check clicks ./demoreel LC_ALL=C.UTF-8 STANDIN_STOPS="$tmp/standin-stops.py" \
        XDG_DATA_HOME="$tmp/apps-clicks" XDG_DATA_DIRS="$tmp/apps-clicks/none"
    echo "four clicks record an installed application and open the video, two add a"
    echo "step, the keyboard needs no Tab, and Record stays in view in a short window"
else
    skipped "PySide6 cannot be imported, so no click was counted"
fi

step "the window: a screen reader is told what the form came to"
# needs window applications
# DEMO-0490, DEMO-0086 INV-17. Heard with Orca: without these a search said
# nothing of what it found, and a refused step nothing of why. The step above
# made the applications.
if [ -n "$have_pyside" ]; then
    window_check described ./demoreel LC_ALL=C.UTF-8 \
        XDG_DATA_HOME="$tmp/apps-clicks" XDG_DATA_DIRS="$tmp/apps-clicks/none"
    echo "the search tells what it found, and each field why it cannot be used"
else
    skipped "PySide6 cannot be imported, so nothing was told to a screen reader"
fi

step "the window: an idea or a problem goes out as shown"
# needs window failure
# DEMO-0276, DEMO-0086 INV-18. What a person reads in the dialog is all that each
# link holds, and nothing opens but on its button. No browser or mail program is
# started here.
if [ -n "$have_pyside" ]; then
    window_check report ./demoreel LC_ALL=C.UTF-8 STANDIN_FAILS="$tmp/standin-fails.py"
    echo "each link holds the two fields and no more, and Close opens nothing"
else
    skipped "PySide6 cannot be imported, so no report was written"
fi
python3 - "$tmp" <<'WINDOWREPORTPY'
import importlib.machinery, importlib.util, os, sys
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
home = Path(sys.argv[1], "report-home")
target = home.with_name("report-target")
target.mkdir()
home.symlink_to(target, target_is_directory=True)
os.environ["HOME"] = str(home)
bad = []
paths = f"{home}/a, {target}/b, {home}-other/c"
if d.window_error_for_report(paths) != f"~/a, ~/b, {home}-other/c":
    bad.append("the report did not mask both spellings of home and preserve the sibling")
for code in ("he", "ar"):
    d.use_languages([code])
    message = d.tr("could not write to {path}: {reason}.", path=home / "b", reason="test")
    if d.FIRST_STRONG_ISOLATE not in message:
        sys.exit(f"the {code} control message had no isolates")
    report = d.window_error_for_report(message)
    expected = message.replace(d.FIRST_STRONG_ISOLATE, "").replace(d.POP_DIRECTIONAL_ISOLATE, "")
    if report != expected.replace(str(home), "~"):
        bad.append(f"the {code} report did not drop the message's direction isolates")
if bad:
    sys.exit("\n".join(bad))
WINDOWREPORTPY

step "the window: a run or a stop that goes wrong"
# needs window standin
# DEMO-0384, DEMO-0403, DEMO-0404, DEMO-0414. A stop that cannot start is
# reported and leaves Stop working; a crashed run says so; the folder is looked
# at off the window's thread; the app list is in the language's order.
if [ -n "$have_pyside" ]; then
    cat >"$tmp/standin-long.py" <<'EOF'
import os, sys, time
if sys.argv[1:2] != ["stop"]:
    time.sleep(30)
elif os.path.exists(sys.argv[0] + ".refuses"):
    sys.exit(1)
EOF
    cat >"$tmp/standin-crash.py" <<'EOF'
import os, signal, sys
open(sys.argv[0] + ".got", "w").write('{"argv": [], "stdin": ""}')
print("last words", file=sys.stderr, flush=True)
os.kill(os.getpid(), signal.SIGKILL)
EOF
    window_check stopfails ./demoreel LC_ALL=C.UTF-8 STANDIN_LONG="$tmp/standin-long.py"
    window_check crash ./demoreel LC_ALL=C.UTF-8 STANDIN_CRASH="$tmp/standin-crash.py"
    mkdir -p "$tmp/window-novideos"
    printf 'XDG_VIDEOS_DIR="%s"\n' "$tmp/window-novideos/missing" \
        >"$tmp/window-novideos/user-dirs.dirs"
    window_check folder ./demoreel LC_ALL=C.UTF-8 STANDIN="$tmp/standin.py" \
        XDG_CONFIG_HOME="$tmp/window-novideos"
    rm -rf "$tmp/apps-order"
    mkdir -p "$tmp/apps-order/applications"
    for name in Zebra Äpfel beta; do
        printf '[Desktop Entry]\nType=Application\nExec=true\nName=%s\n' "$name" \
            >"$tmp/apps-order/applications/$name.desktop"
    done
    window_check apps ./demoreel LC_ALL=en_US.UTF-8 XDG_DATA_HOME="$tmp/apps-order" \
        XDG_DATA_DIRS="$tmp/apps-order/none"
    echo "a failed stop is reported, a crash is named, the folder is judged off"
    echo "the window's thread, and the apps are in the language's order"
else
    skipped "PySide6 cannot be imported, so the window's failures were not built"
fi

step "the window: recorded by demoreel, Record and Stop pressed"
# needs recording window
# DEMO-0092. The window runs on a run's private display, and xdotool presses
# Record and then Stop by key, as focus moves to each. The app is picked from the
# installed applications by typing its name and Enter, after a wait taken to be
# long enough to read the list: Enter before that does nothing. The window's own
# run starts a display of its own. Its video must appear while the window is
# still open: once the outer run ends, a run the window started finishes on
# its parent's death (INV-10), which would hide a Stop that did nothing.
# Unstopped, the run lasts record's default 30 seconds. The keys need no wait
# between them: Stop asks again until the run it stops has started.
window_recorded() {  # DEMOREEL
    local dir=$tmp/window-rec status=0 inner=
    rm -rf "$dir"
    mkdir -p "$dir/config" "$dir/videos" "$dir/data/applications"
    printf '[Desktop Entry]\nType=Application\nExec=xclock\nName=Gate clock\n' \
        >"$dir/data/applications/gate-clock.desktop"
    printf 'XDG_VIDEOS_DIR="%s"\n' "$dir/videos" >"$dir/config/user-dirs.dirs"
    env LC_ALL=C.UTF-8 XDG_CONFIG_HOME="$dir/config" XDG_DATA_HOME="$dir/data" "$1" record -n "${GATE_RUN}window" \
        -d 0 -s 1000x1000 -o "$dir/window.mp4" --app-log "$dir/app.log" \
        -a "wait 4" -a "type gate clock" -a "key Return" -a "key space" -a "key space" -- "$(realpath "$1")" window >/dev/null 2>"$dir/record.err" &
    local recorder=$!
    for _ in $(seq 300); do
        inner=$(find "$dir/videos" -name 'xclock-*.mp4')
        [ -n "$inner" ] && break
        sleep 0.1
    done
    "$1" stop "${GATE_RUN}window" >/dev/null 2>&1 || status=1
    wait "$recorder" || status=1
    if [ -z "$inner" ]; then
        echo "the window made no video within 30 seconds of Record and Stop" >&2
        tail -n 20 "$dir/record.err" "$dir/app.log" >&2
        return 1
    fi
    if [ "$status" != 0 ]; then
        echo "the run recording the window failed:" >&2
        cat "$dir/record.err" >&2
        return 1
    fi
    python3 - "$1" "$inner" "$dir/window.mp4" <<'EOF'
import importlib.machinery, importlib.util, subprocess, sys
loader = importlib.machinery.SourceFileLoader("demoreel", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
inner, outer = sys.argv[2], sys.argv[3]
length = float(subprocess.run(
    ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", inner],
    capture_output=True, text=True, check=True).stdout)
if length >= 20:
    sys.exit(f"the window's video lasts {length:.1f}s: Stop did not end it")
for name, video in (("the window's video", inner), ("the video of the window", outer)):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-sseof", "-1", "-i", video,
                          "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "gray", "-"],
                         capture_output=True, check=True, stdin=subprocess.DEVNULL).stdout
    if not raw or d.frame_is_flat(raw):
        sys.exit(f"the last frame of {name} is flat")
EOF
}
if [ -n "$have_pyside" ]; then
    window_recorded ./demoreel || exit 1
    echo "the window, recorded, pressed Record and Stop by key and made a video,"
    echo "and neither video ends flat"
else
    skipped "PySide6 cannot be imported, so the window was not recorded"
fi

step "stop finds a run whose ffmpeg is slow to answer"
# needs recording
# DEMO-0165. A run asked ffmpeg for its encoders before it could be stopped,
# and on a loaded machine a stop sent then gave up after STOP_GRACE. An
# ffmpeg 3s slow to list them, against STOP_GRACE's 1s, makes that certain.
# Its marker says the run has asked. Waiting for the run's state file instead
# would hide the fault: with it, that file came once ffmpeg had answered.
mkdir -p "$tmp/slowstop"
printf '#!/bin/sh\ncase "$*" in *-encoders*) : >"%s"; sleep 3 ;; esac\nexec %s "$@"\n' \
    "$tmp/slowstop/asked" "$(command -v ffmpeg)" >"$tmp/slowstop/ffmpeg"
chmod +x "$tmp/slowstop/ffmpeg"
PATH="$tmp/slowstop:$PATH" ./demoreel record -o "$tmp/slowstop.mp4" -d 0 \
    -n "${GATE_RUN}slow" -s 640x480 -- xclock >/dev/null 2>"$tmp/slowstop.err" &
recorder=$!
for _ in $(seq 1 600); do
    [ ! -e "$tmp/slowstop/asked" ] || break
    sleep 0.05
done
[ -e "$tmp/slowstop/asked" ] || {
    echo "the run never asked ffmpeg for its encoders" >&2
    kill "$recorder"; wait "$recorder" || true; cat "$tmp/slowstop.err" >&2; exit 1; }
stopped=$(./demoreel stop "${GATE_RUN}slow") || {
    echo "stop missed a run still asking ffmpeg for its encoders" >&2
    kill "$recorder"; wait "$recorder" || true; exit 1; }
wait "$recorder" || {
    echo "the run stopped while ffmpeg was slow exited non-zero:" >&2
    cat "$tmp/slowstop.err" >&2; exit 1; }
[ "$stopped" = "$tmp/slowstop.mp4" ] && ffprobe -v error "$tmp/slowstop.mp4" || {
    echo "stop printed '$stopped', and it is not a finished video" >&2; exit 1; }
echo "stop found a run while ffmpeg was still listing its encoders"

step "Ctrl+C finishes a recording, and the blank check still runs"
# needs recording
# DEMO-0054. A terminal sends Ctrl+C's SIGINT to the whole foreground process
# group. Xvfb was in that group and went down with it, so the app died too and
# the end-of-run blank check was skipped as if the app had closed itself. The
# second run draws nothing: it must fail on the blank check, which it can only
# reach if the display outlived the Ctrl+C.
python3 - "$tmp" <<'CTRLCPY'
import os, signal, subprocess, sys, time

tmp = sys.argv[1]


def ctrl_c(name, app, extra=()):
    err = f"{tmp}/{name}.err"
    with open(err, "w") as errfile:
        run = subprocess.Popen(
            ["./demoreel", "record", "-n", os.environ['GATE_RUN'] + "main", "-o", f"{tmp}/{name}.mp4",
             "-d", "0", "-s", "320x240", *extra, "--", *app],
            stdout=subprocess.PIPE, stderr=errfile, start_new_session=True)
        for _ in range(300):
            time.sleep(0.1)
            if "recording :" in open(err).read():
                break
        else:
            run.terminate()  # its teardown unloads its sound sink; a SIGKILL would not
            run.wait(60)
            raise SystemExit(f"{name}: the run never started recording:\n"
                             + open(err).read())
        time.sleep(1)
        os.killpg(run.pid, signal.SIGINT)  # what a terminal's Ctrl+C sends
        out, _ = run.communicate(timeout=60)
    return run.returncode, out.decode().strip(), open(err).read()


status, out, err = ctrl_c("ctrlc", ["xclock"])
if status != 0 or out != f"{tmp}/ctrlc.mp4" or not os.path.getsize(out):
    raise SystemExit(f"Ctrl+C did not finish the video (exit {status}):\n{err}")
status, out, err = ctrl_c("ctrlcblank", ["sleep", "60"], ["--startup-timeout", "1"])
if status == 0 or "was blank at the end" not in err:
    raise SystemExit(f"after Ctrl+C the blank check did not run (exit {status}):\n{err}")
print("Ctrl+C leaves a finished video, and the end-of-run blank check still runs")
CTRLCPY

step "a closed terminal finishes the video and leaves nothing running"
# needs recording
# DEMO-0115. Closing a terminal sends its session SIGHUP. demoreel did not
# handle it: it died on the spot and left Xvfb running, and once it did handle
# it, ffmpeg -- in the same group -- died without writing its index, and the
# run printed the path of a file nothing could play. The run's stderr is a
# pseudo-terminal that is closed first, as a real one would be.
python3 - "$tmp" "$aside_xdg" <<'HUPPY'
import os, pty, signal, subprocess, sys, time
from pathlib import Path

tmp, aside_xdg = sys.argv[1:]


def servers(root):
    """The Xvfb servers started under `root`. Other sessions run demoreel
    too, so one matched by name alone may be theirs and outlive this run."""
    def ancestors(pid):
        while pid > 1:
            try:
                stat = Path(f"/proc/{pid}/stat").read_text()
            except OSError:
                return
            pid = int(stat.rsplit(")", 1)[1].split()[1])
            yield pid
    ps = subprocess.run(["pgrep", "-x", "Xvfb"], capture_output=True,
                        text=True).stdout.split()
    return [pid for pid in ps if root in ancestors(int(pid))]


def hang_up(args, ready, env=None):
    master, slave = pty.openpty()
    run = subprocess.Popen(["./demoreel", *args], stdout=subprocess.PIPE,
                           stderr=slave, start_new_session=True, env=env)
    os.close(slave)
    seen = b""
    for _ in range(300):
        time.sleep(0.1)
        try:
            seen += os.read(master, 4096)
        except OSError:
            pass
        if ready in seen:
            break
    else:
        run.terminate()  # its own teardown takes its display down; a SIGKILL would not
        run.wait(60)
        raise SystemExit(f"never saw {ready!r}:\n{seen.decode(errors='replace')}")
    time.sleep(1)
    started = servers(run.pid)
    os.close(master)                 # the terminal goes away...
    os.killpg(run.pid, signal.SIGHUP)  # ...and its session is hung up
    out, _ = run.communicate(timeout=60)
    time.sleep(1)
    left = [pid for pid in started if os.path.exists(f"/proc/{pid}")]
    if not started or left:
        raise SystemExit(f"{args[0]}: Xvfb {started}, still running after: {left}")
    return run.returncode, out.decode().strip()


video = f"{tmp}/hup.mp4"
status, out = hang_up(["record", "-n", os.environ['GATE_RUN'] + "main", "-o", video, "-d", "0", "-s",
                       "320x240", "--", "xclock"], b"recording :")
readable = subprocess.run(["ffprobe", "-v", "error", video],
                          capture_output=True).returncode == 0
if status != 0 or out != video or not readable:
    raise SystemExit(f"record: exit {status}, stdout {out!r}, playable {readable}")
# A failed shot keeps its folder, and nobody could read where here: it goes with
# $tmp, so the state directory is the gate's own.
hang_up(["shot", "-o", f"{tmp}/hup.png", "-s", "320x240",
         "--startup-timeout", "1", "--settle", "30", "--", "sleep", "60"], b"no window",
        {**os.environ, "XDG_RUNTIME_DIR": aside_xdg})
print("a hung-up run finishes a playable video, and nothing is left running")
HUPPY

step "a terminal sees the countdown, and a script sees nothing new"
# needs recording
# DEMO-0053. On a terminal, one line counts down in place and a summary
# follows. Anywhere else stderr must be exactly what it was: callers such as
# Claude sessions read it, and a stream of carriage returns is noise to them.
python3 - "$tmp" <<'TTYPY'
import os, pty, subprocess, sys

tmp = sys.argv[1]
args = ["./demoreel", "record", "-n", os.environ['GATE_RUN'] + "main", "-d", "2", "-s", "320x240"]
master, slave = pty.openpty()
run = subprocess.Popen([*args, "-o", f"{tmp}/tty.mp4", "--", "xclock"],
                       stdout=subprocess.PIPE, stderr=slave)
os.close(slave)
seen = b""
while True:
    try:
        chunk = os.read(master, 4096)
    except OSError:  # EIO once the run has closed its end
        break
    if not chunk:
        break
    seen += chunk
run.communicate()
os.close(master)
text = seen.decode(errors="replace")
if run.returncode != 0 or "s left" not in text or "s of video" not in text:
    raise SystemExit(f"no countdown or summary on a terminal:\n{text!r}")
plain = subprocess.run([*args, "-o", f"{tmp}/plain.mp4", "--", "xclock"],
                       capture_output=True, text=True)
if plain.returncode != 0 or "\r" in plain.stderr or "left" in plain.stderr:
    raise SystemExit(f"stderr off a terminal changed:\n{plain.stderr!r}")
print("a terminal gets the countdown and summary; a pipe gets neither")
TTYPY

step "a run reports cleanly: an error clears the countdown, --events with stdout closed, shot --settle 0, a long final copy"
# needs recording
# DEMO-0416. An error during a countdown was printed on the countdown's line.
# DEMO-0393. The copy that finishes a --gpu or --audio take had 60s whatever
# the take's size. DEMO-0413. shot sampled the display at --settle 0, which
# asks for no wait, and failed when that sample did. DEMO-0396. With stdout
# closed, --events' first event ended the run in a traceback.
python3 - "$tmp" <<'REPORTPY'
import importlib.machinery, importlib.util, os, pty, select, subprocess, sys
from pathlib import Path
from unittest.mock import patch

tmp = sys.argv[1]
failed = []

master, slave = pty.openpty()
child = subprocess.Popen([sys.executable, "-c",
    "import importlib.machinery as m, importlib.util as u\n"
    "l = m.SourceFileLoader('demoreel', './demoreel')\n"
    "d = u.module_from_spec(u.spec_from_loader('demoreel', l))\n"
    "l.exec_module(d)\n"
    "d.progress('7s left')\n"
    "d.die('gate stop')\n"], stderr=slave)
os.close(slave)
seen = b""
while select.select([master], [], [], 30)[0]:
    try:
        chunk = os.read(master, 4096)
    except OSError:  # EIO once the child has closed its end
        break
    if not chunk:
        break
    seen += chunk
else:
    child.kill()
    failed.append(f"the child printing a countdown and an error hung: {seen!r}")
child.wait()
os.close(master)
if b"7s left\r\x1b[Kdemoreel: gate stop" not in seen:
    failed.append(f"an error did not clear the countdown line first: {seen!r}")

loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)

# A stand-in copy that takes 2s, against a base bound cut to 1.2s: a 40 MB
# take must get the extra time, and a tiny one must still be held to the base.
bindir = Path(tmp, "slowcopy")
bindir.mkdir()
(bindir / "ffmpeg").write_text('#!/bin/sh\nfor a; do last=$a; done\nsleep 2\nprintf x >"$last"\n')
(bindir / "ffmpeg").chmod(0o755)
saved_path, saved_timeout = os.environ["PATH"], d.CALL_TIMEOUT
os.environ["PATH"] = f"{bindir}:{saved_path}"
d.CALL_TIMEOUT = 0.2
for size, should_finish in ((40_000_000, True), (100, False)):
    part = Path(tmp, f"slowcopy-{size}.part.mp4")
    with open(part, "wb") as f:
        f.truncate(size)
    try:
        d.finish_part(part, Path(tmp, f"slowcopy-{size}.mp4"), Path(tmp, f"slowcopy-{size}.log"),
                      ["-i", str(part), "-c", "copy"])
    except SystemExit as exc:
        if should_finish:
            failed.append(f"a {size}-byte take's 2s copy failed: {exc.code}")
    else:
        if not should_finish:
            failed.append(f"a {size}-byte take's 2s copy beat a 1.2s bound, so no bound held")
        elif part.read_bytes() != b"x":
            failed.append(f"a {size}-byte take's copy did not replace the part")
os.environ["PATH"], d.CALL_TIMEOUT = saved_path, saved_timeout

# A sampler that fails: --settle 0 must not ask it, and --settle 1 must still
# fail on it. Whether --settle 0's picture is drawn yet is not the question.
def copy(cmd, *, timeout, **kwargs):
    needed = 6 * d.CALL_TIMEOUT + 2 * part.stat().st_size / d.SLOWEST_COPY
    if timeout < needed:
        failed.append(f"a two-pass copy needs {needed:g}s but gets {timeout:g}s")
    Path(cmd[-1]).write_bytes(b"x")
    return subprocess.CompletedProcess(cmd, 0, b"", b"")

part = Path(tmp, "faststart.part.mp4")
with part.open("wb") as f:
    f.truncate(40_000_000)
with patch.object(subprocess, "run", copy):
    d.finish_part(part, Path(tmp, "faststart.mp4"), Path(tmp, "faststart.log"), ["-c", "copy"])

asked = []
def broken(*args, **kwargs):
    asked.append(args)
    raise d.SampleError("the gate's sampler is broken")
d.wait_until_drawn = broken
for settle in ("0", "1"):
    asked.clear()
    a = d.build_parser().parse_args(["shot", "-o", f"{tmp}/settle{settle}.png", "-s", "320x240",
                                     "--settle", settle, "--", "xclock"])
    try:
        d.cmd_shot(a)
    except SystemExit as exc:
        said = str(exc.code)
    else:
        said = ""
    if settle == "0" and asked:
        failed.append(f"shot --settle 0 sampled the display: {said}")
    if settle == "0" and (said or not Path(tmp, "settle0.png").stat().st_size):
        failed.append(f"shot --settle 0 took no picture: {said!r}")
    if settle == "1" and (not asked or "could not sample" not in said):
        failed.append(f"shot --settle 1 with a broken sampler did not fail on it: {said!r}")

if failed:
    print("\n".join(failed), file=sys.stderr)
    sys.exit(1)
print("an error clears the countdown; a long take's copy gets the time its size needs; shot --settle 0 samples nothing")
REPORTPY
set +e
./demoreel record --events -n "${GATE_RUN}main" -o "$tmp/nostdout.mp4" -d 1 -s 320x240 -- xclock \
    >&- 2>"$tmp/nostdout.err"
nostdout_status=$?
set -e
[ "$nostdout_status" -eq 0 ] && [ -s "$tmp/nostdout.mp4" ] && ! grep -q Traceback "$tmp/nostdout.err" || {
    echo "record --events with stdout closed exited $nostdout_status:" >&2
    cat "$tmp/nostdout.err" >&2
    exit 1
}
echo "record --events with stdout closed finishes its video"
if ! python3 -c '
import os, runpy, stat
pipe = os.pipe
def checked_pipe():
    for fd in range(3):
        assert stat.S_ISCHR(os.fstat(fd).st_mode), fd
    return pipe()
os.pipe = checked_pipe
runpy.run_path("demoreel", run_name="__main__")
' --version <&- >&- 2>&-; then
    echo "a standard descriptor was still closed when demoreel opened its stop pipe" >&2
    exit 1
fi

step "a held key is let go when a stop cuts the hold short"
# needs recording
# DEMO-0098. `hold KEY SECONDS` presses a key and waits. If a stop ends the
# wait and the keyup is skipped, the key stays down on the display for the
# rest of the run. A held key auto-repeats, so an xterm writing what it gets
# to a file shows it: letters arrive during the hold and must stop after.
python3 - "$tmp" <<'HOLDPY'
import importlib.machinery, importlib.util, os, signal, subprocess, sys, threading, time

tmp = sys.argv[1]
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
signal.signal(signal.SIGUSR1, demoreel._request_stop)

def settled(path, quiet=0.3, most=5):
    """The file's size once nothing has been added for `quiet` seconds: a fixed
    wait read xterm's late writes into the next slice."""
    size, since, end = -1, time.monotonic(), time.monotonic() + most
    while time.monotonic() < end:
        now = os.path.getsize(path)
        if now != size:
            size, since = now, time.monotonic()
        elif time.monotonic() - since >= quiet:
            break
        time.sleep(0.05)
    return size

# The gate's prefix on the name puts it in the teardown's Xvfb sweep.
displaylog = demoreel.state_dir() / f"{os.environ['GATE_RUN']}hold.display.log"
proc, display, auth = demoreel.start_xvfb(320, 240, os.environ['GATE_RUN'] + "hold", displaylog)
env = dict(os.environ, DISPLAY=display, XAUTHORITY=str(auth))
keys = f"{tmp}/held.txt"
app = subprocess.Popen(["xterm", "-e", "sh", "-c",
                        f"stty -icanon -echo min 1; cat > {keys}"],
                       env=env, start_new_session=True)
try:
    if demoreel.wait_for_window(env, app, 10) is None:
        raise SystemExit("the xterm never showed a window")
    # The shell makes the file after stty, so keys from here on are read raw.
    end = time.monotonic() + 20
    while not os.path.exists(keys) and time.monotonic() < end:
        time.sleep(0.05)
    if not os.path.exists(keys):
        raise SystemExit("the xterm's shell never started reading keys")

    def stop_once_repeating():
        # The stop waits for auto-repeat to show, not a fixed 1.5 s: a slow
        # keydown let it land first, and "auto-repeat is off" took the blame
        # (DEMO-0366). The cap keeps a broken repeat from holding 30 s.
        end = time.monotonic() + 8
        while os.path.getsize(keys) < 2 and time.monotonic() < end:
            time.sleep(0.05)
        os.kill(os.getpid(), signal.SIGUSR1)

    threading.Thread(target=stop_once_repeating, daemon=True).start()
    began = time.monotonic()
    demoreel.run_action("hold a 30", env)
    held = time.monotonic() - began
    during = settled(keys)
    time.sleep(1.5)
    after = os.path.getsize(keys)
finally:
    demoreel.end_process(app)
    demoreel.end_server(proc)
    auth.unlink(missing_ok=True)
    displaylog.unlink(missing_ok=True)
if held > 10:
    raise SystemExit(f"the stop did not cut the 30 s hold short: it took {held:.1f} s")
if during < 2:
    raise SystemExit(f"only {during} letters while held: auto-repeat is off, "
                     "so this step cannot tell a held key from a released one")
if after != during:
    raise SystemExit(f"the key was still down after the stop: {during} letters, "
                     f"then {after}")
print(f"{during} letters while held, none after the stop")
HOLDPY

step "a drag presses, slides in steps and lets go, a stop included"
# needs recording
# DEMO-0188. An xterm in button-event mouse mode writes a report for each
# press, each move with the button down, and each release. A drag must give
# one press, several moves heading right, and a release; a drag cut short by
# a stop must still give the release, or the button stays down for the run.
# DEMO-0207: a click or a drag ending in `right` presses the right button.
python3 - "$tmp" <<'DRAGPY'
import importlib.machinery, importlib.util, os, signal, subprocess, sys, threading, time

tmp = sys.argv[1]
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
signal.signal(signal.SIGUSR1, demoreel._request_stop)

def settled(path, quiet=0.3, most=5):
    """The file's size once nothing has been added for `quiet` seconds: a fixed
    wait read xterm's late writes into the next slice."""
    size, since, end = -1, time.monotonic(), time.monotonic() + most
    while time.monotonic() < end:
        now = os.path.getsize(path)
        if now != size:
            size, since = now, time.monotonic()
        elif time.monotonic() - since >= quiet:
            break
        time.sleep(0.05)
    return size


def reports(path):
    """(kind, column, button) for each X10 mouse report: ESC [ M, then
    button, x, y. The button is 0 for left and 2 for right, on a press."""
    data = open(path, "rb").read()
    out = []
    for i in range(len(data) - 5):
        if data[i:i + 3] == b"\x1b[M":
            button, column = data[i + 3] - 32, data[i + 4] - 32
            kind = ("release" if button & 3 == 3 else
                    "move" if button & 32 else "press")
            out.append((kind, column, button & 3))
    return out


# The gate's prefix on the name puts it in the teardown's Xvfb sweep.
displaylog = demoreel.state_dir() / f"{os.environ['GATE_RUN']}drag.display.log"
proc, display, auth = demoreel.start_xvfb(640, 240, os.environ['GATE_RUN'] + "drag", displaylog)
env = dict(os.environ, DISPLAY=display, XAUTHORITY=str(auth))
mouse = f"{tmp}/drag.bin"
app = subprocess.Popen(["xterm", "-geometry", "80x10+0+0", "-e", "sh", "-c",
                        "printf '\\033[?1002h'; stty raw -echo; "
                        f"cat > {mouse}"],
                       env=env, start_new_session=True)
try:
    if demoreel.wait_for_window(env, app, 10) is None:
        raise SystemExit("the xterm never showed a window")
    # The xterm reports the mouse once it has read the mode from its shell,
    # which nothing outside shows; so a click away from the drags, until one
    # is reported. Those reports are left out of what follows.
    end = time.monotonic() + 20
    while time.monotonic() < end:
        if os.path.exists(mouse):
            demoreel.run_action("click 450 110", env)
            if reports(mouse):
                break
        time.sleep(0.1)
    else:
        raise SystemExit("the xterm never reported a click")
    settled(mouse)
    probe = len(reports(mouse))
    demoreel.run_action("drag 20 40 400 40", env)
    settled(mouse)
    whole = reports(mouse)[probe:]
    # Before the stop below, which stays set and would cut this drag short.
    demoreel.run_action("click 30 40 right", env)
    demoreel.run_action("drag 20 40 400 40 right", env)
    settled(mouse)
    right = reports(mouse)[probe + len(whole):]

    # DEMO-0301: a move with a time glides. What xdotool is told is the path,
    # and where the pointer then is shows the display followed it.
    def where():
        said = demoreel.xdotool(env, "getmouselocation", "--shell").stdout.split()
        return said[:2]

    demoreel.run_action("move 20 110", env)
    told, real = [], demoreel.xdotool

    def spy(env, *args, **kwargs):
        if args[0] == "mousemove":
            told.append(int(args[-2]))
        return real(env, *args, **kwargs)

    demoreel.xdotool = spy
    began = time.monotonic()
    demoreel.run_action("move 420 110 2", env)
    glide_took = time.monotonic() - began
    demoreel.xdotool = real
    glided = where()

    def stop_mid_drag():
        # The stop waits for this drag's press and a move, not a fixed 0.3 s:
        # a slow xdotool let it land before the press (DEMO-0366).
        seen, end = probe + len(whole) + len(right), time.monotonic() + 8
        while time.monotonic() < end:
            if [k for k, _, _ in reports(mouse)[seen:]][:2] == ["press", "move"]:
                break
            time.sleep(0.05)
        os.kill(os.getpid(), signal.SIGUSR1)

    threading.Thread(target=stop_mid_drag, daemon=True).start()
    began = time.monotonic()
    demoreel.run_action("drag 20 80 400 80 30", env)
    dragged = time.monotonic() - began
    demoreel.run_action("move 20 110 30", env)  # the stop still stands
    glide_stopped = time.monotonic() - began - dragged
    settled(mouse)
    cut = reports(mouse)[probe + len(whole) + len(right):]
finally:
    demoreel.end_process(app)
    demoreel.end_server(proc)
    auth.unlink(missing_ok=True)
    displaylog.unlink(missing_ok=True)
kinds = [k for k, _, _ in whole]
columns = [c for k, c, _ in whole if k == "move"]
if kinds[:1] != ["press"] or kinds[-1:] != ["release"] or len(columns) < 5:
    raise SystemExit(f"a drag should be a press, several moves and a release: {kinds}")
if columns != sorted(columns) or columns[-1] - columns[0] < 30:
    raise SystemExit(f"the moves did not slide right across the xterm: {columns}")
hops = [b - a for a, b in zip([20] + told, told)]
if len(told) < 10 or min(hops) < 0 or glided != ["X=420", "Y=110"]:
    raise SystemExit(f"a move over two seconds did not glide to 420,110: {told}, "
                     f"ending at {glided}")
if glide_took < 1.6:
    raise SystemExit(f"a move over two seconds took {glide_took:.2f} s")
if not hops[0] < max(hops) / 2 > hops[-1]:
    raise SystemExit(f"a glide does not start and end gently: it moved by {hops}")
if glide_stopped > 10:
    raise SystemExit(f"a stop did not cut a 30 s glide short: it took {glide_stopped:.1f} s")
if dragged > 10:
    raise SystemExit(f"the stop did not cut the 30 s drag short: it took {dragged:.1f} s")
if max(c for _, c, _ in cut) > 40:  # its target is near column 66
    raise SystemExit(f"a 30 s drag got as far as {cut[-1]} before the stop cut it short")
if [k for k, _, _ in cut][-1:] != ["release"]:
    raise SystemExit(f"a stop left the button down: {[k for k, _, _ in cut]}")
presses = [b for k, _, b in right if k == "press"]
if presses != [2, 2] or [k for k, _, _ in right][-1:] != ["release"]:
    raise SystemExit(f"a right click and a right drag should press button 3 "
                     f"twice and let go: {right}")
print(f"press, {len(columns)} moves from column {columns[0]} to "
      f"{columns[-1]}, release; a stopped drag still released; right "
      "click and drag pressed the right button; a timed move glided "
      f"in {len(told)} moves")
DRAGPY

step "a missing program, or an ffmpeg without libx264, says what to install"
# needs recording
# DEMO-0051: a missing program is named with the command that installs it on
# this distro. DEMO-0117: the distros' own ffmpeg on openSUSE and Fedora has
# no libx264, so every recording failed there; it is refused up front. Both
# use a PATH built for the test, so the machine's own tools are untouched.
# setup paths
mkdir -p "$tmp/noxdo" "$tmp/nox264"
for t in ffmpeg ffprobe xauth Xvfb dbus-daemon xclock; do ln -s "$(command -v "$t")" "$tmp/noxdo/$t"; done
for t in ffprobe xdotool xauth Xvfb dbus-daemon xclock; do ln -s "$(command -v "$t")" "$tmp/nox264/$t"; done
printf '#!/bin/sh\ncase "$*" in *-encoders*) echo " V....D libopenh264 OpenH264" ;;\n*) exec %s "$@" ;; esac\n' \
    "$(command -v ffmpeg)" >"$tmp/nox264/ffmpeg"
chmod +x "$tmp/nox264/ffmpeg"
py=$(command -v python3)
# end setup
for case in noxdo nox264; do
    set +e
    PATH="$tmp/$case" "$py" ./demoreel record -n "${GATE_RUN}main" -o "$tmp/$case.mp4" -- xclock \
        2>"$tmp/$case.err"
    case_status=$?
    set -e
    [ "$case_status" -ne 0 ] || { echo "$case: the run did not fail" >&2; exit 1; }
done
grep -q 'missing required program(s): xdotool' "$tmp/noxdo.err" \
    && [ -n "$(sed -n '/Install with: .*xdotool/p' "$tmp/noxdo.err")" ] || {
    echo "a missing xdotool did not name its install command:" >&2
    cat "$tmp/noxdo.err" >&2
    exit 1
}
grep -q 'cannot encode H.264 with libx264' "$tmp/nox264.err" || {
    echo "an ffmpeg without libx264 was not refused:" >&2
    cat "$tmp/nox264.err" >&2
    exit 1
}
echo "a missing program names its install command; no libx264 is refused"

step "check says whether this machine can record"
# needs paths
# DEMO-0052. This machine can, so check must say so, exit 0 and print nothing
# on stdout. The PATH without xdotool from the step above cannot: check must
# say NOT READY with the install command, and exit non-zero.
# setup check
check_out=$(./demoreel check 2>"$tmp/check.err") || {
    echo "check failed on a machine that records:" >&2; cat "$tmp/check.err" >&2; exit 1
}
[ -z "$check_out" ] && grep -q 'record and shot: ready' "$tmp/check.err" || {
    echo "check did not report ready, or wrote to stdout ('$check_out'):" >&2
    cat "$tmp/check.err" >&2
    exit 1
}
# end setup
set +e
PATH="$tmp/noxdo" "$py" ./demoreel check 2>"$tmp/check-noxdo.err"
check_status=$?
set -e
[ "$check_status" -ne 0 ] && grep -q 'record and shot: NOT READY' "$tmp/check-noxdo.err" \
    && [ -n "$(sed -n '/Install with: .*xdotool/p' "$tmp/check-noxdo.err")" ] || {
    echo "check without xdotool exited $check_status:" >&2
    cat "$tmp/check-noxdo.err" >&2
    exit 1
}
echo "check reports ready here, and names the install command when it is not"
# DEMO-0541. A dbus-daemon that is installed but cannot start fails every run on
# either backend, and check, which only looked for the program, said ready.
mkdir -p "$tmp/nobus"
printf '#!/bin/sh\necho "gate-broken bus" >&2\nexit 1\n' >"$tmp/nobus/dbus-daemon"
chmod +x "$tmp/nobus/dbus-daemon"
nobus_status=0
PATH="$tmp/nobus:$PATH" ./demoreel check 2>"$tmp/check-nobus.err" || nobus_status=$?
[ "$nobus_status" = 1 ] && grep -q 'record and shot: NOT READY' "$tmp/check-nobus.err" \
    && grep -q -- '--gpu: NOT READY' "$tmp/check-nobus.err" \
    && [ "$(grep -c 'dbus-daemon did not start' "$tmp/check-nobus.err")" = 2 ] \
    && grep -q 'gate-broken bus' "$tmp/check-nobus.err" || {
    echo "check with a dbus-daemon that cannot start exited $nobus_status:" >&2
    cat "$tmp/check-nobus.err" >&2
    exit 1
}
echo "check says so when dbus-daemon cannot start"

step "demoreel check asks ffmpeg for its encoders once"
# Each backend's line and the finishing commands' asked again, so a slow ffmpeg
# was waited for three times.
mkdir -p "$tmp/askonce"
printf '#!/bin/sh\ncase "$*" in *-encoders*) echo asked >>"%s" ;; esac\nexec %s "$@"\n' \
    "$tmp/askonce/log" "$(command -v ffmpeg)" >"$tmp/askonce/ffmpeg"
chmod +x "$tmp/askonce/ffmpeg"
PATH="$tmp/askonce:$PATH" ./demoreel check 2>/dev/null || true
asked=$(wc -l <"$tmp/askonce/log")
[ "$asked" = 1 ] || { echo "check asked ffmpeg for its encoders $asked times" >&2; exit 1; }
echo "asked once"

step "check says when it could not tell whether ffmpeg has libx264"
# DEMO-0202. A probe that times out used to read as "has libx264", so on a
# loaded machine check printed ready without knowing. An ffmpeg that is slow
# to list its encoders, under a one-second timeout, must give neither the
# ready line nor the no-libx264 one, but say it could not tell. DEMO-0203:
# the same for listing its devices, which is how --audio's line asks.
mkdir -p "$tmp/slowx264"
printf '#!/bin/sh\ncase "$*" in *-encoders*|*-devices*) sleep 3 ;;\n*) exec %s "$@" ;; esac\n' \
    "$(command -v ffmpeg)" >"$tmp/slowx264/ffmpeg"
chmod +x "$tmp/slowx264/ffmpeg"
slow_status=0
PATH="$tmp/slowx264:$PATH" python3 - 2>"$tmp/check-slow.err" <<'SLOWPY' || slow_status=$?
import importlib.machinery, importlib.util

loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
demoreel.CALL_TIMEOUT = 1
demoreel.display_problems = lambda: []  # a display is not what this tests
demoreel.cmd_check(None)
SLOWPY
# Not knowing is not ready: check's exit says only whether record can run.
[ "$slow_status" = 1 ] || {
    echo "check exited $slow_status, not 1, when it could not tell whether ffmpeg has libx264:" >&2
    cat "$tmp/check-slow.err" >&2
    exit 1
}
! grep -q 'record and shot: ready' "$tmp/check-slow.err" \
    && ! grep -q 'this ffmpeg has no libx264' "$tmp/check-slow.err" \
    && [ "$(grep -c 'could not tell whether this ffmpeg has libx264' "$tmp/check-slow.err")" -ge 3 ] || {
    echo "check did not say it could not tell whether ffmpeg has libx264:" >&2
    cat "$tmp/check-slow.err" >&2
    exit 1
}
# Without pactl the --audio line stops at naming it, before asking ffmpeg.
if command -v pactl >/dev/null; then
    ! grep -q -- '--audio: ready' "$tmp/check-slow.err" \
        && grep -q 'could not tell whether this ffmpeg can read from a sound server' \
            "$tmp/check-slow.err" || {
        echo "check did not say it could not tell whether ffmpeg reads sound:" >&2
        cat "$tmp/check-slow.err" >&2
        exit 1
    }
else
    skipped "no pactl, so check's could-not-tell answer for --audio did not run"
fi
echo "check says it could not tell when ffmpeg is too slow to answer"

step "check says whether --audio can record"
# needs nosound sound check
# DEMO-0106 INV-8. check says whether --audio can record, and like --gpu's
# line it never changes the exit status. $nosound points both sound servers
# at nothing (the "no sound server" step).
"${nosound[@]}" ./demoreel check 2>"$tmp/check-nosound.err" || {
    echo "check failed for want of a sound server:" >&2
    cat "$tmp/check-nosound.err" >&2; exit 1; }
grep -q -- '--audio: NOT READY' "$tmp/check-nosound.err" || {
    echo "check did not say --audio is not ready without a sound server:" >&2
    cat "$tmp/check-nosound.err" >&2; exit 1; }
if [ -n "$sound_skip" ]; then
    skipped "the ready half: $sound_skip"
else
    grep -q -- '--audio: ready' "$tmp/check.err" || {
        echo "check did not say --audio is ready on a machine with a sound server:" >&2
        cat "$tmp/check.err" >&2; exit 1; }
    echo "check says --audio is ready here, and not ready without a sound server"
fi

step "check says it could not tell when ffmpeg fails, and --audio is not ready without ffmpeg"
# needs paths
# DEMO-0397. An ffmpeg that fails when asked for its encoders lists none, and
# check read that as "no libx264". It must say it could not tell, with what
# ffmpeg said, and the same for its devices on the --audio line. DEMO-0412:
# with no ffmpeg at all, the --audio line said ready.
mkdir -p "$tmp/failx264"
printf '#!/bin/sh\ncase "$*" in *-encoders*|*-devices*) echo "ffmpeg: gate-broken library" >&2; exit 1 ;;\n*) exec %s "$@" ;; esac\n' \
    "$(command -v ffmpeg)" >"$tmp/failx264/ffmpeg"
chmod +x "$tmp/failx264/ffmpeg"
PATH="$tmp/failx264:$PATH" python3 - 2>"$tmp/check-fail.err" <<'FAILPY' || true
import importlib.machinery, importlib.util

loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
demoreel.display_problems = lambda: []  # a display is not what this tests
demoreel.cmd_check(None)
FAILPY
! grep -q 'record and shot: ready' "$tmp/check-fail.err" \
    && ! grep -q 'this ffmpeg has no libx264' "$tmp/check-fail.err" \
    && [ "$(grep -c 'could not tell whether this ffmpeg has libx264: asking it failed' "$tmp/check-fail.err")" -ge 3 ] \
    && grep -q 'gate-broken library' "$tmp/check-fail.err" || {
    echo "check did not say it could not tell whether a failing ffmpeg has libx264:" >&2
    cat "$tmp/check-fail.err" >&2
    exit 1
}
if command -v pactl >/dev/null; then
    ! grep -q -- '--audio: ready' "$tmp/check-fail.err" \
        && grep -q 'could not tell whether this ffmpeg can read from a sound server: asking it failed' \
            "$tmp/check-fail.err" || {
        echo "check did not say it could not tell whether a failing ffmpeg reads sound:" >&2
        cat "$tmp/check-fail.err" >&2
        exit 1
    }
    mkdir -p "$tmp/noffmpeg"
    ln -sf "$(command -v pactl)" "$tmp/noffmpeg/pactl"
    PATH="$tmp/noffmpeg" "$py" ./demoreel check 2>"$tmp/check-noffmpeg.err" || true
    sed -n '/--audio:/,/^demoreel: edit/p' "$tmp/check-noffmpeg.err" >"$tmp/check-noffmpeg.audio"
    grep -q -- '--audio: NOT READY' "$tmp/check-noffmpeg.audio" \
        && grep -q 'missing ffmpeg' "$tmp/check-noffmpeg.audio" || {
        echo "check without ffmpeg did not say --audio is not ready for want of it:" >&2
        cat "$tmp/check-noffmpeg.err" >&2
        exit 1
    }
else
    skipped "no pactl, so check's --audio line for a failing or missing ffmpeg did not run"
fi
echo "check says it could not tell when ffmpeg fails, and --audio names a missing ffmpeg"

step "check reads the encoders of the libavcodec a program loads"
# DEMO-0171. check said --gpu was ready because ffmpeg had libx264, while the
# libavcodec wf-recorder loads had none. ffmpeg's own library has libx264 here,
# since every recording above used it, so it must say yes to that and no to a
# made-up name; python3 loads no libavcodec, so there is nothing to find.
python3 - <<'ENCPY'
import importlib.machinery, importlib.util, sys

loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)

library = demoreel.linked_library("ffmpeg", "libavcodec.so")
if library is None:
    sys.exit("could not find the libavcodec ffmpeg loads")
if not demoreel.has_encoder(library, "libx264"):
    sys.exit(f"{library} reported no libx264, though ffmpeg records with it")
if demoreel.has_encoder(library, "no-such-encoder"):
    sys.exit(f"{library} reported an encoder that does not exist")
if demoreel.linked_library("python3", "libavcodec.so") is not None:
    sys.exit("found a libavcodec in python3, which loads none")
print(f"{library}: libx264 yes, a made-up encoder no; python3 has none")
ENCPY

step "check names Packman's library package on openSUSE"
# DEMO-0174. When wf-recorder's libavcodec has no libx264, check prints the
# command that takes it from Packman, with the package named from the file,
# and only on openSUSE: no other distro has Packman.
python3 - <<'PACKPY'
import importlib.machinery, importlib.util, sys

loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
demoreel.tr = lambda text, **fields: text.format(**fields)

command = "sudo zypper install --from packman --allow-vendor-change libavcodec62"
advice = demoreel.packman_advice("/usr/lib64/libavcodec.so.62", "zypper")
if not advice.endswith("\n    " + command):
    sys.exit(f"openSUSE advice does not end in {command!r}: {advice!r}")
for library, family in (("/usr/lib64/libavcodec.so.62", "apt"),
                        ("/usr/lib64/libavcodec.so.62", None),
                        ("/usr/lib64/libavcodec.so", "zypper")):
    if demoreel.packman_advice(library, family):
        sys.exit(f"advice given for {library} on {family}")
print("libavcodec.so.62 on openSUSE: libavcodec62; none elsewhere")
PACKPY

step "check says --gpu is not ready when wf-recorder cannot start"
# needs paths
# DEMO-0176. A libavcodec from another repository left wf-recorder unable to
# load, and check still said --gpu was ready: it read the library's encoders
# but never ran the program. A wf-recorder that fails the same way, and stand-ins
# for the rest of the backend, make the case the same on any machine.
mkdir -p "$tmp/badwf"
for t in ffmpeg ffprobe xdotool xauth Xvfb dbus-daemon; do ln -s "$(command -v "$t")" "$tmp/badwf/$t"; done
for t in cage Xwayland wlr-randr; do printf '#!/bin/sh\nexit 0\n' >"$tmp/badwf/$t"; done
printf '#!/bin/sh\necho "wf-recorder: /lib64/libavcodec.so.63: version %s not found" >&2\nexit 127\n' \
    "'LIBAVCODEC_63.1'" >"$tmp/badwf/wf-recorder"
chmod +x "$tmp/badwf/"{cage,Xwayland,wlr-randr,wf-recorder}
PATH="$tmp/badwf" "$py" ./demoreel check 2>"$tmp/check-badwf.err" || true
grep -q -- '--gpu: NOT READY' "$tmp/check-badwf.err" \
    && grep -q 'wf-recorder could not start recording' "$tmp/check-badwf.err" \
    && grep -q 'LIBAVCODEC_63.1' "$tmp/check-badwf.err" || {
    echo "check did not report a wf-recorder that cannot start:" >&2
    cat "$tmp/check-badwf.err" >&2
    exit 1
}
echo "check reports --gpu not ready, with wf-recorder's own error"

step "a malformed step is refused before anything starts"
# needs recording
# DEMO-0055. A step with a missing or wrong argument reached float() or args[1]
# and ended the run with a Python traceback, mid-recording when it was a late
# step. Every step is now read first, and the error shows how to write it.
set +e
./demoreel record -n "${GATE_RUN}main" -o "$tmp/badstep.mp4" -a 'wait 1' -a 'move 5' -- xclock \
    2>"$tmp/badstep.err"
badstep_status=$?
set -e
[ "$badstep_status" -ne 0 ] && grep -q "write it like 'move 400 300'" "$tmp/badstep.err" \
    && ! grep -q 'Traceback\|recording :' "$tmp/badstep.err" || {
    echo "a malformed step was not refused up front (exit $badstep_status):" >&2
    cat "$tmp/badstep.err" >&2
    exit 1
}
echo "a malformed step is refused before the display starts, with an example"

step "a step xdotool rejects fails the run"
# needs recording
# DEMO-0094. Every step's result was thrown away, so a step that did nothing
# was simply missing from a video that exited 0. A mistyped key is the common
# case, and xdotool exits 0 for it: it only says so on stderr (measured).
for rejected in 'key Bogus_Key' 'hold Bogus_Key 0.1'; do
    set +e
    ./demoreel record -n "${GATE_RUN}rejected" -o "$tmp/rejected.mp4" -d 2 -s 320x240 \
        -a "$rejected" -- xclock >"$tmp/rejected.out" 2>"$tmp/rejected.err"
    rejected_status=$?
    set -e
    [ "$rejected_status" -ne 0 ] && [ ! -s "$tmp/rejected.out" ] \
        && grep -q "${rejected%% *} step failed" "$tmp/rejected.err" \
        && grep -q 'No such key name' "$tmp/rejected.err" || {
        echo "'$rejected' was not reported (exit $rejected_status):" >&2
        cat "$tmp/rejected.err" >&2
        exit 1
    }
    if server_left "${GATE_RUN}rejected"; then
        echo "'$rejected' left its display running" >&2
        exit 1
    fi
done
echo "a key xdotool does not know fails the run and ends the display"

step "a stop during the steps is not a failed step"
# needs recording
python3 - <<'TYPESTOPPY'
import runpy, subprocess
from unittest.mock import patch
d = runpy.run_path("demoreel")
run = d["run_action"]
text = "A longer line of text. " * 10
typed = []
def xdotool(env, *args, stdin_text=None):
    assert args[0] == "type" and args[-2:] == ("--file", "-"), args
    typed.append(stdin_text)
    d["_stop"].set()
    return subprocess.CompletedProcess(args, 0, "", "")
with patch.dict(run.__globals__, xdotool=xdotool):
    run("type " + text, {})
assert len(typed) == 1 and 0 < len(typed[0]) < len(text) and text.startswith(typed[0]), typed
TYPESTOPPY
# A terminal's Ctrl+C goes to the whole foreground group. xdotool in that group
# dies with it, and a step's result now counts, so it must have a session of its
# own, as the recorder and the display do.
# A stand-in counts the clicks, so the step shows the stop landed among them.
mkdir -p "$tmp/clickcount"
# shellcheck disable=SC2016  # written into a script, which expands it
printf '#!/bin/sh\ncase "$1" in click) echo >> "%s" ;; esac\nexec %s "$@"\n' \
    "$tmp/clicks" "$(command -v xdotool)" > "$tmp/clickcount/xdotool"
chmod +x "$tmp/clickcount/xdotool"
python3 - "$tmp" <<'STEPSTOPPY'
import os, signal, subprocess, sys, time
tmp = sys.argv[1]
err = f"{tmp}/stepstop.err"
with open(err, "w") as errfile:
    run = subprocess.Popen(
        ["./demoreel", "record", "-n", os.environ['GATE_RUN'] + "stepstop", "-o", f"{tmp}/stepstop.mp4",
         "-d", "0", "-s", "320x240", *["-a", "click"] * 500, "--", "xclock"],
        stdout=subprocess.PIPE, stderr=errfile, start_new_session=True,
        env=dict(os.environ, PATH=f"{tmp}/clickcount:{os.environ['PATH']}"))
    for _ in range(300):
        time.sleep(0.1)
        if "recording :" in open(err).read():
            break
    else:
        run.terminate()  # its teardown unloads its sound sink; a SIGKILL would not
        run.wait(60)
        raise SystemExit("the run never started recording:\n" + open(err).read())
    time.sleep(0.5)
    os.killpg(run.pid, signal.SIGINT)
    out, _ = run.communicate(timeout=60)
if run.returncode != 0 or out.decode().strip() != f"{tmp}/stepstop.mp4":
    raise SystemExit(f"Ctrl+C in the steps failed the run (exit {run.returncode}):\n"
                     + open(err).read())
try:
    clicks = len(open(f"{tmp}/clicks").read().splitlines())
except FileNotFoundError:
    clicks = 0
if not 0 < clicks < 500:
    raise SystemExit(f"the stop did not land during the steps: {clicks} of 500 clicks ran")
print(f"Ctrl+C during a run of steps finishes the video, after {clicks} of 500 clicks")
STEPSTOPPY

step "two clicks at one spot do not hang the run"
# needs recording
# DEMO-0287. On Ubuntu 24.04's xdotool a mousemove --sync to where the pointer
# already is never returns, and the run ended as a display that stopped
# answering. The Ubuntu leg runs this on that xdotool.
./demoreel record -n "${GATE_RUN}twoclicks" -o "$tmp/twoclicks.mp4" -d 1 -s 320x240 \
    -a "click 40 40" -a "click 40 40" -a "move 40 40" -- xclock >/dev/null 2>"$tmp/twoclicks.err" || {
    echo "two clicks at one spot failed the run:" >&2; cat "$tmp/twoclicks.err" >&2; exit 1; }
echo "two clicks and a move at one spot ran"

step "a run goes on past what used to hang it, and stops where there is no more to film"
# needs recording
# The pointer cannot reach a point outside the frame, and xdotool's own wait for
# it had no end.
./demoreel record -n "${GATE_RUN}main" -o "$tmp/outside.mp4" -d 1 -s 320x240 \
    -a "move 900 900" -a "click 900 900" -- xclock >/dev/null 2>"$tmp/outside.err" || {
    echo "a point outside the frame failed the run:" >&2; cat "$tmp/outside.err" >&2; exit 1; }
# Close the clock during the first step, even when opening its window is slow.
cat > "$tmp/leftover-app" <<'LEFTOVER'
#!/bin/sh
xclock &
clock=$!
trap 'kill "$clock" 2>/dev/null; wait "$clock" 2>/dev/null' 0
for _ in $(seq 1 600); do
    if [ -e "$1" ]; then
        exit 0
    fi
    sleep 0.1
done
exit 1
LEFTOVER
chmod +x "$tmp/leftover-app"
./demoreel record --events -n "${GATE_RUN}main" -o "$tmp/leftover.mp4" -d 0 -s 320x240 \
    -a "wait 4" -a "wait 1" -a "wait 1" -- "$tmp/leftover-app" "$tmp/leftover.started" \
    2>"$tmp/leftover.err" | while IFS= read -r line; do  # Ubuntu's awk reads a pipe in blocks
        case $line in *'"event": "step"'*) touch "$tmp/leftover.started" ;; esac
        printf '%s\n' "$line"
    done >"$tmp/leftover.events" || {
    echo "a run whose app closed during its steps failed:" >&2; cat "$tmp/leftover.err" >&2; exit 1; }
[ "$(grep -cF '"event": "step"' "$tmp/leftover.events")" = 1 ] || {
    echo "expected just the first step before the app closed:" >&2
    cat "$tmp/leftover.events" >&2; exit 1; }
echo "the clock closed during the first step and no leftover steps ran"
# A pipe that nothing reads ends the run, saying so; one read late is used.
# A pipe opened without O_NONBLOCK waits for ever, so the whole block is bounded.
timeout -s KILL 300 python3 - "$tmp" <<'PIPEPY'
import os, signal, subprocess, sys, threading, time
import importlib.machinery, importlib.util
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.APP_LOG_PIPE_TIMEOUT = 1
pipe = os.path.join(sys.argv[1], "log.pipe")
os.mkfifo(pipe)
try:
    d.open_app_log(pipe)
    raise AssertionError("a pipe nothing reads was opened")
except SystemExit as exc:
    assert pipe in str(exc.code), exc.code
d.APP_LOG_PIPE_TIMEOUT = 20
got = []
late = threading.Thread(target=lambda: (time.sleep(0.4), got.append(open(pipe, "rb").read())), daemon=True)
late.start()
with d.open_app_log(pipe) as log:
    assert os.get_blocking(log.fileno())
    log.write(b"said")
late.join(10)
assert got == [b"said"], got
name = os.environ["GATE_RUN"] + "pipe"
opened = d.open_app_log
def while_starting(path):
    assert any(run["name"] == name and not run["recording"] for run in d.live_runs()), \
        "stop could not find the run while it opened its log pipe"
    os.kill(os.getpid(), signal.SIGTERM)
    return opened(path)
d.open_app_log = while_starting
args = d.build_parser().parse_args(["record", "-n", os.environ["GATE_RUN"] + "pipe",
                                    "-o", pipe + ".mp4", "--app-log", pipe, "--", "true"])
try:
    d.cmd_record(args)
except SystemExit as exc:
    assert "could not write to" in str(exc.code) and pipe in str(exc.code), exc.code
else:
    raise AssertionError("SIGTERM did not end the run while it opened its log pipe")
finally:
    d.open_app_log = opened
    d._stop.clear()
# The log naming the video's own file would empty the last good take.
take = os.path.join(sys.argv[1], "take.mp4")
with open(take, "wb") as file:
    file.write(b"good")
same = os.path.join(sys.argv[1], "same.mp4")
os.link(take, same)
for name in (take, same):
    said = subprocess.run(["./demoreel", "record", "-n", os.environ["GATE_RUN"] + "main", "-o", take,
                           "--app-log", name, "--", "true"], capture_output=True, text=True, timeout=60)
    assert said.returncode == 1 and "--app-log and -o both name" in said.stderr, said
    assert open(take, "rb").read() == b"good"
# nohup asks for a run that outlives its terminal.
was = signal.signal(signal.SIGHUP, signal.SIG_IGN)
d.take_signal(signal.SIGHUP, d._exit_on_signal)
assert signal.getsignal(signal.SIGHUP) == signal.SIG_IGN
signal.signal(signal.SIGHUP, signal.SIG_DFL)
d.take_signal(signal.SIGHUP, d._exit_on_signal)
assert signal.getsignal(signal.SIGHUP) is d._exit_on_signal
signal.signal(signal.SIGHUP, was)
# The private sink outlives every program that could still be playing into it.
order = []
d.end_process = lambda proc: order.append("app")
d.end_server = lambda server: order.append("display")
d.end_strays = lambda auth, sound: order.append("strays")
from types import SimpleNamespace as Stub
d.end_run(None, Stub(end=lambda: order.append("bus")), Stub(unload=lambda: order.append("sink")),
          None, Stub(unlink=lambda missing_ok: None))
assert order == ["app", "bus", "display", "strays", "sink"], order
PIPEPY
echo "a point outside the frame, leftover steps, a pipe, nohup and a stray's sound are each handled"

step "a time in a step is one the clock can hold"
# needs recording
# DEMO-0094. `drag` refused an endless time and `wait` and `hold` did not, so
# `wait inf` passed "every step is readable" and raised OverflowError in the
# middle of the recording.
for bad in 'wait inf' 'wait -1' 'wait nan' 'wait 1e300' 'hold w inf' 'drag 1 1 2 2 1e300'; do
    set +e
    ./demoreel record -n "${GATE_RUN}time" -o "$tmp/time.mp4" -a "$bad" -- xclock 2>"$tmp/time.err"
    time_status=$?
    set -e
    [ "$time_status" -ne 0 ] && grep -q 'write it like' "$tmp/time.err" \
        && ! grep -q 'Traceback\|recording :' "$tmp/time.err" || {
        echo "the step '$bad' was not refused up front (exit $time_status):" >&2
        cat "$tmp/time.err" >&2
        exit 1
    }
done
echo "a time that is endless, negative or too long is refused before the display starts"

step "a step that cannot be read does not print its text"
# needs recording
# DEMO-0094. A mistyped line that has a quote in it, such as `Type pass'word`,
# cannot be split, and the message printed the whole of it, secret included.
set +e
./demoreel record -n "${GATE_RUN}secret" -o "$tmp/secret.mp4" -a "Type hunter'2" -- xclock \
    2>"$tmp/secret.err"
secret_status=$?
set -e
[ "$secret_status" -ne 0 ] && grep -q "cannot read the step 'Type'" "$tmp/secret.err" || {
    echo "the step was not refused by its first word (exit $secret_status):" >&2
    cat "$tmp/secret.err" >&2
    exit 1
}
if grep -q hunter "$tmp/secret.err"; then
    echo "the message printed the text of the step" >&2
    exit 1
fi
echo "the step is refused by its first word, and its text is not printed"

step "a key step cannot chain xdotool commands"
# needs recording
# DEMO-0094. xdotool reads a command's name anywhere among another's arguments,
# whatever its case, as the start of the next command. Measured with xdotool
# 4.20260303.1: `xdotool key a exec sh -c 'touch F'` makes F, `keydown` does
# too, and `key Help` prints xdotool's help rather than pressing anything. A
# --steps file is trusted as the command is, by the user's ruling of
# 2026-10-30, but a key step takes keys and nothing else. The real xdotool's
# own list is the one tried, so a command it gains fails here.
set +e
./demoreel record -n "${GATE_RUN}chain" -o "$tmp/chain.mp4" -s 320x240 -d 1 \
    -a "key a exec sh -c 'touch $tmp/chained'" -- xclock >/dev/null 2>"$tmp/chain.err"
chain_status=$?
set -e
sleep 0.3
if [ -e "$tmp/chained" ]; then
    echo "a key step ran a command" >&2
    exit 1
fi
[ "$chain_status" -ne 0 ] && grep -q "write it like 'key Return'" "$tmp/chain.err" \
    && ! grep -q 'recording :' "$tmp/chain.err" || {
    echo "the key step was not refused up front (exit $chain_status):" >&2
    cat "$tmp/chain.err" >&2
    exit 1
}
python3 - <<'CHAINPY'
import importlib.machinery, importlib.util, os, re, subprocess
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
# Ubuntu's older xdotool will not even list them without a display.
log = d.state_dir() / f"{os.environ['GATE_RUN']}help.display.log"
proc, display, auth = d.start_xvfb(320, 240, os.environ['GATE_RUN'] + "help", log)
try:
    said = subprocess.run(["xdotool", "help"], capture_output=True, text=True, check=False,
                          env=dict(os.environ, DISPLAY=display, XAUTHORITY=str(auth)))
finally:
    proc.kill()
    proc.wait()
    auth.unlink(missing_ok=True)
    log.unlink(missing_ok=True)
commands = re.findall(r"^\s+(\w+)", said.stdout + said.stderr, re.M)
assert len(commands) > 40, said
refused = [f"key {c}" for c in commands] + [f"key {c.upper()}" for c in commands]
refused += [f"hold {c} 1" for c in commands]
refused += ["key --window 1 a", "key --delay 5 a", "key a;b", "key a\\ b", "key +",
            "key ctrl+", "key é", "key ?", "hold --delay 1", "hold a+ 1"]
for step in refused:
    try:
        d.parse_step(step)
    except SystemExit:
        continue
    raise SystemExit(f"{step!r} was accepted")
for step in ("key Return", "key ctrl+a", "key ctrl+shift+Tab", "key F5 KP_1 XF86AudioPlay",
             "key 0xff0d U00e9 a 1 plus", "key super+l", "hold w 3", "hold Shift_L 0.5"):
    try:
        d.parse_step(step)
    except SystemExit as exc:
        raise SystemExit(f"{step!r} was refused: {exc}") from None
print(f"xdotool's {len(commands)} commands are refused as keys; key names are not")
CHAINPY
# A quoted `type` step is refused before the run, and what it was to type may be
# a password, so the refusal shows none of it.
said=$(./demoreel record -n "${GATE_RUN}main" -a '"type hunter2"' -- true 2>&1) && {
    echo "a type step in quotes was accepted" >&2; exit 1; }
[[ $said == *"cannot read the step"* && $said != *hunter2* ]] || {
    echo "a type step in quotes was not refused quietly: $said" >&2; exit 1; }

step "a stop is noticed at once"
# DEMO-0075. The recording loop slept between checks, and a sleep resumes after
# the signal handler runs, so a stop landed up to a fifth of a second late --
# a median 107 ms, all of it in the video. Ten stops at random moments: the
# old loop misses 50 ms on three in four, so it cannot pass nine of them. One
# miss is let through, since a busy machine can stall any one (DEMO-0366).
python3 - <<'STOPPY'
import importlib.machinery, importlib.util, os, random, signal, threading, time, types

loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
signal.signal(signal.SIGUSR1, demoreel._request_stop)


class Running:  # an app and a recorder that never exit on their own
    def poll(self):
        return None


delays = []
for _ in range(10):
    demoreel._stop.clear()
    sent = []
    threading.Timer(random.uniform(0.05, 0.3), lambda: (
        sent.append(time.monotonic()), os.kill(os.getpid(), signal.SIGUSR1))).start()
    demoreel.run_countdown(types.SimpleNamespace(action=[], duration=0), {},
                           Running(), None, ":0", Running(), 2, 2,
                           time.monotonic(), demoreel.Checks())
    delays.append(time.monotonic() - sent[0])
second = sorted(delays)[-2]
if second > 0.05:
    raise SystemExit(f"two stops took over 50 ms to be noticed: "
                     f"{', '.join(f'{d * 1000:.0f}' for d in sorted(delays)[-2:])} ms")
print(f"nine stops in ten noticed within {second * 1000:.1f} ms")
STOPPY

step "a stop arriving during a wait cannot hang the run"
# DEMO-0094. threading.Event is not safe in a signal handler: a signal landing
# while the main thread holds the Event's lock, inside wait, made the handler
# block on that lock for good. The recording then ran on, and stop waited on it
# for ever. Measured: signals landing at random against wait(0) hung three runs
# of three. So one signal at a time for two seconds, under a time limit: put
# back, the old Event hung within its first millisecond on each of ten timed
# runs (measured 2026-12-12).
set +e
timeout -s KILL 20 python3 - <<'STORMPY'
import importlib.machinery, importlib.util, random, signal, time
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
signal.signal(signal.SIGALRM, d._request_stop)
end = time.monotonic() + 2
rounds = 0
while time.monotonic() < end:
    d._stop.clear()
    signal.setitimer(signal.ITIMER_REAL, random.uniform(0.00001, 0.0002))
    while not d._stop.is_set():
        d._stop.wait(0)
    if not d._stop.wait(1):
        raise SystemExit("wait did not see the stop")
    rounds += 1
print(f"{rounds} signals landed on a wait, and none hung it")
STORMPY
storm_status=$?
set -e
[ "$storm_status" -eq 0 ] || {
    echo "the stop handler hung the run, or the check failed (exit $storm_status)" >&2
    exit 1
}

step "an app that cannot be started leaves no display behind"
# needs recording
# DEMO-0094. A script with no shebang fails to start with ENOEXEC, which was
# not one of the two errors caught. The run ended in a traceback, and its Xvfb
# ran on holding its number, since the caller has no server to end until
# launch returns. Anything else between the server and the app leaks the same
# way, so that gap is tried too: park_pointer dies when the display hangs.
printf 'echo hi\n' >"$tmp/noshebang"
chmod +x "$tmp/noshebang"
set +e
./demoreel record -n "${GATE_RUN}noexec" -o "$tmp/noexec.mp4" -d 1 -s 320x240 -- "$tmp/noshebang" \
    >"$tmp/noexec.out" 2>"$tmp/noexec.err"
noexec_status=$?
set -e
if server_left "${GATE_RUN}noexec"; then
    echo "an app that could not start left its display running" >&2
    exit 1
fi
[ "$noexec_status" -ne 0 ] && grep -q 'could not run' "$tmp/noexec.err" \
    && ! grep -q Traceback "$tmp/noexec.err" || {
    echo "the failure was not named (exit $noexec_status):" >&2
    cat "$tmp/noexec.err" >&2
    exit 1
}
python3 - <<'PARKPY'
import os
import importlib.machinery, importlib.util, sys, types
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
bus = None
start_private_bus = d.start_private_bus

def start_bus(*args):
    global bus
    bus = start_private_bus(*args)
    return bus

def park(*_):
    assert bus is not None and bus.proc.poll() is None and bus.socket.is_socket(), \
        "the private bus was never listening at park_pointer"
    d.die("stopped answering")

d.start_private_bus = start_bus
d.park_pointer = park
try:
    d.launch(types.SimpleNamespace(gpu=False, desktop_bus=False, cursor=False), ["xclock"], 320, 240,
             d.state_dir() / f"{os.environ['GATE_RUN']}park", d.state_dir() / f"{os.environ['GATE_RUN']}park.display.log",
             sys.stderr, None)
except SystemExit as exc:
    assert "stopped answering" in str(exc.code), f"did not reach park_pointer: {exc.code}"
else:
    raise AssertionError("launch did not report the stuck pointer")
finally:
    for log in ("display", "bus"):
        (d.state_dir() / f"{os.environ['GATE_RUN']}park.{log}.log").unlink(missing_ok=True)
if bus.proc.poll() is None or bus.socket.exists():
    bus.end()
    raise AssertionError("the private bus outlived the failed launch")
PARKPY
if server_left "${GATE_RUN}park"; then
    echo "a display that hung before the app started was left running" >&2
    exit 1
fi
echo "an app that cannot start ends the display, and a stuck pointer also ends its live private bus"

step "record checks the ending before launch and the take after stopping"
ffmpeg -nostdin -v error -f lavfi -i testsrc2=s=64x48:r=1:d=3 -c:v libx264 -threads 1 -y "$tmp/playable.mkv"
for case_name in audio ending flush killed sync success; do
    XDG_RUNTIME_DIR="$tmp/take-state" python3 - "$tmp" "$case_name" <<'TAKEPY'
import contextlib, errno, importlib.machinery, importlib.util, io, os, subprocess, sys
from pathlib import Path
from unittest.mock import Mock
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
top, case = Path(sys.argv[1]), sys.argv[2]
parser = d.build_parser()
def record(name):
    args = parser.parse_args(["record", "-n", os.environ["GATE_RUN"] + name,
                              "-o", str(top / name), "--", "xclock"])
    d.cmd_record(args)

d.private_sound = Mock(return_value=None)
if case == "audio":
    part, log = top / "cut.part.mp4", top / "cut.ffmpeg.log"
    part.write_bytes(b"\x00\x00\x00\x14ftypisom\x00\x00\x02\x00isom")
    log.write_text("Input #0, x11grab, from ':1':\n  start: 1.000\n"
                   "Input #1, pulse, from 'default':\n  start: 1.100\n")
    try:
        d.finish_audio_video(part, top / "cut.mp4", log)
    except SystemExit as exc:
        said = str(exc.code)
    else:
        raise AssertionError("a cut audio take was reported as finished")
    assert "could not read the picture's duration" in said and str(part) in said, said
    assert part.stat().st_size and not (top / "cut.mp4").exists(), said
    sys.exit()
if case == "ending":
    d.launch = Mock(side_effect=RuntimeError("launched"))
    late = []
    for name in ("no-ending", "bad.unknown", "bad.gif", "bad.webm", "bad.mp3", "bad.png"):
        try:
            record(name)
        except RuntimeError:
            late.append(name)
        except SystemExit as exc:
            assert name in str(exc.code) and ".mp4" in str(exc.code), exc.code
    assert not late, f"reached launch with {late}"
    print("ending: refused all six before launch")
    sys.exit()

# A readable video alone cannot say whether the last frames made it.
def launch(a, command, width, height, base, displaylog, appout, sound):
    Path(f"{base}.bus.log").write_text("private bus log")
    return Mock(poll=lambda: None), None, ":private", None, {}, None, Mock()
d.launch = launch
d.place_window = d.settle = d.run_countdown = d.check_at_end = d.end_run = Mock()
take = (top / "playable.mkv").read_bytes()
def start(a, env, display, wayland, width, height, part, log, sound):
    part.write_bytes(take)
    end = {"flush": "exit 1", "killed": "kill -KILL $$",
           "sync": "exit 0", "success": "exit 0"}[case]
    proc = subprocess.Popen(["sh", "-c", 'read -r key || [ "$key" = q ] || exit 2; ' + end],
                            stdin=subprocess.PIPE)
    return proc, None, 0
d.start_recorder = start
if case == "sync":
    d.sync_part = Mock(side_effect=OSError(errno.ENOSPC, "disk full"))
output = top / (case + ".mkv")
out, err = io.TextIOWrapper(io.BytesIO()), io.StringIO()
buslog = d.state_dir() / f"{os.environ['GATE_RUN']}{output.name}.bus.log"
with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
    try:
        record(output.name)
    except SystemExit as exc:
        said = err.getvalue() + str(exc.code)
    else:
        if case == "success":
            assert out.buffer.getvalue() == os.fsencode(output) + b"\n", err.getvalue()
            assert not buslog.exists(), f"a successful recording left its private bus log: {buslog}"
            sys.exit()
        raise AssertionError(f"{case}: reported success with a cut .mkv")
assert case != "success", said
assert buslog.is_file(), f"a failed recording removed its private bus log: {buslog}"
assert output.read_bytes() == take and not out.tell(), (case, said)
if case == "sync":
    assert "disk full" in said and f"video is in {output}" in said, "sync: kept video not reported"
    print("sync: named the kept video and the write failure")
else:
    assert "recorder stopped early" in said, (case, said)
    print(f"{case}: refused the cut .mkv and kept it")
TAKEPY
done

step "a recorder killed mid-run fails the run"
# needs recording wait
# DEMO-0116. A killed ffmpeg leaves an mp4 with no index. The file is there
# and not empty, and the run used to print its path and exit 0.
set +e
./demoreel record -n "${GATE_RUN}main" -o "$tmp/killed.mp4" -d 6 -s 320x240 -- xclock \
    >"$tmp/killed.out" 2>"$tmp/killed.err" &
killed_rec=$!
wait_said_recording "$tmp/killed.err" "$killed_rec"
sleep 1.5
pkill -KILL -f "^ffmpeg .*-y $tmp/\.demoreel-part-"
wait "$killed_rec"
killed_status=$?
set -e
[ "$killed_status" -ne 0 ] && [ ! -s "$tmp/killed.out" ] || {
    echo "a run whose recorder was killed exited $killed_status and printed" \
         "'$(cat "$tmp/killed.out")'" >&2
    exit 1
}
grep -q 'the video cannot be played' "$tmp/killed.err" || {
    echo "the run failed, but not on the playable-video check:" >&2
    cat "$tmp/killed.err" >&2
    exit 1
}
echo "a run whose recorder was killed fails, and prints no path"

step "a recorder or a display that ends early fails the run"
# needs recording wait
# DEMO-0094. A stray SIGTERM makes ffmpeg finish its file, so a -d 8 run came
# back with a playable 2-second video, exit 0 and a printed path. A display that
# died took the app with it, and the run took that for an app that closed: the
# same result, measured.
for early in recorder display; do
    set +e
    ./demoreel record -n "${GATE_RUN}early" -o "$tmp/early.mp4" -d 20 -s 320x240 -- xclock \
        >"$tmp/early.out" 2>"$tmp/early.err" &
    early_rec=$!
    wait_said_recording "$tmp/early.err" "$early_rec"
    sleep 1
    if [ "$early" = recorder ]; then
        pkill -TERM -f "^ffmpeg .*-y $tmp/\.demoreel-part-"
    else
        for server in $(pgrep -u "$(id -u)" -x Xvfb); do
            grep -q "/${GATE_RUN}early\." < <(tr '\0' ' ' <"/proc/$server/cmdline") && kill -KILL "$server"
        done
    fi
    wait "$early_rec"
    early_status=$?
    set -e
    [ "$early_status" -ne 0 ] && [ ! -s "$tmp/early.out" ] || {
        echo "a run whose $early ended early exited $early_status and printed" \
             "'$(cat "$tmp/early.out")'" >&2
        exit 1
    }
    grep -q 'the recorder stopped early' "$tmp/early.err" || {
        echo "the run failed, but did not say the recorder stopped:" >&2
        cat "$tmp/early.err" >&2
        exit 1
    }
done
echo "a run cut short by its recorder or its display fails, and prints no path"

step "an app's children go with it, after it has exited too, and out of its group"
# needs recording
# DEMO-0094. The app's process group was skipped once its leader had exited, so
# a wrapper script's children outlived the run, and those ignoring SIGTERM got
# no SIGKILL. A survivor's sound moves to the real output once the sink goes,
# against DEMO-0106 INV-9. Measured: both sleeps here were still running.
# DEMO-0365. A child in a session of its own is in no group of the app's: GIMP's
# Flatpak starts its image loaders so, and they outlived every run. The two
# setsid sleeps stand in for them; both were still running.
cat >"$tmp/wrapper.sh" <<'WRAP'
#!/bin/sh
sleep 7771 &
(trap '' TERM; exec sleep 7772) &
setsid sleep 7773 &
setsid sh -c "trap '' TERM; exec sleep 7774" &
xclock &
sleep 2
exit 0
WRAP
chmod +x "$tmp/wrapper.sh"
# The stray sleeps of a run that failed this step, found by this step's group.
wrapper_left() {
    local p
    for p in $(pgrep -u "$(id -u)" -f '^sleep 777[1-4]$' || true); do
        if grep -qz "^XAUTHORITY=.*/${GATE_RUN}wrapper\\." "/proc/$p/environ" 2>/dev/null; then
            echo "$p"
        fi
    done
}
./demoreel record -n "${GATE_RUN}wrapper" -o "$tmp/wrapper.mp4" -d 8 -s 320x240 -- "$tmp/wrapper.sh" \
    >/dev/null 2>"$tmp/wrapper.err" || {
    cat "$tmp/wrapper.err" >&2
    # shellcheck disable=SC2046  # each pid is its own word
    kill -KILL $(wrapper_left) 2>/dev/null || true  # one ignores TERM, for two hours
    exit 1; }
left=$(wrapper_left)
if [ -n "$left" ]; then
    echo "processes the app started outlived the run: $(echo "$left" | tr '\n' ' ')" >&2
    # shellcheck disable=SC2086  # each pid is its own word
    kill -KILL $left
    exit 1
fi
# A group number can be reused once its leader is reaped and the group is empty,
# so a number some process now holds is left alone. This cannot be forced.
python3 - <<'REUSEPY'
import importlib.machinery, importlib.util, os, subprocess
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
done = subprocess.Popen(["true"], start_new_session=True)
done.wait()
signalled = []
os.killpg = lambda *a: signalled.append(a)
d.proc_stat = lambda pid, field: "S"  # the number is held by a process again
d.end_process(done)
assert not signalled, f"signalled a reused group: {signalled}"
print("a run's children go with it, and a reused number is left alone")
REUSEPY

step "a replacement and an app child with an unreadable environment go too"
for stray_kind in replacement unreadable; do
    python3 - "$tmp" "$stray_kind" <<'ORPHANPY'
import importlib.machinery, importlib.util, os, select, sys, types
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
base, kind = Path(sys.argv[1]) / "orphan", sys.argv[2]
d.start_xvfb = lambda *args: (None, ":private", base)
d.park_pointer = lambda *args: None
args = types.SimpleNamespace(gpu=False, desktop_bus=True, cursor=False)
# The orphan holds the output pipe open. Closing its input releases it even
# when the check fails.
child = """
import ctypes, os, signal, sys
if os.fork():
    os._exit(0)
os.setsid()
if sys.argv[1] == "unreadable":
    assert ctypes.CDLL(None).prctl(4, 0, 0, 0, 0) == 0  # PR_SET_DUMPABLE
else:
    def replace(*args):
        signal.signal(signal.SIGTERM, signal.SIG_DFL)
        if os.fork():
            os._exit(0)
    signal.signal(signal.SIGTERM, replace)
print(os.getpid(), flush=True)
os.read(0, 1)
"""
reader, release = os.pipe()
os.dup2(reader, 0)
report, writer = os.pipe()
with os.fdopen(writer, "wb") as out:
    _, app, _, auth, _, _, _ = d.launch(args, [sys.executable, "-c", child, kind],
                                        64, 48, base, None, out, None)
try:
    app.wait(timeout=10)
    pid = int(os.read(report, 128))
    if kind == "unreadable":
        try:
            Path(f"/proc/{pid}/environ").read_bytes()
        except PermissionError:
            pass
        else:
            sys.exit("control: the orphan's environment was readable")
    d.end_run(app, None, None, None, auth)
    assert select.select([report], [], [], 0)[0], f"{kind}: a detached child survived"
finally:
    os.close(release)
print(f"{kind}: no detached child survived")
ORPHANPY
done

step "a sandboxed app's strays go with it, and teardown takes any path, descriptor and namespace"
# needs recording
# DEMO-0382. Inside a Flatpak XAUTHORITY is /run/flatpak/Xauthority, so a stray
# carried the run's marks only through its sink's name, and with no private
# sink it carried none. A pactl that fails leaves the run without a sink; the
# setsid sleep stands in for the sandbox's stray. Measured: it outlived the run.
mkdir -p "$tmp/nopactl"
printf '#!/bin/sh\nexit 1\n' >"$tmp/nopactl/pactl"
chmod +x "$tmp/nopactl/pactl"
cat >"$tmp/sandboxed.sh" <<'WRAP'
#!/bin/sh
XAUTHORITY=/run/flatpak/Xauthority setsid sleep 7775 &
stray=$!
for _ in $(seq 1 100); do
    if [ "$(tr '\0' '\n' 2>/dev/null <"/proc/$stray/cmdline")" = "$(printf 'sleep\n7775')" ]; then
        echo "$stray" >"$0.stray"
        break
    fi
    kill -0 "$stray" 2>/dev/null || break
    sleep 0.1
done
xclock &
sleep 2
exit 0
WRAP
chmod +x "$tmp/sandboxed.sh"
sandboxed_left() {
    local p
    for p in $(pgrep -u "$(id -u)" -f '^sleep 7775$' || true); do
        if grep -qz "^GATE_STRAY=${GATE_RUN}sandboxed$" "/proc/$p/environ" 2>/dev/null; then
            echo "$p"
        fi
    done
}
GATE_STRAY="${GATE_RUN}sandboxed" PATH="$tmp/nopactl:$PATH" \
    ./demoreel record -n "${GATE_RUN}sandboxed" -o "$tmp/sandboxed.mp4" -d 3 -s 320x240 \
    -- "$tmp/sandboxed.sh" >/dev/null 2>"$tmp/sandboxed.err" || {
    cat "$tmp/sandboxed.err" >&2
    # shellcheck disable=SC2046  # each pid is its own word
    kill -KILL $(sandboxed_left) 2>/dev/null || true
    exit 1; }
grep -q 'no private sound output' "$tmp/sandboxed.err" || {
    echo "the run had a private sink, so it did not test a run without one:" >&2
    cat "$tmp/sandboxed.err" >&2
    # shellcheck disable=SC2046  # each pid is its own word
    kill -KILL $(sandboxed_left) 2>/dev/null || true
    exit 1; }
[ -s "$tmp/sandboxed.sh.stray" ] || {
    echo "the stand-in stray never started, so nothing was tested" >&2
    exit 1; }
left=$(sandboxed_left)
if [ -n "$left" ]; then
    echo "a stray with the sandbox's XAUTHORITY outlived a run with no sink: $left" >&2
    # shellcheck disable=SC2086  # each pid is its own word
    kill -KILL $left
    exit 1
fi
echo "the sandboxed stray started and went with the run"
# DEMO-0392, DEMO-0391, DEMO-0411, in-process: a state path that is not UTF-8,
# a pidfd past 1023, and a sink named in another pid namespace.
python3 - <<'SWEEPPY'
import fcntl, importlib.machinery, importlib.util, os, re, resource, signal, subprocess, sys, time
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
failed = []

def stray(auth):
    # A process carrying the run's XAUTHORITY, in a session of its own.
    return subprocess.Popen(["sleep", "7776"], start_new_session=True,
                            env=dict(os.environ, XAUTHORITY=os.fsdecode(auth)))

def swept(proc):
    try:
        proc.wait(timeout=10)
        return True
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait()
        return False

# DEMO-0392. A state path that is not UTF-8 raised in teardown.
odd = Path(os.fsdecode(b"/nonexistent/demoreel-\xff.auth"))
proc = stray(odd)
time.sleep(0.2)
try:
    d.end_strays(odd, None)
except Exception as exc:  # noqa: BLE001
    failed.append(f"a state path that is not UTF-8 raised {exc!r}")
if not swept(proc):
    failed.append("a stray of a state path that is not UTF-8 was left running")

# DEMO-0391. select() refuses a descriptor past 1023.
soft, hard = resource.getrlimit(resource.RLIMIT_NOFILE)
if hard != resource.RLIM_INFINITY and hard < 4096:
    sys.exit(f"the descriptor limit's ceiling is {hard}, below the 4096 this needs")
resource.setrlimit(resource.RLIMIT_NOFILE, (4096, hard))
opened = os.pidfd_open
def high(pid, *args):
    fd = opened(pid, *args)
    moved = fcntl.fcntl(fd, fcntl.F_DUPFD_CLOEXEC, 2000)  # the lowest free one past 2000
    os.close(fd)
    return moved
os.pidfd_open = high
plain = Path("/nonexistent/demoreel-high.auth")
proc = stray(plain)
time.sleep(0.2)
try:
    d.end_strays(plain, None)
except Exception as exc:  # noqa: BLE001
    failed.append(f"a pidfd past 1023 raised {exc!r}")
os.pidfd_open = opened
if not swept(proc):
    failed.append("a stray held by a pidfd past 1023 was left running")

auth = Path(f"/nonexistent/demoreel-fd-limit-{os.getpid()}.auth")
children = [stray(auth) for _ in range(6)]
before = resource.getrlimit(resource.RLIMIT_NOFILE)
limit = max(map(int, os.listdir("/proc/self/fd"))) + 3
try:
    resource.setrlimit(resource.RLIMIT_NOFILE, (limit, before[1]))
    d.end_strays(auth, None)
finally:
    resource.setrlimit(resource.RLIMIT_NOFILE, before)
    left = [proc.pid for proc in children if proc.poll() is None]
    for proc in children:
        if proc.pid in left:
            proc.kill()
        proc.wait()
if left:
    failed.append(f"the descriptor limit left {len(left)} of {len(children)} marked strays running")

# DEMO-0411. A sink's pid is judged only in the namespace that wrote it.
dead = subprocess.Popen(["true"])
dead.wait()
ours = d.pid_namespace()
other = ours + 1
modules = "\n".join([
    f"11\tmodule-null-sink\tsink_name={d.SINK_PREFIX}ns{other}-{dead.pid}-{'a' * 16}",
    f"12\tmodule-null-sink\tsink_name={d.SINK_PREFIX}ns{ours}-{dead.pid}-{'b' * 16}",
    f"13\tmodule-null-sink\tsink_name={d.SINK_PREFIX}ns{ours}-{os.getpid()}-{'c' * 16}",
    # The name a demoreel from before DEMO-0411 gave, which no run else unloads.
    f"14\tmodule-null-sink\tsink_name={d.SINK_PREFIX}{dead.pid}-{'d' * 16} sink_properties=x",
])
unloaded = []
def pactl(*args):
    if args[0] == "list":
        return modules
    unloaded.append(args[1])
    return ""
d.pactl = pactl
try:
    d.sweep_sinks()
except Exception as exc:  # noqa: BLE001
    failed.append(f"sweep_sinks raised {exc!r}")
if unloaded != ["12", "14"]:
    failed.append(f"sweep_sinks unloaded {unloaded}, not just the dead runs of this namespace")

# DEMO-0488. 1.0.0 reads digits after the prefix as a pid, and a namespace's
# number overflowed its os.kill, so it crashed while this demoreel recorded.
loaded = []
def pactl_loading(*args):
    if args[0] == "load-module":
        loaded.append(args[2])
        return "15\n"
    if args[:3] == ("list", "short", "sinks"):
        return "".join(f"1\t{one.removeprefix('sink_name=')}\tx\n" for one in loaded)
    return ""
d.pactl = pactl_loading
d.load_sink("gate")
if len(loaded) != 1 or not loaded[0].startswith(f"sink_name={d.SINK_PREFIX}"):
    failed.append(f"load_sink loaded {loaded}, not one sink of this user's")
elif re.search(rf"(?:^|\s)sink_name={re.escape(d.SINK_PREFIX)}(\d+)-", loaded[0]):
    failed.append(f"demoreel 1.0.0 reads a pid in {loaded[0]}")

if failed:
    print("\n".join(failed), file=sys.stderr)
    sys.exit(1)
print("teardown sweeps take any state path, any descriptor, and only this namespace's sinks")
SWEEPPY

step "a run finishes only what it recorded, and keeps its first error"
# needs recording gpu check
# DEMO-0094. Finishing ran in a finally whether or not this run had recorded
# anything. A part file a killed run left was finished by a later run that had
# failed at start, which overwrote -o and deleted the part; one that could not
# be finished replaced the real error with its own. Measured with both. A part's
# name is random now, so no later run can find one: the file here is at the name
# they used to have, and checks that stays true.
# Each backend gets the same runs: the default one moves its take into place
# alone, and --gpu copies it first, so only --gpu has a copy to fail.
finish_backends=(default)
# check's own step wrote what it says here to $tmp/check.err.
if ! grep -q -- '--gpu: ready' "$tmp/check.err"; then
    skipped "demoreel check says --gpu is not ready, so only the default backend's half ran"
else
    finish_backends+=(--gpu)
fi
for backend in "${finish_backends[@]}"; do
    flags=()
    [ "$backend" = default ] || flags=("$backend")
    stale="$tmp/.stale.demoreel-part.mp4"
    ffmpeg -nostdin -y -v error -f lavfi -i testsrc=d=1 -c:v libx264 "$stale"
    stale_sum=$(sha256sum <"$stale")
    set +e
    gpu_run "$tmp/stale.err" \
        ./demoreel record "${flags[@]}" -n "${GATE_RUN}stale" -o "$tmp/stale.mp4" -s 320x240 -- sh -c 'exit 3'
    stale_status=$?
    set -e
    [ "$stale_status" -ne 0 ] && [ ! -e "$tmp/stale.mp4" ] || {
        echo "$backend: a run that failed at start finished another run's part file" >&2
        cat "$tmp/stale.err" >&2
        exit 1
    }
    [ "$(sha256sum <"$stale")" = "$stale_sum" ] && grep -q 'exited with status 3' "$tmp/stale.err" || {
        echo "$backend: the part file was touched, or the app's failure was not what was said:" >&2
        cat "$tmp/stale.err" >&2
        exit 1
    }
    head -c 5000 /dev/urandom >"$stale"
    set +e
    gpu_run "$tmp/stale.err" \
        ./demoreel record "${flags[@]}" -n "${GATE_RUN}stale" -o "$tmp/stale.mp4" -s 320x240 -- sh -c 'exit 3'
    set -e
    grep -q 'exited with status 3' "$tmp/stale.err" || {
        echo "$backend: an unfinishable part file replaced the app's failure:" >&2
        cat "$tmp/stale.err" >&2
        exit 1
    }
    rm "$stale"
    # A run that did record and failed mid-way still says why last. On --gpu
    # the copy of the take fails too, through a stand-in ffmpeg.
    mkdir -p "$tmp/noremux"
    cat >"$tmp/noremux/ffmpeg" <<SHIM
#!/bin/sh
case "\$*" in *demoreel-part*) exit 1 ;; esac
exec $(command -v ffmpeg) "\$@"
SHIM
    chmod +x "$tmp/noremux/ffmpeg"
    shim=$PATH
    [ "$backend" = default ] || shim="$tmp/noremux:$PATH"
    # A new folder for each try: a stalled run may leave its own part in it.
    midway_take() {
        rm -rf "$tmp/midway"
        mkdir -p "$tmp/midway"
        PATH="$shim" ./demoreel record "$@" -n "${GATE_RUN}stale" -o "$tmp/midway/take.mp4" -s 320x240 \
            -a 'key Bogus_Key' -- xclock
    }
    set +e
    gpu_run "$tmp/midway.err" midway_take "${flags[@]}"
    midway_status=$?
    set -e
    [ "$midway_status" -ne 0 ] \
        && grep -q 'key step failed' < <(sed -n '/^demoreel:/p' "$tmp/midway.err" | tail -n 1) \
        && { [ "$backend" = default ] || grep -q 'could not finish the video' "$tmp/midway.err"; } || {
        echo "$backend: the run's first error was not what it ended on (exit $midway_status):" >&2
        cat "$tmp/midway.err" >&2
        exit 1
    }
    midway_kept=$(find "$tmp/midway" -maxdepth 1 -name '.demoreel-*')
    if [ "$backend" = default ]; then
        # The failed take is at -o, as README promises, with nothing beside it.
        [ -s "$tmp/midway/take.mp4" ] && [ -z "$midway_kept" ] || {
            echo "$backend: a failed take should be at -o, with no part beside it:" >&2
            ls -A "$tmp/midway" >&2
            cat "$tmp/midway.err" >&2
            exit 1
        }
        continue
    fi
    # The recording is kept and named, and the failed copy of it is not kept.
    [ "$(printf '%s\n' "$midway_kept" | wc -l)" = 1 ] && [ -s "$midway_kept" ] \
        && grep -qF "$midway_kept" "$tmp/midway.err" || {
        echo "$backend: a part that could not be finished should be kept and named, alone:" >&2
        find "$tmp/midway" -maxdepth 1 -name '.demoreel-*' >&2
        cat "$tmp/midway.err" >&2
        exit 1
    }
    rm "$midway_kept"
done
echo "on ${finish_backends[*]}: a stale part file is left alone, and the first error is the one said last"

step "a signal while a display starts or ends leaves none behind"
# DEMO-0094. shot and check exit through die() on SIGTERM. Landing while Xvfb
# started, or in the finally that ends it, that skipped the code ending it, and
# check also took it for "the display did not start". The state directory is
# this step's own, so the only servers it can match are these. A stand-in Xvfb
# says when it has begun, and starts the real one a moment later.
mkdir -p "$tmp/sigshim" "$tmp/sigstate"
cat >"$tmp/sigshim/Xvfb" <<SHIM
#!/bin/sh
touch "$tmp/xvfb-begun"
sleep 1
exec $(command -v Xvfb) "\$@"
SHIM
chmod +x "$tmp/sigshim/Xvfb"
cat >"$tmp/stubborn.sh" <<'STUBBORN'
#!/bin/sh
trap '' TERM
xclock &
exec sleep 60
STUBBORN
chmod +x "$tmp/stubborn.sh"
PATH="$tmp/sigshim:$PATH" XDG_RUNTIME_DIR="$tmp/sigstate" python3 - "$tmp" <<'SIGPY'
import os, signal, subprocess, sys, time
from pathlib import Path
tmp = Path(sys.argv[1])
begun, shim_path = tmp / "xvfb-begun", os.environ["PATH"]
plain_path = shim_path.split(":", 1)[1]


def servers():
    # The stand-in too, as the shell running it: a display it has yet to exec
    # is one the case leaves behind, and waiting for the exec raced it.
    found = subprocess.run(["pgrep", "-f", f"^([^ ]*sh )?[^ ]*Xvfb .*{tmp}/sigstate"],
                           capture_output=True, text=True).stdout.split()
    return [pid for pid in found if pid != str(os.getpid())]


def end_servers():
    for pid in servers():
        os.kill(int(pid), signal.SIGKILL)


def wait_for(path):
    for _ in range(300):
        if path.exists():
            return
        time.sleep(0.05)
    raise SystemExit(f"{path} never appeared")


def try_case(name, args, marker, env_path, sig=signal.SIGTERM):
    begun.unlink(missing_ok=True)
    err = tmp / f"sig-{name}.err"
    # Every way out ends what the case started: a failure here once left its
    # Xvfb where no sweep reaches (DEMO-0357).
    try:
        with open(err, "w") as errfile:
            run = subprocess.Popen(["./demoreel", *args], stdout=subprocess.DEVNULL,
                                   stderr=errfile, start_new_session=True,
                                   env=dict(os.environ, PATH=env_path))
            try:
                wait_for(marker)
                time.sleep(0.3)
                run.send_signal(sig)
                run.wait(timeout=60)
            finally:
                if run.poll() is None:
                    run.kill()
                    run.wait()
        left = servers()
    finally:
        end_servers()
    if left:
        raise SystemExit(f"{name}: {sig.name} left a display running:\n{err.read_text()}")
    return run.returncode, err.read_text()


status, said = try_case("shot-start", ["shot", "-o", str(tmp / "sig.png"), "-s", "320x240",
                                       "--", "xclock"], begun, shim_path)
if status == 0 or "ended by SIGTERM" not in said:
    raise SystemExit(f"shot: SIGTERM at start was not reported (exit {status}):\n{said}")

status, said = try_case("check", ["check"], begun, shim_path)
if status == 0 or "ended by SIGTERM" not in said or "did not start" in said:
    raise SystemExit(f"check: SIGTERM at start was not reported (exit {status}):\n{said}")

# Ctrl+C, the same (DEMO-0352): it raised KeyboardInterrupt before the display
# had an owner to end it.
for name, args in (("shot-start-int", ["shot", "-o", str(tmp / "sigint.png"), "-s",
                                       "320x240", "--", "xclock"]),
                   ("check-int", ["check"])):
    status, said = try_case(name, args, begun, shim_path, signal.SIGINT)
    if status == 0 or "ended by SIGINT" not in said:
        raise SystemExit(f"{name}: Ctrl+C at start was not reported (exit {status}):\n{said}")

picture = tmp / "sigend.png"
try_case("shot-end", ["shot", "-o", str(picture), "-s", "320x240", "--settle", "20",
                      "--", str(tmp / "stubborn.sh")], picture, plain_path)
print("SIGTERM or Ctrl+C while a display starts, or SIGTERM as it ends, leaves none behind")
SIGPY

step "the sampling ffmpeg survives a Ctrl+C"
# needs recording
# DEMO-0094. A terminal's Ctrl+C goes to the whole foreground group, and the
# ffmpeg grabbing a sample was in it, so a clean stop landing on a sample failed
# as "could not sample". A stand-in says when the sample has begun, and takes a
# moment over it, so the Ctrl+C lands there every time.
mkdir -p "$tmp/sampleshim"
cat >"$tmp/sampleshim/ffmpeg" <<SHIM
#!/bin/sh
case "\$*" in
    *x11grab*"-pix_fmt gray"*) touch "$tmp/sampling"; sleep 1 ;;
esac
exec $(command -v ffmpeg) "\$@"
SHIM
chmod +x "$tmp/sampleshim/ffmpeg"
PATH="$tmp/sampleshim:$PATH" python3 - "$tmp" <<'SAMPLESTOPPY'
import os, signal, subprocess, sys, time
from pathlib import Path
tmp = Path(sys.argv[1])
err = tmp / "sampling.err"
with open(err, "w") as errfile:
    run = subprocess.Popen(
        ["./demoreel", "record", "-n", os.environ['GATE_RUN'] + "sampling", "-o", str(tmp / "sampling.mp4"),
         "-d", "6", "-s", "320x240", "--", "xclock"],
        stdout=subprocess.PIPE, stderr=errfile, start_new_session=True)
    for _ in range(300):
        if (tmp / "sampling").exists():
            break
        time.sleep(0.05)
    else:
        run.terminate()  # its teardown unloads its sound sink; a SIGKILL would not
        run.wait(60)
        raise SystemExit("no sample ever began:\n" + err.read_text())
    time.sleep(0.2)
    os.killpg(run.pid, signal.SIGINT)
    out, _ = run.communicate(timeout=60)
if run.returncode != 0 or out.decode().strip() != str(tmp / "sampling.mp4"):
    raise SystemExit(f"Ctrl+C on a sample failed the run (exit {run.returncode}):\n"
                     + err.read_text())
print("a Ctrl+C landing on a sample finishes the video")
SAMPLESTOPPY

step "a background run does not stop on the terminal"
# needs recording
# DEMO-0094. Four ffmpeg calls lacked the -nostdin their siblings have. Started
# in the background of a terminal, such an ffmpeg asks to change the terminal's
# settings and is stopped for it (measured: "Stopped (tty output)"), and the run
# ended with a message blaming the display. A real background job, on a real
# pseudo-terminal, covers the sample, the picture, its read-back and the cut.
if ! command -v script >/dev/null; then
    skipped "this machine has no script"
else
    cat >"$tmp/bgshot.sh" <<BG
set -m
XDG_RUNTIME_DIR="$aside_xdg" ./demoreel shot -o "$tmp/bgshot.png" -s 320x240 --region 0,0,100,100 --settle 20 \
    -- xclock >"$tmp/bgshot.out" 2>"$tmp/bgshot.err" &
wait \$!
echo \$? >"$tmp/bgshot.status"
BG
    script -qec "bash --noprofile --norc $tmp/bgshot.sh" /dev/null </dev/null >/dev/null
    [ "$(cat "$tmp/bgshot.status")" = 0 ] && [ -s "$tmp/bgshot.png" ] || {
        echo "a shot in a terminal's background failed (exit $(cat "$tmp/bgshot.status")):" >&2
        cat "$tmp/bgshot.err" >&2
        exit 1
    }
    echo "a shot in a terminal's background takes its picture"
fi

step "the log of a recorder that ended is whole, and written as it goes"
# DEMO-0094. wf-recorder's output reached the log only when the pipe ended, on a
# thread that could write after the run closed the file. That lost the log,
# which is what a failure's message points at, and printed a thread's traceback.
# A stand-in leaves a child holding the pipe past its own exit, so that happens
# every time.
mkdir -p "$tmp/logshim"
cat >"$tmp/logshim/wf-recorder" <<'SHIM'
#!/bin/sh
echo "Output #0"
echo midway
(sleep 1; echo the last line) &
exit 0
SHIM
chmod +x "$tmp/logshim/wf-recorder"
PATH="$tmp/logshim:$PATH" python3 - "$tmp" <<'LOGPY'
import importlib.machinery, importlib.util, os, sys, time
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
tmp = Path(sys.argv[1])
path = tmp / "wf.log"
proc, log = d.start_wf_recorder(dict(os.environ), "w", 1, tmp / "wf.mp4", path)
proc.wait()
# The copying thread may not have run yet on a loaded machine: wait for it.
d.poll(lambda: "midway" in path.read_text(), 5)
if "midway" not in path.read_text():
    raise SystemExit(f"the log was not written as it went: {path.read_text()!r}")
log.close()
if "the last line" not in path.read_text():
    raise SystemExit(f"closing the log lost the end of it: {path.read_text()!r}")
print("the log is written as the recorder talks, and closing waits for its end")
LOGPY

step "stop says what happened when the signal is refused"
# DEMO-0094. A pid reused by another user between the check and the signal
# raised PermissionError, a traceback. The race cannot be forced, so the refusal
# is faked: it must reach the same message as a run that ended on its own.
python3 - <<'REFUSEDPY'
import importlib.machinery, importlib.util, os, types
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
d.live_runs = lambda: [{"name": "x", "pid": 1, "recording": True}]
d.wait_for_video = lambda entry: False
def refuse(pid, sig):
    raise PermissionError
os.kill = refuse
try:
    d.cmd_stop(types.SimpleNamespace(name="x"))
except PermissionError:
    raise SystemExit("a refused signal ended stop in a traceback") from None
except SystemExit as exc:
    assert "the recording failed after it was stopped" in str(exc.code), exc.code
else:
    raise SystemExit("stop returned as if it had stopped a run it could not signal")
print("a refused signal is reported as a run that is no longer ours")
REFUSEDPY

step "a finished path keeps its bytes on an ASCII stdout"
ffmpeg -nostdin -v error -f lavfi -i testsrc2=s=64x48:d=1 -c:v libx264 -threads 1 -y "$tmp/bytes.mp4"
bytes_path="$tmp/$(printf 'b\303\251\377.png')"
if ! PYTHONUTF8=1 PYTHONIOENCODING=ascii ./demoreel poster "$tmp/bytes.mp4" -t 0 -o "$bytes_path" \
        >"$tmp/bytes.out" 2>"$tmp/bytes.err" || [ "$(cat "$tmp/bytes.out")" != "$bytes_path" ]; then
    cat "$tmp/bytes.err" >&2
    echo "ASCII stdout lost the file name's bytes" >&2; exit 1
fi
echo "ASCII stdout delivered the file name byte for byte"

step "a path that cannot be written is said, not a traceback"
# needs recording
# DEMO-0094. -o or --app-log under a folder that cannot be made ended in a
# Python traceback from mkdir or open.
for args in "-o /proc/nope/x.mp4" "--app-log /proc/nope/x.log" "--app-log /proc/nope.log"; do
    for cmd in record shot; do
        output="$tmp/unwritable.mp4"
        [ "$cmd" = shot ] && output="$tmp/unwritable.png"
        run_name=()
        [ "$cmd" = record ] && run_name=(-n "${GATE_RUN}unwritable")
        set +e
        # shellcheck disable=SC2086  # each case is several words
        ./demoreel "$cmd" "${run_name[@]}" -o "$output" -s 320x240 $args -- xclock \
            2>"$tmp/unwritable.err"
        unwritable_status=$?
        set -e
        [ "$unwritable_status" -ne 0 ] && grep -q 'could not write to /proc/nope' "$tmp/unwritable.err" \
            && ! grep -q Traceback "$tmp/unwritable.err" || {
            echo "$cmd $args was not refused in words (exit $unwritable_status):" >&2
            cat "$tmp/unwritable.err" >&2
            exit 1
        }
    done
done
echo "an unwritable -o or --app-log is refused with its reason"

step "the recorder's reports do not pile up in memory"
# DEMO-0094. The thread keeping ffmpeg's pipe drained used read(), which keeps
# everything until the pipe ends, so a -d 0 recording grew for as long as it
# ran. Waiting for that is the harm, so a stand-in ffmpeg sends 64 MB at once.
mkdir -p "$tmp/drainshim"
cat >"$tmp/drainshim/ffmpeg" <<SHIM
#!/bin/sh
echo frame=0
head -c 67108864 /dev/zero
touch "$tmp/drained"
exec sleep 60
SHIM
chmod +x "$tmp/drainshim/ffmpeg"
PATH="$tmp/drainshim:$PATH" python3 - "$tmp" <<'DRAINPY'
import importlib.machinery, importlib.util, os, sys, time
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
tmp = Path(sys.argv[1])
def resident():
    return int(Path("/proc/self/statm").read_text().split()[1]) * os.sysconf("SC_PAGE_SIZE")
before = resident()
proc, log, _ = d.start_ffmpeg(dict(os.environ), ":0", 2, 2, 1, tmp / "drain.mp4",
                              tmp / "drain.log", False)
try:
    if not d.poll(lambda: (tmp / "drained").exists(), 30):
        raise SystemExit("the stand-in ffmpeg never got its 64 MB out")
    grew = (resident() - before) / 1e6
finally:
    proc.kill()
    proc.wait()
    log.close()
if grew > 16:
    raise SystemExit(f"64 MB of reports grew demoreel by {grew:.0f} MB")
print(f"64 MB of reports grew demoreel by {grew:.1f} MB")
DRAINPY

step "stop fails when the run it stopped fails"
# needs recording
# DEMO-0047. A -d 0 run that is blank when stopped fails its end-of-run check,
# and stop used to print its path anyway, so `out=$(demoreel stop ...)` held a
# path for a failed run. sleep opens no window, so the display stays blank.
./demoreel record -o "$tmp/blankstop.mp4" -d 0 -n "${GATE_RUN}blankstop" -s 320x240 \
    --startup-timeout 1 -- sleep 60 >/dev/null 2>&1 &
recorder=$!
# stop gives a run that has not started yet only a moment, and its refusal
# would pass below; so it is aimed only once the run has its state file.
for _ in $(seq 1 300); do
    [ -e "$statedir/${GATE_RUN}blankstop.json" ] && break
    sleep 0.1
done
[ -e "$statedir/${GATE_RUN}blankstop.json" ] || {
    kill "$recorder" 2>/dev/null || true
    echo "the blank run never wrote its state file" >&2; exit 1; }
if blankpath=$(./demoreel stop "${GATE_RUN}blankstop" 2>"$tmp/blankstop.err"); then
    echo "stop succeeded for a run that failed, printing '$blankpath'" >&2
    exit 1
fi
[ -z "$blankpath" ] || {
    echo "stop printed '$blankpath' for a run that failed" >&2; exit 1; }
grep -q 'failed after it was stopped' "$tmp/blankstop.err" || {
    echo "stop failed, but not because the run it stopped failed:" >&2
    cat "$tmp/blankstop.err" >&2; exit 1; }
if wait "$recorder"; then
    echo "the blank run succeeded, so this step tested nothing" >&2; exit 1
fi
echo "stop failed with the run, and printed no path"

step "two runs started together under one name: one records, one is refused"
# needs recording
# DEMO-0011. The duplicate-name check used to read the state file and write it
# much later, so two runs launched together both passed it, both recorded, and
# the later one's state file hid the earlier one from `stop`. Measured at the
# time. A lock now makes the check atomic. Two runs started together need not
# overlap, so the first is held in the window instead: the name is claimed as a
# run claims it, and has no state file yet, while a second run starts.
python3 - "$tmp" <<'RACEPY'
import importlib.machinery, importlib.util, os, subprocess, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
name = os.environ["GATE_RUN"] + "race"
run = ["./demoreel", "record", "-n", os.environ["GATE_RUN"] + "race", "-o",
       f"{sys.argv[1]}/race.mp4", "-d", "1", "-s", "320x240", "--", "xclock"]
# The state file still there is an earlier run's (DEMO-0541): the refusal must not
# give its pid as the holder's. Once the holder has written its own, it does.
gone = subprocess.Popen(["true"])
gone.wait()
statefile = d.run_file(name, ".json")
d.write_state(statefile, {"name": name, "pid": gone.pid, "starttime": "1"})
held = d.claim_name(name)
try:
    second = subprocess.run(run, capture_output=True, text=True, timeout=60)
    d.write_state(statefile, {"name": name, "pid": os.getpid(),
                              "starttime": d.proc_starttime(os.getpid())})
    try:
        d.claim_name(name)
        named = "nothing: the name was claimed twice"
    except SystemExit as exc:
        named = str(exc.code)
finally:
    for fd in held:
        os.close(fd)
if "(pid" in second.stderr or f"(pid {os.getpid()})" not in named:
    sys.exit(f"over an earlier run's state file, whose pid was {gone.pid}, a run said:\n"
             f"{second.stderr}and over the holder's own, {os.getpid()}:\n{named}")
if second.returncode == 0 or "already running" not in second.stderr:
    sys.exit(f"a run started while its name was claimed exited {second.returncode}:\n"
             f"{second.stderr}")
# The control: let go, the same name records, so the claim was what refused it.
again = subprocess.run(run, capture_output=True, text=True, timeout=60)
if again.returncode != 0:
    sys.exit(f"with the claim let go, the run still failed:\n{again.stderr}")
print("a second run under a claimed name said:",
      second.stderr.strip().splitlines()[0].removeprefix("demoreel: "))
RACEPY

step "stop refuses a state file whose process is not ours"
# needs recording
python3 - <<'PROCCOMMPY'
import os, runpy
from pathlib import Path
start = runpy.run_path("demoreel")["proc_starttime"]
expected = start(os.getpid())
Path("/proc/self/comm").write_bytes(b"name ) \xd0")
try:
    got = start(os.getpid())
except UnicodeDecodeError as exc:
    raise AssertionError("a process name that is not UTF-8 broke the start-time check") from exc
assert expected and got == expected, (expected, got)
PROCCOMMPY
# A run killed with SIGKILL never reaches the cleanup in its `finally` block,
# so its state file outlives it -- and Linux recycles pids. Before the run's
# start time was recorded alongside the pid, stop asked only whether SOME
# process held that number and sent it SIGUSR1, whose default action is to
# terminate. Demonstrated at the time against a plain `sleep`, which died
# reporting "User defined signal 1", while stop printed a path and exited 0.
sleep 60 &
victim=$!
# A start time of 1 belongs to no real process: the field counts clock ticks
# since boot, so anything running now is far past it. That is the recycled-pid
# case -- right pid, wrong incarnation.
printf '{"name":"%s","pid":%d,"starttime":"1","display":":9","output":"%s"}\n' \
    "${GATE_RUN}stale" "$victim" "$tmp/never.mp4" > "$statedir/${GATE_RUN}stale.json"
if ./demoreel stop "${GATE_RUN}stale" >/dev/null 2>"$tmp/stale.err"; then
    kill "$victim" 2>/dev/null || true
    echo "stop acted on a state file whose recorded start time does not match" >&2
    exit 1
fi
# Refused as no such run, not by falling over first (DEMO-0095).
grep -q 'no recording named' "$tmp/stale.err" || {
    kill "$victim" 2>/dev/null || true
    echo "stop failed on the stale state file, but not by refusing it:" >&2
    cat "$tmp/stale.err" >&2; exit 1; }
if ! kill -0 "$victim" 2>/dev/null; then
    echo "stop signalled a process it never started" >&2
    exit 1
fi
kill "$victim" 2>/dev/null || true
wait "$victim" 2>/dev/null || true
rm -f "$statedir/${GATE_RUN}stale.json"
echo "stop left the unrelated process alone"
python3 - <<'PROCSTATPY'
import ctypes, importlib.machinery, importlib.util, os, sys
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
pid = os.getpid()
before = d.proc_starttime(pid)
assert before is not None, "the control process has no start time"
assert ctypes.CDLL(None).prctl(15, "яяяяяяяя".encode(), 0, 0, 0) == 0, "PR_SET_NAME failed"
raw = Path(f"/proc/{pid}/stat").read_bytes()
assert b"\xd1)" in raw, "the kernel did not cut the Cyrillic name mid-character"
try:
    after = d.proc_starttime(pid)
except UnicodeDecodeError:
    sys.exit("reading the start time rejected the cut Cyrillic process name")
assert after == before, f"a cut Cyrillic process name changed the start time: {before!r} to {after!r}"
PROCSTATPY

step "the virtual display refuses a client with no cookie, and the cookie stays private"
# needs recording gpu card
# The display is private or the tool has no point. Measured before this guard
# existed: a client with no credential at all read the geometry and grabbed a
# frame of whatever was on screen. Socket permissions cannot fix it, because
# Xvfb also listens on an abstract socket, which has none.
# The app itself probes first: the lock must already be in force when the app
# starts, not only by the time the gate looks (DEMO-0113). It also proves the
# refusal is the lock and not a dead display, by getting in with the cookie.
# xauth is wrapped to log its command line: any local user can read a command
# line, so the cookie must never be in one (DEMO-0094).
mkdir -p "$tmp/xauthspy"
cat >"$tmp/xauthspy/xauth" <<SPY
#!/bin/sh
printf '%s\n' "\$*" >>"$tmp/xauth.argv"
exec $(command -v xauth) "\$@"
SPY
chmod +x "$tmp/xauthspy/xauth"
# The server is logged in the same place: the file must hold the cookie before
# it starts, or a stranger can connect first and stay (DEMO-0094).
for server in Xvfb cage; do
    command -v "$server" >/dev/null || continue
    cat >"$tmp/xauthspy/$server" <<SPY
#!/bin/sh
echo 'server starts' >>"$tmp/xauth.argv"
exec $(command -v "$server") "\$@"
SPY
    chmod +x "$tmp/xauthspy/$server"
done
lock_check() {
    local name=$1; shift
    : >"$tmp/xauth.argv"
    # shellcheck disable=SC2016  # $? and $1 belong to the inner sh, not to us
    PATH="$tmp/xauthspy:$PATH" ./demoreel record -o "$tmp/$name.mp4" -d 0 -n "$name" \
        -s 640x480 "$@" \
        -- sh -c 'XAUTHORITY=/dev/null xdotool getdisplaygeometry >/dev/null 2>&1
                  echo $? >"$1.atstart"
                  xdotool getdisplaygeometry >/dev/null 2>&1
                  echo $? >"$1.holder"
                  stat -c %a "$XAUTHORITY" >"$1.mode"
                  exec xclock' sh "$tmp/$name" \
        >/dev/null 2>"$tmp/$name.err" &
    local rec=$! disp=""
    # Longer than a slow start takes, and over as soon as the run is.
    for _ in $(seq 1 200); do
        # sed, not grep: this script runs under pipefail, and grep exits 1 when
        # it matches nothing, which kills the run silently while we are still
        # waiting for the line to appear. sed exits 0 either way.
        disp=$(sed -n 's/.*recording \(:[0-9][0-9]*\).*/\1/p' "$tmp/$name.err" | head -1)
        [ -n "$disp" ] && break
        kill -0 "$rec" 2>/dev/null || break
        sleep 0.2
    done
    if [ -z "$disp" ]; then
        # Stop the run before failing, or it outlives the gate holding a display,
        # and the next run refuses the name it is still using.
        ./demoreel stop "$name" >/dev/null 2>&1 || kill "$rec" 2>/dev/null || true
        # DEMO-0496, as gpu_run does for a run in the foreground.
        if [ "${1:-}" = --gpu ] && [ "${lock_try:-1}" -lt 3 ]; then
            wait "$rec" || true
            if gpu_stalled "$tmp/$name.err"; then
                echo "try ${lock_try:-1} of 3: the display did not answer in time, and the card is busy elsewhere"
                lock_try=$((${lock_try:-1} + 1)) lock_check "$name" "$@"
                return
            fi
        fi
        echo "$name: the run never reported its display:" >&2
        cat "$tmp/$name.err" >&2
        exit 1
    fi
    set +e
    XAUTHORITY=/dev/null DISPLAY="$disp" xdotool getdisplaygeometry >/dev/null 2>&1
    local uncredentialed=$?
    # -nolisten tcp: an X server's TCP port is 6000 plus its display number.
    local port
    port=$(printf '%04X' $((6000 + ${disp#:})))
    awk -v p=":$port" '$4 == "0A" && $2 ~ p "$" { found = 1 } END { exit !found }' \
        /proc/net/tcp /proc/net/tcp6 2>/dev/null
    local listening=$?
    set -e
    ./demoreel stop "$name" >/dev/null
    wait "$rec" || true
    local atstart holder mode
    atstart=$(cat "$tmp/$name.atstart" 2>/dev/null || echo missing)
    holder=$(cat "$tmp/$name.holder" 2>/dev/null || echo missing)
    mode=$(cat "$tmp/$name.mode" 2>/dev/null || echo missing)
    case "$atstart" in
        missing|0)
            echo "$name: a client with no cookie was not refused when the app" \
                 "started (probe: $atstart) -- the lock was not yet in force" >&2
            exit 1 ;;
    esac
    [ "$holder" = 0 ] || {
        echo "$name: the app, holding the cookie, could not reach its display" \
             "(probe: $holder), so the refusal above proves nothing" >&2
        exit 1
    }
    [ "$uncredentialed" -ne 0 ] || {
        echo "$name: a client with no cookie read $disp -- the display is not private" >&2
        exit 1
    }
    [ "$mode" = 600 ] || {
        echo "$name: the auth file is mode $mode, not 600" >&2; exit 1; }
    [ "$listening" -ne 0 ] || {
        echo "$name: the X server for $disp is listening on TCP" >&2; exit 1; }
    # The display spies write "server starts" here too, so a line of xauth's own.
    grep -qvx 'server starts' "$tmp/xauth.argv" || {
        echo "$name: xauth was never called, so nothing checked its command line" >&2
        exit 1
    }
    if grep -Eq '[0-9a-fA-F]{32}' "$tmp/xauth.argv"; then
        echo "$name: the display's cookie was on xauth's command line" >&2; exit 1
    fi
    [ "$(head -1 "$tmp/xauth.argv")" != 'server starts' ] || {
        echo "$name: the X server started before its auth file held a cookie" >&2
        exit 1
    }
    echo "$name: no cookie, no way in, from the app's start on; 0600, no TCP, cookie in no command line"
}
lock_check "${GATE_RUN}cookie"
if [ "$gpu_ready" = 1 ]; then
    lock_check "${GATE_RUN}cookiegpu" --gpu
else
    skipped "on --gpu: the --gpu step above did not run here"
fi

step "a real Flatpak records with no flags, and with README's three"
# needs recording
# DEMO-0007, DEMO-0284. Nothing else tests a Flatpak itself, so a Flatpak
# release changing what it binds could break both commands README prints and
# the gate would stay green. The plain command works because demoreel's empty
# WAYLAND_DISPLAY gives the sandbox no Wayland socket, so a fallback-x11
# manifest binds X11, to the private display. The three flags are README's
# fallback for an app the plain command does not bring up.
#
# GIMP, deliberately not finbreak: a startup dialog and single-instance handover
# are the two traps README names, and a gate step is the wrong place to meet
# them. It is a plain GTK application, installed from Flathub, and it reaches
# the private display in about five seconds.
#
# What this proves is that a real Flatpak draws on the private display. It is
# NOT a check that GIMP finished starting: at three seconds the window in frame
# is its splash, which is what a recording that short honestly shows.
flatpak_app=org.gimp.GIMP
if ! command -v flatpak >/dev/null; then
    skipped "this machine has no flatpak"
elif ! flatpak info "$flatpak_app" >/dev/null 2>&1; then
    skipped "$flatpak_app is not installed"
elif grep -qx "$flatpak_app" < <(flatpak ps --columns=application 2>/dev/null); then
    # A running copy takes the launch over on the real desktop and the private
    # display stays empty, so the step would fail for a reason that is not
    # demoreel's. Skipping says which it is.
    skipped "$flatpak_app is already running, so a launch would hand over"
else
    for flags in "" "--socket=x11 --nosocket=wayland --filesystem=/tmp/.X11-unix"; do
        # shellcheck disable=SC2086  # $flags is a list of words, or none
        ./demoreel record -n "${GATE_RUN}flatpak" -o "$tmp/real-fp.mp4" -d 3 -s 800x600 \
            --startup-timeout 60 -- flatpak run $flags "$flatpak_app" >/dev/null
        [ -s "$tmp/real-fp.mp4" ] || {
            echo "no video written for flatpak run $flags $flatpak_app" >&2; exit 1; }
        assert_frame_drawn "$tmp/real-fp.mp4" 45 \
            "flatpak run ${flags:-with no flags} never reached the private display"
        rm "$tmp/real-fp.mp4"
    done
    echo "$flatpak_app drew on the private display with no flags, and with the three"
fi

step "stop and the name lock find a run begun before login"
python3 - "$tmp" <<'LOGINPY'
import contextlib, importlib.machinery, importlib.util, io, os, sys, types
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
top = Path(sys.argv[1])
fallback, login = top / "fallback", top / "login"
d.Path = lambda path: fallback if path == "/tmp" else Path(path)
os.environ["XDG_RUNTIME_DIR"] = str(fallback)
name = os.environ["GATE_RUN"] + "login"
held = d.claim_name(name)
file = d.run_file(name, ".json")
entry = dict(pid=os.getpid(), starttime=d.proc_starttime(os.getpid()), name=name,
             recording=False, output="before.mp4")
d.write_state(file, entry)
os.environ["XDG_RUNTIME_DIR"] = str(login)
failures = []
try:
    d.claim_name(name)
    failures.append("claimed twice")
except SystemExit as exc:
    assert "already running" in str(exc.code), exc.code
d.claim_name(name + "second")
os.environ["XDG_RUNTIME_DIR"] = str(fallback)
try:
    d.claim_name(name + "second")
    failures.append("claimed twice in reverse order")
except SystemExit as exc:
    assert "already running" in str(exc.code), exc.code
os.environ["XDG_RUNTIME_DIR"] = str(login)
if not d.live_runs():
    failures.append("missing from live runs")
assert not failures, failures
# The first read sees startup. Both later reads must use that same folder.
live = d.live_runs()
d.live_runs = lambda: live
d.write_state(file, dict(entry, recording=True))
def finish(pid, sig):
    if sig:
        assert pid == entry["pid"] and sig == d.signal.SIGUSR1, (pid, sig)
        d.write_state(file, dict(entry, recording=True, result="ok", output="finished.mp4"))
        d.is_our_run = lambda entry: False
d.os.kill = finish
out = io.TextIOWrapper(io.BytesIO())
with contextlib.redirect_stdout(out):
    d.cmd_stop(types.SimpleNamespace(name=name))
out.flush()
assert out.buffer.getvalue() == b"finished.mp4\n", out.buffer.getvalue()
print("login: name held, run listed, stop read the final path")
LOGINPY

step "a session without XDG_RUNTIME_DIR finds a run that has it"
# needs recording wait
# DEMO-0094. cron, or SSH without PAM, has no XDG_RUNTIME_DIR, and looked in
# /tmp: stop said no recording was running while one recorded, and a second run
# could take the same name. Measured. Where logind keeps the directory, that is
# what the variable would have said, so both ask there.
runtime="/run/user/$(id -u)"
if [ ! -d "$runtime" ] || [ ! -O "$runtime" ]; then
    skipped "this machine has no $runtime"
else
    XDG_RUNTIME_DIR="$runtime" ./demoreel record -n "${GATE_RUN}xdg" -o "$tmp/xdg.mp4" -d 0 -s 320x240 \
        -- xclock >/dev/null 2>"$tmp/xdg.err" &
    xdg_rec=$!
    wait_said_recording "$tmp/xdg.err" "$xdg_rec"
    set +e
    env -u XDG_RUNTIME_DIR ./demoreel record -n "${GATE_RUN}xdg" -o "$tmp/xdg2.mp4" -d 1 -s 320x240 \
        -- xclock >/dev/null 2>"$tmp/xdg2.err"
    second_status=$?
    xdg_stopped=$(env -u XDG_RUNTIME_DIR ./demoreel stop "${GATE_RUN}xdg" 2>"$tmp/xdg-stop.err")
    xdg_status=$?
    set -e
    # Finishes the video if stop could not find the run; a no-op if it did.
    kill "$xdg_rec" 2>/dev/null || true
    wait "$xdg_rec" || true
    [ "$xdg_status" -eq 0 ] && [ "$xdg_stopped" = "$tmp/xdg.mp4" ] || {
        echo "stop without the variable did not find the run (exit $xdg_status):" >&2
        cat "$tmp/xdg-stop.err" >&2
        exit 1
    }
    [ "$second_status" -ne 0 ] && grep -q 'already running' "$tmp/xdg2.err" || {
        echo "a second run without the variable took the same name (exit $second_status)" >&2
        exit 1
    }
    echo "stop and the name lock work across a missing XDG_RUNTIME_DIR"
fi

step "the state directory must be one we own"
# The run-state directory's name is predictable, so on a shared machine another
# user can create it first and demoreel would adopt it. The check is exercised
# inside $tmp with XDG_RUNTIME_DIR pointed at it, so nothing outside this run's
# own scratch directory is touched -- planting the real name under /tmp would
# collide with any other recording on the machine.
mkdir -p "$tmp/fakerun"
ln -s /tmp "$tmp/fakerun/demoreel-$(id -u)"
set +e
XDG_RUNTIME_DIR="$tmp/fakerun" ./demoreel record -n "${GATE_RUN}main" -o "$tmp/planted.mp4" \
    -d 3 -s 640x480 -- xclock >"$tmp/planted.out" 2>"$tmp/planted.err"
planted_status=$?
set -e
[ "$planted_status" -ne 0 ] || { echo "demoreel used a planted symlink" >&2; exit 1; }
grep -q 'not a directory you own' "$tmp/planted.err" || {
    echo "the run failed, but not on the state-directory guard:" >&2
    cat "$tmp/planted.err" >&2
    exit 1
}
# The link above is the caller's own, so only the not-a-directory half trips on it.
# The owner half is the one that stops another user who made the name first. It runs
# on a stand-in for lstat, in place of a second user, and nothing here touches /tmp.
python3 - "$tmp/stateowner" <<'STATEPY'
import importlib.machinery, importlib.util, os, stat, sys, tempfile
from pathlib import Path
from unittest.mock import Mock, patch
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
top = Path(sys.argv[1])
top.mkdir()
top = top.resolve()
me = os.getuid()
os.environ["XDG_RUNTIME_DIR"] = str(top)
name = top / f"demoreel-{me}"
logind = Path(f"/run/user/{me}")
real_lstat = os.lstat
owners = {}
def lstat(path, **kw):
    if owners.get(str(path)) == "absent":
        raise FileNotFoundError(path)
    st = real_lstat(path, **kw)
    uid = owners.get(str(path))
    return st if uid is None else os.stat_result((*st[:4], uid, *st[5:]))
os.lstat = lstat
def refused(said):
    try:
        got = d.state_dir()
    except SystemExit as exc:
        assert said in str(exc.code), exc.code
        return
    sys.exit(f"state_dir() took {got}, and should have said: {said}")
# A real directory, another user's.
name.mkdir(mode=0o755)
owners[str(name)] = me + 1
refused("not a directory you own")
assert stat.S_IMODE(real_lstat(name).st_mode) == 0o755, "it changed the mode of a folder not its own"
# The control: the same directory, the caller's, is taken and locked down.
owners.clear()
assert d.state_dir() == name
assert stat.S_IMODE(real_lstat(name).st_mode) == 0o700
name.rmdir()
# A file at that name.
name.write_text("")
refused("could not use")
name.unlink()
# With no variable: logind's directory if it is ours, and otherwise /tmp.
del os.environ["XDG_RUNTIME_DIR"]
owners[str(logind)] = "absent"
assert d.runtime_dir() == Path("/tmp"), d.runtime_dir()
if logind.is_dir() and real_lstat(logind).st_uid == me:
    owners[str(logind)] = me + 1
    assert d.runtime_dir() == Path("/tmp"), d.runtime_dir()
    owners.clear()
    assert d.runtime_dir() == logind, d.runtime_dir()

with tempfile.TemporaryFile(dir=top) as output:
    output.write(b"Output #0\n")
    output.seek(0)
    proc = Mock(stdout=output)

    def reported(fd, count):
        os.close(fd)
        return "wayland-0\n42\n"

    with patch.multiple(d, runtime_dir=lambda: Path("/tmp"), state_dir=lambda: top,
                        new_auth_file=Mock(), read_reported=reported, lock_display=Mock()):
        with patch.object(d.subprocess, "Popen", return_value=proc) as opened:
            d.start_gpu_display(320, 240, top / "gpu", top / "gpu.log")
            _, log = d.start_wf_recorder({}, "wayland-0", 1, top / "video.mp4", top / "wf.log")
            log.close()
    wrong = [(args[0], options["env"]["XDG_RUNTIME_DIR"])
             for (args,), options in opened.call_args_list
             if options["env"]["XDG_RUNTIME_DIR"] != str(top)]
    assert not wrong, f"GPU children used a shared runtime directory: {wrong}"
STATEPY
if [ ! -d "/run/user/$(id -u)" ] || [ ! -O "/run/user/$(id -u)" ]; then
    skipped "this machine has no /run/user folder of the caller's, so taking one did not run"
fi
echo "a state directory that is a link, a file or another user's is refused, and /tmp is the last resort"

step "environment and steps are read as written: a relative runtime folder, extra words, a gone display, os-release, a zero size or rate"
# needs recording
# DEMO-0383, 0388, 0389, 0399, in-process. A relative XDG_RUNTIME_DIR put the
# run's lock under the caller's folder; wait, move and hold dropped extra
# words; a hold or drag on a display that stopped answering waited a second
# timeout to release, and reported that instead of the first; and os-release's
# single quotes, or a system with only /usr/lib/os-release, gave no family.
python3 - <<'PARSEPY'
import importlib.machinery, importlib.util, os, subprocess, sys, tempfile
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
failed = []

# DEMO-0383. Not absolute is not a runtime folder (XDG Base Directory spec).
saved = os.environ.get("XDG_RUNTIME_DIR")
for value in ("rel", "./rel", "rel/x"):
    os.environ["XDG_RUNTIME_DIR"] = value
    got = d.runtime_dir()
    if not got.is_absolute():
        failed.append(f"XDG_RUNTIME_DIR={value!r} gave the runtime folder {got}")
os.environ["XDG_RUNTIME_DIR"] = "/somewhere/absolute"
if d.runtime_dir() != Path("/somewhere/absolute"):
    failed.append(f"an absolute XDG_RUNTIME_DIR was not taken: {d.runtime_dir()}")
if saved is None:
    del os.environ["XDG_RUNTIME_DIR"]
else:
    os.environ["XDG_RUNTIME_DIR"] = saved

# DEMO-0388. Extra words are refused, naming the step; the right count is read.
for step in ("wait 2 3", "move 1 2 3 4", "move 1 2 soon", "hold a 1 2",
             "move -1 2", "click 1 -2 right", "drag 1 2 -3 4"):
    try:
        d.parse_step(step)
    except SystemExit as exc:
        if repr(step) not in str(exc.code):
            failed.append(f"{step!r} was refused without naming it: {exc.code}")
        continue
    failed.append(f"{step!r} was accepted")
for step in ("wait 2", "move 1 2", "move 1 2 0.5", "hold a 1"):
    try:
        d.parse_step(step)
    except SystemExit as exc:
        failed.append(f"{step!r} was refused: {exc.code}")

# DEMO-0389. The display stops answering in the middle of a drag: a move
# times out, and the button's release must not wait a second timeout, or its
# error replaces the first. A hold shares the guard. Nothing runs beside a
# hold today, so its case marks the display gone during the wait by hand.
calls = []
def hung(cmd, **kw):
    calls.append(cmd[1])
    if cmd[1] == "getmouselocation":
        return subprocess.CompletedProcess(cmd, 0, b"X=0 Y=0", b"")
    if cmd[1] in ("keydown", "mousedown"):
        if cmd[1] == "keydown":  # the display goes, and the run stops, mid-hold
            d._display_gone.set()
            d._stop.set()
        return subprocess.CompletedProcess(cmd, 0, b"", b"")
    raise subprocess.TimeoutExpired(cmd, 1)
real_run = d.subprocess.run
d.subprocess.run = hung
env = {"DISPLAY": ":gate"}
for step, release in (("hold a 5", "keyup"), ("drag 0 0 10 10 0.1", "mouseup")):
    calls.clear()
    d._display_gone.clear()
    d._stop.clear()
    try:
        d.run_action(step, env)
    except SystemExit as exc:
        if step.startswith("hold") or "xdotool mousemove" not in str(exc.code):
            failed.append(f"{step!r} on a gone display said: {exc.code}")
    else:
        if step.startswith("drag"):
            failed.append(f"{step!r} on a hung display did not fail")
    if release in calls:
        failed.append(f"{step!r} tried {release} on a display known to be gone")
    if not calls or calls[-1] == "getmouselocation":
        failed.append(f"{step!r} never reached the display, so nothing was tested: {calls}")
d.subprocess.run = real_run
d._display_gone.clear()
d._stop.clear()

# DEMO-0399. Either quote is stripped; /usr/lib/os-release is the fallback.
real_path = d.Path
with tempfile.TemporaryDirectory() as tmp:
    single = Path(tmp, "single")
    single.write_text("NAME='Fedora Linux'\nID='fedora'\n")
    like = Path(tmp, "like")
    like.write_text("ID=nobara\nID_LIKE='rhel fedora'\n")
    for files, what in (({"/etc/os-release": single}, "ID='fedora'"),
                        ({"/etc/os-release": Path(tmp, "absent"),
                          "/usr/lib/os-release": single}, "only /usr/lib/os-release"),
                        ({"/etc/os-release": like}, "ID_LIKE='rhel fedora'")):
        d.Path = lambda p, *rest, files=files: real_path(files.get(str(p), p), *rest)
        family = d.distro_family()
        d.Path = real_path
        if family is None or family is not d.DISTRO_FAMILIES.get("fedora"):
            failed.append(f"{what} gave the family {family!r}, not Fedora's")

if failed:
    print("\n".join(failed), file=sys.stderr)
    sys.exit(1)
print("a relative runtime folder is ignored, extra words refused, no release on a gone display, os-release read as written")
PARSEPY
# DEMO-0400. A zero size or rate is refused before the display starts. The
# stand-in Xvfb leaves a mark if it is started at all.
mkdir -p "$tmp/markxvfb"
printf '#!/bin/sh\ntouch "%s"\nexit 1\n' "$tmp/xvfb-started" >"$tmp/markxvfb/Xvfb"
chmod +x "$tmp/markxvfb/Xvfb"
for args in "record -r 0" "record -r -5" "record -s 0x0" "record -s 0x480" "shot -s 640x0"; do
    rm -f "$tmp/xvfb-started"
    zero_name=()  # shot takes no run name
    [ "${args%% *}" = shot ] || zero_name=(-n "${GATE_RUN}zero")
    # shellcheck disable=SC2086  # each word is its own argument
    if PATH="$tmp/markxvfb:$PATH" ./demoreel $args "${zero_name[@]}" -o "$tmp/zero.out" \
            -- xclock >/dev/null 2>"$tmp/zero.err"; then
        echo "$args recorded instead of refusing" >&2; exit 1
    fi
    [ ! -e "$tmp/xvfb-started" ] || {
        cat "$tmp/zero.err" >&2
        echo "$args started the display before refusing" >&2; exit 1; }
    grep -qE 'above zero' "$tmp/zero.err" || {
        cat "$tmp/zero.err" >&2
        echo "$args did not say why it was refused" >&2; exit 1; }
done
# The control: a size and rate above zero do reach the display.
rm -f "$tmp/xvfb-started"
PATH="$tmp/markxvfb:$PATH" ./demoreel record -n "${GATE_RUN}zero" -r 30 -s 640x480 \
    -o "$tmp/zero.mp4" -- xclock >/dev/null 2>&1 || true
[ -e "$tmp/xvfb-started" ] || {
    echo "the control never started the stand-in Xvfb, so the refusals proved nothing" >&2
    exit 1; }
echo "a zero or negative size or rate is refused before the display starts"

step "the gate will not run as root"
# DEMO-0094. Several steps stand a root-owned file or link in for another
# user's. As root those are the caller's own, the guards let them through, and
# a step would write over a system file. The refusal is the first thing ci.sh
# does, so a stand-in for root is enough: no step behind it can run.
mkdir -p "$tmp/rootshim"
cat >"$tmp/rootshim/id" <<SHIM
#!/bin/sh
[ "\$1" = -u ] && { echo 0; exit 0; }
exec $(command -v id) "\$@"
SHIM
chmod +x "$tmp/rootshim/id"
set +e
PATH="$tmp/rootshim:$PATH" ./ci.sh --docs >"$tmp/asroot.out" 2>"$tmp/asroot.err"
asroot_status=$?
set -e
[ "$asroot_status" -ne 0 ] && grep -q 'will not run as root' "$tmp/asroot.err" \
    && [ ! -s "$tmp/asroot.out" ] || {
    echo "the gate ran as root (exit $asroot_status):" >&2
    cat "$tmp/asroot.err" >&2
    exit 1
}
echo "the gate stops before any step when run as root"

step "a path demoreel writes is walked, and every link and file on it checked"
# DEMO-0094. Only the last name used to be checked, so a planted link earlier in
# the path, or further along a chain, was followed. The gate has one account, so
# a stand-in for os.lstat says who owns what: that covers each rule, but not the
# kernel's own view of a second user. /etc/passwd and the root-owned link in the
# next step are real files of another owner. A link swapped in after the walk
# is covered at the last name only, here for the app log.
python3 - "$tmp/walk" <<'WALKPY'
import importlib.machinery, importlib.util, os, stat, sys
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
t = Path(sys.argv[1])
t.mkdir()
t = t.resolve()
(t / "dir").mkdir()
(t / "other").mkdir()
real_lstat = os.lstat
owners = {}
def lstat(path, **kw):
    st = real_lstat(path, **kw)
    uid = owners.get(str(path))
    return st if uid is None else os.stat_result((*st[:4], uid, *st[5:]))
os.lstat = lstat
THEM = os.getuid() + 1
def answer(raw, what, owned):
    """What own_path says about raw with these names owned by these users."""
    owners.clear()
    owners.update({str(t / name): uid for name, uid in owned.items()})
    try:
        return d.own_path(str(raw), what)
    except SystemExit as exc:
        return str(exc.code)
def refused(said, raw, what="output", **owned):
    got = answer(raw, what, owned.get("by", {}))
    assert isinstance(got, str) and said in got, (raw, owned, got)
def goes_to(where, raw, what="output", **owned):
    got = answer(raw, what, owned.get("by", {}))
    assert got == where, (raw, owned, got)

# A link on the way up: another user's is refused, root's and the caller's are
# followed, which is what /var/run -> /run needs.
(t / "up").symlink_to(t / "dir")
refused("goes through the symbolic link", t / "up/demo.mp4", by={"up": THEM})
refused(str(t / "up"), t / "up/demo.mp4", by={"up": THEM})
refused("goes through the symbolic link", t / "up/app.log", "app log", by={"up": THEM})
goes_to(t / "dir/demo.mp4", t / "up/demo.mp4", by={"up": 0})
goes_to(t / "dir/demo.mp4", t / "up/demo.mp4")
if os.path.islink("/var/run"):
    goes_to(Path(os.path.realpath("/var/run")) / "nothing.mp4", "/var/run/nothing.mp4")

# Along a chain: the caller's own link pointing at another link.
(t / "mine.mp4").symlink_to("hop")
(t / "hop").symlink_to("dir/real.mp4")
refused("goes through the symbolic link", t / "mine.mp4", by={"hop": THEM})
goes_to(t / "dir/real.mp4", t / "mine.mp4", by={"hop": 0})
goes_to(t / "dir/real.mp4", t / "mine.mp4")

# The name given itself: only the caller's, even in a folder reached through a
# trusted link.
(t / "dir/leaf.mp4").symlink_to("real.mp4")
refused("symbolic link another user made", t / "up/leaf.mp4",
        by={"up": 0, "dir/leaf.mp4": 0})
refused("symbolic link another user made", t / "mine.mp4", by={"mine.mp4": 0})
refused("symbolic link another user made", t / "mine.mp4", "app log", by={"mine.mp4": THEM})

# A link's own target can climb, and can go round for ever.
(t / "dir/back").symlink_to("../other")
goes_to(t / "other/f.mp4", t / "dir/back/f.mp4")
# DEMO-0398. ".." after a link climbs from where the link leads, as the kernel
# does. Folded first, it climbed from the folder the link is in.
(t / "dir/sub").mkdir()
(t / "deep").symlink_to(t / "dir/sub")
goes_to(t / "dir/x.mp4", f"{t}/deep/../x.mp4")
goes_to(t / "dir/x.mp4", f"{t}/deep/../x.mp4", "app log")
(t / "loop.mp4").symlink_to("loop.mp4")
refused("could not write to", t / "loop.mp4")

# Files: another user's regular file or pipe would hand them what is written.
(t / "theirs.mp4").write_bytes(b"")
refused("is a file another user owns", t / "theirs.mp4", by={"theirs.mp4": THEM})
refused("is a file another user owns", t / "theirs.mp4", "app log", by={"theirs.mp4": THEM})
goes_to(t / "theirs.mp4", t / "theirs.mp4")
(t / "to-theirs.mp4").symlink_to("theirs.mp4")
refused("is a file another user owns", t / "to-theirs.mp4", by={"theirs.mp4": THEM})
os.mkfifo(t / "pipe")
refused("is a file another user owns", t / "pipe", "app log", by={"pipe": THEM})
goes_to(t / "pipe", t / "pipe", "app log")
refused("is a file another user owns", "/etc/passwd")
refused("is a file another user owns", "/etc/passwd", "app log")
goes_to(Path("/dev/null"), "/dev/null", "app log")

# -o only ever takes an ordinary file: ffmpeg cannot write an mp4 to a pipe,
# and a finished file moved over a device or a pipe would replace it.
for bad in (t / "pipe", t / "dir", "/dev/null"):
    refused("is not an ordinary file", bad)

# A line break breaks the one-line stdout and the list of pieces given to ffmpeg.
refused("control character", t / "a\nb.mp4")
refused("control character", t / "dir\tx/b.mp4")
# And a name of the caller's own whose link reaches one: stdout prints the target.
(t / "to-break.mp4").symlink_to("a\nc.mp4")
refused("control character", t / "to-break.mp4")
# And whatever else a terminal or a text view obeys: C1, the line and paragraph
# separators, the bidi overrides and isolates, and a byte that is not UTF-8
# but is C1 to an 8-bit terminal. Each would be printed as it is on stdout
# (DEMO-0374). Any other such byte is the name's own: fin_s73 makes a film there.
for bad in ("\x85", "\x9b", "\u2028", "\u2029", "\u202e", "\u2066", "\udc9b"):
    refused("control", t / f"a{bad}b.mp4")
goes_to(t / "a\udcffb.mp4", t / "a\udcffb.mp4")
goes_to(t / "a b'c%d.mp4", t / "a b'c%d.mp4")

cwd = Path.cwd()
gone = t / "gone"
gone.mkdir()
os.chdir(gone)
gone.rmdir()
try:
    try:
        goes_to(t / "absolute.mp4", t / "absolute.mp4")
        refused("could not write to", "relative.mp4")
    except FileNotFoundError as exc:
        raise AssertionError("a removed working directory caused a traceback") from exc
finally:
    os.chdir(cwd)

readonly = t / "readonly"
readonly.mkdir(mode=0o500)
long_name = "x" * os.pathconf(t, "PC_NAME_MAX") + ".png"
parser = d.build_parser()
for path, reason in ((readonly / "out.png", "Permission denied"),
                     (t / long_name, "File name too long")):
    args = parser.parse_args(["shot", "-o", str(path), "--", "xclock"])
    try:
        d.prepare(args, recording=False)
    except SystemExit as exc:
        assert str(path) in str(exc.code) and reason in str(exc.code), exc.code
    else:
        raise AssertionError(f"prepare accepted {path}: expected {reason}")

# A link planted after the walk: demoreel opens the app log itself, and does
# not follow one at the last name. /dev/null and an ordinary file still open.
owners.clear()
log = d.own_path(str(t / "app.log"), "app log")
victim = t / "victim"
victim.write_bytes(b"precious")
log.symlink_to(victim)
try:
    d.open_app_log(log).close()
    raise AssertionError("the app log followed a link planted after the walk")
except SystemExit as exc:
    assert "could not write to" in str(exc.code), exc.code
assert victim.read_bytes() == b"precious"
log.unlink()
old = os.umask(0o027)
with d.open_app_log(log) as out:
    out.write(b"said")
os.umask(old)
assert stat.S_IMODE(real_lstat(log).st_mode) == 0o640, oct(real_lstat(log).st_mode)
with d.open_app_log(log) as out:
    pass
assert log.stat().st_size == 0, "an app log is written afresh"
d.open_app_log(Path("/dev/null")).close()
# DEMO-0290. `--app-log >(cmd)` names a pipe through /dev/fd: its /proc entry
# reads pipe:[N], no path, and the walk took that as a name to write.
owners.clear()
r, w = os.pipe()
try:
    log = d.own_path(f"/dev/fd/{w}", "app log")
    with d.open_app_log(log) as out:
        out.write(b"through the pipe")
    os.close(w)
    w = None
    assert os.read(r, 100) == b"through the pipe", "the app log did not reach the pipe"
    w2 = os.pipe()
    try:
        d.own_path(f"/dev/fd/{w2[1]}", "output")
        raise AssertionError("-o took a pipe")
    except SystemExit as exc:
        assert "not an ordinary file" in str(exc.code), exc.code
    finally:
        os.close(w2[0]); os.close(w2[1])
finally:
    os.close(r)
    if w is not None:
        os.close(w)
print("links on the way up and along a chain, and other users' files, are checked")
WALKPY

step "a recording is moved to -o when whole, and a failed retake leaves the last good take"
# needs recording wait
# DEMO-0094. The plain path wrote to -o from the first frame, so a retake that
# failed had already destroyed the take before it. This step records on the
# default backend; --gpu and --audio move their file into place through the
# same move_into_place, after a copy of their own.
parts() { find "$1" -maxdepth 1 -name '.demoreel-*' | wc -l; }
retake="$tmp/retake"
mkdir -p "$retake"
./demoreel record -d 0 -n "${GATE_RUN}part" -o "$retake/take.mp4" -s 320x240 -- xclock \
    >/dev/null 2>"$retake/take.err" &
take_rec=$!
wait_said_recording "$retake/take.err" "$take_rec"
[ ! -e "$retake/take.mp4" ] && [ "$(parts "$retake")" = 1 ] || {
    echo "a recording under way should be a part file, with nothing at -o:" >&2
    ls -la "$retake" >&2
    exit 1
}
sleep 1
take_stopped=$(./demoreel stop "${GATE_RUN}part") || true
wait "$take_rec" || true
[ "$take_stopped" = "$retake/take.mp4" ] || {
    echo "stop did not print the finished path, but '$take_stopped':" >&2
    cat "$retake/take.err" >&2
    exit 1
}
[ "$(parts "$retake")" = 0 ] || { echo "a finished run left a part" >&2; exit 1; }
ffprobe -v error "$retake/take.mp4" || { echo "the recording moved into place cannot be read" >&2; exit 1; }
good=$(sha256sum <"$retake/take.mp4")
chmod 600 "$retake/take.mp4"
# A retake that fails on the blank check.
set +e
./demoreel record -n "${GATE_RUN}part" -o "$retake/take.mp4" -d 1 -s 320x240 --settle 0 \
    --startup-timeout 2 -- sleep 30 \
    >"$retake/blank.out" 2>"$retake/blank.err"
retake_status=$?
set -e
kept=$(find "$retake" -maxdepth 1 -name '.demoreel-part-*')
[ "$retake_status" -ne 0 ] && [ ! -s "$retake/blank.out" ] \
    && [ "$(sha256sum <"$retake/take.mp4")" = "$good" ] \
    && grep -qF "was left as it was" "$retake/blank.err" \
    && [ -n "$kept" ] && [ -s "$kept" ] && grep -qF "flat colour: $kept" "$retake/blank.err" || {
    echo "a retake that failed should leave the last take, and say where it put its own:" >&2
    cat "$retake/blank.err" >&2
    ls -la "$retake" >&2
    exit 1
}
rm "$kept"
# A retake that fails before it records.
set +e
./demoreel record -n "${GATE_RUN}part" -o "$retake/take.mp4" -d 1 -s 320x240 -- sh -c 'exit 3' \
    >/dev/null 2>"$retake/early.err"
early_status=$?
set -e
[ "$early_status" -ne 0 ] && [ "$(sha256sum <"$retake/take.mp4")" = "$good" ] \
    && [ "$(parts "$retake")" = 0 ] || {
    echo "a retake that failed at start touched the take, or left a part:" >&2
    cat "$retake/early.err" >&2
    exit 1
}
# A recorder that cannot start leaves no part. Only the recorder is given a
# part's name, so everything else this ffmpeg is asked for still works.
mkdir -p "$retake/norec"
cat >"$retake/norec/ffmpeg" <<SHIM
#!/bin/sh
case "\$*" in *demoreel-part*) exit 1 ;; esac
exec $(command -v ffmpeg) "\$@"
SHIM
chmod +x "$retake/norec/ffmpeg"
set +e
PATH="$retake/norec:$PATH" ./demoreel record -n "${GATE_RUN}part" -o "$retake/norec.mp4" -d 1 -s 320x240 \
    -- xclock >/dev/null 2>"$retake/norec.err"
norec_status=$?
set -e
[ "$norec_status" -ne 0 ] && grep -q 'could not start recording' "$retake/norec.err" \
    && [ ! -e "$retake/norec.mp4" ] && [ "$(parts "$retake")" = 0 ] || {
    echo "a recorder that could not start left something behind:" >&2
    cat "$retake/norec.err" >&2
    exit 1
}
# A first take that fails part-way leaves what it recorded at -o, as before.
set +e
./demoreel record -n "${GATE_RUN}part" -o "$retake/midway.mp4" -s 320x240 -a 'key Bogus_Key' -- xclock \
    >/dev/null 2>"$retake/midway.err"
midway_status=$?
set -e
[ "$midway_status" -ne 0 ] && grep -q 'key step failed' "$retake/midway.err" \
    && [ -s "$retake/midway.mp4" ] && [ "$(parts "$retake")" = 0 ] || {
    echo "a take that failed part-way should leave its file at -o, and no part:" >&2
    cat "$retake/midway.err" >&2
    exit 1
}
# A retake that works replaces it, and keeps its mode.
./demoreel record -n "${GATE_RUN}part" -o "$retake/take.mp4" -d 1 -s 320x240 -- xclock >/dev/null 2>&1
[ "$(sha256sum <"$retake/take.mp4")" != "$good" ] && [ "$(stat -c %a "$retake/take.mp4")" = 600 ] || {
    echo "a retake that worked did not replace the take, or did not keep its mode" >&2
    exit 1
}
# A new file takes the umask, and a chosen ending still picks the container.
( umask 027; ./demoreel record -n "${GATE_RUN}part" -o "$retake/um.mkv" -d 1 -s 320x240 -- xclock >/dev/null 2>&1 )
[ "$(stat -c %a "$retake/um.mkv")" = 640 ] || {
    echo "a new video did not take the caller's umask: $(stat -c %a "$retake/um.mkv")" >&2; exit 1; }
case $(ffprobe -v error -show_entries format=format_name -of csv=p=0 "$retake/um.mkv") in
    *matroska*) ;;
    *) echo "-o um.mkv is not a Matroska file" >&2; exit 1 ;;
esac
# The caller's own link keeps writing to its target.
ln -s through-target.mp4 "$retake/through.mp4"
[ "$(./demoreel record -n "${GATE_RUN}part" -o "$retake/through.mp4" -d 1 -s 320x240 -- xclock 2>/dev/null)" \
    = "$retake/through-target.mp4" ] && [ -L "$retake/through.mp4" ] || {
    echo "a recording through the caller's own link replaced it" >&2; exit 1; }
# The default name, taken after the plan named it: the new name is what is printed.
mkdir -p "$retake/default"
dr_path="$PWD/demoreel"
( cd "$retake/default" && exec "$dr_path" record -d 0 -n "${GATE_RUN}part" -s 320x240 -- xclock ) \
    >"$retake/default.out" 2>"$retake/default.err" &
take_rec=$!
wait_said_recording "$retake/default.err" "$take_rec"
planned=$(sed -n 's/.*recording :[0-9]* to \(.*\) (until stopped).*/\1/p' "$retake/default.err")
[ -n "$planned" ] || { cat "$retake/default.err" >&2; exit 1; }
# A path from the code under test is written only once it is where it should be.
case $planned in
    "$(cd "$retake/default" && pwd -P)"/*) ;;
    *) echo "the default name is outside the folder the run started in: $planned" >&2; exit 1 ;;
esac
: >"$planned"
sleep 1
stopped=$(./demoreel stop "${GATE_RUN}part")
wait "$take_rec"
[ "$stopped" = "$(cat "$retake/default.out")" ] && [ "$stopped" != "$planned" ] \
    && [ -s "$stopped" ] && [ ! -s "$planned" ] && grep -qF "$planned was taken" "$retake/default.err" || {
    echo "a default name taken mid-run: planned $planned, stop said $stopped:" >&2
    cat "$retake/default.err" >&2
    exit 1
}
echo "a recording lands whole; a failed retake leaves the last take"

step "a shot lands whole; a flat one is refused, prints no path and leaves what was at -o"
# needs recording
# DEMO-0094. A flat shot, or a --region cut that failed, took a file already at
# -o with it. A % is a character of the name, not a frame number.
shots="$tmp/shots"
mkdir -p "$shots"
shot_aside -o "$shots/keep.png" -s 320x240 -- xclock >/dev/null
keep_sum=$(sha256sum <"$shots/keep.png")
set +e
flat_out=$(shot_aside -o "$shots/keep.png" -s 320x240 --settle 1 --startup-timeout 2 -- sleep 30 \
    2>"$shots/flat.err")
flat_status=$?
set -e
[ "$flat_status" -ne 0 ] && [ -z "$flat_out" ] && grep -q 'one flat colour' "$shots/flat.err" \
    && [ "$(sha256sum <"$shots/keep.png")" = "$keep_sum" ] || {
    echo "a flat shot was not refused, printed a path ('$flat_out'), or touched the file already at -o:" >&2
    cat "$shots/flat.err" >&2
    exit 1
}
mkdir -p "$shots/nocut"
cat >"$shots/nocut/ffmpeg" <<SHIM
#!/bin/sh
case "\$*" in *crop=*) exit 1 ;; esac
exec $(command -v ffmpeg) "\$@"
SHIM
chmod +x "$shots/nocut/ffmpeg"
set +e
PATH="$shots/nocut:$PATH" shot_aside -o "$shots/keep.png" -s 320x240 --region 0,0,100,100 \
    -- xclock >/dev/null 2>"$shots/cut.err"
cut_status=$?
set -e
[ "$cut_status" -ne 0 ] && grep -q 'could not cut' "$shots/cut.err" \
    && [ "$(sha256sum <"$shots/keep.png")" = "$keep_sum" ] \
    && [ -z "$(find "$shots" -maxdepth 1 -name '.demoreel-*')" ] || {
    echo "a failed cut touched the file at -o, or left a part:" >&2
    cat "$shots/cut.err" >&2
    exit 1
}
shot=$(shot_aside -o "$shots/p%d.png" -s 320x240 -- xclock)
[ "$shot" = "$shots/p%d.png" ] && [ -s "$shots/p%d.png" ] || {
    echo "a % in a shot's name did not reach the file: '$shot'" >&2; exit 1; }
( umask 027; shot_aside -o "$shots/um.png" -s 320x240 -- xclock >/dev/null )
[ "$(stat -c %a "$shots/um.png")" = 640 ] || {
    echo "a new shot did not take the umask: $(stat -c %a "$shots/um.png")" >&2; exit 1; }
ln -s lnk-target.png "$shots/lnk.png"
[ "$(shot_aside -o "$shots/lnk.png" -s 320x240 -- xclock)" = "$shots/lnk-target.png" ] \
    && [ -L "$shots/lnk.png" ] || {
    echo "a shot through the caller's own link replaced it" >&2; exit 1; }
echo "a shot lands whole; a flat one is refused, prints no path and leaves what was there"

step "a run's name stays inside the state directory"
# DEMO-0094. A name becomes file names in the state directory, so ../x and /x
# wrote lock, state and log outside it, and a/b was a traceback. The state
# directory is this step's own, so anything written outside it is seen.
mkdir -p "$tmp/namestate"
for bad in ../gateescape /gateabs/x a/b . .. .hidden -x 'a b' 'é' '' $'a\n' \
           "$(printf 'x%.0s' $(seq 1 65))"; do
    set +e
    XDG_RUNTIME_DIR="$tmp/namestate" ./demoreel record --name="$bad" -o "$tmp/name.mp4" -d 1 \
        -s 320x240 -- sh -c "touch '$tmp/name-started'" >/dev/null 2>"$tmp/name.err"
    name_status=$?
    set -e
    [ "$name_status" -ne 0 ] && grep -q -- '--name takes up to' "$tmp/name.err" \
        && [ ! -e "$tmp/name-started" ] && ! grep -q Traceback "$tmp/name.err" || {
        echo "--name '$bad' was not refused before the app started (exit $name_status):" >&2
        cat "$tmp/name.err" >&2
        exit 1
    }
done
[ -z "$(find "$tmp/namestate" -mindepth 1 -maxdepth 1 ! -name "demoreel-$(id -u)")" ] || {
    echo "a refused name wrote beside the state directory:" >&2
    ls -la "$tmp/namestate" >&2
    exit 1
}
python3 - "$tmp/namestate/x" <<'NAMEPY'
import importlib.machinery, importlib.util, sys
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
# Every name the gate and README use, and the longest and the shortest.
for good in ("default", "mydemo", "gate-sound-a", "a.b", "A_1", "_x", "7", "x" * 64):
    d.check_name(good)
# Two names must never share a file. Each backend's auth file is read off the
# call that writes it, which stops there.
class Stop(Exception):
    pass
def auth_path(start, base):
    def stop(path):
        raise Stop(str(path))
    d.new_auth_file = stop
    try:
        start(320, 240, base, Path("/nonexistent"))
    except Stop as said:
        return str(said)
    raise AssertionError("no auth file was asked for")
d.state_dir = lambda: Path("/s")
def files_of(name):
    return {auth_path(d.start_xvfb, f"/s/{name}"), auth_path(d.start_gpu_display, f"/s/{name}"),
            *(str(d.run_file(name, ending)) for ending in d.RUN_FILES)}
# The names to try are the ones a file of "a" starts with: "a.ffmpeg" for
# a.ffmpeg.log, and so on, read off demoreel rather than written here.
names = {"a"}
for path in files_of("a"):
    words = Path(path).name.split(".")
    names |= {".".join(words[:n]) for n in range(1, len(words) + 1)}
assert len(names) > len(d.RUN_FILES), names
seen = {}
for name in sorted(names):
    for path in files_of(name):
        assert seen.setdefault(path, name) == name, (path, name, seen[path])
print("a name stays in the state directory, and no two names share a file")
NAMEPY

step "an output path that is another user's symlink is refused"
# needs recording
# DEMO-0082. demoreel resolves -o itself, so the kernel's protected_symlinks
# never sees the link: a planted /tmp/demo.mp4 had its target overwritten. A
# root-owned link in /usr/bin stands in for another user's, since the gate
# cannot make a link owned by someone else. It is refused before anything runs.
foreign=$(find /usr/bin -maxdepth 1 -type l -user 0 -print -quit)
[ -n "$foreign" ] || { echo "no root-owned symlink in /usr/bin to test with" >&2; exit 1; }
for flag in -o --app-log; do
    set +e
    if [ "$flag" = -o ]; then
        shot_aside -o "$foreign" -s 320x240 -- xclock 2>"$tmp/foreign.err"
    else
        shot_aside -o "$tmp/foreign.png" --app-log "$foreign" -s 320x240 \
            -- xclock 2>"$tmp/foreign.err"
    fi
    foreign_status=$?
    set -e
    [ "$foreign_status" -ne 0 ] || { echo "$flag wrote through $foreign" >&2; exit 1; }
    grep -q 'symbolic link another user made' "$tmp/foreign.err" || {
        echo "$flag failed, but not on the planted-link guard:" >&2
        cat "$tmp/foreign.err" >&2
        exit 1
    }
done
echo "-o and --app-log refuse a symlink another user made"

step "the gate removes a failed shot's folder, and nothing else a message names"
# needs recording
# DEMO-0094. The path comes from demoreel's stderr. Each of these must be refused;
# this asks the part that decides, which removes nothing, whatever it answers. It
# works in a state directory of its own.
said_state="$tmp/said-state"
mkdir -p "$said_state/shot-control/b"
for said in '' "$said_state" "$said_state/" "$said_state/gate.json" "$said_state/../x" \
            "$said_state/shot-control/b" "$tmp/shot-a" /; do
    printf 'Its display log is kept in %s\n' "$said" >"$tmp/said.err"
    if ( kept_shot_folder "$tmp/said.err" "$said_state" ) >/dev/null 2>&1; then
        echo "the gate would have removed '$said'" >&2; exit 1
    fi
done
# A link to a folder, and a folder whose name holds a line break, are each
# refused though they exist: the answer comes from the branch for each.
mkdir "$said_state/shot-target" "$said_state/shot-x"$'\n'"shot-y"
ln -s shot-target "$said_state/shot-link"
for said in "$said_state/shot-link" "$said_state/shot-x"$'\n'"Its display log is kept in shot-y"; do
    printf 'Its display log is kept in %s\n' "$said" >"$tmp/said.err"
    if ( kept_shot_folder "$tmp/said.err" "$said_state" ) >/dev/null 2>&1; then
        echo "the gate would have removed '$said'" >&2; exit 1
    fi
done
rm -r "$said_state/shot-target" "$said_state/shot-x"$'\n'"shot-y" "$said_state/shot-link"
printf 'Its display log is kept in %s\n' "$said_state/shot-control" >"$tmp/said.err"
remove_kept_shot_folder "$tmp/said.err" "$said_state"
[ ! -e "$said_state/shot-control" ] || { echo "the control folder stayed" >&2; exit 1; }
echo "only a shot-* folder directly in the state directory is removed"

step "shot takes one picture, prints its path, and leaves nothing behind"
# DEMO-0100. The picture is checked by reading the saved file back, with the
# same frame_is_flat as a recording. An odd size is allowed: that rule is
# H.264's. A shot writes no state file, so `stop` cannot see one, and its
# private folder goes when it succeeds. These shots keep their folders in a state
# directory of their own, so another session's shot cannot change the count.
# setup shots
own_shot_state="$tmp/shotstate"
mkdir -m 700 "$own_shot_state"
# end setup
# A failed shot's folder from 8 days ago, which this shot must remove (DEMO-0295).
mkdir -m 700 "$own_shot_state/demoreel-$(id -u)"
mkdir "$own_shot_state/demoreel-$(id -u)/shot-aged"
touch -d '8 days ago' "$own_shot_state/demoreel-$(id -u)/shot-aged"
shot=$(XDG_RUNTIME_DIR="$own_shot_state" ./demoreel shot -o "$tmp/clock.png" -s 321x241 -- xclock)
[ "$shot" = "$tmp/clock.png" ] || { echo "shot printed '$shot', not its path" >&2; exit 1; }
python3 - "$tmp/clock.png" <<'PY'
import importlib.machinery, importlib.util, subprocess, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
dr = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(dr)
raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", sys.argv[1],
                      "-pix_fmt", "gray", "-f", "rawvideo", "-"],
                     capture_output=True, check=True).stdout
assert len(raw) == 321 * 241, len(raw)
assert not dr.frame_is_flat(raw), "the picture is flat"
PY
[ -z "$(find "$own_shot_state" -mindepth 2 -maxdepth 2 -name "shot-*")" ] || {
    echo "a successful shot left its folder behind, or a week-old one" >&2; exit 1; }
echo "one 321x241 picture of the app, its path on stdout, nothing left over"

step "a shot removes failed shots' folders over a week old, and nothing else"
# DEMO-0295. Each folder below is one the sweep must leave, beside one it must
# take. A running shot's lock is held here as a shot holds it.
python3 - "$tmp/sweep-state" <<'PY'
import fcntl, importlib.machinery, importlib.util, os, sys, time
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
dr = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(dr)
state = Path(sys.argv[1])
state.mkdir(mode=0o700)
aged = time.time() - 8 * 86400
outside = state.parent / "sweep-outside"
outside.mkdir()
for name in ("shot-old", "shot-live", "shot-fresh", "other-old"):
    (state / name).mkdir()
(state / "shot-file").write_text("")
(state / "shot-link").symlink_to(outside)
dr.hold_shot_folder(state / "shot-live")
for name in ("shot-old", "shot-live", "other-old", "shot-file", "outside"):
    path = outside if name == "outside" else state / name
    os.utime(path, (aged, aged))
os.utime(state / "shot-link", (aged, aged), follow_symlinks=False)
dr.remove_old_shots(state)
left = sorted(p.name for p in state.iterdir())
assert left == ["other-old", "shot-file", "shot-fresh", "shot-link", "shot-live"], left
assert outside.is_dir(), "the sweep followed a link"
PY
echo "only an unlocked shot-* folder over a week old went"

step "shot --region keeps one rectangle, and only of a checked screen"
# needs recording shots
# DEMO-0205. The cut is tested on a known picture: a white box at 50,30,
# 40x20 on black. Swapping x and y, or w and h, cuts some black with it.
ffmpeg -loglevel error -f lavfi -i color=black:s=320x240 -frames:v 1 \
    -vf "drawbox=x=50:y=30:w=40:h=20:color=white:t=fill" -y "$tmp/box.png"
python3 - "$tmp/box.png" "$tmp/boxcut.png" <<'PY'
import importlib.machinery, importlib.util, subprocess, sys
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
dr = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(dr)
assert dr.save_checked_picture(Path(sys.argv[1]), (50, 30, 40, 20), Path(sys.argv[2])) is None
raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", sys.argv[2],
                      "-pix_fmt", "gray", "-f", "rawvideo", "-"],
                     capture_output=True, check=True).stdout
assert len(raw) == 40 * 20, len(raw)
assert min(raw) > 200, "the cut holds more than the box"
PY
# DEMO-0541. Reading the saved picture back, or cutting it, that takes too long
# or fails is said as that, with what ffmpeg said. It was blamed on the display.
mkdir -p "$tmp/slowread"
cat >"$tmp/slowread/ffmpeg" <<'SHIM'
#!/bin/sh
case "$*" in
    *x11grab*) for last; do :; done; cp "$BOX" "$last" ;;
    *) [ "$HOW" = fail ] || sleep 3; echo "gate-broken reader" >&2; exit 1 ;;
esac
SHIM
chmod +x "$tmp/slowread/ffmpeg"
BOX="$tmp/box.png" PATH="$tmp/slowread:$PATH" python3 - "$tmp/slowread.png" <<'PY'
import importlib.machinery, importlib.util, os, sys
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
dr = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(dr)
screen = Path(sys.argv[1])
dr.CALL_TIMEOUT = 1
for how, why in (("slow", "took over 1s"), ("fail", "gate-broken reader")):
    os.environ["HOW"] = how
    said = dr.take_picture(None, ":0", 320, 240, False, screen, False)
    assert "could not read back" in said and why in said, (how, said)
    said = dr.save_checked_picture(screen, None, screen.with_name("slowcut.png"))
    assert "could not take the picture" in said and why in said, (how, said)
PY
# A real shot: the rectangle's size, its path, and no folder left behind.
shot=$(XDG_RUNTIME_DIR="$own_shot_state" ./demoreel shot -o "$tmp/region.png" -s 321x241 --region 10,20,101,61 -- xclock)
[ "$shot" = "$tmp/region.png" ] || { echo "shot printed '$shot', not its path" >&2; exit 1; }
size=$(ffprobe -v error -show_entries stream=width,height -of csv=p=0 "$tmp/region.png")
[ "$size" = "101,61" ] || { echo "--region 10,20,101,61 made a $size picture" >&2; exit 1; }
[ -z "$(find "$own_shot_state" -mindepth 2 -maxdepth 2 -name "shot-*")" ] || {
    echo "a --region shot left its folder behind" >&2; exit 1; }
# A rectangle that cannot be kept stops the run before the app starts.
for bad in '0,0,400,300 does not fit inside' '1,2,3 takes x,y,w,h' '0,0,0,5 takes x,y,w,h'; do
    said=${bad#* } bad=${bad%% *}
    if shot_aside -o "$tmp/bad.png" -s 320x240 --region "$bad" -- \
           sh -c "touch '$tmp/started'" 2>"$tmp/bad.err"; then
        echo "--region $bad was accepted" >&2; exit 1
    fi
    grep -qF -- "$said" "$tmp/bad.err" || {
        echo "--region $bad was refused without saying '$said':" >&2
        cat "$tmp/bad.err" >&2; exit 1; }
    [ ! -e "$tmp/started" ] || { echo "--region $bad started the app" >&2; exit 1; }
done
# A flat screen fails even with --region: nothing at -o, and the folder
# keeps the whole screen it judged.
if shot_aside -o "$tmp/flatcut.png" -s 320x240 --region 0,0,100,100 \
       --settle 1 --startup-timeout 2 -- sleep 30 >/dev/null 2>"$tmp/flatcut.err"; then
    echo "a --region picture of nothing was accepted" >&2; exit 1
fi
grep -q 'one flat colour' "$tmp/flatcut.err" || { cat "$tmp/flatcut.err" >&2; exit 1; }
[ ! -e "$tmp/flatcut.png" ] || { echo "a failed --region shot wrote to -o" >&2; exit 1; }
kept=$(kept_shot_folder "$tmp/flatcut.err" "$aside_state")
[ -s "$kept/screen.png" ] || { echo "the kept folder has no whole screen" >&2; exit 1; }
echo "the rectangle is the one named; bad ones stop early; a flat screen still fails"

step "a shot that fails early names the folder it kept"
# needs recording
# DEMO-0107. A failed shot keeps its private folder, and that folder lives
# in RAM under /run/user. Only two failure paths said where it was, so one
# failing before the picture left it behind unnamed.
if shot_aside -o "$tmp/none.png" -s 320x240 -- /nonexistent/app \
       >/dev/null 2>"$tmp/early.err"; then
    echo "a shot of an app that cannot start succeeded" >&2; exit 1
fi
kept_shot_folder "$tmp/early.err" "$aside_state" >/dev/null || {
    echo "an early shot failure did not name the folder it kept:" >&2
    cat "$tmp/early.err" >&2; exit 1; }
echo "the early failure named its folder"

step "tab completion offers what demoreel accepts, in bash, zsh and fish"
# DEMO-0056. Each script is asked what it offers, the way the shell asks it,
# and the answer is held against demoreel's own parser: the subcommands, every
# option of record and shot, and the -a verbs. So a flag added to the tool and
# forgotten in a script fails here. `stop` must offer the runs still going and
# nothing else: every run leaves its state file behind, and a file whose pid
# has been recycled is not a run either. Three fake state files cover the
# three cases, against a sleep standing in for a live run.
sleep 300 &
fake_run=$!
expected=$(XDG_RUNTIME_DIR="$tmp/xdg" python3 - "$fake_run" <<'COMPLETIONPY'
import argparse, importlib.machinery, importlib.util, json, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
demoreel = importlib.util.module_from_spec(
    importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(demoreel)
pid = int(sys.argv[1])
d = demoreel.state_dir()
for name, entry in {
        "gatelive": {"pid": pid, "starttime": demoreel.proc_starttime(pid)},
        "gaterecycled": {"pid": pid, "starttime": "1"},
        "gatefinished": {"pid": 2 ** 22 + 1, "starttime": "1"}}.items():
    (d / f"{name}.json").write_text(json.dumps({"name": name, **entry}))
sub = next(a for a in demoreel.build_parser()._actions
           if isinstance(a, argparse._SubParsersAction))
# Each line: the command line exactly as typed before Tab | what it must offer.
print("demoreel |" + " ".join(sub.choices))
for cmd in ("record", "shot"):
    print(f"demoreel {cmd} -|" + " ".join(
        o for a in sub.choices[cmd]._actions for o in a.option_strings))
print("demoreel record -a |" + " ".join(demoreel.ACTION_EXAMPLES))
print("demoreel stop |gatelive")
COMPLETIONPY
)
write_zcomp
completion_bad=0
for shell in bash zsh fish; do
    command -v "$shell" >/dev/null || { skipped "$shell is not installed"; continue; }
    bad_before=$completion_bad
    while IFS='|' read -r line want; do
        # Quotes and the trailing space are how a step is offered, not what;
        # a lone - or -- is the separator, not an option.
        got=$(XDG_RUNTIME_DIR="$tmp/xdg" PATH="$PWD:$PATH" offered "$shell" "$line" \
              </dev/null | sed "s/^['\"]//; s/ *\$//; /^-\{0,2\}\$/d" | sort -u | xargs)
        # shellcheck disable=SC2086  # the expected list is meant as separate words
        want=$(printf '%s\n' $want | sort -u | xargs)
        [ "$got" = "$want" ] || {
            printf '%s offers for "%s":\n  %s\nbut demoreel accepts:\n  %s\n' \
                "$shell" "$line" "$got" "$want" >&2
            completion_bad=$((completion_bad + 1)); }
    done <<< "$expected"
    [ "$completion_bad" -eq "$bad_before" ] && echo "$shell: subcommands, options, steps and running recordings all match"
done
kill "$fake_run" 2>/dev/null
[ "$completion_bad" -eq 0 ] || exit 1

step "--option-places finds an option everywhere, and a new one nowhere"
# DEMO-0213. --region is in every place on all three commands that take it, and
# an option nobody has added yet is in none of them.
places=$("$gate_self" --option-places --region) || {
    echo "--option-places reported a place missing for --region:" >&2
    echo "$places" >&2; exit 1; }
[ "$(grep -c '^  present ' <<<"$places")" -eq 21 ] || {
    echo "--option-places did not find --region in all seven places on" \
         "shot, motion and sheet:" >&2; echo "$places" >&2; exit 1; }
if places=$("$gate_self" --option-places --not-an-option poster); then
    echo "--option-places passed an option nobody has added" >&2; exit 1
fi
grep -q '^  present ' <<<"$places" && {
    echo "--option-places found an option nobody has added:" >&2
    echo "$places" >&2; exit 1; }
# It looked, and found it missing everywhere, rather than failing first (DEMO-0095).
[ "$(grep -c '^  MISSING ' <<<"$places")" -eq 7 ] || {
    echo "--option-places did not report --not-an-option missing in all seven places:" >&2
    echo "$places" >&2; exit 1; }
echo "--option-places found --region in every place, and --not-an-option in none"

# end step
finishing_checks

step "one gate step runs by title and leaves nothing running"
step_tmp="$tmp/by-title"
mkdir "$step_tmp"
# The first use of podman in a session, as on GitHub, leaves its own helper
# running with that caller's environment, so it is not left to the run below.
! command -v podman >/dev/null || podman ps >/dev/null 2>&1 || true
rc=0; out=$(TMPDIR="$step_tmp" "$gate_self" --step "stop refuses a state file" 2>"$tmp/mode.err") || rc=$?
if [ "$rc" != 0 ] || [ "$(grep '^===' <<<"$out")" != $'=== stop refuses a state file whose process is not ours ===\n=== all checks passed ===' ] \
        || ! grep -qF 'stop left the unrelated process alone' <<<"$out"; then
    echo "FAIL: --step should run only the stop check; exit $rc, output: $out" >&2
    cat "$tmp/mode.err" >&2; exit 1
fi
for p in $(pgrep -u "$(id -u)"); do
    if grep -qzxF "TMPDIR=$step_tmp" "/proc/$p/environ" 2>/dev/null; then
        echo "FAIL: --step left process $p running: $(tr '\0' ' ' <"/proc/$p/cmdline")" >&2; exit 1
    fi
done
[ -z "$(ls -A "$step_tmp")" ] || { echo "FAIL: --step left files in $step_tmp" >&2; exit 1; }
rc=0; out=$("$gate_self" --step "gate wirinx" 2>"$tmp/mode.err") || rc=$?
if [ "$rc" != 2 ] || [ -n "$out" ] || ! grep -qxF '  gate wiring' "$tmp/mode.err"; then
    echo "FAIL: --step should suggest gate wiring; exit $rc, output: $out" >&2
    cat "$tmp/mode.err" >&2; exit 1
fi
rc=0; out=$("$gate_self" --step "smoke:" 2>"$tmp/mode.err") || rc=$?
if [ "$rc" != 2 ] || [ -n "$out" ] \
        || ! grep -qxF '  smoke: record an app and prove it reached the frame' "$tmp/mode.err" \
        || ! grep -qxF '  smoke: a blank recording is refused' "$tmp/mode.err"; then
    echo "FAIL: --step should list both smoke checks; exit $rc, output: $out" >&2
    cat "$tmp/mode.err" >&2; exit 1
fi

step "a gate stopped by a signal leaves no finishing check running"
{
    declare -f cleanup
    cat <<'PARITYTEST'
signals=$tmp/parity-signals
tmp=$tmp/parity-ended
mkdir "$tmp"
echo 0 > "$tmp/parity.rc"
parity_name='' parity_pid=12345 GATE_RUN='' statedir=''
stop_children() { :; }
pgrep() { return 1; }
podman() { :; }
kill() { printf '%s\n' "$*" >> "$signals"; }
cleanup
[ ! -e "$signals" ] || { echo "FAIL: cleanup signalled the finished parity group" >&2; exit 1; }
mkdir "$tmp"
cleanup
grep -qxF -- '-- -12345' "$signals" || {
    echo "FAIL: cleanup missed the running parity group" >&2; exit 1; }
PARITYTEST
} | tmp="$tmp" bash -euo pipefail
fin_mode_failed=0
rc=0; out=$("$gate_self" --finishing fin_s60 2>"$tmp/mode.err") || rc=$?
fin_ran=$(sed -n '/^=== finishing:/d; /^=== finishing checks passed ===$/d; s/^=== \(.*\) ===$/\1/p' <<<"$out")
if [ "$rc" != 0 ] || [ "$fin_ran" != "edit refuses a bad push or zoom" ] \
        || ! grep -qF 'bad push and zoom lines were each refused' <<<"$out"; then
    echo "FAIL: --finishing fin_s60 should run only the push and zoom check; exit $rc, checks: ${fin_ran:-<none>}" >&2
    cat "$tmp/mode.err" >&2
    fin_mode_failed=1
fi
rc=0; out=$("$gate_self" --finishing fin_s60x 2>"$tmp/mode.err") || rc=$?
if [ "$rc" != 2 ] || [ -n "$out" ] || ! grep -qxF '  fin_s60' "$tmp/mode.err"; then
    echo "FAIL: --finishing fin_s60x should exit 2, print no step and suggest fin_s60; exit $rc" >&2
    cat "$tmp/mode.err" >&2
    fin_mode_failed=1
fi
[ "$fin_mode_failed" = 0 ] || exit 1

# DEMO-0094. Workers, and the demoreel and ffmpeg under them, went on working
# after a TERM to the gate alone, while its teardown removed their files. Every
# process of that nested gate has this TMPDIR, so nothing else is counted.
# The shim holds every later ffmpeg of a check, so a stray one is still there to
# be seen rather than finishing while this looks.
fin_kill="$tmp/fin-kill"
mkdir "$fin_kill" "$tmp/fin-hold"
cat >"$tmp/fin-hold/ffmpeg" <<SHIM
#!/bin/sh
[ -e "$tmp/fin-hold/now" ] && exec sleep 303
exec $(command -v ffmpeg) "\$@"
SHIM
chmod +x "$tmp/fin-hold/ffmpeg"
PATH="$tmp/fin-hold:$PATH" TMPDIR="$fin_kill" ./ci.sh --finishing >"$tmp/fin-kill.log" 2>&1 &
nested=$!
started=
for _ in $(seq 1 600); do
    # A worker's out folder comes once it has copied its inputs.
    compgen -G "$fin_kill/tmp.*/fin-steps/4/out" >/dev/null && { started=yes; break; }
    sleep 0.1
done
[ -n "$started" ] || { echo "the nested gate never started its checks:" >&2
                       cat "$tmp/fin-kill.log" >&2; exit 1; }
touch "$tmp/fin-hold/now"
# The TERM tests teardown only once a check's ffmpeg is held: with none held,
# nothing would be left to find however teardown behaved.
held=
for _ in $(seq 1 300); do
    for p in $(pgrep -u "$(id -u)" -x sleep); do
        grep -qzx "TMPDIR=$fin_kill" "/proc/$p/environ" 2>/dev/null \
            && [ "$(tr '\0' ' ' <"/proc/$p/cmdline" 2>/dev/null)" = "sleep 303 " ] \
            && { held=yes; break 2; }
    done
    sleep 0.1
done
[ -n "$held" ] || { kill "$nested"; wait "$nested" || true
                    echo "no check's ffmpeg was ever held, so a TERM would test nothing:" >&2
                    cat "$tmp/fin-kill.log" >&2; exit 1; }
kill "$nested"
nested_status=0
wait "$nested" || nested_status=$?
# 143 is 128 + TERM: the gate ended on the signal, not by failing on its own
# just before it, which would leave the same empty folder behind.
[ "$nested_status" = 143 ] || { echo "the nested gate ended with $nested_status, not by TERM:" >&2
                                cat "$tmp/fin-kill.log" >&2; exit 1; }
# The gate's teardown has waited for its groups, so one look after a moment's
# grace. demoreel's own time limits end a stray in seconds, so a later look, or a
# loop of them, would find nothing and pass.
sleep 1
left=$(for p in $(pgrep -u "$(id -u)"); do
           grep -qzx "TMPDIR=$fin_kill" "/proc/$p/environ" 2>/dev/null && echo "$p"
       done || true)
[ -z "$left" ] || { echo "still running after the gate was stopped:" >&2
                    for p in $left; do tr '\0' ' ' <"/proc/$p/cmdline" >&2; echo >&2; done
                    # shellcheck disable=SC2086  # each pid is its own word
                    kill -KILL $left 2>/dev/null || true
                    exit 1; }
[ -z "$(ls -A "$fin_kill")" ] || { echo "the stopped gate left its files:" >&2
                                   ls -A "$fin_kill" >&2; exit 1; }
echo "a TERM to the gate ended every worker under it, and its files went with them"

# end step
# setup catalogs
# The translation checks (docs/specs/DEMO-0060-translation-catalogs.md § 4.8).
# No catalog ships yet, so they run against copies of demoreel beside catalogs
# built here: the pseudo-locale wraps every message in ⟦ ⟧, and the hostile
# ones are written by hand. The checks over shipped catalogs run on po/*.po,
# and each is also run on a pseudo catalog and on broken copies of it, so it
# is seen to fail, for the right reason, while po/ holds none.
shopt -s nullglob
committed=(po/*.po)
shopt -u nullglob
cat_base="$tmp/tr/cat/po/zz.po"  # built by the first catalog step

# catalog_check CHECK CATALOG...: one of $CATALOG_PY's checks.
catalog_check() { python3 -c "$CATALOG_PY" "$1" po/demoreel.pot "${@:2}"; }

# mutant SRC CASE OLD NEW: SRC with OLD replaced, exactly once, written as
# CASE/zz.po (the name a catalog for zz must have). Prints its path.
mutant() {
    mkdir -p "$tmp/tr/cat/$2"
    python3 - "$1" "$tmp/tr/cat/$2/zz.po" "$3" "$4" <<'MUTANTPY'
import sys
src, dst, old, new = sys.argv[1:]
text = open(src, encoding="utf-8").read()
if text.count(old) != 1:
    sys.exit(f"mutant: {old!r} is in {src} {text.count(old)} times, not once")
open(dst, "w", encoding="utf-8").write(text.replace(old, new))
MUTANTPY
    printf '%s\n' "$tmp/tr/cat/$2/zz.po"
}

# refused CHECK SRC CASE OLD NEW WHY: CHECK must fail on that mutant of SRC,
# and say WHY -- a failure for another reason would hide a check that is dead.
refused() {
    local file err
    file=$(mutant "$2" "$3" "$4" "$5")
    if err=$(catalog_check "$1" "$file" 2>&1); then
        echo "the $1 check passed a catalog with $3" >&2
        exit 1
    fi
    [[ $err == *"$6"* ]] || {
        echo "the $1 check failed a catalog with $3, but not for that reason:" >&2
        echo "$err" >&2
        exit 1; }
}

# shipped CHECK: run CHECK over the committed catalogs, and say what it saw.
shipped() {
    if [ ${#committed[@]} -eq 0 ]; then
        echo "no catalog is committed yet, so only the built ones were checked"
    else
        catalog_check "$1" "${committed[@]}"
        echo "${#committed[@]} committed catalogs checked: ${committed[*]}"
    fi
}
# end setup

step "translation: the template matches the source"
# INV-6. A message added or reworded without `./ci.sh --pot` leaves the
# template behind, and every catalog starts from the template.
pot_text > "$tmp/demoreel.pot"
cmp -s "$tmp/demoreel.pot" po/demoreel.pot || {
    echo "po/demoreel.pot is not what the source extracts: run ./ci.sh --pot" >&2
    diff po/demoreel.pot "$tmp/demoreel.pot" | head -20 >&2 || true
    exit 1; }
mkdir -p "$tmp/bad-pot/po"
cp ci.sh "$tmp/bad-pot/"
printf 'tr(message)\n' > "$tmp/bad-pot/demoreel"
printf 'kept\n' > "$tmp/bad-pot/po/demoreel.pot"
if out=$("$tmp/bad-pot/ci.sh" --pot 2>&1) || [[ $out != *"must be a string literal"* ]]; then
    echo "FAIL: --pot did not refuse a computed message: $out" >&2; exit 1
fi
if [ -e "$tmp/bad-pot/po/demoreel.pot.tmp" ] || ! grep -qx kept "$tmp/bad-pot/po/demoreel.pot"; then
    echo "FAIL: a failed --pot changed or left a template" >&2; exit 1
fi
echo "po/demoreel.pot holds every message the source has"

step "translation: nothing translated at import time"
# INV-15. The language is chosen in main(), so a message translated at import
# is always English -- and passes every check that runs in English. A default
# argument and a decorator run at import too, so they count as outside.
python3 - <<'IMPORTPY'
import ast, pathlib, sys
NAMES = ("tr", "trn", "tr_help", "tr_listed")
tree = ast.parse(pathlib.Path("demoreel").read_text(encoding="utf-8"))
calls, outside = [], []
def walk(node, inside):
    if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.Lambda)):
        args = node.args
        for part in [*args.defaults, *[d for d in args.kw_defaults if d],
                     *getattr(node, "decorator_list", [])]:
            walk(part, inside)
        body = node.body if isinstance(node.body, list) else [node.body]
        for part in body:
            walk(part, True)
        return
    if isinstance(node, ast.Call) and isinstance(node.func, ast.Name) \
            and node.func.id in NAMES:
        calls.append(node.lineno)
        if not inside:
            outside.append(node.lineno)
    for child in ast.iter_child_nodes(node):
        walk(child, inside)
walk(tree, False)
for line in outside:
    print(f"demoreel line {line}: a message translated at import time", file=sys.stderr)
if len(calls) < 100:
    sys.exit(f"found only {len(calls)} translated messages, so this check saw "
             "less of the source than it should")
sys.exit(1 if outside else 0)
IMPORTPY
echo "every translated message is translated inside a function"

step "translation: argparse still has our strings"
# INV-13's first half. ARGPARSE_MESSAGES are argparse's own msgids. One this
# Python has reworded is never looked up, and nothing else would say so: the
# fix is to remove it from the list, not to reword it (DEMO-0060 § 6). This
# runs in the Ubuntu leg too, which is how both Pythons are held to it.
python3 - <<'ARGPY'
import argparse, importlib.machinery, importlib.util, inspect, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
source = inspect.getsource(argparse)
missing = [m for m in d.ARGPARSE_MESSAGES
           if f"_({m!r}" not in source and f"ngettext({m!r}" not in source]
for m in missing:
    print(f"this Python's argparse has no {m!r}", file=sys.stderr)
# DEMO-0545. A plural's positional %s are held to one English form's, not to both
# forms' together.
one, many = "one is missing: %s", "some are missing: %s"
for text, fits in (("fehlt: %s", True), ("fehlt", False), ("%s fehlt: %s", False)):
    if d._usable(text, one, many, True) != fits:
        missing.append(text)
        print(f"for an argparse plural, {text!r} should {'' if fits else 'not '}be usable",
              file=sys.stderr)
sys.exit(1 if missing else 0)
ARGPY
echo "argparse $(python3 -c 'import sys; print(sys.version.split()[0])') has every string demoreel translates"

step "translation: every catalog reads"
# needs catalogs
# A catalog a run refuses costs its whole language, with only a note on
# stderr to say so. The gate refuses it first: § 4.3's grammar, a charset,
# Language: matching the file name, and a name that is a language code.
python3 - <<'OBSOLETEPY'
import importlib.machinery, importlib.util
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
entries = d.read_po('''#, fuzzy
#~ msgid "old"
#~ msgstr "old translation"

msgid "live"
msgstr "live translation"

#, fuzzy
msgid "draft"
msgstr "draft translation"
''')
assert [(e["msgid"], e["fuzzy"]) for e in entries] == [("live", False), ("draft", True)], entries
OBSOLETEPY
# setup pseudo
pseudo_copy "$tmp/tr/cat" zz
# end setup
catalog_check reads "$cat_base"
refused reads "$cat_base" "another Language" '"Language: zz\n"' '"Language: yy\n"' \
    "its Language is not zz"
refused reads "$cat_base" "an unknown escape" 'msgstr "⟦usage: ⟧"' 'msgstr "⟦usage: \q⟧"' \
    "unknown escape"
mkdir -p "$tmp/tr/cat/name"
# Its header agrees with its name, so the name is the one thing to refuse.
sed 's/"Language: zz\\n"/"Language: z-z\\n"/' "$cat_base" > "$tmp/tr/cat/name/z-z.po"
grep -qF '"Language: z-z\n"' "$tmp/tr/cat/name/z-z.po" || {
    echo "the copy named z-z.po did not get Language: z-z" >&2; exit 1; }
if err=$(catalog_check reads "$tmp/tr/cat/name/z-z.po" 2>&1); then
    echo "the reads check passed a catalog whose name is not a language code" >&2
    exit 1
fi
[[ $err == *"not a language code"* ]] || {
    echo "the reads check refused z-z.po, but not for its name:" >&2
    echo "$err" >&2; exit 1; }
shipped reads

step "translation: every catalog is complete"
# needs catalogs pseudo
# INV-5. A message a catalog lacks prints in English in the middle of
# translated text; the user chose a failing gate over that (§ 3).
catalog_check complete "$cat_base"
refused complete "$cat_base" "a missing message" 'msgid "usage: "' 'msgid "usage was: "' \
    "no entry for 'usage: '"
refused complete "$cat_base" "a fuzzy message" 'msgid "options"' $'#, fuzzy\nmsgid "options"' \
    "'options' is fuzzy"
refused complete "$cat_base" "an empty translation" 'msgstr "⟦positional arguments⟧"' \
    'msgstr ""' "'positional arguments' is not translated in every form"
refused complete "$cat_base" "a plural form missing" \
    'msgstr[1] "⟦{count} recordings are running: {names}.\n  Name the one to stop, e.g. {example}⟧"' \
    '' "'{count} recording is running: {names}."
shipped complete

step "translation: the language is chosen as gettext chooses it"
# INV-3, each row of the spec's table, and INV-4, the fallback from one
# catalog to the next and then to English.
mkdir -p "$tmp/tr/chain/po"
cp demoreel "$tmp/tr/chain/demoreel"
python3 - "$tmp/tr/chain" <<'CHAINPY'
import importlib.machinery, importlib.util, pathlib, sys
here = pathlib.Path(sys.argv[1])
loader = importlib.machinery.SourceFileLoader("demoreel", str(here / "demoreel"))
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
bad = 0
# A menu entry may be named in English too, for one country or for all.
assert d.chosen_languages({"LANG": "en_GB.UTF-8", "LANGUAGE": "en_GB:de"}, desktop=True) == ["en_GB", "en"]
# There the country comes before the modifier (DEMO-0404).
assert d.chosen_languages({"LANG": "sr_RS.UTF-8@latin"}, desktop=True) == ["sr_RS@latin", "sr_RS", "sr@latin", "sr"]
for env, want in (
        ({"LANGUAGE": "de:fr", "LANG": "es_ES.UTF-8"}, ["de", "fr"]),
        ({"LC_ALL": "C", "LANGUAGE": "de"}, []),
        ({"LANG": "pt_BR.UTF-8"}, ["pt_BR", "pt"]),
        ({"LC_MESSAGES": "zh_TW.UTF-8", "LANG": "de_DE.UTF-8"}, ["zh_TW", "zh"]),
        ({"LC_ALL": "he_IL.UTF-8", "LC_MESSAGES": "de_DE.UTF-8"}, ["he_IL", "he"]),
        ({"LANGUAGE": "en:de", "LANG": "de_DE.UTF-8"}, []),
        ({"LANG": "sr_RS.UTF-8@latin"}, ["sr_RS@latin", "sr@latin", "sr_RS", "sr"]),
        ({}, [])):
    got = d.chosen_languages(env)
    if got != want:
        print(f"chosen_languages({env}) gave {got}, not {want}", file=sys.stderr)
        bad += 1
missing = ("trim needs something to do: --from, --to, a fade, --music or "
           "--no-sound.")
fuzzy = "join takes two or more videos; one on its own is already whole."
empty = "no recording is running, so there is nothing to stop."
kept = "the app closed; ending the recording."
neither = "give the steps with -a or with --steps, not both."
def catalog(code, entries):
    head = ('msgid ""\nmsgstr ""\n"Content-Type: text/plain; charset=UTF-8\\n"\n'
            f'"Language: {code}\\n"\n"Plural-Forms: nplurals=2; plural=n != 1;\\n"\n')
    (here / "po" / f"{code}.po").write_text(head + "".join(entries), encoding="utf-8")
catalog("zz", [f'\n#, fuzzy\nmsgid "{fuzzy}"\nmsgstr "zz"\n',
               f'\nmsgid "{empty}"\nmsgstr ""\n', f'\nmsgid "{kept}"\nmsgstr "from zz"\n'])
catalog("yy", [f'\nmsgid "{m}"\nmsgstr "from yy"\n' for m in (missing, fuzzy, empty, kept)])
d.use_languages(["zz", "yy"])
for msgid, want in ((missing, "from yy"), (fuzzy, "from yy"), (empty, "from yy"),
                    (kept, "from zz"), (neither, neither)):
    if d.tr(msgid) != want:
        print(f"{msgid!r} came out as {d.tr(msgid)!r}, not {want!r}", file=sys.stderr)
        bad += 1
sys.exit(1 if bad else 0)
CHAINPY
echo "every row of the language table, and the fallback from catalog to catalog to English"

step "translation: placeholders and code tokens match"
# needs catalogs pseudo
# INV-12: in a right-to-left language each value and each code token is held
# in an isolate, so a path or a flag reads left to right inside the sentence.
# The marks go outside a token, never inside it. Checked in bytes; how a
# terminal draws them is DEMO-0063's. INV-7 follows.
pseudo_copy "$tmp/tr/rtl" he
pseudo_copy "$tmp/tr/rtl" zz
python3 - "$tmp/tr/rtl" <<'RTLPY'
import importlib.machinery, importlib.util, pathlib, sys
here = pathlib.Path(sys.argv[1])
loader = importlib.machinery.SourceFileLoader("demoreel", str(here / "demoreel"))
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
FSI, PDI = "⁨", "⁩"
own = ("-o is {output}, which is also a file this command reads. demoreel never "
       "writes over its own input.")
cases = [
    ((own,), {"output": "/tmp/x.mp4"},
     f"⟦{FSI}-o{PDI} is {FSI}/tmp/x.mp4{PDI}, which is also a file this command "
     "reads. demoreel never writes over its own input.⟧"),
    (("trim needs something to do: --from, --to, a fade, --music or --no-sound.",), {},
     f"⟦trim needs something to do: {FSI}--from{PDI}, {FSI}--to{PDI}, a fade, "
     f"{FSI}--music{PDI} or {FSI}--no-sound{PDI}.⟧"),
    (("the private display {display} stopped answering: `xdotool {command}` did "
      "not return within {seconds}s.",), {"display": ":5", "command": "key", "seconds": "10"},
     f"⟦the private display {FSI}:5{PDI} stopped answering: {FSI}`xdotool key`{PDI} "
     f"did not return within {FSI}10{PDI}s.⟧"),
]
bad = 0
d.use_languages(["he"])
for args, values, want in cases:
    got = d.tr(*args, **values)
    if got != want:
        print(f"in he:\n  got  {got!r}\n  want {want!r}", file=sys.stderr)
        bad += 1
for codes in (["zz"], []):
    d.use_languages(codes)
    for args, values, _ in cases:
        got = d.tr(*args, **values)
        if FSI in got or PDI in got or (codes and "⟦" not in got):
            print(f"in {codes or 'English'}: {got!r}", file=sys.stderr)
            bad += 1
sys.exit(1 if bad else 0)
RTLPY
echo "right-to-left messages isolate each value and each code token, and no other language does"
# Chinese and Japanese write a flag straight against their own letters and
# punctuation. It is still a code token there, and its =value ends at the
# first character that is not ASCII.
python3 - <<'CJKPY'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("demoreel", "./demoreel")
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
bad = 0
for text, want in (("使用--name参数", ["--name"]), ("使用-o指定", ["-o"]),
                   ("--nosocket=wayland；参见", ["--nosocket=wayland"]),
                   ("ב־--name", ["--name"]), ("e-mail --gpu, -d 3", ["--gpu", "-d"])):
    got = d.CODE_TOKEN_RE.findall(text)
    if got != want:
        print(f"code tokens in {text!r}: {got}, not {want}", file=sys.stderr)
        bad += 1
sys.exit(1 if bad else 0)
CJKPY
echo "a flag written against Chinese, Japanese or Hebrew letters is still a code token"
# INV-7, over the catalogs. A run already falls back to English for a bad
# placeholder; the gate makes it a failure, so the language never loses the
# message. A renamed placeholder, a translated flag and a bare % in text
# argparse formats are each refused; a plural form leaving out {count} is not.
catalog_check placeholders "$cat_base"
refused placeholders "$cat_base" "a renamed placeholder" \
    '"⟦the video cannot be played: {output}⟧"' '"⟦the video cannot be played: {ouput}⟧"' \
    "its placeholders, or its %, are not the English ones"
# shellcheck disable=SC2016  # the backticks are catalog text, not a command
refused placeholders "$cat_base" "a translated flag" \
    '"⟦`demoreel check` says whether --gpu has what it needs.⟧"' \
    '"⟦`demoreel check` says whether --grafik has what it needs.⟧"' \
    "its code tokens are not the English ones"
refused placeholders "$cat_base" "a bare % in help" '"⟦show this help message and exit⟧"' \
    '"⟦50 % show this help message and exit⟧"' "its placeholders, or its %, are not"
catalog_check placeholders "$(mutant "$cat_base" "a plural without count" \
    'msgstr[0] "⟦{count} recording' 'msgstr[0] "⟦one recording')"
shipped placeholders

step "translation: stdout and exit status do not move"
# needs recording catalogs
# INV-2: whatever the language, a caller reads the same stdout and the same
# exit status -- the paths, motion's report, --version. INV-14: under the
# pseudo-locale every message demoreel writes, and every option's help, is
# translated whole, so a message left out of tr() shows up here. One
# successful and one failing run of each command, under LC_ALL=C and then
# under the pseudo-locale, from the same copy.
tr_out="$tmp/tr/out"
pseudo_copy "$tr_out" zz
ffmpeg -nostdin -loglevel error -f lavfi -i testsrc=s=320x200:r=30:d=2 \
    -pix_fmt yuv420p "$tr_out/clip.mp4"
printf 'card 1\ntext "Hello"\nclip clip.mp4 to 1\n' > "$tr_out/film.txt"
python3 - "$tr_out" "$statedir" "$aside_xdg" <<'MOVEPY'
import json, os, pathlib, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
here = pathlib.Path(sys.argv[1])
script = str(here / "demoreel")
plain = {k: v for k, v in os.environ.items() if k not in ("LC_ALL", "LC_MESSAGES")}
english = {**plain, "LC_ALL": "C"}
pseudo = {**plain, "LANGUAGE": "zz", "LANG": "de_DE.UTF-8"}
state = pathlib.Path(sys.argv[2]) / f"{os.environ['GATE_RUN']}tr.json"
bad, checked = [], 0

def run(argv, env):
    if argv[0] == "shot":  # a failed shot's folder goes with the gate's own
        env = {**env, "XDG_RUNTIME_DIR": sys.argv[3]}
    return subprocess.run([script, *argv], cwd=here, env=env, capture_output=True,
                          text=True, timeout=180)

# A translation of a few words inside another: a sentence built from fragments,
# which reads wrongly wherever word order differs (INV-15).
FRAGMENT = re.compile(r"⟦[^⟧\n]*⟦[^⟦⟧\n ]+(?: [^⟦⟧\n ]+){0,2}⟧")

def whole(stderr, argv):
    """Each message demoreel wrote must be one translation, ⟦ to ⟧, with no
    fragment inside it."""
    global checked
    messages = []
    for line in stderr.splitlines():
        # argparse's error line is translated whole, prog and all (DEMO-0166),
        # and its closing ⟧ lands on a line of its own after the newline.
        prefix = re.match(r"demoreel(?: [a-z]+)?: ", line)
        if re.match(r"⟦demoreel(?: [a-z]+)?: error: ", line):
            checked += 1
        elif prefix:
            messages.append(line[prefix.end():])
        elif line.startswith("  ") and messages:
            messages[-1] += "\n" + line
    for message in messages:
        checked += 1
        if not (message.startswith("⟦") and message.endswith("⟧")):
            bad.append(f"{argv}: a message not translated whole: {message!r}")
        if FRAGMENT.search(message):
            bad.append(f"{argv}: a message holding a translated fragment: {message!r}")

RUNS = [
    ["record", "-n", os.environ['GATE_RUN'] + "tr", "-d", "1", "-s", "320x240", "-o", "rec.mp4", "--", "xclock"],
    ["shot", "-s", "320x240", "-o", "shot.png", "--", "xclock"],
    ["trim", "clip.mp4", "-o", "trim.mp4", "--to", "1"],
    ["caption", "clip.mp4", "-o", "cap.mp4", "--text", "Hi", "--to", "1"],
    ["join", "clip.mp4", "clip.mp4", "-o", "join.mp4"],
    ["card", "-d", "1", "--text", "Hi", "-o", "card.mp4", "--like", "clip.mp4"],
    ["edit", "film.txt", "-o", "film.mp4"],
    ["poster", "clip.mp4", "-o", "poster.png", "-t", "1"],
    ["motion", "clip.mp4"],
    ["motion", "clip.mp4", "--json"],
    ["thumbnail", "clip.mp4", "-t", "0.5", "-o", "thumb.jpg"],
    ["sheet", "clip.mp4", "--every", "0.5", "-o", "sheet.png"],
    ["--version"],
    ["record", "-n", os.environ['GATE_RUN'] + "tr", "-s", "301x200", "--", "xclock"],
    ["shot", "-s", "320x240"],
    ["stop", os.environ['GATE_RUN'] + "tr-nobody"],
    ["trim", "clip.mp4", "-o", "trim2.mp4"],
    ["caption", "clip.mp4", "-o", "clip.mp4", "--text", "Hi"],
    ["join", "clip.mp4", "-o", "join2.mp4"],
    ["card", "-d", "0", "-o", "card2.mp4"],
    ["card", "-d", "1", "-s", "320x200", "--text", " ", "-o", "card3.mp4"],
    ["edit", "nofile.txt", "-o", "film2.mp4"],
    ["poster", "clip.mp4", "-o", "poster2.png", "-t", "9"],
    ["motion", "clip.mp4", "--from", "9"],
    ["thumbnail", "clip.mp4", "-t", "9", "-o", "thumb2.jpg"],
    ["sheet", "clip.mp4", "--at", "9", "-o", "sheet2.png"],
    ["trim", "clip.mp4"],
]
def both_locales(argv):
    seen = []
    for env in (english, pseudo):
        r = run(argv, env)
        fields = None
        if argv[0] == "record" and r.returncode == 0:
            entry = json.loads(state.read_text())
            fields = (entry.get("output"), entry.get("result"))
        seen.append((r.returncode, r.stdout, fields, r.stderr))
    return seen

# Four at a time, as the languages below (DEMO-0358). The commands that start a
# display share one -n and its state file, so they run one after another, as
# one task; each command on files is a task of its own. The checks then read
# the results in RUNS' order, so the report is the same as one at a time.
on_display = [i for i, argv in enumerate(RUNS) if argv[0] in ("record", "shot", "stop")]
with ThreadPoolExecutor(max_workers=4) as pool:
    display = pool.submit(lambda: {i: both_locales(RUNS[i]) for i in on_display})
    files = {i: pool.submit(both_locales, argv)
             for i, argv in enumerate(RUNS) if i not in on_display}
    results = {**display.result(), **{i: task.result() for i, task in files.items()}}
for i, argv in enumerate(RUNS):
    in_c, in_pseudo = results[i]
    whole(in_pseudo[3], argv)
    seen = [in_c[:3], in_pseudo[:3]]
    if seen[0] != seen[1]:
        bad.append(f"{argv}: C gave {seen[0]!r:.300}, the pseudo-locale {seen[1]!r:.300}")
# stop prints a path too: a -d 0 run, stopped by name, in each language.
for env in (english, pseudo):
    rec = subprocess.Popen([script, "record", "-n", os.environ['GATE_RUN'] + "tr", "-d", "0", "-s", "320x240",
                            "-o", "stopped.mp4", "--", "xclock"], cwd=here, env=env,
                           stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    r = run(["stop", os.environ['GATE_RUN'] + "tr"], env)
    rec.communicate(timeout=60)
    if (r.returncode, r.stdout) != (0, f"{here / 'stopped.mp4'}\n"):
        bad.append(f"stop under {env.get('LANGUAGE', 'C')}: {r.returncode} {r.stdout!r}")
    if env is pseudo:
        whole(r.stderr, ["stop"])

def help_entries(text):
    """The help text of each entry under the options and positional headings."""
    entries, current, reading = [], None, False
    for line in text.splitlines():
        if line and not line.startswith(" "):
            reading = line.endswith("⟧:")  # a translated section heading
            current = None
            continue
        entry = re.match(r"^( {2}| {4})(\S.*?)(?: {2,}(.*))?$", line)
        if not reading:
            continue
        if entry:
            current = [entry[3]] if entry[3] else []
            entries.append(current)
        elif current is not None and line.strip():
            current.append(line.strip())
    return [" ".join(parts) for parts in entries if parts]

pages = [[], ["record"], ["shot"], ["check"], ["stop"], ["edit"], ["trim"], ["caption"],
         ["join"], ["card"], ["motion"], ["poster"], ["thumbnail"], ["sheet"]]
with ThreadPoolExecutor(max_workers=4) as pool:
    helps = list(pool.map(lambda page: run([*page, "--help"], pseudo), pages))
for page, r in zip(pages, helps, strict=True):
    found = help_entries(r.stdout)
    if r.returncode or not found or "⟦usage: ⟧" not in r.stdout:
        bad.append(f"{page} --help under the pseudo-locale: status {r.returncode}, "
                   f"{len(found)} entries, usage translated: {'⟦usage: ⟧' in r.stdout}")
    for text in found:
        checked += 1
        if not (text.startswith("⟦") and text.endswith("⟧")):
            bad.append(f"{page} --help: an entry not translated whole: {text!r}")
# INV-13's second half: argparse's own error and usage, through the hook.
r_c, r_z = run(["--bogus"], english), run(["--bogus"], pseudo)
if r_c.returncode != r_z.returncode or "⟦usage: ⟧" not in r_z.stderr \
        or not re.search(r"⟦(the following arguments|unrecognized arguments)", r_z.stderr):
    bad.append(f"--bogus: C {r_c.returncode}, pseudo {r_z.returncode}: {r_z.stderr!r:.300}")
for line in bad:
    print(line, file=sys.stderr)
print(f"{len(RUNS) + 2} commands compared under both locales; "
      f"{checked} messages and help entries checked whole")
sys.exit(1 if bad or checked < 100 else 0)
MOVEPY
# INV-2 again, in each committed language as a user would choose it: a
# recording still prints the bare path, and a failing command the same
# status. The failing command's message must differ from the English one,
# which is what shows the catalog was used at all. Run on the pseudo copy
# first, so the check is seen to work while po/ holds no catalog. The
# languages run four at a time (DEMO-0277), each in a directory of its own
# under a -n of its own, so a recording's path differs from C's by that
# directory and nothing else.
# same_stdout SCRIPT CODE...
same_stdout() {
    python3 - "$tr_out" "$@" <<'LANGPY'
import os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
here, script, *codes = sys.argv[1:]
plain = {k: v for k, v in os.environ.items() if k not in ("LC_ALL", "LC_MESSAGES")}
FAIL = ["trim", "../clip.mp4", "-o", "lang-trim.mp4"]
def run(argv, env, where):
    return subprocess.run([script, *argv], cwd=where, env=env, capture_output=True,
                          text=True, timeout=120)
def both(code, env):
    where = os.path.join(here, f"lang-{code}")
    os.makedirs(where, exist_ok=True)
    record = ["record", "-n", f"{os.environ['GATE_RUN']}lang-{code}", "-d", "1", "-s", "320x240",
              "-o", "lang.mp4", "--", "xclock"]
    return where, run(record, env, where), run(FAIL, env, where)
english = {**plain, "LC_ALL": "C"}
c_where, c_rec, c_fail = both("C", english)
bad = []
if c_rec.returncode or c_rec.stdout != f"{c_where}/lang.mp4\n" or not c_fail.returncode:
    bad.append(f"under C: record {c_rec.returncode} {c_rec.stdout!r}, trim {c_fail.returncode}")
with ThreadPoolExecutor(max_workers=4) as pool:
    runs = list(pool.map(lambda code: both(code, {**plain, "LANGUAGE": code,
                                                  "LANG": "de_DE.UTF-8"}), codes))
for code, (where, rec, fail) in zip(codes, runs):
    for what, a, b in (("record", c_rec, rec), ("a failing trim", c_fail, fail)):
        want = a.stdout.replace(c_where, where)
        if (a.returncode, want) != (b.returncode, b.stdout):
            bad.append(f"{code}: {what} gave {b.returncode} {b.stdout!r:.200}, "
                       f"not {a.returncode} {want!r:.200}")
    if fail.stderr == c_fail.stderr or "could not be read" in rec.stderr + fail.stderr:
        bad.append(f"{code}: its catalog was not used: {fail.stderr!r:.300}")
for line in bad:
    print(line, file=sys.stderr)
sys.exit(1 if bad else 0)
LANGPY
}
same_stdout "$tr_out/demoreel" zz
if [ ${#committed[@]} -eq 0 ]; then
    echo "no catalog is committed yet, so only the pseudo-locale was recorded in"
else
    codes=()
    for catalog in "${committed[@]}"; do
        codes+=("$(basename "$catalog" .po)")
    done
    same_stdout "$PWD/demoreel" "${codes[@]}"
    echo "a recording and a failing command compared in: ${codes[*]}"
fi

step "translation: confirmed means unchanged"
# needs catalogs pseudo
# INV-16's runtime half: --help says a draft is a draft and a reviewed catalog
# is reviewed, and says nothing for a confirmed catalog or in English. The
# digest follows.
pseudo_copy "$tmp/tr/draft" zz
pseudo_copy "$tmp/tr/reviewed" zz "reviewed 0123456789abcdef"
pseudo_copy "$tmp/tr/confirmed" zz "confirmed 0123456789abcdef"
draft_line="This translation is a draft and has not yet been checked by a native speaker."
reviewed_line="This translation has been checked by machine, but not yet by a native speaker."
help_draft=$("${PSEUDO_ENV[@]}" "$tmp/tr/draft/demoreel" --help)
help_reviewed=$("${PSEUDO_ENV[@]}" "$tmp/tr/reviewed/demoreel" --help)
help_confirmed=$("${PSEUDO_ENV[@]}" "$tmp/tr/confirmed/demoreel" --help)
help_english=$("$tmp/tr/draft/demoreel" --help)
[[ $help_draft == *$'\n'"⟦$draft_line⟧" && $help_draft != *"$reviewed_line"* ]] || {
    echo "--help from a draft catalog does not end with the draft line alone" >&2
    exit 1; }
[[ $help_reviewed == *$'\n'"⟦$reviewed_line⟧" && $help_reviewed != *"$draft_line"* ]] || {
    echo "--help from a reviewed catalog does not end with the reviewed line alone" >&2
    exit 1; }
[[ $help_confirmed == *"⟦"* && $help_confirmed != *"$draft_line"* &&
   $help_confirmed != *"$reviewed_line"* ]] || {
    echo "--help from a confirmed catalog has a review line, or was not translated" >&2
    exit 1; }
[[ $help_english != *"$draft_line"* && $help_english != *"$reviewed_line"* ]] || {
    echo "--help in English has a review line" >&2; exit 1; }
echo "a draft and a reviewed catalog say so at the end of --help; a confirmed one and English do not"
# INV-16's digest: a catalog marked reviewed or confirmed holds the
# translations that were reviewed or confirmed. One edited afterwards fails
# until it says draft again or is marked anew. --catalog-digest is what a
# review or a confirmation records.
cat_digest=$(./ci.sh --catalog-digest "$cat_base")
[[ $cat_digest =~ ^[0-9a-f]{16}$ ]] || {
    echo "--catalog-digest printed $cat_digest, not 16 hex digits" >&2; exit 1; }
cat_confirmed=$(mutant "$cat_base" confirmed '"X-Demoreel-Review: draft\n"' \
    "\"X-Demoreel-Review: confirmed $cat_digest\\n\"")
catalog_check digest "$cat_base" "$cat_confirmed"
refused digest "$cat_confirmed" "a translation edited after confirming" \
    'msgstr "⟦options⟧"' 'msgstr "⟦choices⟧"' "it was edited after it was confirmed"
cat_reviewed=$(mutant "$cat_base" reviewed '"X-Demoreel-Review: draft\n"' \
    "\"X-Demoreel-Review: reviewed $cat_digest\\n\"")
catalog_check digest "$cat_reviewed"
refused digest "$cat_reviewed" "a translation edited after reviewing" \
    'msgstr "⟦options⟧"' 'msgstr "⟦choices⟧"' "it was edited after it was reviewed"
shipped digest

step "translation: a bad catalog costs only the language"
# INV-1, INV-8, INV-9, INV-10 and INV-11. A catalog is text from someone a
# reviewer cannot check, so a broken or hostile one may cost its language and
# never the run. Each refusal is believed only beside a control: the same run
# with a good catalog shows translated text, so "English" means refused, not
# never loaded.
pseudo_copy "$tmp/tr/bad" zz
cp "$tmp/tr/bad/po/zz.po" "$tmp/tr/good.po"
python3 - "$tmp/tr" <<'BADPY'
import os, pathlib, subprocess, sys
top = pathlib.Path(sys.argv[1])
here = top / "bad"
good = (top / "good.po").read_text(encoding="utf-8")
plain = {k: v for k, v in os.environ.items() if k not in ("LC_ALL", "LC_MESSAGES")}
english = {**plain, "LC_ALL": "C"}
pseudo = {**plain, "LANGUAGE": "zz", "LANG": "de_DE.UTF-8"}
NOTHING = ["trim", "x.mp4", "-o", "y.mp4"]
NOTHING_MSG = ("trim needs something to do: --from, --to, a fade, --music or "
               "--no-sound.")
OWN = ["trim", "clip.mp4", "-o", "clip.mp4", "--to", "1"]
OWN_MSG = ("-o is {output}, which is also a file this command reads. demoreel never "
           "writes over its own input.")
bad = []

def run(catalog, argv, env=pseudo, script=here / "demoreel", cwd=here):
    if isinstance(catalog, str):
        catalog = catalog.encode("utf-8")
    (here / "po" / "zz.po").write_bytes(catalog)
    return subprocess.run([str(script), *argv], cwd=cwd, env=env, capture_output=True,
                          timeout=60)

def swap(msgid, msgstr):
    old = 'msgstr "⟦' + msgid + '⟧"'
    assert good.count(old) == 1, msgid
    return good.replace(old, "msgstr " + msgstr)

def expect(what, r, rc, english_text, note=None):
    err = r.stderr.decode("utf-8", "replace")
    problems = []
    if r.returncode != rc:
        problems.append(f"status {r.returncode}, not {rc}")
    if english_text not in err or "⟦" in err:
        problems.append("the message is not the English one")
    notes = err.count("could not be read")
    if note is None and notes:
        problems.append("a catalog was opened")
    if note is not None and (notes != 1 or "po/zz.po" not in err
                             or (note and "line " not in err)):
        problems.append("not exactly one note naming the file and line")
    if "class" in err:
        problems.append("a template reached an attribute")
    if problems:
        bad.append(f"{what}: {'; '.join(problems)}\n    {err!r:.400}")

rc_nothing = run(good, NOTHING, english).returncode
rc_own = run(good, OWN, english).returncode
for argv, msg in ((NOTHING, NOTHING_MSG), (OWN, "-o is ")):
    r = run(good, argv)
    if "⟦" + msg[:20] not in r.stderr.decode("utf-8", "replace"):
        bad.append(f"control: a good catalog did not translate {argv}")

# INV-1: C, and English first in LANGUAGE, open nothing under po/.
broken = "msgid\n"
if "could not be read" not in run(broken, NOTHING).stderr.decode():
    bad.append("control: the unreadable catalog was not reported under the pseudo-locale")
(here / "po" / "yy.po").write_text(good.replace("Language: zz", "Language: yy"), encoding="utf-8")
r = run(broken, NOTHING, {**pseudo, "LANGUAGE": "zz:yy"})
err = r.stderr.decode()
if (r.returncode != rc_nothing or "po/zz.po could not be read" not in err
        or "⟦" + NOTHING_MSG not in err or "messages are in English" in err):
    bad.append(f"a refused catalog followed by a good one gave a wrong note or fallback: {err!r}")
r = run(good.replace(f'msgid "{NOTHING_MSG}"',
                     f'#, fuzzy\n#~ msgid "old"\n#~ msgstr "old"\n\nmsgid "{NOTHING_MSG}"'),
        NOTHING)
if r.returncode != rc_nothing or "⟦" + NOTHING_MSG not in r.stderr.decode():
    bad.append(f"an obsolete entry made a live translation fuzzy: {r.stderr!r}")
expect("LC_ALL=C LANGUAGE=zz", run(broken, NOTHING, {**english, "LANGUAGE": "zz"}),
       rc_nothing, NOTHING_MSG)
expect("LANGUAGE=en:zz", run(broken, NOTHING, {**plain, "LANG": "en_GB.UTF-8",
                                                "LANGUAGE": "en:zz"}),
       rc_nothing, NOTHING_MSG)
# INV-11: a terminal that cannot show the translation gets English.
expect("PYTHONIOENCODING=latin-1", run(broken, NOTHING, {**pseudo,
                                                          "PYTHONIOENCODING": "latin-1"}),
       rc_nothing, NOTHING_MSG)
# INV-10: refused whole, with one note.
hostile = {
    "an ESC": swap(NOTHING_MSG, '"\x1b[31mred"'),
    "another C0 control": swap(NOTHING_MSG, '"\x01"'),
    "a C1 control": swap(NOTHING_MSG, '"\u009b31m"'),
    "a bidi override": swap(NOTHING_MSG, '"‮evil"'),
    "an unknown escape": swap(NOTHING_MSG, '"\\x41"'),
    "msgctxt": good.replace(f'msgid "{NOTHING_MSG}"', f'msgctxt "x"\nmsgid "{NOTHING_MSG}"'),
    "a Latin-1 charset": good.replace("charset=UTF-8", "charset=ISO-8859-1"),
    "a plural expression that raises": good.replace("plural=n != 1;", "plural=n%0;"),
    "a plural expression out of range": good.replace("plural=n != 1;", "plural=n+5;"),
}
for what, text in hostile.items():
    assert text != good, what
    expect(what, run(text, NOTHING), rc_nothing, NOTHING_MSG, note=True)
expect("more than 1 MiB", run(good + "#" * (1024 * 1024) + "\n", NOTHING), rc_nothing,
       NOTHING_MSG, note=False)
# A refusal's note holds none of the catalog's own bytes (§ 4.3), and a keyword
# outside the grammar is the catalog's own bytes.
for what, text in (("a control code as the first keyword", "\x1b]0;forged\x07\n" + good),
                   ("a control code as a later keyword", good + "\n\x1b]0;forged\x07\n"),
                   ("a keyword in the wrong place", good + '\nmsgid_plural "x"\n')):
    r = run(text, NOTHING)
    expect(what, r, rc_nothing, NOTHING_MSG, note=True)
    if b"\x1b" in r.stderr or b"forged" in r.stderr or b"msgid_plural" in r.stderr:
        bad.append(f"{what}: the note holds the catalog's own bytes: {r.stderr!r:.300}")
# A catalog is a regular file of its own, or it costs its language: not a link,
# which would read outside po/ (INV-9), and not a thing that never ends or never
# answers. Limited, since a read of /dev/zero grows until memory runs out.
import resource
def small():
    resource.setrlimit(resource.RLIMIT_AS, (2 << 30, 2 << 30))
catalog = here / "po" / "zz.po"
(top / "outside.po").write_text(good, encoding="utf-8")
for what, place in (("a link to a good catalog", lambda: catalog.symlink_to(top / "outside.po")),
                    ("a link to /dev/zero", lambda: catalog.symlink_to("/dev/zero")),
                    ("a named pipe", lambda: os.mkfifo(catalog)),
                    ("a folder", lambda: catalog.mkdir())):
    catalog.rmdir() if catalog.is_dir() and not catalog.is_symlink() else catalog.unlink()
    place()
    try:
        r = subprocess.run([str(here / "demoreel"), *NOTHING], cwd=here, env=pseudo,
                           capture_output=True, timeout=30, preexec_fn=small)
        expect(what, r, rc_nothing, NOTHING_MSG, note=False)
    except subprocess.TimeoutExpired:
        bad.append(f"{what}: the run hung")
catalog.rmdir()
# A folder link above the catalog is how an installed copy may be reached, and
# it still works.
(top / "linked" / "real-po").mkdir(parents=True)
(top / "linked" / "demoreel").write_bytes((here / "demoreel").read_bytes())
(top / "linked" / "demoreel").chmod(0o755)
(top / "linked" / "real-po" / "zz.po").write_text(good, encoding="utf-8")
(top / "linked" / "po").symlink_to("real-po")
r = subprocess.run([str(top / "linked" / "demoreel"), *NOTHING], cwd=here, env=pseudo,
                   capture_output=True, timeout=30)
if "⟦" not in r.stderr.decode("utf-8", "replace"):
    bad.append(f"a folder link above the catalog: not translated: {r.stderr!r:.300}")
# § 4.6: argparse fills a positional %s with `%`, so a translation holding it
# another number of times raises TypeError on any usage error.
for what, msgid, argv in (
        ("unrecognized arguments losing its %s", "unrecognized arguments: %s",
         ["trim", "x.mp4", "--to", "1", "--no-such"]),
        ("required arguments losing its %s", "the following arguments are required: %s",
         ["trim"])):
    for form in ('"⟦nothing⟧"', '"⟦%s %s⟧"'):
        r = run(swap(msgid, form), argv)
        err = r.stderr.decode("utf-8", "replace")
        if r.returncode != 2 or "Traceback" in err or msgid.split(":")[0] not in err:
            bad.append(f"{what} ({form}): status {r.returncode}: {err!r:.300}")
# INV-8: a template reaching past plain substitution is not used -- refused
# by the check on each translation, and, behind it, filled by a substitution
# that cannot reach an attribute, an index or a conversion. Each defence is
# held on its own: through a catalog, the check hides the fill.
import importlib.machinery, importlib.util
loader = importlib.machinery.SourceFileLoader("demoreel", str(here / "demoreel"))
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("demoreel", loader))
loader.exec_module(d)
for template in ("{output.__class__}", "{output[0]}", "{output!r}", "{output:>9}"):
    for marks in (False, True):
        if d._fill(template, {"output": "/x"}, marks) != template:
            bad.append(f"the fill reached past plain substitution in {template!r}")
for template in ("{output.__class__}", "{output[0]}", "{output!r}", "{unknown}",
                 "⟦{output}⟧ {output.__class__}"):
    expect(f"the template {template}", run(swap(OWN_MSG, f'"{template}"'), OWN), rc_own,
           "which is also a file this command reads")
r_c = run(good, ["--bogus"], english)
r = run(swap("usage: ", '"%(x)s usage: "'), ["--bogus"])
if r.returncode != r_c.returncode or b"usage: demoreel" not in r.stderr or b"%(x)" in r.stderr:
    bad.append(f"argparse %(x)s: {r.returncode} {r.stderr!r:.300}")
r = run(swap("end a running recording early", '"50 % ⟦end a running recording early⟧"'),
        ["--help"])
out = r.stdout.decode("utf-8", "replace")
if r.returncode != 0 or "end a running recording early" not in out \
        or "50 %" in out or "⟦record an app" not in out:
    bad.append(f"a bare % in help: {r.returncode} {out!r:.400}")
# INV-9: a catalog in the working directory, or named by TEXTDOMAINDIR, is
# never read -- only po/ beside the script.
cwd = top / "cwd"
(cwd / "po").mkdir(parents=True, exist_ok=True)
(cwd / "po" / "zz.po").write_text(good, encoding="utf-8")
r = run(good, NOTHING, {**pseudo, "TEXTDOMAINDIR": str(cwd / "po")},
        script=pathlib.Path("demoreel").resolve(), cwd=cwd)
expect("a catalog in the working directory", r, rc_nothing, NOTHING_MSG)
# The route the environment really has: LANGUAGE is joined to po/ as a file's name,
# and only the check on its shape stops a path. A dot ends a language's name, as in
# de.UTF-8, so ../ falls apart on its own, and this path has none: run from here,
# /proc/self/cwd/ is this folder. It reached the same catalog that po/zz.po holds.
(here / "cwd").mkdir(exist_ok=True)
(here / "cwd" / "zz.po").write_text(good, encoding="utf-8")
for path in ("/proc/self/cwd/cwd/zz", "../cwd/zz"):
    r = run(good, NOTHING, {**pseudo, "LANGUAGE": path})
    expect(f"LANGUAGE={path}", r, rc_nothing, NOTHING_MSG)
for line in bad:
    print(line, file=sys.stderr)
sys.exit(1 if bad else 0)
BADPY
echo "a broken or hostile catalog costs its language, never the run"

step "default output name"
# needs recording
# -o is optional; without it the file is named from the app and a timestamp.
named=$(cd "$tmp" && "$OLDPWD/demoreel" record -n "${GATE_RUN}default" -d 3 -s 640x480 -- xclock)
# stdout is the path, and the name is the app and the time (DEMO-0095).
[[ $named =~ ^$tmp/xclock-[0-9]{8}-[0-9]{6}(-[0-9]+)?\.mp4$ ]] && [ -s "$named" ] || {
    echo "record without -o printed '$named', not the app-and-time file it wrote:" >&2
    ls "$tmp"/xclock-* >&2; exit 1; }
echo "without -o the file is $(basename "$named")"

step "only the release job can write to the repository"
# DEMO-0068 INV-10 and DEMO-0084 INV-6. It reads the workflow files, not
# GitHub's effective permissions. Each grant appears once, in release.yml,
# indented six spaces as a job's own permission, under the release: job.
for grant in 'contents: write' 'id-token: write' 'attestations: write'; do
    grants=$(grep -rn -- "$grant" .github/workflows/ || true)
    job=$(awk -v g="      $grant" '/^  [A-Za-z0-9_-]+:/ { job = $1 } $0 == g { print job }' \
        .github/workflows/release.yml)
    [ "$(wc -l <<<"$grants")" = 1 ] && [[ $grants == .github/workflows/release.yml:* ]] \
        && [ "$job" = release: ] || {
        echo "'$grant' must appear once, as the release job's own permission; found:" >&2
        echo "${grants:-<none>}" >&2
        exit 1; }
    echo "$grants"
done
# And no other grant, however it is spelled: write-all, a quoted value, extra
# spaces (DEMO-0095), or inside braces on one line (DEMO-0434). Every write
# grant found must be one of the three above.
write_grants() {  # folder: each write grant in it, but the release job's three
    grep -rnE -- "write-all|:[[:space:]]*['\"]?write['\"]?[[:space:]]*([,}#].*)?\$" "$1" \
        | grep -vE '^\.github/workflows/release\.yml:[0-9]+:      (contents|id-token|attestations): write$' \
        || true
}
mkdir -p "$tmp/grants"
printf 'jobs:\n  x:\n    permissions: { packages: write }\n' > "$tmp/grants/braces.yml"
[ -n "$(write_grants "$tmp/grants")" ] || {
    echo "FAIL: the grant check missed permissions: { packages: write }" >&2; exit 1; }
others=$(write_grants .github/workflows/)
[ -z "$others" ] || { echo "a workflow grants write beyond the release job's three:" >&2
                      echo "$others" >&2; exit 1; }
echo "no other write grant"

step "no private key is in the repository"
# DEMO-0084 INV-7. The header is built from two parts, so this file does not
# hold the line it looks for. The Ubuntu leg gets the files without .git.
key_header="-----BEGIN"
# OpenSSH, PEM (RSA, EC, DSA, ENCRYPTED or none) and a CRLF copy of each.
key_header="^$key_header ([A-Z]+ )?PRIVATE KEY-----[[:space:]]*\$"
# An error from either grep is a refusal, never "nothing found" (DEMO-0435).
key_scan() {  # -> the lines holding a key, in found; returns 1 if it could not search
    local grep_status=0
    if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        found=$(git grep -nE -- "$key_header") || grep_status=$?
    else
        found=$(grep -rnE -- "$key_header" .) || grep_status=$?
    fi
    [ "$grep_status" -le 1 ] || { echo "grep could not search (exit $grep_status)" >&2; return 1; }
}
# The control: outside a repository, a grep that fails must stop the step.
mkdir -p "$tmp/keyscan/bin"
printf '#!/bin/sh\nexit 2\n' > "$tmp/keyscan/bin/grep"
chmod +x "$tmp/keyscan/bin/grep"
if (cd "$tmp/keyscan" && PATH="$tmp/keyscan/bin:$PATH" GIT_DIR=/nonexistent key_scan) 2>/dev/null; then
    echo "FAIL: the key search passed when grep could not search" >&2; exit 1
fi
# And a key that is there must be found, outside a repository and in one. The
# Ubuntu leg has no git, and searches as outside one.
for where in outside inside; do
    mkdir -p "$tmp/keyscan/$where"
    printf '%s RSA %s-----\n' '-----BEGIN' 'PRIVATE KEY' > "$tmp/keyscan/$where/planted"
done
if command -v git >/dev/null; then
    git init -q "$tmp/keyscan/inside"
    git -C "$tmp/keyscan/inside" add planted
fi
(cd "$tmp/keyscan/outside" && GIT_DIR=/nonexistent key_scan && [ -n "$found" ]) \
    && (cd "$tmp/keyscan/inside" && key_scan && [ -n "$found" ]) || {
    echo "FAIL: the key search missed a key that is there" >&2; exit 1; }
key_scan || exit 1
[ -z "$found" ] || { echo "a private key is in the repository:" >&2; echo "$found" >&2; exit 1; }
echo "no file holds a private key"

step "only this machine submits to OBS"
# DEMO-0068 INV-14. Partial: it reads the workflow files for names, and a
# workflow could reach OBS without one.
if grep -rnE 'opensuse\.org|obs-submit|OBS_|\bosc\b' .github/workflows/ >&2; then
    echo "a workflow names OBS (above); OBS submits run on this machine only" >&2
    exit 1
fi
echo "no workflow names OBS"

# end step
chain_checks

parity_step() {
step "the same gate on GitHub's Ubuntu"
# run with ./ci.sh (full gate)
# Its run is parity_run, started with the gate where the cores allow. Read last
# where they do not, because it is the slow one and everything above is cheaper
# to fail on.
if [ -n "${GITHUB_ACTIONS:-}" ] || [ -n "${DEMOREEL_PARITY_INSIDE:-}" ]; then
    echo "not applicable: this run already is on that Ubuntu"
elif [ -n "${no_podman:-}" ]; then
    echo "not run: podman is not installed, as counted above"
elif ! podman image exists "$PARITY_IMAGE"; then
    skipped "the Ubuntu leg: its image is not built; build it once (a few minutes): ./ci.sh --parity-build"
else
    # GitHub's runner takes Ubuntu's package updates every week; the image keeps
    # the ones it was built with. So say when it has had time to fall behind.
    # A warning, not a rebuild: a rebuild takes minutes and does not belong
    # inside a push.
    built=$(podman image inspect --format '{{.Created.Unix}}' "$PARITY_IMAGE")
    age_days=$(( ($(date +%s) - built) / 86400 ))
    if [ "$age_days" -ge 14 ]; then
        echo "note: the image is $age_days days old, and GitHub's packages may have moved on."
        echo "      rebuild it: ./ci.sh --parity-build"
    fi
    if [ -n "$parity_early" ]; then
        # Disowned, so `wait` cannot have it; its file says it has ended.
        while [ ! -s "$tmp/parity.rc" ] && kill -0 "$parity_pid" 2>/dev/null; do sleep 1; done
        echo "it ran beside the checks above, and ended $((SECONDS - parity_early)) s after the gate began"
    else
        parity_name=demoreel-parity-$$
        parity_run 0-3
    fi
    parity_pid=''
    rc=$(cat "$tmp/parity.rc" 2>/dev/null || echo "none: it ended without saying")
    [ "$rc" = 0 ] || {
        echo "the gate failed on $PARITY_BASE (exit $rc); its output:" >&2
        cat "$tmp/parity.log" >&2
        exit 1; }
    parity_name=''
    grep -q '^=== all checks passed\( ===$\|; \)' "$tmp/parity.log" || {
        echo "the Ubuntu run exited 0 without finishing; its output:" >&2
        cat "$tmp/parity.log" >&2
        exit 1; }
    echo "every check in this gate also passed on $PARITY_BASE"
    # Its own skips are not counted here: they are the --gpu, Flatpak and sound
    # parts the container lacks, which this machine ran. The leg is for
    # Ubuntu's package versions.
fi
}

# Before the packages, never beside them (see parity_run).
[ -z "$parity_early" ] || parity_step

step "the packages, on every distro they target"
# run with ./ci.sh --packages
# Slow, so near the end. GitHub runs it in its own job, and the Ubuntu leg
# is a copy of this run, so neither runs it again.
if [ -n "${GITHUB_ACTIONS:-}" ] || [ -n "${DEMOREEL_PARITY_INSIDE:-}" ]; then
    echo "not applicable: the packages job runs it on GitHub"
elif ! command -v podman >/dev/null; then
    skipped "podman is not installed, so the packages and the Ubuntu leg did not run"
    no_podman=1
else
    packages_check ''
fi

[ -n "$parity_early" ] || parity_step

gate_finish 'all checks passed'
