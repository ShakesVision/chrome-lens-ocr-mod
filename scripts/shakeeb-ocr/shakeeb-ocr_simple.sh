#!/usr/bin/env bash

# ============================================================
# Shakeeb OCR
#
# OCR PNG pages in a folder using lens_scan, save individual
# OCR results under shakeeb-ocr/pages/, and create combined
# text files under shakeeb-ocr/combined/.
#
# Usage:
#   shakeeb-ocr "/path/to/book"
#
# Examples:
#   shakeeb-ocr "/Books/My Book"
#   shakeeb-ocr "/Books/My Book" --range 101-200
#   shakeeb-ocr "/Books/My Book" --range 101-200 --workers 6
#   shakeeb-ocr "/Books/My Book" --combine-only --range 101-200
#
# ============================================================

export PYTHONIOENCODING=utf-8

set -u
set -o pipefail

# ------------------------------------------------------------
# Defaults
# ------------------------------------------------------------

WORKERS=4
OCR_CONCURRENCY=1
RETRIES=3

RANGE_START=""
RANGE_END=""

FORCE=0
COMBINE_ONLY=0
NO_COMBINE=0
DRY_RUN=0

# ------------------------------------------------------------
# Help
# ------------------------------------------------------------

show_help() {
    cat <<'EOF'

SHAKEEB OCR
============

OCR PNG pages in any folder using lens_scan.

The script can:
  • OCR an entire folder
  • OCR only a selected page range
  • automatically resume interrupted jobs
  • skip pages that were already OCR'd successfully
  • retry failed pages
  • run multiple pages in parallel
  • combine OCR text into a clean final TXT
  • rebuild a combined TXT without doing OCR again
  • safely handle spaces and special characters in filenames


USAGE
=====

  shakeeb-ocr FOLDER [OPTIONS]


BASIC EXAMPLES
==============

OCR an entire folder:

  shakeeb-ocr "/Books/My Book"

OCR pages 101 through 200 only:

  shakeeb-ocr "/Books/My Book" --range 101-200

Retry the same range after a network failure:

  shakeeb-ocr "/Books/My Book" --range 101-200

Already successful pages will automatically be skipped.


OUTPUT
======

For a folder called:

  My Book/

the script creates:

  My Book/
  ├── 001.png
  ├── 002.png
  ├── ...
  │
  └── shakeeb-ocr/
      ├── pages/
      │   ├── 001.txt
      │   ├── 002.txt
      │   └── ...
      │
      └── combined/
          └── My Book [p001-p850] (850 pages).txt


RANGE OUTPUT
============

For:

  --range 101-200

the combined file will be:

  My Book [p101-p200] (100 pages).txt


If some pages fail, for example 97 of 100 succeed:

  My Book [p101-p200] (97 of 100 pages).txt


After you rerun the same range and all 100 succeed:

  My Book [p101-p200] (100 pages).txt


PAGE ORDER
==========

Pages are numbered according to the natural order of PNG files.

For example:

  1.png
  2.png
  3.png
  ...
  9.png
  10.png
  11.png

NOT:

  1.png
  10.png
  11.png
  2.png


OPTIONS
=======

-r, --range START-END

  OCR only the specified page range.

  Example:

    --range 101-200

  Page numbers are 1-based and refer to the naturally sorted
  PNG files in the folder.


-w, --workers N

  Number of PNG files processed simultaneously.

  Default: 4

  Example:

    --workers 6

  Increase this for faster processing if your network/API and
  computer can handle it.


-c, --ocr-concurrency N

  Value passed to lens_scan's --concurrency option.

  Default: 1

  Example:

    --ocr-concurrency 2

  Note: total OCR load is approximately:

    workers × OCR concurrency

  Start conservatively and increase only if appropriate.


--retries N

  Number of attempts for each failed page.

  Default: 3

  Example:

    --retries 5


--force

  Re-OCR pages even if their TXT files already exist.

  Without --force, successful existing OCR files are skipped.

  Example:

    shakeeb-ocr "/Books/My Book" --range 101-200 --force


--combine-only

  Do NOT perform OCR.

  Only rebuild the combined TXT from existing page TXT files.

  Example:

    shakeeb-ocr "/Books/My Book" \
        --range 101-200 \
        --combine-only

  This is useful after manually correcting individual page TXT
  files.


--no-combine

  OCR pages but do not create/update the combined TXT.

  Example:

    shakeeb-ocr "/Books/My Book" --no-combine


--dry-run

  Show what would be processed without performing OCR or
  modifying files.


-h, --help

  Show this help.


RESUMING INTERRUPTED JOBS
=========================

This is the normal recovery workflow.

Suppose you start:

  shakeeb-ocr "/Books/My Book"

and the network disconnects after page 437.

Simply run:

  shakeeb-ocr "/Books/My Book"

again.

Pages 1-437 that already have successful TXT files will be
skipped. The script will continue with the remaining pages.

For a known range:

  shakeeb-ocr "/Books/My Book" --range 401-500

The script will process only that range and skip any pages
already completed.


FORCE RE-OCR
============

To deliberately OCR pages again:

  shakeeb-ocr "/Books/My Book" --range 401-500 --force


REBUILD COMBINED TEXT
=====================

If you manually edit page TXT files, you do not need to
run OCR again.

Use:

  shakeeb-ocr "/Books/My Book" \
      --range 401-500 \
      --combine-only


FULL COMBINED FILE
==================

To combine all successfully OCR'd pages:

  shakeeb-ocr "/Books/My Book" --combine-only


IMPORTANT
=========

The original PNG files are never modified.

All generated OCR files are kept under:

  shakeeb-ocr/


REQUIREMENTS
============

The following commands must be available:

  bash
  python3
  lens_scan

The script uses python3 only to perform reliable natural
sorting of filenames.

Make the script executable:

  chmod +x shakeeb-ocr


OPTIONAL: INSTALL AS A COMMAND
==============================

Put the script somewhere in your PATH, for example:

  ~/bin/shakeeb-ocr

Then:

  chmod +x ~/bin/shakeeb-ocr

and run it from anywhere:

  shakeeb-ocr "/path/to/book"


EOF
}

# ------------------------------------------------------------
# Error helper
# ------------------------------------------------------------

die() {
    echo
    echo "ERROR: $*" >&2
    echo
    exit 1
}

# ------------------------------------------------------------
# Parse arguments
# ------------------------------------------------------------

if [ "$#" -eq 0 ]; then
    show_help
    exit 1
fi

DIR=""

while [ "$#" -gt 0 ]; do
    case "$1" in

        -h|--help)
            show_help
            exit 0
            ;;

        -r|--range)
            [ "$#" -ge 2 ] || die "--range requires START-END"
            RANGE="$2"

            if [[ ! "$RANGE" =~ ^[0-9]+-[0-9]+$ ]]; then
                die "Invalid range '$RANGE'. Use START-END, e.g. 101-200."
            fi

            RANGE_START="${RANGE%-*}"
            RANGE_END="${RANGE#*-}"

            RANGE_START=$((10#$RANGE_START))
            RANGE_END=$((10#$RANGE_END))

            [ "$RANGE_START" -ge 1 ] || die "Range must start at 1 or higher."
            [ "$RANGE_END" -ge "$RANGE_START" ] ||
                die "Range end must be greater than or equal to range start."

            shift 2
            ;;

        -w|--workers)
            [ "$#" -ge 2 ] || die "--workers requires a number"
            WORKERS="$2"
            [[ "$WORKERS" =~ ^[1-9][0-9]*$ ]] ||
                die "Workers must be a positive integer."
            shift 2
            ;;

        -c|--ocr-concurrency)
            [ "$#" -ge 2 ] || die "--ocr-concurrency requires a number"
            OCR_CONCURRENCY="$2"
            [[ "$OCR_CONCURRENCY" =~ ^[1-9][0-9]*$ ]] ||
                die "OCR concurrency must be a positive integer."
            shift 2
            ;;

        --retries)
            [ "$#" -ge 2 ] || die "--retries requires a number"
            RETRIES="$2"
            [[ "$RETRIES" =~ ^[1-9][0-9]*$ ]] ||
                die "Retries must be a positive integer."
            shift 2
            ;;

        --force)
            FORCE=1
            shift
            ;;

        --combine-only)
            COMBINE_ONLY=1
            shift
            ;;

        --no-combine)
            NO_COMBINE=1
            shift
            ;;

        --dry-run)
            DRY_RUN=1
            shift
            ;;

        -*)
            die "Unknown option '$1'. Use --help."
            ;;

        *)
            if [ -n "$DIR" ]; then
                die "Only one folder may be specified."
            fi

            DIR="$1"
            shift
            ;;

    esac
done

[ -n "$DIR" ] || die "No folder specified."

# ------------------------------------------------------------
# Validate dependencies
# ------------------------------------------------------------

command -v lens_scan >/dev/null 2>&1 ||
    die "'lens_scan' was not found in PATH."

command -v python3 >/dev/null 2>&1 ||
    die "'python3' was not found in PATH."

command -v xargs >/dev/null 2>&1 ||
    die "'xargs' was not found in PATH."

# ------------------------------------------------------------
# Resolve absolute directory
# ------------------------------------------------------------

[ -d "$DIR" ] || die "Folder not found: $DIR"

DIR="$(cd "$DIR" && pwd)"

FOLDER_NAME="$(basename "$DIR")"

OC_DIR="$DIR/shakeeb-ocr"
PAGES_DIR="$OC_DIR/pages"
COMBINED_DIR="$OC_DIR/combined"

mkdir -p "$PAGES_DIR" "$COMBINED_DIR"

# ------------------------------------------------------------
# Collect PNG files in natural order
# ------------------------------------------------------------

PNG_FILES=()

while IFS= read -r -d '' f; do
    PNG_FILES+=("$f")
done < <(
    find "$DIR" \
        -maxdepth 1 \
        -type f \
        \( -iname '*.png' \) \
        -print0 |
    python3 -c '
import sys, re

files = sys.stdin.buffer.read().split(b"\0")
files = [f for f in files if f]

def natural_key(value):
    parts = re.split(rb"([0-9]+)", value)
    result = []
    for part in parts:
        if part.isdigit():
            result.append((0, int(part)))
        else:
            result.append((1, part.lower()))
    return result

files.sort(key=natural_key)

sys.stdout.buffer.write(b"\0".join(files))
if files:
    sys.stdout.buffer.write(b"\0")
'
)

TOTAL_PAGES="${#PNG_FILES[@]}"

[ "$TOTAL_PAGES" -gt 0 ] ||
    die "No PNG files found in '$DIR'."

# ------------------------------------------------------------
# Determine selected range
# ------------------------------------------------------------

if [ -n "$RANGE_START" ]; then
    SELECT_START="$RANGE_START"
    SELECT_END="$RANGE_END"
else
    SELECT_START=1
    SELECT_END="$TOTAL_PAGES"
fi

[ "$SELECT_START" -le "$TOTAL_PAGES" ] ||
    die "Range starts at page $SELECT_START, but only $TOTAL_PAGES PNG files exist."

if [ "$SELECT_END" -gt "$TOTAL_PAGES" ]; then
    echo "Warning: requested end page $SELECT_END exceeds available pages."
    echo "Using page $TOTAL_PAGES instead."
    SELECT_END="$TOTAL_PAGES"
fi

REQUESTED_COUNT=$((SELECT_END - SELECT_START + 1))

# ------------------------------------------------------------
# Create selected-page array
# ------------------------------------------------------------

SELECTED_FILES=()

for ((i=SELECT_START-1; i<SELECT_END; i++)); do
    SELECTED_FILES+=("${PNG_FILES[$i]}")
done

# ------------------------------------------------------------
# Print summary
# ------------------------------------------------------------

echo
echo "============================================================"
echo " Shakeeb OCR"
echo "============================================================"
echo "Folder:             $DIR"
echo "PNG files found:    $TOTAL_PAGES"
echo "Selected range:     $SELECT_START-$SELECT_END"
echo "Pages selected:     $REQUESTED_COUNT"
echo "Workers:             $WORKERS"
echo "OCR concurrency:     $OCR_CONCURRENCY"
echo "Retries per page:    $RETRIES"
echo "Output directory:    $OC_DIR"
echo "============================================================"
echo

# ------------------------------------------------------------
# Dry run
# ------------------------------------------------------------

if [ "$DRY_RUN" -eq 1 ]; then
    echo "DRY RUN — nothing will be changed."
    echo

    for f in "${SELECTED_FILES[@]}"; do
        base="$(basename "$f")"
        name="${base%.*}"
        out="$PAGES_DIR/$name.txt"

        if [ -s "$out" ] && [ "$FORCE" -eq 0 ]; then
            echo "SKIP   $base"
        else
            echo "OCR    $base"
        fi
    done

    exit 0
fi

# ------------------------------------------------------------
# Worker function
# ------------------------------------------------------------

process_file() {
    local f="$1"
    local base
    local name
    local out
    local tmp
    local attempt

    base="$(basename "$f")"
    name="${base%.*}"
    out="$PAGES_DIR/$name.txt"

    if [ -s "$out" ] && [ "$FORCE" -eq 0 ]; then
        echo "SKIP: $base"
        return 0
    fi

    for ((attempt=1; attempt<=RETRIES; attempt++)); do

        echo "OCR [$attempt/$RETRIES]: $base"

        tmp="$(mktemp "$PAGES_DIR/.${name}.XXXXXX")"

        if lens_scan \
            -q \
            --concurrency "$OCR_CONCURRENCY" \
            "$f" \
            ur \
            > "$tmp"
        then
            if [ -s "$tmp" ]; then
                mv -f "$tmp" "$out"
                echo "DONE: $base"
                return 0
            fi
        fi

        rm -f "$tmp"

        echo "FAIL [$attempt/$RETRIES]: $base"

        if [ "$attempt" -lt "$RETRIES" ]; then
            sleep 2
        fi
    done

    echo "FAILED: $base"
    return 1
}

export -f process_file

# Export variables required by child shells
export PAGES_DIR
export RETRIES
export WORKERS
export OCR_CONCURRENCY
export FORCE

# ------------------------------------------------------------
# OCR
# ------------------------------------------------------------

if [ "$COMBINE_ONLY" -eq 0 ]; then

    echo "Starting OCR..."
    echo

    printf '%s\0' "${SELECTED_FILES[@]}" |
        xargs -0 -P "$WORKERS" -I {} \
        bash -c 'process_file "$1"' _ {}

    echo
    echo "OCR pass complete."
    echo

else
    echo "Combine-only mode: skipping OCR."
    echo
fi

# ------------------------------------------------------------
# Count successful pages
# ------------------------------------------------------------

SUCCESS_COUNT=0
FAILED_COUNT=0

for f in "${SELECTED_FILES[@]}"; do
    base="$(basename "$f")"
    name="${base%.*}"
    out="$PAGES_DIR/$name.txt"

    if [ -s "$out" ]; then
        SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
    else
        FAILED_COUNT=$((FAILED_COUNT + 1))
    fi
done

# ------------------------------------------------------------
# Combined output filename
# ------------------------------------------------------------

# Determine padding based on total number of pages.
PAD_WIDTH="${#TOTAL_PAGES}"

if [ "$PAD_WIDTH" -lt 3 ]; then
    PAD_WIDTH=3
fi

printf -v PAD_START "%0${PAD_WIDTH}d" "$SELECT_START"
printf -v PAD_END "%0${PAD_WIDTH}d" "$SELECT_END"

if [ "$SUCCESS_COUNT" -eq "$REQUESTED_COUNT" ]; then
    PAGE_DESCRIPTION="${SUCCESS_COUNT} pages"
else
    PAGE_DESCRIPTION="${SUCCESS_COUNT} of ${REQUESTED_COUNT} pages"
fi

COMBINED_FILE="$COMBINED_DIR/${FOLDER_NAME} [p${PAD_START}-p${PAD_END}] (${PAGE_DESCRIPTION}).txt"

# ------------------------------------------------------------
# Combine
# ------------------------------------------------------------

if [ "$NO_COMBINE" -eq 0 ]; then

    echo "Combining OCR text..."
    echo

    # Write to a temporary file first.
    # This prevents an interrupted combine from leaving a
    # partially written final file.
    COMBINED_TMP="$COMBINED_DIR/.combined-$$.tmp"

    rm -f "$COMBINED_TMP"

    for f in "${SELECTED_FILES[@]}"; do

        base="$(basename "$f")"
        name="${base%.*}"
        out="$PAGES_DIR/$name.txt"

        if [ -s "$out" ]; then
            {
                echo "============================================================"
                echo "Page: $base"
                echo "============================================================"
                cat "$out"
                echo
                echo
            } >> "$COMBINED_TMP"
        fi

    done

    mv -f "$COMBINED_TMP" "$COMBINED_FILE"

    echo "Combined file:"
    echo "  $COMBINED_FILE"
    echo

else
    echo "Skipping combined TXT (--no-combine)."
    echo
fi

# ------------------------------------------------------------
# Final summary
# ------------------------------------------------------------

echo "============================================================"
echo " COMPLETE"
echo "============================================================"
echo "Selected pages:     $REQUESTED_COUNT"
echo "Successful OCR:     $SUCCESS_COUNT"
echo "Failed/missing:     $FAILED_COUNT"

if [ "$NO_COMBINE" -eq 0 ]; then
    echo "Combined output:    $COMBINED_FILE"
fi

echo "Page OCR directory: $PAGES_DIR"
echo "============================================================"

if [ "$FAILED_COUNT" -gt 0 ]; then
    echo
    echo "The following pages still need OCR:"
    echo

    page_number=0

    for f in "${PNG_FILES[@]}"; do
        page_number=$((page_number + 1))

        if [ "$page_number" -lt "$SELECT_START" ] ||
           [ "$page_number" -gt "$SELECT_END" ]; then
            continue
        fi

        base="$(basename "$f")"
        name="${base%.*}"
        out="$PAGES_DIR/$name.txt"

        if [ ! -s "$out" ]; then
            echo "  Page $page_number: $base"
        fi
    done

    echo
    echo "Simply run the same command again to retry them."
    echo
fi

exit 0