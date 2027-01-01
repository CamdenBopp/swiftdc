#!/usr/bin/env python3
"""Builds the local denylist Tools/audit/private-terms.txt for privacy-check.py.

    python3 -I Tools/audit/harvest-private-terms.py                      apps in Tools/audit/apps.conf
    python3 -I Tools/audit/harvest-private-terms.py --builds /path/to/audit/builds
    python3 -I Tools/audit/harvest-private-terms.py --app /Applications/Some.app

The output names private apps' identifiers: it is git-ignored and must stay
out of the repository. privacy-check.py fails if it is ever tracked.

Where the binaries come from, for each `Name|/path/Project.xcodeproj|Scheme`
line of apps.conf:
  - `--builds DIR`: the products of Tools/audit/build-apps.sh
    (DIR/Name-Debug and DIR/Name-Release: the executable and any
    *.debug.dylib inside the .app);
  - otherwise /Applications/Name.app, when it is installed.
The second field may also be an .app bundle or a Mach-O file, and `--app`
and `--binary Name=/path` add apps that are not in the conf.

For each binary, one app at a time, through system tools that stream (the
binary is never read into this process):
  - Objective-C class names (`otool -s __TEXT __objc_classname`), Swift
    classes among them demangled;
  - selectors (`__objc_methname`) that carry one of the app's class prefixes
    or its module name, or have two or more keywords;
  - Swift type names of the app's own module, from `nm` through
    `xcrun swift-demangle`, field and case names (`__swift5_reflstr`) and
    Objective-C ivar names (`_name` in `__objc_methname`);
  - C string literals of 12 or more characters (`strings -a`).
Then everything a public tree would also hold is dropped: Apple prefixes,
dictionary words, generic names, names in this repository's fixture sources
and generated SDK tables, every selector and string that an unrelated
reference binary also holds (`--reference`, by default a few system apps:
what two unrelated programs share is SDK or runtime text), and anything in
`--exclude-file`.

The module name itself is not a term (app names are allowed); a qualified
use `Module.Name` is, as a regex.
"""
import argparse
import os
import re
import subprocess
import sys

APPLE_PREFIXES = ("NS", "UI", "CF", "CG", "CA", "AV", "WK", "SK", "_", "objc_", "swift_",
                  "CI", "CL", "CK", "CT", "CV", "MK", "MT", "PH", "UN", "SF", "AX", "NW", "OS_",
                  "os_", "dispatch_", "xpc_", "kSec", "kCF", "kCG", "kCT", "kCV", "kAX", "$s", "$S",
                  "com.apple.", "T@\"", "v16@", "@16@", "@24@", "v24@", "B16@", "B24@", "q16@", "d16@")
GENERIC = {
    "AppDelegate", "SceneDelegate", "ViewController", "ContentView", "MainView", "RootView",
    "WindowController", "DocumentController", "Document", "Coordinator", "ViewModel",
    "PreviewProvider", "Previews", "CodingKeys", "Configuration", "Constants", "Settings",
    "SettingsView", "DetailView", "ListView", "RowView", "Controller", "Manager", "Delegate",
    "rawValue", "hashValue", "description", "debugDescription", "allCases", "wrappedValue",
    "projectedValue", "viewDidLoad", "awakeFromNib", "init(coder:) has not been implemented",
}
BOILERPLATE_STRING = re.compile(
    r"^(?:[vB@cCsSiIlLqQfd#:*^?{}\[\]0-9\"<>_=]+|[\^{(\[]+\??[A-Za-z_][A-Za-z0-9_]*[=}\]].*|[0-9a-fA-F-]+|[A-Za-z]:\\|%[-0-9.@a-zA-Z ]+)$")
IDENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
CLASS_PREFIX = re.compile(r"^([A-Z]{2,4})[A-Z][a-z]")
DEMANGLED_TYPE = re.compile(
    r"^(?:nominal type descriptor|protocol descriptor|type metadata|full type metadata|"
    r"type metadata accessor|class metadata base offset|reflection metadata field descriptor) for (.+)$")
SYSTEM_MODULES = {
    "Swift", "Foundation", "SwiftUI", "Combine", "UIKit", "AppKit", "CoreData", "Observation",
    "_Concurrency", "_StringProcessing", "Dispatch", "ObjectiveC", "CoreGraphics", "CoreFoundation",
    "SwiftData", "os", "Darwin", "XCTest", "Testing", "__C", "Synchronization", "Distributed",
    "RegexBuilder", "WidgetKit", "AppIntents", "StoreKit", "CloudKit", "MapKit", "WebKit",
}


def log(text):
    print("harvest: " + text, file=sys.stderr)


def stream(command, stdin=None):
    """Lines of a command's output, one at a time. A tool that is missing or
    fails yields what it printed and is reported, never silently empty."""
    try:
        process = subprocess.Popen(command, stdin=stdin, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError as error:
        log("cannot run %s: %s" % (command[0], error))
        return
    for raw in process.stdout:
        yield raw.decode("utf-8", "replace").rstrip("\n")
    process.stdout.close()
    if process.wait() != 0:
        log("%s exited %d" % (" ".join(command[:3]), process.returncode))


def architecture(binary):
    result = subprocess.run(["lipo", "-archs", binary], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    found = result.stdout.decode().split()
    for wanted in ("arm64", "arm64e"):
        if wanted in found:
            return wanted
    return found[0] if found else None


def section_strings(binary, arch, section):
    """The C strings of a __TEXT section, as `otool -v` prints them."""
    command = ["otool"] + (["-arch", arch] if arch else []) + ["-v", "-s", "__TEXT", section, binary]
    for line in stream(command):
        match = re.match(r"^[0-9a-fA-F]{8,16}\s+(.*)$", line)
        if match and match.group(1):
            yield match.group(1)


def demangle(lines):
    """Feeds names through one `xcrun swift-demangle` process."""
    try:
        process = subprocess.Popen(["xcrun", "swift-demangle"], stdin=subprocess.PIPE,
                                   stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError as error:
        log("cannot run swift-demangle: %s" % error)
        return []
    out, _ = process.communicate(("\n".join(lines) + "\n").encode("utf-8", "replace"))
    return out.decode("utf-8", "replace").split("\n")


class Filter:
    def __init__(self, repo, exclude_files, use_dictionary=True):
        self.words = set()
        if use_dictionary and os.path.isfile("/usr/share/dict/words"):
            with open("/usr/share/dict/words", encoding="utf-8", errors="replace") as handle:
                self.words = {line.strip().lower() for line in handle}
        self.own_identifiers, self.own_strings = set(), set()
        fixtures = os.path.join(repo, "Fixtures", "Sample") if repo else None
        if fixtures and os.path.isdir(fixtures):
            for root, _, names in os.walk(fixtures):
                for name in names:
                    if name.endswith((".swift", ".m", ".mm", ".c", ".h", ".cpp", ".sh", ".py")):
                        self.learn(os.path.join(root, name))
        core = os.path.join(repo, "Sources", "SwiftDecompilerCore") if repo else None
        if core and os.path.isdir(core):
            for name in os.listdir(core):
                if name.startswith("SDK") and name.endswith(".swift"):
                    self.learn(os.path.join(core, name))
        self.excluded = set()
        self.public = set()
        for path in exclude_files:
            with open(path, encoding="utf-8", errors="replace") as handle:
                self.excluded.update(line.strip() for line in handle if line.strip() and not line.startswith("#"))

    def learn_reference(self, binary, min_string):
        """Selectors and strings of an unrelated binary: what two unrelated
        programs share is SDK or runtime text, not either one's own."""
        arch = architecture(binary)
        before = len(self.public)
        self.public.update(section_strings(binary, arch, "__objc_methname"))
        command = ["strings", "-a"] + (["-arch", arch] if arch else []) + ["-n", str(min_string), binary]
        self.public.update(text.strip() for text in stream(command))
        return len(self.public) - before

    def learn(self, path):
        with open(path, encoding="utf-8", errors="replace") as handle:
            for line in handle:
                self.own_identifiers.update(IDENT.findall(line))
                self.own_strings.update(re.findall(r"\"((?:[^\"\\]|\\.)*)\"", line))

    def keeps(self, term):
        if len(term) < 4 or len(term) > 200 or term in GENERIC or term in self.excluded:
            return False
        if term.startswith(APPLE_PREFIXES) or term.lower() in self.words:
            return False
        if term in self.own_identifiers or term in self.own_strings or term in self.public:
            return False
        if term.endswith(":") and term.count(":") > 0:  # a selector the fixtures also send
            parts = [part for part in term.split(":") if part]
            if parts and all(part in self.own_identifiers for part in parts):
                return False
        return True

    def keeps_string(self, text):
        return self.keeps(text) and not BOILERPLATE_STRING.match(text) and any(c.isalpha() for c in text)


def harvest(name, binary, keep, options):
    """The kept terms of one binary, by kind."""
    arch = architecture(binary)
    module = re.sub(r"[^A-Za-z0-9_]", "_", name)
    modules = {module} | set(options.module)
    kinds = {"class": set(), "selector": set(), "type": set(), "field": set(), "string": set()}
    other_modules = set()

    classes, mangled = [], []
    for text in section_strings(binary, arch, "__objc_classname"):
        (mangled if text.startswith(("_Tt", "$s", "_$s")) else classes).append(text)
    prefixes = {}
    for text in classes:
        match = CLASS_PREFIX.match(text)
        if match and not text.startswith(APPLE_PREFIXES):
            prefixes[match.group(1)] = prefixes.get(match.group(1), 0) + 1
    prefixes = sorted(prefix for prefix, count in prefixes.items() if count >= 3)
    kinds["class"].update(text for text in classes if keep.keeps(text))

    def take_type(path):
        parts = [part for part in re.split(r"\.", path.split(" ")[0].split("<")[0]) if part]
        if len(parts) < 2:
            return
        if parts[0] in modules:
            kinds["type"].update(part for part in parts[1:] if IDENT.fullmatch(part) and keep.keeps(part))
        elif parts[0] not in SYSTEM_MODULES and IDENT.fullmatch(parts[0]):
            other_modules.add(parts[0])

    for line in demangle(mangled):
        if line and not line.startswith(("_Tt", "$s", "_$s")):
            take_type(line)

    nm = subprocess.Popen(["nm"] + (["-arch", arch] if arch else []) + [binary],
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    for line in stream(["xcrun", "swift-demangle"], stdin=nm.stdout):
        match = DEMANGLED_TYPE.match(line.split(" ", 2)[-1] if re.match(r"^[0-9a-f ]{16} \S ", line) else line)
        if match:
            take_type(match.group(1))
    nm.stdout.close()
    nm.wait()

    # Selectors, class names and type encodings are C strings too: `strings`
    # must not bring back as a literal what the rules above turned down.
    not_literals = set(classes) | set(mangled)
    not_literals.update(section_strings(binary, arch, "__objc_methtype"))
    lowered = [prefix.lower() + "_" for prefix in prefixes]
    for text in section_strings(binary, arch, "__objc_methname"):
        not_literals.add(text)
        # An ivar is named in the same section: `_name`, one identifier.
        if re.fullmatch(r"_[a-z][A-Za-z0-9]*", text) and len(text) - 1 >= options.min_field \
                and text not in keep.public and keep.keeps(text[1:]):
            kinds["field"].add(text[1:])
            continue
        own = text.startswith(tuple(lowered)) or any(re.search(prefix + r"[A-Z][a-z]", text) for prefix in prefixes) \
            or module in text
        if (own or (text.count(":") >= 2 and len(text) >= options.min_selector)) and keep.keeps(text):
            kinds["selector"].add(text)

    for text in section_strings(binary, arch, "__swift5_reflstr"):
        if len(text) >= options.min_field and IDENT.fullmatch(text) and keep.keeps(text):
            kinds["field"].add(text)

    strings = ["strings", "-a"] + (["-arch", arch] if arch else []) + ["-n", str(options.min_string), binary]
    for text in stream(strings):
        text = text.strip()
        if text not in not_literals and keep.keeps_string(text):
            kinds["string"].add(text)
    return kinds, prefixes, sorted(other_modules), module


def binaries_for(name, second, options):
    found = []
    if second and os.path.isfile(second) and not second.endswith((".xcodeproj", ".pbxproj")):
        return [second]
    bundles = [second] if second and second.endswith(".app") else []
    if options.builds:
        for config in ("Debug", "Release"):
            products = os.path.join(options.builds, "%s-%s" % (name, config), "Build", "Products")
            for root, directories, _ in os.walk(products):
                for directory in list(directories):
                    if directory.endswith(".app"):
                        bundles.append(os.path.join(root, directory))
                        directories.remove(directory)
    if not bundles and os.path.isdir("/Applications/%s.app" % name):
        bundles.append("/Applications/%s.app" % name)
    for bundle in bundles:
        stem = os.path.basename(bundle)[:-4]
        for folder in (os.path.join(bundle, "Contents", "MacOS"), bundle):
            for candidate in (os.path.join(folder, stem), os.path.join(folder, name),
                              os.path.join(folder, stem + ".debug.dylib")):
                if os.path.isfile(candidate) and candidate not in found:
                    found.append(candidate)
    return found


def as_line(term):
    """A terms-file line for a literal: escaped into a regex when the literal
    would read as a comment or a regex."""
    return "re:" + re.escape(term) if term.startswith(("#", "re:")) or term != term.strip() else term


def main(argv):
    here = os.path.dirname(os.path.abspath(__file__))
    default_repo = os.path.dirname(os.path.dirname(here))  # Tools/audit/ -> repository
    parser = argparse.ArgumentParser(description="Harvest private app identifiers into a local denylist.")
    parser.add_argument("--repo", default=default_repo)
    parser.add_argument("--conf", default=None, help="default <repo>/Tools/audit/apps.conf")
    parser.add_argument("--builds", default=None, help="output directory of Tools/audit/build-apps.sh")
    parser.add_argument("--app", action="append", default=[], help="an .app bundle (repeatable)")
    parser.add_argument("--binary", action="append", default=[], metavar="NAME=PATH", help="a Mach-O (repeatable)")
    parser.add_argument("--module", action="append", default=[], help="another module that is the app's own")
    parser.add_argument("--exclude-file", action="append", default=[],
                        help="terms to drop, one per line (open-source library names, say)")
    parser.add_argument("--reference", action="append", default=None, metavar="BINARY",
                        help="an unrelated Mach-O whose selectors and strings are dropped as SDK text "
                             "(repeatable; default: a few system apps)")
    parser.add_argument("--output", default=None, help="default <repo>/Tools/audit/private-terms.txt")
    parser.add_argument("--min-string", type=int, default=12)
    parser.add_argument("--min-selector", type=int, default=20)
    parser.add_argument("--min-field", type=int, default=8,
                        help="shortest field or ivar name kept (default 8: shorter ones are generic)")
    options = parser.parse_args(argv)

    conf = options.conf or os.path.join(options.repo, "Tools", "audit", "apps.conf")
    output = options.output or os.path.join(options.repo, "Tools", "audit", "private-terms.txt")
    apps = []
    if os.path.isfile(conf):
        with open(conf, encoding="utf-8") as handle:
            for line in handle:
                line = line.strip()
                if line and not line.startswith("#"):
                    fields = line.split("|")
                    apps.append((fields[0], fields[1] if len(fields) > 1 else None))
    elif options.conf:
        log("no such conf: %s" % conf)
        return 2
    for bundle in options.app:
        apps.append((os.path.basename(bundle.rstrip("/"))[:-4], bundle.rstrip("/")))
    for pair in options.binary:
        name, _, path = pair.partition("=")
        apps.append((name, path))
    if not apps:
        log("no apps: %s is absent or empty, and no --app or --binary was given" % conf)
        return 2

    keep = Filter(options.repo, options.exclude_file)
    references = options.reference
    if references is None:
        references = ["/System/Applications/%s.app/Contents/MacOS/%s" % (app, app)
                      for app in ("TextEdit", "Calculator", "Preview", "Notes", "Mail", "Maps", "Reminders")]
    targets = {os.path.realpath(path) for name, second in apps for path in binaries_for(name, second, options)}
    for reference in references:
        if os.path.isfile(reference) and os.path.realpath(reference) not in targets:
            log("reference %s: %d selector(s) and string(s)" % (reference, keep.learn_reference(reference, options.min_string)))
    if references and not keep.public:
        log("no reference binary was readable: SDK selectors and runtime strings are NOT filtered out")
    written, unread = set(), []
    temporary = output + ".tmp"
    with open(temporary, "w", encoding="utf-8") as out:
        out.write("# Private app identifiers for Tools/privacy-check.py. Git-ignored: never commit this file.\n"
                  "# Built by Tools/audit/harvest-private-terms.py. One literal or re:<regex> per line.\n")
        for name, second in apps:  # one app at a time
            binaries = binaries_for(name, second, options)
            if not binaries:
                unread.append(name)
                log("%s: no binary found (build it with build-apps.sh and pass --builds, or --binary)" % name)
                out.write("# app: %s: NO BINARY FOUND, nothing harvested\n" % name)
                continue
            for binary in binaries:
                kinds, prefixes, others, module = harvest(name, binary, keep, options)
                total = sum(len(terms) for terms in kinds.values())
                log("%s: %s: %s" % (name, binary, ", ".join("%d %s" % (len(kinds[k]), k) for k in kinds)))
                out.write("# app: %s  binary: %s\n# module: %s  class prefixes: %s\n" %
                          (name, binary, module, " ".join(prefixes) or "none"))
                if others:
                    out.write("# other modules seen (not harvested; pass --module if one is the app's own): %s\n"
                              % " ".join(others))
                if total == 0:  # an empty harvest is a failed one until shown otherwise
                    unread.append(name)
                    log("%s: nothing harvested from %s: check the tools ran" % (name, binary))
                out.write("re:\\b%s\\.(?!app\\b|debug\\b|dylib\\b|xcodeproj\\b|dSYM\\b)[A-Za-z_]\\w*\n" % re.escape(module))
                for kind in kinds:
                    fresh = sorted(kinds[kind] - written)
                    written.update(fresh)
                    if fresh:
                        out.write("# %s %s (%d)\n" % (name, kind, len(fresh)))
                        out.writelines(as_line(term) + "\n" for term in fresh)
    os.replace(temporary, output)
    log("wrote %d term(s) to %s" % (len(written), output))
    if unread:
        log("INCOMPLETE: nothing harvested for: %s" % ", ".join(unread))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
