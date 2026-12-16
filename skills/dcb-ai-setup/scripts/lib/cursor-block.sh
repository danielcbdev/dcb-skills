# shellcheck shell=sh

# Check new negations when replacing a managed block that follows user content.
# Offsets are validated byte positions in the original. A new negation is safe
# if the prefix contains only blank lines and comments. Cursor glob matching
# remains unverified, so any preceding rule makes a new negation ambiguous.
dcb_cursor_exceptions_preserved() (
  staged=$1
  original=$2
  start=$3
  stop=$4
  scratch=$5
  dd bs=1 skip="$start" count="$((stop - start))" < "$original" > "$scratch/cursor-original" 2>/dev/null ||
    return 1
  added=$(LC_ALL=C awk '
    { sub(/\r$/, "") }
    FILENAME == ARGV[1] { if (/^!/) original[$0] = 1; next }
    /^!/ && !($0 in original) { added = 1 }
    END { if (added) print "yes" }
  ' "$scratch/cursor-original" "$staged") || return 1
  [ "$added" = yes ] || return 0
  dd bs=1 count="$start" < "$original" > "$scratch/cursor-prefix" 2>/dev/null ||
    return 1
  LC_ALL=C awk '
    { sub(/\r$/, "") }
    !/^(#.*|[ \t]*)$/ { exit 1 }
  ' "$scratch/cursor-prefix"
)
