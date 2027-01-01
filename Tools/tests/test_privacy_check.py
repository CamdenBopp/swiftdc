#!/usr/bin/env python3
"""Tests for privacy-check.py and harvest-private-terms.py.

    python3 -I Tools/tests/test_privacy_check.py

Builds a temporary git repository with one planted violation of every rule
and a clean look-alike for each, and checks the full-tree, --diff, --staged
and --messages modes. Every planted string is assembled at run time, so
this file holds none of them and passes the guard itself (the last test
proves it).
"""
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))


def locate(name):
    for folder in (HERE, os.path.dirname(HERE), os.path.join(os.path.dirname(HERE), "audit")):
        if os.path.isfile(os.path.join(folder, name)):
            return os.path.join(folder, name)
    raise unittest.SkipTest("%s not found beside the tests" % name)


GUARD = locate("privacy-check.py")
HARVEST = locate("harvest-private-terms.py")

# Planted values, assembled so that this file does not contain them.
USERS = "/" + "Users/"
APPS = "/" + "Applications/"
HOME_NAME = "alic" + "eq"
APP_NAME = "Fuzzy " + "Feeds"
EMAIL = "pat.doe" + "@" + "mailhost.io"
GH_TOKEN = "gh" + "p_" + "A1b2C3d4E5" * 4
SK_TOKEN = "s" + "k-" + "Zx9" * 10
AWS_KEY = "AK" + "IA" + "ABCDEFGHIJKLMNOP"
PEM = "-" * 5 + "BEGIN RSA PRIVATE KEY" + "-" * 5
PASSWORD = "hunter2" + "hunter2"
UDID = "00008120" + "-" + "00112233AABBCCDD"
SERIAL = "C02XK" + "1ABCDE"
SOURCE_MODULE = "Readmark"
SOURCE_FILE = "MainSplit" + "ViewController.swift"
SESSION = "claude" + ".ai/code/session_" + "01AbCdEfGh"
TERM_CLASS = "RMK" + "ShelfCoordinator"
TERM_IVAR = "shelf" + "Inset"
TERM_SELECTOR = "rebuildShelf:" + "animated:"
TERM_REGEX_HIT = "Readmark" + ".ShelfModel"
SECRETS = [HOME_NAME, APP_NAME, EMAIL, GH_TOKEN, SK_TOKEN, AWS_KEY, PASSWORD, UDID, SERIAL,
           SOURCE_FILE, SESSION, TERM_CLASS, TERM_IVAR, TERM_SELECTOR, TERM_REGEX_HIT]

DIRTY = [  # (rule, line text); line N of dirty.md is entry N
    ("home-path", "ran `%s%s/src/tool --flag`" % (USERS, HOME_NAME)),
    ("app-path", "swiftdc disasm \"%s%s.app/Contents/MacOS/%s\"" % (APPS, APP_NAME, APP_NAME)),
    ("email", "contact %s for access" % EMAIL),
    ("credential", "export GH_TOKEN=%s" % GH_TOKEN),
    ("credential", "key = %s" % SK_TOKEN),
    ("credential", "aws %s" % AWS_KEY),
    ("credential", PEM),
    ("credential", "password = \"%s\"" % PASSWORD),
    ("device-id", "device %s attached" % UDID),
    ("device-id", "SerialNumber: %s" % SERIAL),
    ("source-path", "(\"Fatal error\", \"msg\", \"%s/%s\", 37, 0)" % (SOURCE_MODULE, SOURCE_FILE)),
    ("source-path", "assert at \"%s/%s:37\"" % (SOURCE_MODULE, SOURCE_FILE)),
    ("session-link", "see https://%s" % SESSION),
    ("home-path", "cd %s%s" % (USERS, HOME_NAME)),
]
CLEAN = [
    "cp %syou/src/Example /tmp" % USERS,
    "%sme/x %sexample/y %sShared/z %srunner/work/repo" % (USERS, USERS, USERS, USERS),
    "the %s<name>/ placeholder and %s$USER/ and /Users alone" % (USERS, USERS),
    "sudo xcode-select --switch %sXcode_27.1.app" % APPS,
    "%sXcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc" % APPS,
    "%sXcode.app/Contents/Developer/Applications/Simulator.app" % APPS,
    "/System%sStickies.app/Contents/MacOS/Stickies" % APPS,
    "%sUtilities/Terminal.app and find %s -type f" % (APPS, APPS),
    "mail probe@example.invalid or someone@example.com; clone git@github.com:owner/repo.git",
    "@objc @MainActor self@unchecked x@2x.png",
    "commit 3c1828051a9498adffd5fdbfe37cd64c9f92995d and sha " + "ab" * 32,
    "image UUID 6F1C2B3A-1111-2222-3333-444455556666, addresses 0x10017e040",
    "ask-the-analysis risk-sk-" + "a" * 8 + " and ghp_ alone and sk- alone and AKIA alone",
    "password: see the keychain; token = value; secret=\"short\"",
    # This repository has neither module, so the two paths are assembled.
    "(\"Fatal error\", \"boom\", \"Core/Thing.%s\", 12, 0) and \"FixMod/input.%s\", 3" % (("sw" + "ift",) * 2),
    "\"Act2/act2.swift\", 25 and \"S3O/s3.swift\", 31 and \"Sources/Core/Thing.swift:9\"",
    "Sources/Core/Thing.swift:12 and Unquoted/Other.swift:3 and \"NoLine/File.swift\"",
    "claude" + ".ai is a site; a session is a session_thing",
    "serial loop, the serial number of tests: 12 and SWIFTDC_SERIAL=1",
    "----- a rule ----- and BEGIN alone",
]


def run(arguments, cwd=None, check=True):
    result = subprocess.run(arguments, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if check and result.returncode != 0:
        raise AssertionError("%s failed: %s" % (arguments, result.stderr.decode()))
    return result


class Repo:
    def __init__(self):
        self.path = os.path.realpath(tempfile.mkdtemp(prefix="privacy-check-test."))
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.email", "test@example.com")
        self.git("config", "user.name", "Test")
        self.git("config", "commit.gpgsign", "false")

    def git(self, *arguments):
        return run(["git", "-C", self.path] + list(arguments)).stdout.decode()

    def write(self, relative, text, mode="w"):
        full = os.path.join(self.path, relative)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, mode) as handle:
            handle.write(text)

    def commit(self, message="change"):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", message)

    def guard(self, *arguments):
        result = run([sys.executable, "-I", GUARD, "--repo", self.path] + list(arguments), check=False)
        out = result.stdout.decode()
        findings = []
        for line in out.splitlines():
            match = re.match(r"^(.+?):(\d+): ([a-z-]+): (.*)$", line)
            if match and not line.startswith("privacy-check:"):
                findings.append((match.group(1), int(match.group(2)), match.group(3), match.group(4)))
        return result.returncode, findings, out, result.stderr.decode()

    def remove(self):
        shutil.rmtree(self.path, ignore_errors=True)


def base_repo():
    """Clean tracked look-alikes, and the layout the source-path rule reads."""
    repo = Repo()
    repo.write("Sources/Core/Thing.swift", "// a source file\n")
    repo.write("Fixtures/Sample/build.sh", "swiftc -module-name FixMod -O input.swift\n")
    repo.write("Fixtures/Sample/act2.swift", "// fixture\n")
    repo.write("Fixtures/Sample/s3.swift", "// fixture\n")
    repo.write("clean.md", "\n".join(CLEAN) + "\n")
    repo.write(".gitignore", "ignored/\nTools/audit/private-terms.txt\nTools/audit/apps.conf\n")
    repo.commit("base")
    return repo


class FullTree(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.repo = base_repo()
        cls.repo.write("docs/dirty.md", "\n".join(text for _, text in DIRTY) + "\n")
        cls.repo.write("blob.bin", b"\0\1\2 " + (USERS + HOME_NAME + "/x\n").encode(), mode="wb")
        cls.repo.commit("dirty")
        cls.repo.write("untracked.md", "%s%s/never-added\n" % (USERS, HOME_NAME))
        cls.repo.write("ignored/notes.md", "%s\n" % EMAIL)
        cls.code, cls.findings, cls.out, cls.err = cls.repo.guard()

    @classmethod
    def tearDownClass(cls):
        cls.repo.remove()

    def test_every_planted_line_fires_its_rule_and_nothing_else_does(self):
        expected = sorted(("docs/dirty.md", number, rule) for number, (rule, _) in enumerate(DIRTY, 1))
        self.assertEqual(sorted(finding[:3] for finding in self.findings), expected, self.out)
        self.assertEqual(self.code, 1)

    def test_each_rule_is_planted(self):
        planted = {rule for rule, _ in DIRTY}
        for rule in ("home-path", "app-path", "email", "credential", "device-id", "source-path", "session-link"):
            self.assertIn(rule, planted)

    def test_look_alikes_untracked_ignored_and_binary_files_pass(self):
        paths = {finding[0] for finding in self.findings}
        self.assertEqual(paths, {"docs/dirty.md"}, self.out)
        self.assertIn("1 binary file(s) not read", self.out)

    def test_excerpts_are_redacted(self):
        for secret in SECRETS[:11]:
            self.assertNotIn(secret, self.out + self.err)
        self.assertIn("docs/dirty.md:1: home-path: /Users/%s…[%d]" % (HOME_NAME[:3], len(HOME_NAME)), self.out)
        self.assertIn("app-path: /Applications/%s…[%d].app" % (APP_NAME[:3], len(APP_NAME)), self.out)
        for finding in self.findings:
            self.assertRegex(finding[3], r"…\[\d+\]")

    def test_absent_terms_list_is_said_and_can_be_required(self):
        self.assertIn("private-terms list absent: app identifier rule not applied", self.out)
        code, _, out, err = self.repo.guard("--require-terms")
        self.assertEqual(code, 2)
        self.assertIn("private-terms list absent", err)

    def test_rule_selection_and_usage_errors(self):
        code, findings, _, _ = self.repo.guard("--rules", "email")
        self.assertEqual((code, [finding[2] for finding in findings]), (1, ["email"]))
        self.assertEqual(self.repo.guard("--rules", "nonsense")[0], 2)
        self.assertEqual(self.repo.guard("--no-such-flag")[0], 2)
        self.assertEqual(self.repo.guard("--messages")[0], 2)
        self.assertEqual(self.repo.guard("--diff", "no-such-ref")[0], 2)
        outside = tempfile.mkdtemp(prefix="privacy-check-nogit.")
        try:
            result = run([sys.executable, "-I", GUARD, "--repo", outside], check=False)
            self.assertEqual(result.returncode, 2)
        finally:
            shutil.rmtree(outside)

    def test_explain_names_every_rule(self):
        result = run([sys.executable, "-I", GUARD, "--explain"])
        for rule in ("home-path", "app-path", "email", "credential", "device-id", "source-path",
                     "session-link", "private-term", "tracked-private-file"):
            self.assertIn(rule + "\n", result.stdout.decode())


class CleanTree(unittest.TestCase):
    def test_a_clean_tree_exits_zero(self):
        repo = base_repo()
        try:
            code, findings, out, _ = repo.guard()
            self.assertEqual((code, findings), (0, []), out)
            self.assertIn("0 finding(s)", out)
        finally:
            repo.remove()


class DiffModes(unittest.TestCase):
    def setUp(self):
        self.repo = base_repo()
        # An old violation, already in the base: diff modes must not report it.
        self.repo.write("docs/notes.md", "old %s%s/old\nkeep\n" % (USERS, HOME_NAME))
        self.repo.commit("old violation")
        self.repo.git("branch", "base")

    def tearDown(self):
        self.repo.remove()

    def test_diff_reports_only_added_lines_with_their_new_line_numbers(self):
        self.repo.write("docs/notes.md", "old %s%s/old\nkeep\nnew line, clean\nmail %s\n" % (USERS, HOME_NAME, EMAIL))
        self.repo.write("docs/dirty.md", "\n".join(text for _, text in DIRTY) + "\n")
        self.repo.write("more-clean.md", "\n".join(CLEAN) + "\n")
        self.repo.commit("new")
        code, findings, out, _ = self.repo.guard("--diff", "base")
        expected = sorted([("docs/dirty.md", number, rule) for number, (rule, _) in enumerate(DIRTY, 1)]
                          + [("docs/notes.md", 4, "email")])
        self.assertEqual(sorted(finding[:3] for finding in findings), expected, out)
        self.assertEqual(code, 1)
        for secret in SECRETS[:11]:
            self.assertNotIn(secret, out)
        # The full tree still sees the old one.
        full = self.repo.guard()[1]
        self.assertIn(("docs/notes.md", 1, "home-path"), [finding[:3] for finding in full])

    def test_diff_with_only_clean_additions_exits_zero(self):
        self.repo.write("more-clean.md", "\n".join(CLEAN) + "\n")
        self.repo.commit("clean")
        code, findings, out, _ = self.repo.guard("--diff", "base")
        self.assertEqual((code, findings), (0, []), out)

    def test_a_removed_violation_is_not_a_finding(self):
        self.repo.write("docs/notes.md", "keep\n")
        self.repo.commit("remove it")
        self.assertEqual(self.repo.guard("--diff", "base")[0], 0)

    def test_staged_reports_only_staged_additions(self):
        self.repo.write("docs/notes.md", "old %s%s/old\nkeep\n%s\n" % (USERS, HOME_NAME, PEM))
        self.repo.write("unstaged.md", "%s\n" % EMAIL)
        self.repo.git("add", "docs/notes.md")
        code, findings, out, _ = self.repo.guard("--staged")
        self.assertEqual([finding[:3] for finding in findings], [("docs/notes.md", 3, "credential")], out)
        self.assertEqual(code, 1)

    def test_messages_checks_commit_messages(self):
        self.repo.write("more-clean.md", "fine\n")
        self.repo.git("add", "-A")
        self.repo.git("commit", "-q", "-m", "Subject\n\nBody.\n\nClaude-Session: https://%s" % SESSION)
        self.assertEqual(self.repo.guard("--diff", "base")[0], 0)
        code, findings, out, _ = self.repo.guard("--diff", "base", "--messages")
        self.assertEqual(code, 1, out)
        self.assertEqual({finding[2] for finding in findings}, {"session-link"})
        self.assertTrue(findings[0][0].startswith("commit "), out)
        self.assertNotIn(SESSION, out)


class TermsAndAllowlist(unittest.TestCase):
    def setUp(self):
        self.repo = base_repo()
        self.repo.write("docs/app.md", "\n".join([
            "the class %s sends it" % TERM_CLASS,
            "self->_%s = 4" % TERM_IVAR,
            "[x %s] twice" % TERM_SELECTOR,
            "calls %s.init" % TERM_REGEX_HIT,
            "Readmark.app is an app name; %sx is longer; rebuildShelf: alone" % TERM_CLASS,
        ]) + "\n")
        self.repo.commit("app notes")
        self.terms = "# comment\n%s\n%s\n%s\nre:\\bReadmark\\.(?!app\\b)[A-Za-z_]\\w*\nab\n" % (
            TERM_CLASS, TERM_IVAR, TERM_SELECTOR)

    def tearDown(self):
        self.repo.remove()

    def test_terms_fire_whole_identifiers_ivars_phrases_and_regexes(self):
        self.repo.write("Tools/audit/private-terms.txt", self.terms)
        code, findings, out, _ = self.repo.guard("--require-terms")
        self.assertEqual([finding[:3] for finding in findings],
                         [("docs/app.md", number, "private-term") for number in (1, 2, 3, 4)], out)
        self.assertEqual(code, 1)
        self.assertIn("private-terms list: 4 term(s), 1 shorter than 4 characters skipped", out)
        for secret in (TERM_CLASS, TERM_IVAR, TERM_SELECTOR, TERM_REGEX_HIT):
            self.assertNotIn(secret, out)

    def test_terms_apply_to_diff_mode(self):
        self.repo.git("branch", "base")
        self.repo.write("Tools/audit/private-terms.txt", self.terms)
        self.repo.write("docs/later.md", "ok\n%s again\n" % TERM_CLASS)
        self.repo.commit("later")
        code, findings, out, _ = self.repo.guard("--diff", "base")
        self.assertEqual([finding[:3] for finding in findings], [("docs/later.md", 2, "private-term")], out)

    def test_an_empty_terms_list_is_said(self):
        self.repo.write("Tools/audit/private-terms.txt", "# nothing\n")
        code, _, out, _ = self.repo.guard()
        self.assertEqual(code, 0)
        self.assertIn("private-terms list is empty: app identifier rule not applied", out)
        self.assertEqual(self.repo.guard("--require-terms")[0], 2)

    def test_a_tracked_terms_list_or_app_list_is_a_finding(self):
        self.repo.write("Tools/audit/private-terms.txt", "# nothing\n")
        self.repo.write("Tools/audit/apps.conf", "# none\n")
        self.repo.git("add", "-f", "Tools/audit/private-terms.txt", "Tools/audit/apps.conf")
        self.repo.git("commit", "-q", "-m", "oops")
        code, findings, out, _ = self.repo.guard()
        self.assertEqual(sorted(finding[:3] for finding in findings),
                         [("Tools/audit/apps.conf", 1, "tracked-private-file"),
                          ("Tools/audit/private-terms.txt", 1, "tracked-private-file")], out)

    def test_allowlist_silences_with_a_reason_and_reports_unused_entries(self):
        self.repo.write("CODE_OF_CONDUCT.md", "report to %s\nor %s%s\n" % (EMAIL, USERS, HOME_NAME))
        self.repo.write("Tools/privacy-allow.txt",
                        "# comment\n"
                        "email\tCODE_OF_CONDUCT.md\t%s\tthe published contact\n"
                        "email\tdocs/*.md\t.*\tnever used\n" % re.escape(EMAIL))
        self.repo.commit("conduct")
        code, findings, out, _ = self.repo.guard()
        self.assertEqual([finding[:3] for finding in findings], [("CODE_OF_CONDUCT.md", 2, "home-path")], out)
        self.assertIn("1 allowed", out)
        # The allowlist quotes what it allows and is not checked against itself...
        self.repo.write("Tools/privacy-allow.txt",
                        "email\tCODE_OF_CONDUCT.md\t%s\tthe published contact, %s\n" % (re.escape(EMAIL), EMAIL))
        self.repo.commit("reason quotes it")
        self.assertEqual([finding[:3] for finding in self.repo.guard()[1]], [("CODE_OF_CONDUCT.md", 2, "home-path")])
        # ...but with --no-allow it is a file like any other.
        self.assertIn(("Tools/privacy-allow.txt", 1, "email"),
                      [finding[:3] for finding in self.repo.guard("--no-allow")[1]])
        self.repo.write("Tools/privacy-allow.txt",
                        "# comment\n"
                        "email\tCODE_OF_CONDUCT.md\t%s\tthe published contact\n"
                        "email\tdocs/*.md\t.*\tnever used\n" % re.escape(EMAIL))
        self.repo.commit("back")
        self.assertIn("warning: unused allowlist entry Tools/privacy-allow.txt:3 (email, docs/*.md)", out)
        # The same address in another file is still a finding: the glob scopes the entry.
        self.repo.write("README.md", "write %s\n" % EMAIL)
        self.repo.commit("readme")
        self.assertIn(("README.md", 1, "email"), [finding[:3] for finding in self.repo.guard()[1]])
        # --no-allow brings it back.
        self.assertIn(("CODE_OF_CONDUCT.md", 1, "email"),
                      [finding[:3] for finding in self.repo.guard("--no-allow")[1]])

    def test_the_allowlist_regex_must_match_the_whole_text(self):
        self.repo.write("CODE_OF_CONDUCT.md", "report to %s\n" % EMAIL)
        self.repo.write("Tools/privacy-allow.txt", "email\t*\tpat\tpartial\n")
        self.repo.commit("conduct")
        self.assertEqual(self.repo.guard()[0], 1)

    def test_a_malformed_allowlist_is_an_error(self):
        for bad in ("email\tonly-two\n", "no-such-rule\t*\t.*\twhy\n", "email\t*\t(\twhy\n", "email\t*\t.*\t \n"):
            self.repo.write("Tools/privacy-allow.txt", bad)
            code, _, _, err = self.repo.guard()
            self.assertEqual(code, 2, bad)
            self.assertIn("privacy-allow.txt:1", err)


class Harvest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        spec = importlib.util.spec_from_file_location("harvest_private_terms", HARVEST)
        cls.module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cls.module)

    def test_filter_drops_public_names_and_keeps_app_names(self):
        repo = base_repo()
        try:
            repo.write("Fixtures/Sample/widget.swift", "final class FixtureWidget { var spinRate = 1; let s = \"fixture literal text\" }\n")
            keep = self.module.Filter(repo.path, [])
            for dropped in ("NSString", "UIView", "CFRelease", "_private", "objc_msgSend", "swift_retain",
                            "dictionary", "Rectangle", "AppDelegate", "FixtureWidget", "spinRate",
                            "fixture literal text", "abc"):
                self.assertFalse(keep.keeps(dropped), dropped)
            for kept in (TERM_CLASS, TERM_IVAR, TERM_SELECTOR, "Shelf is rebuilding now"):
                self.assertTrue(keep.keeps(kept), kept)
            self.assertFalse(keep.keeps_string("{CGPoint=dd}"))
            self.assertFalse(keep.keeps_string("v24@0:8@16"))
        finally:
            repo.remove()

    def test_lines_that_would_read_as_comments_or_regexes_are_escaped(self):
        self.assertEqual(self.module.as_line("plain term"), "plain term")
        self.assertTrue(self.module.as_line("#hashtag literal").startswith("re:"))
        self.assertTrue(self.module.as_line("re:not a regex").startswith("re:re"))

    def test_end_to_end_on_a_compiled_binary_feeds_the_guard(self):
        work = tempfile.mkdtemp(prefix="privacy-harvest-test.")
        repo = base_repo()
        try:
            source = os.path.join(work, "app.m")
            with open(source, "w") as handle:
                handle.write(
                    "#import <Foundation/Foundation.h>\n"
                    "@interface %s : NSObject { int _%s; } - (void)%s(BOOL)b; @end\n"
                    "@interface RMKOther : NSObject @end @implementation RMKOther @end\n"
                    "@interface RMKThird : NSObject @end @implementation RMKThird @end\n"
                    "@implementation %s - (void)%s(BOOL)b { _%s = 1; NSLog(@\"%%s\", \"shelf rebuilt for reader\"); } @end\n"
                    "int main(void) { [[%s new] %s NO]; return 0; }\n"
                    % (TERM_CLASS, TERM_IVAR, TERM_SELECTOR.replace(":", ":(id)a ", 1), TERM_CLASS,
                       TERM_SELECTOR.replace(":", ":(id)a ", 1), TERM_IVAR, TERM_CLASS,
                       TERM_SELECTOR.replace(":", ":nil ", 1)))
            binary = os.path.join(work, "Readmark")
            built = run(["xcrun", "clang", "-fobjc-arc", "-framework", "Foundation", "-o", binary, source], check=False)
            if built.returncode != 0:
                self.skipTest("no Objective-C compiler: %s" % built.stderr.decode()[:200])
            conf = os.path.join(work, "apps.conf")
            with open(conf, "w") as handle:
                handle.write("# Name|path|Scheme\nReadmark|%s|Readmark\nMissing|/nonexistent/Missing.xcodeproj|Missing\n" % binary)
            output = os.path.join(repo.path, "Tools", "audit", "private-terms.txt")
            os.makedirs(os.path.dirname(output))
            result = run([sys.executable, "-I", HARVEST, "--repo", repo.path, "--conf", conf,
                          "--output", output, "--reference", "/usr/bin/true"], check=False)
            # One app had no binary: the harvest says it is incomplete.
            self.assertEqual(result.returncode, 1, result.stderr.decode())
            self.assertIn("INCOMPLETE: nothing harvested for: Missing", result.stderr.decode())
            with open(output) as handle:
                terms = handle.read().splitlines()
            for wanted in (TERM_CLASS, TERM_IVAR, TERM_SELECTOR, "shelf rebuilt for reader"):
                self.assertIn(wanted, terms)
            for unwanted in ("NSObject", "NSLog", "main", "Readmark"):
                self.assertNotIn(unwanted, terms)
            repo.write("docs/app.md", "ivar self->_%s\nsends %s\n\"shelf rebuilt for reader\"\nReadmark is an app\n"
                       % (TERM_IVAR, TERM_SELECTOR))
            repo.commit("notes")
            code, findings, out, _ = repo.guard("--require-terms")
            self.assertEqual([finding[:3] for finding in findings],
                             [("docs/app.md", number, "private-term") for number in (1, 2, 3)], out)
        finally:
            repo.remove()
            shutil.rmtree(work)


class SelfCheck(unittest.TestCase):
    def test_the_guard_its_harvester_and_these_tests_pass_the_guard(self):
        repo = base_repo()
        try:
            for source, target in ((GUARD, "Tools/privacy-check.py"), (HARVEST, "Tools/audit/harvest-private-terms.py"),
                                   (os.path.abspath(__file__), "Tools/tests/test_privacy_check.py")):
                with open(source) as handle:
                    repo.write(target, handle.read())
            repo.commit("tools")
            code, findings, out, _ = repo.guard()
            self.assertEqual((code, findings), (0, []), out)
        finally:
            repo.remove()


if __name__ == "__main__":
    unittest.main(verbosity=2)
