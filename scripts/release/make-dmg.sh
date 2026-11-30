#!/usr/bin/env bash
# Builds the installer disk image (C42): the app and a link to /Applications in a styled Finder
# window (background with an arrow from the app to Applications, large icons, the app's icon on the
# volume), compressed.
#
# Usage: scripts/release/make-dmg.sh <CleanerXcode.app> <output.dmg>
# Needs a logged-in Finder: Finder writes the window layout (.DS_Store) through AppleScript. If the
# layout can't be applied the script fails rather than ship a plain window.
set -euo pipefail

[ $# -eq 2 ] || { echo "Usage: scripts/release/make-dmg.sh <CleanerXcode.app> <output.dmg>" >&2; exit 2; }

readonly APP="$1"
readonly OUTPUT="$2"
readonly VOLUME_NAME="CleanerXcode"
APP_NAME="$(basename "$APP")"
BACKGROUND="$(cd "$(dirname "$0")" && pwd)/dmg/background.tiff"
readonly APP_NAME BACKGROUND
readonly ICON="$APP/Contents/Resources/AppIcon.icns"

# Window content size and icon centers, in points. dmg/background.html draws the arrow and the hint
# for exactly these values; change them together.
readonly WINDOW_WIDTH=640 WINDOW_HEIGHT=400
readonly ICON_SIZE=128 TEXT_SIZE=13
readonly APP_X=176 APP_Y=180 APPLICATIONS_X=464 APPLICATIONS_Y=180
# Hidden items (.background, .VolumeIcon.icns) sit this low, below the design, so they stay out of
# it when someone shows hidden files.
readonly HIDDEN_Y=560

# Longest one osascript run may take, in seconds, so a stalled AppleEvent (say, a permission prompt
# nobody answers) fails the attempt instead of hanging the job. DMG_OSASCRIPT_TIMEOUT overrides it.
readonly OSASCRIPT_TIMEOUT="${DMG_OSASCRIPT_TIMEOUT:-180}"

WORK="$(mktemp -d)"
readonly WORK
readonly STAGE="$WORK/stage"
readonly RW_IMAGE="$WORK/CleanerXcode-rw.dmg"
DEVICE=""
MOUNT=""

cleanup() {
  if [ -n "$DEVICE" ]; then
    hdiutil detach "$DEVICE" -quiet 2>/dev/null || hdiutil detach "$DEVICE" -force -quiet 2>/dev/null || true
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT

fail() { echo "error: $*" >&2; exit 1; }

# osascript with a watchdog: the alarm survives exec and kills osascript (exit 142) when it fires.
# perl ships with macOS.
osascript_bounded() {
  perl -e 'alarm shift; exec @ARGV or die "exec failed: $!\n"' "$OSASCRIPT_TIMEOUT" osascript "$@"
}

# Attaches an image with the given options and sets DEVICE (whole disk, for detaching) and MOUNT
# from hdiutil's answer. The volume lands on "/Volumes/CleanerXcode 1" when another disk has that
# name, so the path is read, never assumed.
attach_image() {
  local plist="$WORK/attach.plist" entry point i
  hdiutil attach "$@" -noverify -noautoopen -plist >"$plist"
  for i in 0 1 2 3 4 5 6 7; do
    entry="$(plutil -extract "system-entities.$i.dev-entry" raw -o - "$plist" 2>/dev/null)" || break
    DEVICE="${entry%s[0-9]*}"
    point="$(plutil -extract "system-entities.$i.mount-point" raw -o - "$plist" 2>/dev/null)" || continue
    MOUNT="$point"
  done
  [ -n "$DEVICE" ] && [ -d "$MOUNT" ] || fail "could not find where the image was mounted"
}

# Detaches DEVICE. Finder can hold the volume for a moment after closing its window.
detach_image() {
  for _ in 1 2 3 4 5; do
    hdiutil detach "$DEVICE" -quiet && DEVICE="" && return 0
    sleep 2
  done
  hdiutil detach "$DEVICE" -force -quiet
  DEVICE=""
}

# A saved layout holds the icon locations (Iloc), the window settings (bwsp) and the icon view
# settings (icvp) with the background picture's alias.
layout_saved() {
  local store="$MOUNT/.DS_Store" marker
  [ -s "$store" ] || return 1
  for marker in Iloc bwsp icvp backgroundImageAlias; do
    LC_ALL=C grep -aq "$marker" "$store" || return 1
  done
}

[[ "$OSASCRIPT_TIMEOUT" =~ ^[1-9][0-9]*$ ]] || fail "DMG_OSASCRIPT_TIMEOUT must be a whole number of seconds"
[ -d "$APP" ] || fail "app not found at $APP"
[ -f "$BACKGROUND" ] || fail "background not found at $BACKGROUND (run scripts/release/dmg/render-background.sh)"

# --- Stage and create a writable image ---------------------------------------------------------
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/$APP_NAME"
ln -s /Applications "$STAGE/Applications"

# Room for the files plus slack for the hidden extras and Finder's .DS_Store; the compressed image
# drops the free space.
size_mb=$(( $(du -sk "$STAGE" | cut -f1) / 1024 + 20 ))
hdiutil create -volname "$VOLUME_NAME" -srcfolder "$STAGE" -fs HFS+ -format UDRW -size "${size_mb}m" \
  "$RW_IMAGE" >/dev/null

# --- Mount it ------------------------------------------------------------------------------------
attach_image "$RW_IMAGE" -readwrite
echo "Mounted $DEVICE at $MOUNT"

# --- Hidden extras -------------------------------------------------------------------------------
# Copied after mounting (hdiutil leaves .VolumeIcon.icns out of -srcfolder) and before the layout, so
# Finder can move them out of the design.
mkdir "$MOUNT/.background"
cp "$BACKGROUND" "$MOUNT/.background/background.tiff"
if [ -f "$ICON" ]; then
  cp "$ICON" "$MOUNT/.VolumeIcon.icns"
else
  echo "warning: $ICON not found; the volume keeps the generic disk icon." >&2
fi

# --- Finder layout -------------------------------------------------------------------------------
# Finder's window bounds include the title bar, whose height changes between macOS versions. Ask
# AppKit for the frame of a standard window whose content is WINDOW_WIDTH x WINDOW_HEIGHT.
frame_height="$(osascript_bounded -l JavaScript -e "ObjC.import('AppKit'); Math.round(\$.NSWindow.frameRectForContentRectStyleMask(\$.NSMakeRect(0, 0, $WINDOW_WIDTH, $WINDOW_HEIGHT), 15).size.height)" 2>/dev/null || true)"
if ! [[ "$frame_height" =~ ^[0-9]+$ ]] || [ "$frame_height" -lt "$WINDOW_HEIGHT" ]; then
  frame_height=$((WINDOW_HEIGHT + 32))
  echo "warning: could not read the title bar height; assuming 32 points." >&2
fi

layout_window() {
  osascript_bounded - "$MOUNT" "$APP_NAME" "$WINDOW_WIDTH" "$frame_height" "$ICON_SIZE" "$TEXT_SIZE" \
    "$APP_X" "$APP_Y" "$APPLICATIONS_X" "$APPLICATIONS_Y" "$HIDDEN_Y" >/dev/null <<'APPLESCRIPT'
on run argv
	set mountPoint to item 1 of argv
	set appName to item 2 of argv
	set frameWidth to (item 3 of argv) as integer
	set frameHeight to (item 4 of argv) as integer
	set iconSize to (item 5 of argv) as integer
	set textSize to (item 6 of argv) as integer
	set appPosition to {(item 7 of argv) as integer, (item 8 of argv) as integer}
	set linkPosition to {(item 9 of argv) as integer, (item 10 of argv) as integer}
	set hiddenY to (item 11 of argv) as integer
	set hiddenItems to {{".background", {item 1 of appPosition, hiddenY}}, {".VolumeIcon.icns", {item 1 of linkPosition, hiddenY}}}

	tell application "Finder"
		with timeout of 120 seconds
			-- By path, never by name: another disk called CleanerXcode may be mounted.
			set theDisk to disk of item (POSIX file mountPoint as alias)
			open theDisk
			set theWindow to container window of theDisk
			set current view of theWindow to icon view
			set toolbar visible of theWindow to false
			set statusbar visible of theWindow to false
			set pathbar visible of theWindow to false
			set bounds of theWindow to {200, 120, 200 + frameWidth, 120 + frameHeight}

			set viewOptions to icon view options of theWindow
			set arrangement of viewOptions to not arranged
			set icon size of viewOptions to iconSize
			set text size of viewOptions to textSize
			set label position of viewOptions to bottom
			set shows item info of viewOptions to false
			set shows icon preview of viewOptions to false
			set background picture of viewOptions to file ".background:background.tiff" of theDisk

			set position of item appName of theDisk to appPosition
			set position of item "Applications" of theDisk to linkPosition

			-- Hidden items go below the design. Cosmetic (they only show with hidden files on), so a
			-- failure here only logs a warning (osascript's log goes to stderr).
			repeat with hiddenItem in hiddenItems
				set {hiddenName, hiddenPosition} to contents of hiddenItem
				try
					if exists item hiddenName of theDisk then set position of item hiddenName of theDisk to hiddenPosition
				on error errorMessage
					log "warning: could not move " & hiddenName & " out of the design: " & errorMessage
				end try
			end repeat

			-- Closing and reopening makes Finder apply the view options and save them in .DS_Store.
			-- No "update theDisk": it deletes the volume's custom icon.
			close theWindow
			open theDisk
			delay 2
			close container window of theDisk
		end timeout
	end tell
end run
APPLESCRIPT
}

# AppleEvents time out now and then on CI runners, so try a few times before giving up.
laid_out=""
for attempt in 1 2 3; do
  status=0
  layout_window || status=$?
  if [ "$status" -eq 0 ]; then
    laid_out="yes"
    break
  fi
  if [ "$status" -eq 142 ]; then
    echo "warning: Finder layout attempt $attempt timed out after $OSASCRIPT_TIMEOUT seconds." >&2
  else
    echo "warning: Finder layout attempt $attempt failed (exit $status)." >&2
  fi
  sleep 5
done
[ -n "$laid_out" ] || fail "Finder could not lay out the disk image window after 3 attempts"

# --- Volume icon ---------------------------------------------------------------------------------
# The custom-icon flag on the volume root makes Finder use .VolumeIcon.icns. It is set after Finder
# is done, since Finder can drop the icon while it sets up the window. Cosmetic, so problems only warn.
if [ -f "$ICON" ]; then
  if [ ! -f "$MOUNT/.VolumeIcon.icns" ]; then
    echo "warning: Finder removed .VolumeIcon.icns; copying it again, outside the saved layout." >&2
    cp "$ICON" "$MOUNT/.VolumeIcon.icns"
  fi
  setfile="$(xcrun --find SetFile 2>/dev/null || command -v SetFile || true)"
  if [ -z "$setfile" ]; then
    echo "warning: SetFile not found; the volume keeps the generic disk icon." >&2
  elif ! "$setfile" -a C "$MOUNT"; then
    echo "warning: SetFile could not set the volume's custom-icon flag." >&2
  fi
fi

# --- Detach, check the saved layout, compress ----------------------------------------------------
rm -rf "$MOUNT/.fseventsd"
sync
detach_image

# While the volume is mounted .DS_Store can be an empty placeholder: Finder writes the layout for
# good when the volume goes away. So check it on a fresh read-only mount that Finder doesn't see.
attach_image "$RW_IMAGE" -readonly -nobrowse
layout_saved || fail "Finder did not save the window layout (.DS_Store lacks the icon positions, window settings or background)"
detach_image

hdiutil convert "$RW_IMAGE" -format UDZO -imagekey zlib-level=9 -ov -o "$OUTPUT" >/dev/null

echo "Created $OUTPUT"
