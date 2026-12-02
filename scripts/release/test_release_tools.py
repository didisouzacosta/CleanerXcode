#!/usr/bin/env python3
"""Tests for release_tools.py. Run: python3 -m unittest discover -s scripts/release"""

import argparse
import base64
import contextlib
import io
import json
import os
import plistlib
import tempfile
import unittest
import xml.etree.ElementTree as ET
from unittest import mock

import release_tools as tools

NS = {"sparkle": tools.SPARKLE_NS}

# RFC 8032, section 7.1: public key, message and signature of TEST 1, 2, 3 and SHA(abc).
RFC8032_VECTORS = [
    (
        "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
        "",
        "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
    ),
    (
        "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c",
        "72",
        "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00",
    ),
    (
        "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025",
        "af82",
        "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a",
    ),
    (
        "ec172b93ad5e563bf4932c70e1245034c35467ef2efd4d64ebf819683467e2bf",
        "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
        "dc2a4459e7369633a52b1bf277839a00201009a3efbf3ecb69bea2186c26b58909351fc9ac90b3ecfdfbc7c66431e0303dca179c138ac17ad9bef1177331a704",
    ),
]

# TEST 2 in base64, as sign_update and generate_keys print them.
TEST2_PUBLIC_KEY = "PUAXw+hDiVqStwqnTRt+vJyYLM8uxJaMwM1V8Sr0Zgw="
TEST2_SIGNATURE = "kqAJqfDUyrhyDoILX2QlQKKye1QWUD+Ps3YiI+vbadoIWsHkPhWZbkWPNhPQ8R2MOHsurrQwKu6wDSkWErsMAA=="
TEST2_ARCHIVE = b"\x72"
TEST1_PUBLIC_KEY = base64.b64encode(bytes.fromhex(RFC8032_VECTORS[0][0])).decode()

# The shape of today's public feed: two items, the newest first, with signed enclosures.
PUBLISHED_FEED = """<?xml version="1.0" encoding="utf-8"?>
<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" version="2.0">
  <channel>
    <title>CleanerXcode</title>
    <item>
      <title>Version 1.0.1</title>
      <pubDate>Fri, 27 Nov 2026 18:00:00 GMT</pubDate>
      <sparkle:version>230</sparkle:version>
      <sparkle:shortVersionString>1.0.1</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
      <description>&lt;ul&gt;&lt;li&gt;Fixes&lt;/li&gt;&lt;/ul&gt;</description>
      <enclosure url="https://downloads.example.com/CleanerXcode-1.0.1-230.zip" length="5012345" type="application/octet-stream" sparkle:edSignature="c2lnbmF0dXJl" />
    </item>
    <item>
      <title>Version 1.0.0</title>
      <pubDate>Fri, 27 Nov 2026 12:00:00 GMT</pubDate>
      <sparkle:version>228</sparkle:version>
      <sparkle:shortVersionString>1.0.0</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
      <description>&lt;p&gt;First release.&lt;/p&gt;</description>
      <enclosure url="https://downloads.example.com/CleanerXcode-1.0.0-228.zip" length="5000000" type="application/octet-stream" sparkle:edSignature="c2lnbmF0dXJl" />
    </item>
  </channel>
</rss>
"""


# The cask published in didisouzacosta/homebrew-tap for 1.0.4, as it is.
PUBLISHED_CASK = """cask "cleanerxcode" do
  version "1.0.4"
  sha256 "a5317da19e06a8e32820b44e47002fcc2191529ab3b1200a7330c6161ed0b7f1"

  url "https://cleanerxcode.adrianosouzacosta.com.br/CleanerXcode-#{version}.dmg"
  name "CleanerXcode"
  desc "Frees disk space used by Xcode caches, simulators and archives"
  homepage "https://cleanerxcode.adrianosouzacosta.com.br/"

  livecheck do
    url "https://cleanerxcode.adrianosouzacosta.com.br/appcast.xml"
    strategy :sparkle, &:short_version
  end

  auto_updates true
  depends_on macos: :tahoe

  app "CleanerXcode.app"

  zap trash: [
    "~/Library/Caches/com.didisouzacosta.CleanerXcode",
    "~/Library/HTTPStorages/com.didisouzacosta.CleanerXcode",
    "~/Library/HTTPStorages/didisouzacosta.CleanerXcode",
    "~/Library/Preferences/com.didisouzacosta.CleanerXcode.plist",
    "~/Library/Preferences/didisouzacosta.CleanerXcode.plist",
  ]
end
"""
PUBLISHED_SHA = "a5317da19e06a8e32820b44e47002fcc2191529ab3b1200a7330c6161ed0b7f1"
NEW_SHA = "0123456789abcdef" * 4


def feed(*items):
    return (
        '<rss xmlns:sparkle="%s" version="2.0"><channel><title>CleanerXcode</title>%s</channel></rss>'
        % (tools.SPARKLE_NS, "".join(items))
    )


def item(build):
    return "<item><sparkle:version>%s</sparkle:version></item>" % build


@contextlib.contextmanager
def environment(**values):
    """Only the given R2 keys and GITHUB_ACTIONS, whatever the shell running the tests has."""
    with mock.patch.dict(os.environ, values):
        for name in ("R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY", "GITHUB_ACTIONS"):
            if name not in values:
                os.environ.pop(name, None)
        yield


def run(argv):
    output = io.StringIO()
    with contextlib.redirect_stdout(output), contextlib.redirect_stderr(io.StringIO()):
        status = tools.main(argv)
    return status, output.getvalue()


def appcast_args(version="1.0.1", build=221, keep=10):
    return argparse.Namespace(
        version=version,
        build=build,
        url="https://downloads.example.com/CleanerXcode-%s-%d.zip" % (version, build),
        length=1234,
        signature="c2lnbmF0dXJl",
        minimum_system="26.0",
        keep=keep,
        pub_date="Mon, 09 Nov 2026 12:00:00 GMT",
    )


class NextVersionTests(unittest.TestCase):

    def test_the_first_release_of_a_new_line_uses_the_project_version(self):
        self.assertEqual(tools.next_version(["v0.6.0", "v0.7.0"], "1.0.0", "patch"), "1.0.0")
        self.assertEqual(tools.next_version(["v0.7.0"], "1.0.0", "minor"), "1.0.0")

    def test_later_releases_bump_the_latest_tag(self):
        self.assertEqual(tools.next_version(["v0.7.0", "v1.0.0"], "1.0.0", "patch"), "1.0.1")
        self.assertEqual(tools.next_version(["v1.0.3"], "1.0.0", "minor"), "1.1.0")
        self.assertEqual(tools.next_version(["v1.4.2"], "1.0.0", "major"), "2.0.0")

    def test_tags_are_compared_as_numbers_and_others_are_ignored(self):
        self.assertEqual(tools.next_version(["v1.0.9", "v1.0.10", "nightly"], "1.0.0", "patch"), "1.0.11")

    def test_no_tags_starts_from_the_project(self):
        self.assertEqual(tools.next_version([], "1.0.0", "patch"), "1.0.0")

    def test_unknown_bump_fails(self):
        with self.assertRaises(ValueError):
            tools.next_version(["v1.0.0"], "1.0.0", "huge")


class BuildNumberTests(unittest.TestCase):

    def test_the_build_follows_the_commits_and_never_goes_back(self):
        self.assertEqual(tools.build_number(220, 116), 220)
        self.assertEqual(tools.build_number(50, 116), 117)

    def test_the_build_stays_above_the_published_one(self):
        self.assertEqual(tools.build_number(229, 116, 228), 229)
        self.assertEqual(tools.build_number(228, 116, 228), 229)
        self.assertEqual(tools.build_number(200, 116, 230), 231)
        self.assertEqual(tools.build_number(50, 116, 0), 117)


class PublishedBuildTests(unittest.TestCase):

    def test_the_highest_build_wins_not_the_first(self):
        self.assertEqual(tools.highest_published_build(feed(item(228), item(230), item(229))), 230)

    def test_todays_feed(self):
        self.assertEqual(tools.highest_published_build(PUBLISHED_FEED), 230)

    def test_no_feed_or_no_items_is_zero(self):
        self.assertEqual(tools.highest_published_build(None), 0)
        self.assertEqual(tools.highest_published_build("  "), 0)
        self.assertEqual(tools.highest_published_build(feed()), 0)

    def test_the_older_enclosure_attribute_counts(self):
        old = '<item><enclosure url="https://x/y.zip" sparkle:version="231" /></item>'

        self.assertEqual(tools.highest_published_build(feed(old, item(230))), 231)

    def test_anything_but_a_feed_fails(self):
        for text in ("<rss><channel>", "<html><body>Not found</body></html>", feed(item("1.0.0")), feed(item(""))):
            with self.subTest(text=text), self.assertRaises(ValueError):
                tools.highest_published_build(text)


class Ed25519Tests(unittest.TestCase):

    @staticmethod
    def vector(index):
        public_key, message, signature = RFC8032_VECTORS[index]
        return bytes.fromhex(public_key), bytes.fromhex(message), bytes.fromhex(signature)

    @staticmethod
    def flipped(data, index):
        changed = bytearray(data)
        changed[index] ^= 1
        return bytes(changed)

    def test_the_rfc_8032_vectors_verify(self):
        for index in range(len(RFC8032_VECTORS)):
            with self.subTest(vector=index):
                self.assertTrue(tools.ed25519_verify(*self.vector(index)))

    def test_a_changed_message_or_another_key_fails(self):
        public_key, _, signature = self.vector(1)
        other_key, _, _ = self.vector(0)

        self.assertFalse(tools.ed25519_verify(public_key, b"\x73", signature))
        self.assertFalse(tools.ed25519_verify(other_key, b"\x72", signature))

    def test_a_changed_signature_fails(self):
        public_key, message, signature = self.vector(1)
        s_plus_l = (int.from_bytes(signature[32:], "little") + tools.ED_L).to_bytes(32, "little")

        self.assertFalse(tools.ed25519_verify(public_key, message, self.flipped(signature, 0)))
        self.assertFalse(tools.ed25519_verify(public_key, message, self.flipped(signature, 40)))
        self.assertFalse(tools.ed25519_verify(public_key, message, signature[:32] + s_plus_l))

    def test_a_non_canonical_key_or_wrong_sizes_fail(self):
        public_key, message, signature = self.vector(1)
        non_canonical = (2**255 - 19).to_bytes(32, "little")

        self.assertFalse(tools.ed25519_verify(non_canonical, message, signature))

        # The identity point written as y = p + 1 instead of y = 1: the equation would hold, so
        # only the canonical-encoding check rejects it, as the key and as R.
        identity = (1).to_bytes(32, "little")
        identity_as_p_plus_1 = (2**255 - 18).to_bytes(32, "little")
        base = tools.ED_BASE[1].to_bytes(32, "little")
        zero, one = (0).to_bytes(32, "little"), (1).to_bytes(32, "little")

        self.assertFalse(tools.ed25519_verify(identity_as_p_plus_1, message, base + one))
        self.assertFalse(tools.ed25519_verify(identity, message, identity_as_p_plus_1 + zero))

        # y = 1 with the sign bit set names x = 0 with the wrong sign, and y = 2 has no x on the
        # curve: neither decodes. As the key, the first would otherwise read as the identity and
        # let S = 1 with R = B verify.
        identity_with_sign = (1 | 1 << 255).to_bytes(32, "little")
        no_x = (2).to_bytes(32, "little")

        self.assertIsNone(tools._decode_point(identity_with_sign))
        self.assertIsNone(tools._decode_point(no_x))
        self.assertFalse(tools.ed25519_verify(identity_with_sign, message, base + one))
        self.assertFalse(tools.ed25519_verify(no_x, message, signature))
        self.assertFalse(tools.ed25519_verify(public_key, message, no_x + signature[32:]))

        self.assertFalse(tools.ed25519_verify(public_key[:31], message, signature))
        self.assertFalse(tools.ed25519_verify(public_key + b"\0", message, signature))
        self.assertFalse(tools.ed25519_verify(public_key, message, signature[:63]))
        self.assertFalse(tools.ed25519_verify(public_key, message, signature + b"\0"))


class SparkleSignatureTests(unittest.TestCase):

    @staticmethod
    def problems(embedded=TEST2_PUBLIC_KEY, expected=TEST2_PUBLIC_KEY, signature=TEST2_SIGNATURE, archive=TEST2_ARCHIVE):
        info_plist = {} if embedded is None else {"SUPublicEDKey": embedded}
        return tools.sparkle_signature_problems(info_plist, expected, signature, archive)

    def test_a_signature_made_with_the_apps_key_passes(self):
        self.assertEqual(self.problems(), [])

    def test_spaces_around_the_values_are_ignored(self):
        self.assertEqual(self.problems(expected=" %s\n" % TEST2_PUBLIC_KEY, signature="%s\n" % TEST2_SIGNATURE), [])

    def test_each_problem_is_reported(self):
        short_key = base64.b64encode(b"\1" * 31).decode()
        short_signature = base64.b64encode(base64.b64decode(TEST2_SIGNATURE)[:63]).decode()
        cases = {
            "no key": (self.problems(embedded=None), "no SUPublicEDKey"),
            "unexpanded": (self.problems(embedded="$(SPARKLE_PUBLIC_ED_KEY)"), "SUPublicEDKey in the app is not"),
            "not base64": (self.problems(expected="not base64!!"), "SPARKLE_PUBLIC_ED_KEY is not"),
            "short key": (self.problems(expected=short_key), "SPARKLE_PUBLIC_ED_KEY is not"),
            "other key": (self.problems(embedded=TEST1_PUBLIC_KEY), "differs from the SPARKLE_PUBLIC_ED_KEY"),
            "short signature": (self.problems(signature=short_signature), "not a base64 Ed25519 signature"),
            "changed archive": (self.problems(archive=b"\x73"), "does not verify"),
        }

        for name, (problems, expected) in cases.items():
            with self.subTest(case=name):
                self.assertTrue(problems)
                self.assertTrue(any(expected in problem for problem in problems), problems)

    def test_the_signature_is_checked_with_the_key_in_the_app(self):
        problems = self.problems(expected=TEST1_PUBLIC_KEY)

        self.assertEqual(len(problems), 1)
        self.assertIn("differs from the SPARKLE_PUBLIC_ED_KEY", problems[0])

        problems = self.problems(embedded=TEST1_PUBLIC_KEY)

        self.assertEqual(len(problems), 2)
        self.assertTrue(any("does not verify" in problem for problem in problems), problems)


class R2KeyTests(unittest.TestCase):

    ACCESS = "0123456789abcdef0123456789ABCDEF"
    SECRET = "0123456789abcdef" * 4

    def assertNoValue(self, problems, *values):
        for problem in problems:
            for value in values:
                self.assertNotIn(value.strip(), problem)

    def test_s3_keys_pass(self):
        self.assertEqual(tools.r2_key_problems(self.ACCESS, self.SECRET), [])
        self.assertEqual(tools.r2_key_problems(self.ACCESS.lower(), self.SECRET.upper()), [])

    def test_a_token_value_names_the_key_and_its_length(self):
        token = "t" * 85
        problems = tools.r2_key_problems(token, None)

        self.assertEqual(len(problems), 1)
        self.assertIn("R2_ACCESS_KEY_ID", problems[0])
        self.assertIn("85", problems[0])
        self.assertNoValue(problems, token)

    def test_the_right_length_with_other_characters_fails(self):
        value = "g" + self.ACCESS[1:]
        problems = tools.r2_key_problems(value, None)

        self.assertEqual(len(problems), 1)
        self.assertIn("not hex", problems[0])
        self.assertNoValue(problems, value)

    def test_a_trailing_newline_fails(self):
        problems = tools.r2_key_problems(self.ACCESS + "\n", None)

        self.assertEqual(len(problems), 1)
        self.assertNoValue(problems, self.ACCESS)

    def test_swapped_keys_fail_twice(self):
        problems = tools.r2_key_problems(self.SECRET, self.ACCESS)

        self.assertEqual(len(problems), 2)
        self.assertIn("R2_ACCESS_KEY_ID", problems[0])
        self.assertIn("R2_SECRET_ACCESS_KEY", problems[1])
        self.assertNoValue(problems, self.SECRET, self.ACCESS)

    def test_a_missing_key_is_not_checked(self):
        self.assertEqual(tools.r2_key_problems(None, None), [])
        self.assertEqual(tools.r2_key_problems(None, self.SECRET), [])
        self.assertEqual(len(tools.r2_key_problems("", None)), 1)


class CommandLineTests(unittest.TestCase):

    def test_highest_build_reads_the_feed(self):
        with mock.patch("sys.stdin", io.StringIO(feed(item(228)))):
            self.assertEqual(run(["highest-build"]), (0, "228\n"))

    def test_build_number_takes_the_published_build(self):
        self.assertEqual(
            run(["build-number", "--commit-count", "200", "--project-build", "116", "--published-build", "228"]),
            (0, "229\n"),
        )
        self.assertEqual(run(["build-number", "--commit-count", "200", "--project-build", "116"]), (0, "200\n"))

    def test_check_sparkle_signature(self):
        with tempfile.TemporaryDirectory() as directory:
            info_plist = os.path.join(directory, "Info.plist")
            archive = os.path.join(directory, "update.zip")
            with open(info_plist, "wb") as handle:
                plistlib.dump({"SUPublicEDKey": TEST2_PUBLIC_KEY}, handle, fmt=plistlib.FMT_BINARY)
            with open(archive, "wb") as handle:
                handle.write(TEST2_ARCHIVE)
            argv = [
                "check-sparkle-signature",
                "--info-plist", info_plist,
                "--expected-public-key", TEST2_PUBLIC_KEY,
                "--signature", TEST2_SIGNATURE,
                "--file", archive,
            ]

            with environment():
                self.assertEqual(run(argv)[0], 0)

            with open(archive, "wb") as handle:
                handle.write(b"\x73")

            with environment():
                status, output = run(argv)
            self.assertEqual(status, 1)
            self.assertTrue(output.startswith("Error: "), output)

            with environment(GITHUB_ACTIONS="true"):
                status, output = run(argv)
            self.assertEqual(status, 1)
            self.assertTrue(output.startswith("::error::"), output)

    def test_check_r2_keys(self):
        token = "t" * 85

        with environment(R2_ACCESS_KEY_ID=R2KeyTests.ACCESS, R2_SECRET_ACCESS_KEY=R2KeyTests.SECRET):
            self.assertEqual(run(["check-r2-keys"])[0], 0)

        with environment(R2_ACCESS_KEY_ID=token, GITHUB_ACTIONS="true"):
            status, output = run(["check-r2-keys"])
        self.assertEqual(status, 1)
        self.assertTrue(output.startswith("::error::"), output)
        self.assertNotIn(token, output)

        with environment():
            self.assertEqual(run(["check-r2-keys"])[0], 2)

    def test_homebrew_cask_writes_the_file_and_prints_the_status(self):
        with tempfile.TemporaryDirectory() as directory:
            cask = os.path.join(directory, "cleanerxcode.rb")
            output = os.path.join(directory, "updated.rb")
            with open(cask, "w", encoding="utf-8") as handle:
                handle.write(PUBLISHED_CASK)
            argv = ["homebrew-cask", "--cask", cask, "--version", "1.0.5", "--sha256", NEW_SHA, "--output", output]

            with environment():
                self.assertEqual(run(argv), (0, "status=updated\n"))
            with open(output, encoding="utf-8") as handle:
                self.assertIn('  version "1.0.5"\n', handle.read())

            unchanged = ["homebrew-cask", "--cask", cask, "--version", "1.0.4", "--sha256", PUBLISHED_SHA, "--output", output]
            with environment():
                self.assertEqual(run(unchanged), (0, "status=unchanged\n"))
            with open(output, encoding="utf-8") as handle:
                self.assertEqual(handle.read(), PUBLISHED_CASK)

            with environment(GITHUB_ACTIONS="true"):
                status, printed = run(["homebrew-cask", "--cask", cask, "--version", "1.0.3", "--sha256", NEW_SHA, "--output", output])
            self.assertEqual(status, 1)
            self.assertTrue(printed.startswith("::error::"), printed)
            self.assertIn("newer", printed)


class HomebrewCaskTests(unittest.TestCase):

    @staticmethod
    def changed_lines(before, after):
        return [(old, new) for old, new in zip(before.splitlines(), after.splitlines()) if old != new]

    def test_only_the_version_and_the_sha_change(self):
        cask, status = tools.update_homebrew_cask(PUBLISHED_CASK, "1.0.5", NEW_SHA)

        self.assertEqual(status, "updated")
        self.assertEqual(len(cask.splitlines()), len(PUBLISHED_CASK.splitlines()))
        self.assertEqual(
            self.changed_lines(PUBLISHED_CASK, cask),
            [
                ('  version "1.0.4"', '  version "1.0.5"'),
                ('  sha256 "%s"' % PUBLISHED_SHA, '  sha256 "%s"' % NEW_SHA),
            ],
        )
        self.assertTrue(cask.endswith("end\n"))

    def test_the_same_version_and_sha_leave_the_cask_as_it_is(self):
        self.assertEqual(tools.update_homebrew_cask(PUBLISHED_CASK, "1.0.4", PUBLISHED_SHA), (PUBLISHED_CASK, "unchanged"))

    def test_a_new_sha_for_the_same_version_replaces_only_the_sha(self):
        cask, status = tools.update_homebrew_cask(PUBLISHED_CASK, "1.0.4", NEW_SHA)

        self.assertEqual(status, "updated")
        self.assertEqual(self.changed_lines(PUBLISHED_CASK, cask), [('  sha256 "%s"' % PUBLISHED_SHA, '  sha256 "%s"' % NEW_SHA)])

    def test_an_uppercase_sha_is_written_in_lowercase(self):
        cask, _ = tools.update_homebrew_cask(PUBLISHED_CASK, "1.0.5", " %s\n" % NEW_SHA.upper())

        self.assertIn('  sha256 "%s"\n' % NEW_SHA, cask)

    def test_an_invalid_version_fails(self):
        for version in ("1.0", "v1.0.5", "1.0.5-beta", "", "1.0.5 "):
            with self.subTest(version=version), self.assertRaises(ValueError):
                tools.update_homebrew_cask(PUBLISHED_CASK, version, NEW_SHA)

    def test_an_invalid_sha_fails(self):
        for sha in (NEW_SHA[:63], NEW_SHA + "0", "g" + NEW_SHA[1:], ""):
            with self.subTest(sha=sha), self.assertRaises(ValueError):
                tools.update_homebrew_cask(PUBLISHED_CASK, "1.0.5", sha)

    def test_a_missing_or_repeated_stanza_fails(self):
        version_line = '  version "1.0.4"\n'
        sha_line = '  sha256 "%s"\n' % PUBLISHED_SHA
        cases = {
            "no sha256": PUBLISHED_CASK.replace(sha_line, ""),
            "sha256 no_check": PUBLISHED_CASK.replace(sha_line, "  sha256 :no_check\n"),
            "two versions": PUBLISHED_CASK.replace(version_line, version_line * 2),
            "two shas": PUBLISHED_CASK.replace(sha_line, sha_line * 2),
            "no version": PUBLISHED_CASK.replace(version_line, ""),
            "not a cask": "<html><body>Not found</body></html>",
        }

        for name, cask in cases.items():
            with self.subTest(case=name), self.assertRaises(ValueError):
                tools.update_homebrew_cask(cask, "1.0.5", NEW_SHA)

    def test_a_url_without_the_version_fails(self):
        cask = PUBLISHED_CASK.replace("CleanerXcode-#{version}.dmg", "latest/CleanerXcode.dmg")

        with self.assertRaises(ValueError):
            tools.update_homebrew_cask(cask, "1.0.5", NEW_SHA)

    def test_an_older_version_never_replaces_a_newer_one(self):
        with self.assertRaises(ValueError) as raised:
            tools.update_homebrew_cask(PUBLISHED_CASK, "1.0.3", NEW_SHA)

        self.assertIn("newer", str(raised.exception))

        with self.assertRaises(ValueError):
            tools.update_homebrew_cask(PUBLISHED_CASK.replace('"1.0.4"', '"1.0.10"'), "1.0.9", NEW_SHA)

    def test_a_cask_version_outside_x_y_z_fails(self):
        cask = PUBLISHED_CASK.replace('version "1.0.4"', 'version "1.0.4,123"')

        with self.assertRaises(ValueError):
            tools.update_homebrew_cask(cask, "1.0.5", NEW_SHA)

    def test_windows_line_endings_fail_instead_of_being_rewritten(self):
        with self.assertRaises(ValueError):
            tools.update_homebrew_cask(PUBLISHED_CASK.replace("\n", "\r\n"), "1.0.5", NEW_SHA)


class LabelTests(unittest.TestCase):

    def test_skip_wins_then_the_biggest_bump(self):
        self.assertEqual(tools.bump_from_labels(["release:major", "skip-release"]), "skip")
        self.assertEqual(tools.bump_from_labels(["release:minor", "release:major"]), "major")
        self.assertEqual(tools.bump_from_labels(["Release:Minor"]), "minor")
        self.assertEqual(tools.bump_from_labels(["docs", ""]), "patch")
        self.assertEqual(tools.bump_from_labels([]), "patch")


class PullRequestTests(unittest.TestCase):

    def test_only_a_pull_request_merged_into_main_counts(self):
        pulls = [
            {"number": 7, "merged_at": None, "base": {"ref": "main"}, "labels": [{"name": "skip-release"}]},
            {"number": 8, "merged_at": "2026-11-09T10:00:00Z", "base": {"ref": "develop"}, "labels": []},
            {"number": 9, "merged_at": "2026-11-09T11:00:00Z", "base": {"ref": "main"}, "labels": [{"name": "release:minor"}]},
        ]

        self.assertEqual(tools.merged_pull_request(pulls, "main"), (9, ["release:minor"]))

    def test_a_direct_push_has_no_pull_request(self):
        self.assertEqual(tools.merged_pull_request([], "main"), (None, []))

    def test_an_unexpected_answer_fails(self):
        with self.assertRaises(ValueError):
            tools.merged_pull_request({"message": "API rate limit exceeded"}, "main")


class ProjectSettingTests(unittest.TestCase):

    APP = "com.didisouzacosta.CleanerXcode"

    @staticmethod
    def configuration(bundle_id, version, build):
        return (
            "\t\tA /* Release */ = {\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {\n"
            "\t\t\t\tCURRENT_PROJECT_VERSION = %s;\n\t\t\t\tMARKETING_VERSION = %s;\n"
            "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = %s;\n\t\t\t};\n\t\t\tname = Release;\n\t\t};\n"
        ) % (build, version, bundle_id)

    def test_reads_the_app_target_and_ignores_the_test_target(self):
        pbxproj = (
            self.configuration(self.APP, "1.0.0", "116")
            + self.configuration(self.APP, "1.0.0", "116")
            + self.configuration("didisouzacosta.CleanerXcodeTests", "1.0", "1")
        )

        self.assertEqual(tools.project_setting(pbxproj, "MARKETING_VERSION", self.APP), "1.0.0")
        self.assertEqual(tools.project_setting(pbxproj, "CURRENT_PROJECT_VERSION", self.APP), "116")

    def test_different_values_or_none_fail(self):
        mixed = self.configuration(self.APP, "1.0.0", "116") + self.configuration(self.APP, "1.1.0", "116")

        with self.assertRaises(ValueError):
            tools.project_setting(mixed, "MARKETING_VERSION", self.APP)
        with self.assertRaises(ValueError):
            tools.project_setting("", "MARKETING_VERSION", self.APP)


class AppcastTests(unittest.TestCase):

    def test_a_new_feed_has_the_signed_item(self):
        feed = tools.update_appcast(None, appcast_args(), "- Faster cleanup\n- <b>Fix</b>")
        item = ET.fromstring(feed).find("channel/item")

        self.assertEqual(item.find("sparkle:version", NS).text, "221")
        self.assertEqual(item.find("sparkle:shortVersionString", NS).text, "1.0.1")
        self.assertEqual(item.find("sparkle:minimumSystemVersion", NS).text, "26.0")
        enclosure = item.find("enclosure")
        self.assertEqual(enclosure.get("{%s}edSignature" % tools.SPARKLE_NS), "c2lnbmF0dXJl")
        self.assertEqual(enclosure.get("length"), "1234")
        self.assertIn("&lt;b&gt;Fix&lt;/b&gt;", item.find("description").text)

    def test_the_newest_item_comes_first_and_old_ones_are_trimmed(self):
        feed = None
        for build in range(200, 205):
            feed = tools.update_appcast(feed, appcast_args("1.0.%d" % (build - 200), build, keep=3), "")

        builds = [node.text for node in ET.fromstring(feed).findall("channel/item/sparkle:version", NS)]

        self.assertEqual(builds, ["204", "203", "202"])

    def test_publishing_the_same_build_again_replaces_it(self):
        feed = tools.update_appcast(None, appcast_args(), "first")
        feed = tools.update_appcast(feed, appcast_args(), "second")

        items = ET.fromstring(feed).findall("channel/item")

        self.assertEqual(len(items), 1)
        self.assertIn("second", items[0].find("description").text)

    def test_empty_notes_get_a_default_text(self):
        self.assertEqual(tools.notes_html(""), "<p>Bug fixes and improvements.</p>")


class VersionJSONTests(unittest.TestCase):

    def test_the_legacy_file_keeps_its_keys(self):
        data = json.loads(tools.version_json("1.0.1", 221, "https://downloads.example.com/x.dmg"))

        self.assertEqual(data, {"version": "1.0.1", "build": "221", "downloadURL": "https://downloads.example.com/x.dmg"})


if __name__ == "__main__":
    unittest.main()
