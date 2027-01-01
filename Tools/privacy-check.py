#!/usr/bin/env python3
"""Privacy guard for a public repository.

    python3 -I Tools/privacy-check.py                    every tracked text file
    python3 -I Tools/privacy-check.py --diff origin/dev  lines added since origin/dev
    python3 -I Tools/privacy-check.py --staged           lines staged for commit
    python3 -I Tools/privacy-check.py --explain          what each rule means

It reads tracked files only (`git ls-files -z`) and judges the current tree
or the added lines of a diff, never old commits. One finding per line:

    path:line: rule-id: redacted excerpt

An excerpt never holds the matched text: it shows the first three characters
and the length. Exit 0 clean, 1 findings, 2 usage or internal error.

Two optional files, both relative to the repository root:

    Tools/privacy-allow.txt        tracked. rule-id<TAB>path-glob<TAB>regex<TAB>reason
                                   The regex must match the whole matched text.
    Tools/audit/private-terms.txt  git-ignored. One term or `re:<regex>` per
                                   line, `#` comments. Built by
                                   Tools/audit/harvest-private-terms.py.

Without the terms file the app identifier rule cannot run, and the output
says so: an empty result then is not a clean one. `--require-terms` makes
the absence an error.
"""
import argparse
import fnmatch
import os
import re
import subprocess
import sys

TERMS_DEFAULT = "Tools/audit/private-terms.txt"
ALLOW_DEFAULT = "Tools/privacy-allow.txt"
# Files that must never be tracked: they name private apps and their identifiers.
NEVER_TRACKED = (TERMS_DEFAULT, "Tools/audit/apps.conf")

RULES = {
    "home-path": "A home directory path under /Users/ whose user is not a placeholder "
                 "(you, me, example, Shared, runner). Write /Users/you or a relative path.",
    "app-path": "An /Applications/<Name>.app path other than Xcode, an app inside Xcode or "
                "Utilities, a system app under /System/Applications, or a placeholder "
                "(Name, Some, Example, App, YourApp). It records what is "
                "installed on a host; name the app without its path.",
    "email": "An email address outside the placeholder domains (example.com, example.org, "
             "example.net, *.invalid, *.example, *.test) and the allowlist.",
    "credential": "A credential shape: a PEM BEGIN header, a GitHub, OpenAI-style, AWS, Slack, "
                  "Google or Hugging Face token, a Bearer token, or a quoted value assigned "
                  "to a password, secret, token or API key.",
    "device-id": "A device identifier shape: a 25-character UDID, a 40-hex UDID after the "
                 "word UDID, or a value assigned to a serial number.",
    "source-path": "A quoted source path with a line number (\"<Module>/<File>.swift\", 37 or "
                   "\"<Module>/<File>.swift:37\") whose first component is not a directory of "
                   "this repository or a fixture module name. That is the shape of a "
                   "compiled-in #file literal from somebody else's binary.",
    "session-link": "A link to an assistant session or an attribution trailer for one. "
                    "Commits and files carry no session links.",
    "private-term": "An identifier or string listed in the local, git-ignored "
                    "Tools/audit/private-terms.txt, harvested from the private apps being "
                    "audited. Reduce to your own fixture and rename.",
    "tracked-private-file": "A file that must stay git-ignored is tracked "
                            "(the private terms list or the app list).",
}

PLACEHOLDER_USERS = {"you", "me", "example", "Shared", "runner"}
PLACEHOLDER_APPS = {"Name", "Some", "Example", "App", "YourApp"}
PLACEHOLDER_EMAIL_DOMAINS = ("example.com", "example.org", "example.net")
PLACEHOLDER_EMAIL_SUFFIXES = (".invalid", ".example", ".test", ".localhost")

FILE_EXTENSIONS = {"png", "jpg", "jpeg", "gif", "pdf", "svg", "tiff", "icns", "swift", "json", "plist", "txt", "md"}

HOME = re.compile(r"/Users/([A-Za-z0-9][A-Za-z0-9._-]*)(?=[/\s\"'`),:;\]>]|$)")
APP = re.compile(r"/Applications/((?:[^/\n\"'`<>|*$%(){}\[\]]+/)?)([^/\n\"'`<>|*$%(){}\[\]]+?)\.app\b")
EMAIL = re.compile(r"(?<![A-Za-z0-9._%+/-])([A-Za-z0-9._%+-]+)@([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,})\b")
CREDENTIALS = [re.compile(p) for p in (
    r"-{5}BEGIN [A-Z0-9 ]+-{5}",
    r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{30,}",
    r"\bgithub_pat_[A-Za-z0-9_]{20,}",
    r"\bsk-[A-Za-z0-9_-]{20,}",
    r"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b",
    r"\bxox[baprs]-[A-Za-z0-9-]{10,}",
    r"\bAIza[0-9A-Za-z_-]{30,}",
    r"\bhf_[A-Za-z0-9]{30,}",
    r"\bBearer [A-Za-z0-9._-]{20,}",
)]
ASSIGNED_SECRET = re.compile(
    r"(?i)(?:password|passwd|secret|api[_-]?key|access[_-]?token|auth[_-]?token|client[_-]?secret)"
    r"\w{0,8}\s{0,2}[:=]\s{0,2}[\"']([^\"'\s]{8,})[\"']")
DEVICE_IDS = [re.compile(p) for p in (
    r"(?<![0-9A-Fa-f-])([0-9A-F]{8}-[0-9A-F]{16})(?![0-9A-Fa-f-])",
    r"(?i)\budid\b\W{0,8}([0-9a-f]{40})\b",
    r"(?i)\bserial(?:[ _-]?number)?\b[\"']?\s{0,2}[:=]\s{0,2}[\"']?([A-Z0-9]{10,12})\b",
)]
SOURCE_EXT = r"(?:swift|mm|m)"
SOURCE_PATHS = [re.compile(p) for p in (
    r"\"([^\"/\s]+)/([^\"\n]*?\." + SOURCE_EXT + r")\\?\"\s*[,:]\s*(?:line:\s*)?\d+",
    r"\"([^\"/\s]+)/([^\"\n:]*?\." + SOURCE_EXT + r")[:#]\d+",
)]
SESSION = re.compile(
    r"claude\.ai/(?:code/)?session_[0-9A-Za-z]+|claude\.ai/(?:chat|share)/[0-9A-Za-z-]+"
    r"|chatgpt\.com/(?:c|share)/[0-9A-Za-z-]+|^\s*Claude-Session:\s*\S+")
TOKEN = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")


class UsageError(Exception):
    pass


def git(repo, *arguments):
    result = subprocess.run(["git", "-C", repo, "-c", "core.quotepath=off", *arguments],
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if result.returncode != 0:
        raise UsageError("git %s: %s" % (" ".join(arguments), result.stderr.decode("utf-8", "replace").strip()))
    return result.stdout


def redact(text):
    """The first three characters and the length, never the text."""
    shown = 3 if len(text) > 5 else 1
    return "%s…[%d]" % (text[:shown], len(text))


class Finding:
    __slots__ = ("path", "line", "rule", "match", "excerpt")

    def __init__(self, path, line, rule, match, excerpt):
        self.path, self.line, self.rule, self.match, self.excerpt = path, line, rule, match, excerpt

    def render(self):
        return "%s:%d: %s: %s" % (self.path, self.line, self.rule, self.excerpt)


class Allowlist:
    def __init__(self, path):
        self.entries = []  # [rule, glob, regex, reason, uses, line number]
        self.path = path
        if path is None or not os.path.isfile(path):
            return
        with open(path, encoding="utf-8") as handle:
            for number, raw in enumerate(handle, 1):
                line = raw.rstrip("\n")
                if not line.strip() or line.lstrip().startswith("#"):
                    continue
                fields = line.split("\t")
                if len(fields) != 4 or not all(field.strip() for field in fields):
                    raise UsageError("%s:%d: want rule-id<TAB>path-glob<TAB>regex<TAB>reason" % (path, number))
                rule, glob, pattern, reason = (field.strip() for field in fields)
                if rule not in RULES:
                    raise UsageError("%s:%d: unknown rule '%s'" % (path, number, rule))
                try:
                    compiled = re.compile(pattern)
                except re.error as error:
                    raise UsageError("%s:%d: bad regex: %s" % (path, number, error))
                self.entries.append([rule, glob, compiled, reason, 0, number])

    def allows(self, finding):
        for entry in self.entries:
            if entry[0] == finding.rule and fnmatch.fnmatchcase(finding.path, entry[1]) \
                    and entry[2].fullmatch(finding.match):
                entry[4] += 1
                return True
        return False

    def unused(self):
        return [entry for entry in self.entries if entry[4] == 0]


class Terms:
    """The local denylist. A literal that is one identifier is matched as a
    whole identifier (leading underscores ignored, so an ivar `_name`
    matches `name`); any other literal is matched as a substring; `re:`
    lines are regular expressions."""

    def __init__(self, path):
        self.present = path is not None and os.path.isfile(path)
        self.identifiers = set()
        self.phrases = {}  # longest identifier of the phrase -> [phrase]
        self.loose = []    # phrases with no identifier in them
        self.patterns = []
        self.count = 0
        self.skipped = 0
        if not self.present:
            return
        with open(path, encoding="utf-8", errors="replace") as handle:
            for number, raw in enumerate(handle, 1):
                term = raw.rstrip("\n").strip()
                if not term or term.startswith("#"):
                    continue
                if term.startswith("re:"):
                    try:
                        self.patterns.append(re.compile(term[3:]))
                    except re.error as error:
                        raise UsageError("%s:%d: bad regex: %s" % (path, number, error))
                    self.count += 1
                    continue
                if len(term) < 4:  # too short to mean anything as a denylist entry
                    self.skipped += 1
                    continue
                self.count += 1
                if TOKEN.fullmatch(term):
                    self.identifiers.add(term.lstrip("_") or term)
                    continue
                tokens = TOKEN.findall(term)
                if tokens:  # indexed by its longest identifier, the rarest one in prose
                    self.phrases.setdefault(max(tokens, key=len), []).append(term)
                else:
                    self.loose.append(term)

    def matches(self, line):
        found = []
        if self.identifiers or self.phrases:
            seen = set()
            for token in TOKEN.findall(line):
                if token in seen:
                    continue
                seen.add(token)
                bare = token.lstrip("_") or token
                if bare in self.identifiers:
                    found.append(bare)
                for phrase in self.phrases.get(token, ()):
                    if phrase in line:
                        found.append(phrase)
        for phrase in self.loose:
            if phrase in line:
                found.append(phrase)
        for pattern in self.patterns:
            for match in pattern.finditer(line):
                if match.group(0):
                    found.append(match.group(0))
        return found


def allowed_source_roots(repo, tracked):
    """First components a quoted source path may have: every directory name
    in the tracked tree, every fixture module name, and every tracked Swift
    or Objective-C file's stem (a file compiled alone is its own module)."""
    roots = {"main", ".", ".."}
    for path in tracked:
        parts = path.split("/")
        roots.update(parts[:-1])
        stem, extension = os.path.splitext(parts[-1])
        if extension in (".swift", ".m", ".mm"):
            roots.add(stem)
    build = os.path.join(repo, "Fixtures", "Sample", "build.sh")
    if os.path.isfile(build):
        with open(build, encoding="utf-8", errors="replace") as handle:
            roots.update(re.findall(r"-module-name[ =]+[\"']?([A-Za-z_][A-Za-z0-9_]*)", handle.read()))
    return roots


def source_basenames(tracked):
    return {os.path.basename(path) for path in tracked if path.endswith((".swift", ".m", ".mm"))}


class Checker:
    def __init__(self, terms, source_roots, rules, basenames=frozenset()):
        self.terms, self.source_roots, self.rules, self.basenames = terms, source_roots, rules, basenames

    def own_source(self, root, rest):
        """A module named after a tracked file it was built from:
        "Act2/act2.swift", or "S3O/s3.swift" for s3.swift built at -O."""
        if root in self.source_roots:
            return True
        name = os.path.basename(rest)
        return name in self.basenames and root.lower().startswith(os.path.splitext(name)[0].lower())

    def check(self, path, number, line):
        rules = self.rules
        out = []

        def add(rule, match, excerpt):
            out.append(Finding(path, number, rule, match, excerpt))

        if "home-path" in rules and "/Users/" in line:
            for match in HOME.finditer(line):
                name = match.group(1)
                if name not in PLACEHOLDER_USERS:
                    add("home-path", match.group(0), "/Users/" + redact(name))
        if "app-path" in rules and "/Applications/" in line:
            for match in APP.finditer(line):
                before, folder, name = line[:match.start()], match.group(1), match.group(2)
                if before.endswith("/System") or before.endswith("/Developer"):
                    continue  # a system app, or an app inside Xcode
                if folder == "" and re.fullmatch(r"Xcode(?:[-_ ][A-Za-z0-9._-]+)?", name):
                    continue
                if folder == "Utilities/" or (folder == "" and name in PLACEHOLDER_APPS):
                    continue
                add("app-path", match.group(0), "/Applications/%s%s.app" % (folder, redact(name)))
        if "email" in rules and "@" in line:
            for match in EMAIL.finditer(line):
                domain = match.group(2).lower()
                if domain in PLACEHOLDER_EMAIL_DOMAINS or domain.endswith(PLACEHOLDER_EMAIL_SUFFIXES) \
                        or domain.endswith(tuple("." + d for d in PLACEHOLDER_EMAIL_DOMAINS)):
                    continue
                if match.group(1) == "git":  # git@host:owner/repo, a clone URL
                    continue
                if domain.rsplit(".", 1)[-1] in FILE_EXTENSIONS:  # icon@2x.png
                    continue
                add("email", match.group(0), "%s@%s" % (redact(match.group(1)), redact(match.group(2))))
        if "credential" in rules:
            for pattern in CREDENTIALS:
                for match in pattern.finditer(line):
                    add("credential", match.group(0), redact(match.group(0)))
            for match in ASSIGNED_SECRET.finditer(line):
                add("credential", match.group(1), "assigned " + redact(match.group(1)))
        if "device-id" in rules:
            for pattern in DEVICE_IDS:
                for match in pattern.finditer(line):
                    add("device-id", match.group(1), redact(match.group(1)))
        if "source-path" in rules and "\"" in line:
            taken = set()
            for pattern in SOURCE_PATHS:
                for match in pattern.finditer(line):
                    root = match.group(1)
                    if match.start() in taken or not re.match(r"[A-Za-z0-9_]", root) \
                            or self.own_source(root, match.group(2)):
                        continue
                    taken.add(match.start())
                    add("source-path", "%s/%s" % (root, match.group(2)),
                        "\"%s/%s\" with a line number" % (redact(root), redact(match.group(2))))
        if "session-link" in rules and ("claude" in line or "chatgpt" in line or "Claude-Session" in line):
            for match in SESSION.finditer(line):
                add("session-link", match.group(0).strip(), redact(match.group(0).strip()))
        if "private-term" in rules and self.terms.count:
            for term in self.terms.matches(line):
                add("private-term", term, redact(term))
        return out


def tracked_files(repo):
    return [p for p in git(repo, "ls-files", "-z").decode("utf-8", "surrogateescape").split("\0") if p]


def tree_lines(repo, tracked, notes):
    """(path, line number, text) for every line of every tracked text file,
    read from the working tree."""
    binary = missing = 0
    for path in tracked:
        full = os.path.join(repo, path)
        if os.path.islink(full) or not os.path.isfile(full):
            missing += 1
            continue
        with open(full, "rb") as handle:
            data = handle.read()
        if b"\0" in data[:8192]:
            binary += 1
            continue
        for number, line in enumerate(data.decode("utf-8", "replace").split("\n"), 1):
            yield path, number, line
    if binary:
        notes.append("%d binary file(s) not read" % binary)
    if missing:
        notes.append("%d tracked path(s) are links or absent from the working tree, not read" % missing)


HUNK = re.compile(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@")


def diff_lines(repo, arguments):
    """(path, line number, text) for every added line of a diff."""
    text = git(repo, "diff", "-U0", "--no-color", "--no-ext-diff", "--no-renames", "--text", *arguments)
    path, number = None, 0
    for line in text.decode("utf-8", "replace").split("\n"):
        if line.startswith("+++ "):
            target = line[4:].rstrip("\t")
            path = None if target == "/dev/null" else target[2:] if target[:2] == "b/" else target
        elif line.startswith("@@"):
            match = HUNK.match(line)
            if match:
                number = int(match.group(1))
        elif line.startswith("+") and path is not None and not line.startswith("+++"):
            yield path, number, line[1:]
            number += 1


def message_lines(repo, base):
    """(commit, line number, text) for every commit message line in base..HEAD."""
    log = git(repo, "log", "--format=%x01%h%x02%B", "%s..HEAD" % base).decode("utf-8", "replace")
    for record in log.split("\x01")[1:]:
        commit, _, body = record.partition("\x02")
        for number, line in enumerate(body.split("\n"), 1):
            yield "commit %s message" % commit, number, line


def main(argv):
    parser = argparse.ArgumentParser(description="Privacy guard for tracked files.", add_help=True)
    parser.add_argument("--repo", default=None, help="repository (default: the one holding the current directory)")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--diff", metavar="BASE", help="check only lines added in BASE...HEAD")
    mode.add_argument("--staged", action="store_true", help="check only lines staged for commit")
    parser.add_argument("--messages", action="store_true",
                        help="with --diff, also check the commit messages of BASE..HEAD")
    parser.add_argument("--terms", default=None, help="private terms file (default %s)" % TERMS_DEFAULT)
    parser.add_argument("--require-terms", action="store_true", help="fail (exit 2) when the terms file is absent")
    parser.add_argument("--allow", default=None, help="allowlist (default %s)" % ALLOW_DEFAULT)
    parser.add_argument("--no-allow", action="store_true", help="ignore the allowlist")
    parser.add_argument("--rules", default=None, help="comma-separated rule ids to run (default all)")
    parser.add_argument("--explain", action="store_true", help="print each rule and exit")
    try:
        options = parser.parse_args(argv)
    except SystemExit as stop:
        return 0 if stop.code == 0 else 2

    if options.explain:
        for rule, text in RULES.items():
            print("%s\n    %s" % (rule, text))
        return 0
    rules = set(RULES)
    if options.rules:
        rules = {rule.strip() for rule in options.rules.split(",") if rule.strip()}
        unknown = rules - set(RULES)
        if unknown:
            raise UsageError("unknown rule(s): %s" % ", ".join(sorted(unknown)))
    if options.messages and not options.diff:
        raise UsageError("--messages needs --diff BASE")

    repo = options.repo or os.getcwd()
    repo = git(repo, "rev-parse", "--show-toplevel").decode().strip()
    tracked = tracked_files(repo)
    terms_path = options.terms or os.path.join(repo, TERMS_DEFAULT)
    terms = Terms(terms_path)
    allow = Allowlist(None if options.no_allow else options.allow or os.path.join(repo, ALLOW_DEFAULT))
    notes = []
    if not terms.present:
        if options.require_terms:
            raise UsageError("private-terms list absent (%s) and --require-terms was given" % terms_path)
        notes.append("private-terms list absent: app identifier rule not applied")
    elif terms.count == 0:
        if options.require_terms:
            raise UsageError("private-terms list is empty (%s) and --require-terms was given" % terms_path)
        notes.append("private-terms list is empty: app identifier rule not applied")
    else:
        notes.append("private-terms list: %d term(s)%s" % (
            terms.count, ", %d shorter than 4 characters skipped" % terms.skipped if terms.skipped else ""))

    checker = Checker(terms, allowed_source_roots(repo, tracked), rules, source_basenames(tracked))
    if options.diff:
        label = "lines added in %s...HEAD" % options.diff
        lines = diff_lines(repo, ["%s...HEAD" % options.diff])
    elif options.staged:
        label = "staged lines"
        lines = diff_lines(repo, ["--cached"])
    else:
        label = "full tree"
        lines = tree_lines(repo, tracked, notes)

    findings, allowed, checked = [], 0, 0
    if "tracked-private-file" in rules:
        for path in NEVER_TRACKED:
            if path in tracked:
                findings.append(Finding(path, 1, "tracked-private-file", path, "tracked, must be git-ignored"))

    # The allowlist is the record of accepted hits and quotes them: it is
    # not checked against itself.
    own = os.path.relpath(allow.path, repo) if allow.path else None

    def consume(stream):
        nonlocal allowed, checked
        for path, number, line in stream:
            if path == own:
                continue
            checked += 1
            if len(line) > 20000:  # generated data, not prose: keep the regexes bounded
                line = line[:20000]
            for finding in checker.check(path, number, line):
                if allow.allows(finding):
                    allowed += 1
                else:
                    findings.append(finding)

    consume(lines)
    if options.messages:
        consume(message_lines(repo, options.diff))
        label += " and commit messages"

    for finding in findings:
        print(finding.render())
    for note in notes:
        print("privacy-check: note: %s" % note)
    if not options.diff and not options.staged:
        for entry in allow.unused():
            print("privacy-check: warning: unused allowlist entry %s:%d (%s, %s)"
                  % (os.path.relpath(allow.path, repo), entry[5], entry[0], entry[1]))
    counts = {}
    for finding in findings:
        counts[finding.rule] = counts.get(finding.rule, 0) + 1
    detail = ", ".join("%s %d" % (rule, counts[rule]) for rule in RULES if rule in counts)
    print("privacy-check: %d finding(s) in %d file(s), %d allowed, %d line(s) checked (%s)%s"
          % (len(findings), len({finding.path for finding in findings}), allowed, checked, label,
             ": " + detail if detail else ""))
    return 1 if findings else 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except UsageError as error:
        print("privacy-check: error: %s" % error, file=sys.stderr)
        sys.exit(2)
    except BrokenPipeError:
        sys.exit(2)
    except Exception as error:  # an internal error is never a clean result
        print("privacy-check: internal error: %s: %s" % (type(error).__name__, error), file=sys.stderr)
        sys.exit(2)
