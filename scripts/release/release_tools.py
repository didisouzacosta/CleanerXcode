#!/usr/bin/env python3
"""Pure helpers for the release workflow (C42): the next version and build, the Sparkle appcast,
the legacy version.json and the checks of the update's signature and the R2 keys. They never
touch the network; the workflow passes everything in.

Usage:
  release_tools.py next-version --tags "<tags>" --project-version 1.0.0 --bump patch
  release_tools.py highest-build < appcast.xml
  release_tools.py build-number --commit-count 220 --project-build 116 --published-build 219
  release_tools.py bump-from-labels --labels "release:minor,docs"
  release_tools.py merged-pull-request --base main < pulls.json
  release_tools.py project-setting --name MARKETING_VERSION \
      --bundle-id com.didisouzacosta.CleanerXcode < project.pbxproj
  release_tools.py appcast --existing appcast.xml --version 1.0.1 --build 221 \
      --url https://downloads.example.com/CleanerXcode-1.0.1-221.zip --length 123 \
      --signature <base64> --notes-file notes.md --minimum-system 26.0 --output appcast.xml
  release_tools.py version-json --version 1.0.1 --build 221 --url <dmg url> --output version.json
  release_tools.py homebrew-cask --cask cleanerxcode.rb --version 1.0.5 --sha256 <hex> \
      --output cleanerxcode.rb
  release_tools.py check-sparkle-signature --info-plist CleanerXcode.app/Contents/Info.plist \
      --expected-public-key <base64> --signature <base64> --file CleanerXcode-1.0.1-221.zip
  R2_ACCESS_KEY_ID=... R2_SECRET_ACCESS_KEY=... release_tools.py check-r2-keys
"""

import argparse
import base64
import hashlib
import html
import json
import os
import plistlib
import re
import sys
import xml.etree.ElementTree as ET
from email.utils import formatdate
from typing import List, Optional, Tuple

SPARKLE_NS = "http://www.andymatuschak.org/xml-namespaces/sparkle"
DC_NS = "http://purl.org/dc/elements/1.1/"
SEMVER = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)$")
BUMPS = ("patch", "minor", "major")
DEFAULT_KEEP = 10

# Ed25519 (RFC 8032): the field prime, the group order, the curve constant and sqrt(-1).
ED_P = 2**255 - 19
ED_L = 2**252 + 27742317777372353535851937790883648493
ED_D = -121665 * pow(121666, -1, ED_P) % ED_P
ED_SQRT_M1 = pow(2, (ED_P - 1) // 4, ED_P)

# The S3 credentials of an R2 API token: (secret name, hex length, what to copy).
R2_KEYS = (
    ("R2_ACCESS_KEY_ID", 32, "Access Key ID"),
    ("R2_SECRET_ACCESS_KEY", 64, "Secret Access Key"),
)

ET.register_namespace("sparkle", SPARKLE_NS)
ET.register_namespace("dc", DC_NS)


def parse_version(text: str) -> Optional[Tuple[int, int, int]]:
    match = SEMVER.match(text.strip())
    return tuple(int(part) for part in match.groups()) if match else None


def format_version(version: Tuple[int, int, int]) -> str:
    return "%d.%d.%d" % version


def bump(version: Tuple[int, int, int], kind: str) -> Tuple[int, int, int]:
    major, minor, patch = version
    if kind == "major":
        return (major + 1, 0, 0)
    if kind == "minor":
        return (major, minor + 1, 0)
    return (major, minor, patch + 1)


def next_version(tags: List[str], project_version: str, kind: str) -> str:
    """The latest semantic tag bumped by `kind`, unless the project already names a newer version
    (the first release of a new line, such as 1.0.0 after v0.7.0)."""
    if kind not in BUMPS:
        raise ValueError("unknown bump: %s" % kind)

    released = [version for version in (parse_version(tag) for tag in tags) if version]
    project = parse_version(project_version)

    if not released:
        return format_version(project or (1, 0, 0))

    latest = max(released)
    candidate = bump(latest, kind)

    if project and project > latest:
        return format_version(max(project, candidate))

    return format_version(candidate)


def build_number(commit_count: int, project_build: int, published_build: int = 0) -> int:
    """Sparkle compares CFBundleVersion, so it only grows: the commits on main, never at or below
    the build already in the project or the highest build in the public appcast."""
    return max(commit_count, project_build + 1, published_build + 1)


def parse_build(text: Optional[str]) -> int:
    value = (text or "").strip()

    if not re.fullmatch(r"[0-9]+", value) or int(value) <= 0:
        raise ValueError("unexpected build in the appcast: %r" % value)

    return int(value)


def highest_published_build(appcast: Optional[str]) -> int:
    """The highest build in the public appcast, from `sparkle:version` elements and the older
    enclosure attribute; 0 without a feed or items. Anything but a feed fails (an error page, a
    build that is not a number), so the plan never guesses."""
    if appcast is None or not appcast.strip():
        return 0

    try:
        root = ET.fromstring(appcast)
    except ET.ParseError:
        raise ValueError("the appcast is not valid XML") from None

    channel = root.find("channel")
    if channel is None:
        raise ValueError("the appcast has no channel")

    builds = []

    for entry in channel.findall("item"):
        element = entry.find(sparkle("version"))
        if element is not None:
            builds.append(parse_build(element.text))

        enclosure = entry.find("enclosure")
        if enclosure is not None and enclosure.get(sparkle("version")) is not None:
            builds.append(parse_build(enclosure.get(sparkle("version"))))

    return max(builds, default=0)


def bump_from_labels(labels: List[str]) -> str:
    """`skip` for `skip-release`, then the biggest `release:<kind>` label, else `patch`."""
    names = {label.strip().lower() for label in labels if label.strip()}

    if "skip-release" in names:
        return "skip"

    for kind in ("major", "minor"):
        if "release:%s" % kind in names:
            return kind

    return "patch"


def project_setting(pbxproj: str, name: str, bundle_id: str) -> str:
    """A build setting of the target with `bundle_id`, the same in all its configurations;
    anything else fails, so the release never takes the test target's value by accident."""
    blocks = re.findall(r"buildSettings = \{(.*?)\n\t\t\t\};", pbxproj, re.S)
    owned = [block for block in blocks if re.search(r"\bPRODUCT_BUNDLE_IDENTIFIER = \"?%s\"?;" % re.escape(bundle_id), block)]
    values = {match.strip().strip('"') for block in owned for match in re.findall(r"\b%s = ([^;]+);" % re.escape(name), block)}

    if len(values) != 1:
        raise ValueError("%s: expected one value, found %s" % (name, sorted(values)))

    return values.pop()


def merged_pull_request(pulls, base: str) -> Tuple[Optional[int], List[str]]:
    """The pull request merged into `base` among those GitHub lists for a commit (it also lists
    open ones that contain it). Anything but a list is an API error: fail instead of releasing."""
    if not isinstance(pulls, list):
        raise ValueError("unexpected answer from the GitHub API: %r" % (pulls,))

    for pull in pulls:
        if pull.get("merged_at") and (pull.get("base") or {}).get("ref") == base:
            labels = [label.get("name", "") for label in pull.get("labels") or []]
            return pull.get("number"), labels

    return None, []


def notes_html(markdown: str) -> str:
    """A small, safe rendering of the PR notes for Sparkle's window: escaped text, `- ` bullets
    as a list and other lines as paragraphs."""
    blocks: List[str] = []
    bullets: List[str] = []

    def flush() -> None:
        if bullets:
            blocks.append("<ul>%s</ul>" % "".join("<li>%s</li>" % item for item in bullets))
            bullets.clear()

    for raw in markdown.splitlines():
        line = raw.strip()

        if line.startswith(("- ", "* ")):
            bullets.append(html.escape(line[2:].strip()))
            continue

        flush()

        if line:
            blocks.append("<p>%s</p>" % html.escape(line.lstrip("#").strip()))

    flush()

    return "".join(blocks) or "<p>Bug fixes and improvements.</p>"


def sparkle(tag: str) -> str:
    return "{%s}%s" % (SPARKLE_NS, tag)


def build_item(args: argparse.Namespace, notes: str) -> ET.Element:
    item = ET.Element("item")
    ET.SubElement(item, "title").text = "Version %s" % args.version
    ET.SubElement(item, "pubDate").text = args.pub_date or formatdate(usegmt=True)
    ET.SubElement(item, sparkle("version")).text = str(args.build)
    ET.SubElement(item, sparkle("shortVersionString")).text = args.version
    ET.SubElement(item, sparkle("minimumSystemVersion")).text = args.minimum_system
    ET.SubElement(item, "description").text = notes_html(notes)
    ET.SubElement(
        item,
        "enclosure",
        {
            "url": args.url,
            "length": str(args.length),
            "type": "application/octet-stream",
            sparkle("edSignature"): args.signature,
        },
    )
    return item


def update_appcast(existing: Optional[str], args: argparse.Namespace, notes: str) -> str:
    """Adds the new item first, drops an older item with the same build, keeps the newest
    `keep` items, and leaves the rest of the feed as it was."""
    if existing and existing.strip():
        root = ET.fromstring(existing)
        channel = root.find("channel")
        if channel is None:
            raise ValueError("appcast without a channel")
    else:
        root = ET.Element("rss", {"version": "2.0"})
        channel = ET.SubElement(root, "channel")
        ET.SubElement(channel, "title").text = "CleanerXcode"

    items = channel.findall("item")

    for item in items:
        version = item.find(sparkle("version"))
        if version is not None and version.text == str(args.build):
            channel.remove(item)

    first_item_index = next(
        (index for index, child in enumerate(list(channel)) if child.tag == "item"),
        len(list(channel)),
    )
    channel.insert(first_item_index, build_item(args, notes))

    for stale in channel.findall("item")[args.keep:]:
        channel.remove(stale)

    ET.indent(root, space="  ")

    return '<?xml version="1.0" encoding="utf-8"?>\n' + ET.tostring(root, encoding="unicode") + "\n"


def version_json(version: str, build: int, url: str) -> str:
    return json.dumps({"version": version, "build": str(build), "downloadURL": url}, indent=4) + "\n"


CASK_VERSION = re.compile(r'^  version "([^"]*)"$', re.M)
CASK_SHA256 = re.compile(r'^  sha256 "([0-9a-f]{64})"$', re.M)
CASK_VERSIONED_URL = re.compile(r'^\s*url "[^"]*#\{version\}[^"]*"', re.M)


def _single_stanza(pattern: "re.Pattern[str]", cask: str, name: str) -> "re.Match[str]":
    matches = list(pattern.finditer(cask))

    if len(matches) != 1:
        raise ValueError("the cask must have exactly one `%s` line in the expected format, found %d" % (name, len(matches)))

    return matches[0]


def update_homebrew_cask(cask: str, version: str, sha256: str) -> Tuple[str, str]:
    """The cask with the new `version` and `sha256` and nothing else changed, and `updated` or
    `unchanged`. Anything unexpected fails instead of guessing: another version or sha format, a
    missing or repeated stanza, a url that does not follow the version, or a newer cask."""
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise ValueError("unexpected version for the cask: %r (expected X.Y.Z)" % version)

    sha256 = sha256.strip().lower()

    if not re.fullmatch(r"[0-9a-f]{64}", sha256):
        raise ValueError("unexpected sha256 for the cask: expected 64 hex characters")

    current_version = _single_stanza(CASK_VERSION, cask, "version")
    current_sha = _single_stanza(CASK_SHA256, cask, "sha256")

    if not CASK_VERSIONED_URL.search(cask):
        raise ValueError("the cask's url does not use #{version}")

    if not re.fullmatch(r"\d+\.\d+\.\d+", current_version.group(1)):
        raise ValueError("unexpected version in the cask: %r" % current_version.group(1))

    if parse_version(current_version.group(1)) > parse_version(version):
        raise ValueError("the cask is at %s, newer than %s: not going back" % (current_version.group(1), version))

    if current_version.group(1) == version and current_sha.group(1) == sha256:
        return cask, "unchanged"

    # Replace from the end, so the first span stays valid.
    edits = sorted(
        [(current_version.span(1), version), (current_sha.span(1), sha256)],
        key=lambda edit: edit[0][0],
        reverse=True,
    )
    updated = cask

    for (start, end), value in edits:
        updated = updated[:start] + value + updated[end:]

    return updated, "updated"


Point = Tuple[int, int, int, int]


def _recover_x(y: int, sign: int) -> Optional[int]:
    if y >= ED_P:
        return None

    x2 = (y * y - 1) * pow(ED_D * y * y + 1, -1, ED_P) % ED_P

    if x2 == 0:
        return None if sign else 0

    x = pow(x2, (ED_P + 3) // 8, ED_P)

    if (x * x - x2) % ED_P:
        x = x * ED_SQRT_M1 % ED_P
    if (x * x - x2) % ED_P:
        return None

    return ED_P - x if (x & 1) != sign else x


def _decode_point(data: bytes) -> Optional[Point]:
    """A compressed point (RFC 8032, 5.1.3) in extended coordinates, or None if it is not one."""
    y = int.from_bytes(data, "little")
    sign = y >> 255
    y &= (1 << 255) - 1
    x = _recover_x(y, sign)

    return None if x is None else (x, y, 1, x * y % ED_P)


def _add(p: Point, q: Point) -> Point:
    """Point addition in extended coordinates (RFC 8032, 5.1.4)."""
    a = (p[1] - p[0]) * (q[1] - q[0]) % ED_P
    b = (p[1] + p[0]) * (q[1] + q[0]) % ED_P
    c = 2 * p[3] * q[3] * ED_D % ED_P
    d = 2 * p[2] * q[2] % ED_P
    e, f, g, h = b - a, d - c, d + c, b + a

    return (e * f % ED_P, g * h % ED_P, f * g % ED_P, e * h % ED_P)


def _multiply(scalar: int, point: Point) -> Point:
    result = (0, 1, 1, 0)

    while scalar:
        if scalar & 1:
            result = _add(result, point)
        point = _add(point, point)
        scalar >>= 1

    return result


def _same_point(p: Point, q: Point) -> bool:
    return (p[0] * q[2] - q[0] * p[2]) % ED_P == 0 and (p[1] * q[2] - q[1] * p[2]) % ED_P == 0


_BASE_Y = 4 * pow(5, -1, ED_P) % ED_P
_BASE_X = _recover_x(_BASE_Y, 0)
ED_BASE = (_BASE_X, _BASE_Y, 1, _BASE_X * _BASE_Y % ED_P)


def ed25519_verify(public_key: bytes, message: bytes, signature: bytes) -> bool:
    """Pure Ed25519 verification (RFC 8032, 5.1.7), the scheme Sparkle's sign_update uses on the
    archive's bytes. It only checks public data, so it needs no constant time."""
    if len(public_key) != 32 or len(signature) != 64:
        return False

    a = _decode_point(public_key)
    r = _decode_point(signature[:32])
    s = int.from_bytes(signature[32:], "little")

    if a is None or r is None or s >= ED_L:
        return False

    k = int.from_bytes(hashlib.sha512(signature[:32] + public_key + message).digest(), "little") % ED_L

    return _same_point(_multiply(s, ED_BASE), _add(r, _multiply(k, a)))


def decode_base64_bytes(text: str, size: int, what: str) -> bytes:
    """Strict base64 of exactly `size` bytes; spaces and line breaks around it are ignored."""
    if not isinstance(text, str):
        raise ValueError("%s is not text" % what)

    data = base64.b64decode(text.strip(), validate=True)

    if len(data) != size:
        raise ValueError("%s has %d bytes instead of %d" % (what, len(data), size))

    return data


def sparkle_signature_problems(info_plist: dict, expected_public_key: str, signature: str, archive: bytes) -> List[str]:
    """Why installed apps would reject the update, if they would: the signature must verify with
    the SUPublicEDKey built into the app, and that key must be the configured one."""
    problems: List[str] = []
    embedded = expected = signed = None
    embedded_text = info_plist.get("SUPublicEDKey")

    if embedded_text is None or (isinstance(embedded_text, str) and not embedded_text.strip()):
        problems.append("The app's Info.plist has no SUPublicEDKey.")
    else:
        try:
            embedded = decode_base64_bytes(embedded_text, 32, "SUPublicEDKey")
        except ValueError:
            problems.append("SUPublicEDKey in the app is not a base64 Ed25519 public key (32 bytes).")

    try:
        expected = decode_base64_bytes(expected_public_key, 32, "SPARKLE_PUBLIC_ED_KEY")
    except ValueError:
        problems.append("SPARKLE_PUBLIC_ED_KEY is not a base64 Ed25519 public key (32 bytes).")

    if embedded is not None and expected is not None and embedded != expected:
        problems.append("SUPublicEDKey in the app differs from the SPARKLE_PUBLIC_ED_KEY variable.")

    try:
        signed = decode_base64_bytes(signature, 64, "the signature")
    except ValueError:
        problems.append("sign_update's signature is not a base64 Ed25519 signature (64 bytes).")

    if embedded is not None and signed is not None and not ed25519_verify(embedded, archive, signed):
        problems.append("The update's signature does not verify with the public key built into the app: installed apps would reject it.")

    return problems


def r2_key_problems(access_key_id: Optional[str], secret_access_key: Optional[str]) -> List[str]:
    """The S3 credentials of an R2 token are hex: 32 characters for the key ID and 64 for the
    secret. The token value itself is longer. None skips a key; messages never show a value."""
    problems: List[str] = []

    for (name, length, label), value in zip(R2_KEYS, (access_key_id, secret_access_key)):
        if value is None or re.fullmatch(r"[0-9a-fA-F]{%d}" % length, value):
            continue

        found = "it has %d characters" % len(value) if len(value) != length else "it has characters that are not hex"
        problems.append(
            "%s must be the S3 %s, %d hex characters; %s. In R2 > Manage API tokens, copy the %s, not the token value."
            % (name, label, length, found, label)
        )

    return problems


def report_problems(problems: List[str]) -> int:
    """Prints each problem, as a GitHub annotation inside Actions, and returns the exit status."""
    prefix = "::error::" if os.environ.get("GITHUB_ACTIONS") == "true" else "Error: "

    for problem in problems:
        print(prefix + problem)

    return 1 if problems else 0


def main(argv: List[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest="command", required=True)

    next_parser = commands.add_parser("next-version")
    next_parser.add_argument("--tags", default="")
    next_parser.add_argument("--project-version", required=True)
    next_parser.add_argument("--bump", choices=BUMPS, default="patch")

    commands.add_parser("highest-build")

    build_parser = commands.add_parser("build-number")
    build_parser.add_argument("--commit-count", type=int, required=True)
    build_parser.add_argument("--project-build", type=int, required=True)
    build_parser.add_argument("--published-build", type=int, default=0)

    labels_parser = commands.add_parser("bump-from-labels")
    labels_parser.add_argument("--labels", default="")

    setting_parser = commands.add_parser("project-setting")
    setting_parser.add_argument("--name", required=True)
    setting_parser.add_argument("--bundle-id", required=True)

    pull_parser = commands.add_parser("merged-pull-request")
    pull_parser.add_argument("--base", default="main")

    appcast_parser = commands.add_parser("appcast")
    appcast_parser.add_argument("--existing")
    appcast_parser.add_argument("--version", required=True)
    appcast_parser.add_argument("--build", type=int, required=True)
    appcast_parser.add_argument("--url", required=True)
    appcast_parser.add_argument("--length", type=int, required=True)
    appcast_parser.add_argument("--signature", required=True)
    appcast_parser.add_argument("--notes-file")
    appcast_parser.add_argument("--minimum-system", default="26.0")
    appcast_parser.add_argument("--keep", type=int, default=DEFAULT_KEEP)
    appcast_parser.add_argument("--pub-date")
    appcast_parser.add_argument("--output", required=True)

    json_parser = commands.add_parser("version-json")
    json_parser.add_argument("--version", required=True)
    json_parser.add_argument("--build", type=int, required=True)
    json_parser.add_argument("--url", required=True)
    json_parser.add_argument("--output", required=True)

    cask_parser = commands.add_parser("homebrew-cask")
    cask_parser.add_argument("--cask", required=True)
    cask_parser.add_argument("--version", required=True)
    cask_parser.add_argument("--sha256", required=True)
    cask_parser.add_argument("--output", required=True)

    signature_parser = commands.add_parser("check-sparkle-signature")
    signature_parser.add_argument("--info-plist", required=True)
    signature_parser.add_argument("--expected-public-key", required=True)
    signature_parser.add_argument("--signature", required=True)
    signature_parser.add_argument("--file", required=True)

    # Reads R2_ACCESS_KEY_ID and R2_SECRET_ACCESS_KEY from the environment, never from argv.
    commands.add_parser("check-r2-keys")

    args = parser.parse_args(argv)

    if args.command == "next-version":
        print(next_version(args.tags.split(), args.project_version, args.bump))
    elif args.command == "highest-build":
        print(highest_published_build(sys.stdin.read()))
    elif args.command == "build-number":
        print(build_number(args.commit_count, args.project_build, args.published_build))
    elif args.command == "bump-from-labels":
        print(bump_from_labels(args.labels.split(",")))
    elif args.command == "project-setting":
        print(project_setting(sys.stdin.read(), args.name, args.bundle_id))
    elif args.command == "merged-pull-request":
        number, labels = merged_pull_request(json.load(sys.stdin), args.base)
        print("number=%s" % (number or ""))
        print("labels=%s" % ",".join(labels))
    elif args.command == "appcast":
        existing = None
        if args.existing:
            try:
                with open(args.existing, encoding="utf-8") as handle:
                    existing = handle.read()
            except FileNotFoundError:
                existing = None
        notes = ""
        if args.notes_file:
            with open(args.notes_file, encoding="utf-8") as handle:
                notes = handle.read()
        with open(args.output, "w", encoding="utf-8") as handle:
            handle.write(update_appcast(existing, args, notes))
    elif args.command == "version-json":
        with open(args.output, "w", encoding="utf-8") as handle:
            handle.write(version_json(args.version, args.build, args.url))
    elif args.command == "homebrew-cask":
        with open(args.cask, encoding="utf-8") as handle:
            cask = handle.read()

        try:
            updated, status = update_homebrew_cask(cask, args.version, args.sha256)
        except ValueError as error:
            return report_problems([str(error)])

        with open(args.output, "w", encoding="utf-8") as handle:
            handle.write(updated)
        print("status=%s" % status)
    elif args.command == "check-sparkle-signature":
        with open(args.info_plist, "rb") as handle:
            info_plist = plistlib.load(handle)
        with open(args.file, "rb") as handle:
            archive = handle.read()

        problems = sparkle_signature_problems(info_plist, args.expected_public_key, args.signature, archive)
        if problems:
            return report_problems(problems)

        print("The update's EdDSA signature verifies with the key built into the app, which matches SPARKLE_PUBLIC_ED_KEY.")
    elif args.command == "check-r2-keys":
        access_key_id = os.environ.get("R2_ACCESS_KEY_ID")
        secret_access_key = os.environ.get("R2_SECRET_ACCESS_KEY")

        if access_key_id is None and secret_access_key is None:
            print("Set R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY or both to check their shape.", file=sys.stderr)
            return 2

        problems = r2_key_problems(access_key_id, secret_access_key)
        if problems:
            return report_problems(problems)

        checked = [name for (name, _, _), value in zip(R2_KEYS, (access_key_id, secret_access_key)) if value is not None]
        print("%s: the expected S3 shape." % " and ".join(checked))

    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
