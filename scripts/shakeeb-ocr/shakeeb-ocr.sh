#!/usr/bin/env bash

# ============================================================
# Shakeeb OCR
#
# OCR PNG/JPG pages or PDF documents using lens_scan.
#
# Folder input:
#   shakeeb-ocr.sh "/path/to/folder"
#
# PDF input:
#   shakeeb-ocr.sh "/path/to/book.pdf"
#
# PDF files are first converted to PNG pages using pdftoppm.
# The PNGs are then processed by the same OCR pipeline.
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
DPI=300

RANGE_START=""
RANGE_END=""

FORCE=0
FORCE_CONVERT=0
COMBINE_ONLY=0
NO_COMBINE=0
CONVERT_ONLY=0
DRY_RUN=0

INPUT=""

# ------------------------------------------------------------
# Help
# ------------------------------------------------------------

show_help() {
cat <<'EOF'

SHAKEEB OCR
===========

OCR PNG/JPG images or PDF documents using lens_scan.

PDF files are automatically converted to PNG pages first.


USAGE
=====

  shakeeb-ocr.sh INPUT [OPTIONS]


INPUT
=====

INPUT can be either:

  1. A folder containing page images

     shakeeb-ocr.sh "/Books/My Book"

  2. A PDF file

     shakeeb-ocr.sh "/Books/My Book.pdf"

On Windows + Git Bash, prefer:

  shakeeb-ocr.sh "C:/Books/My Book.pdf"

instead of:

  shakeeb-ocr.sh "C:\Books\My Book.pdf"


PDF PROCESSING
==============

When a PDF is supplied, Shakeeb OCR first creates a folder
next to the PDF containing PNG page images.

Example:

  DARS_E_ILM_US_SIGHA.pdf

becomes:

  DARS_E_ILM_US_SIGHA/
      page-1.png
      page-2.png
      page-3.png
      ...
      shakeeb-ocr/
          pages/
          combined/


The PDF is converted at 300 DPI by default.

Change this with:

  --dpi 200
  --dpi 300
  --dpi 400


EXAMPLES
========

OCR an entire folder:

  shakeeb-ocr.sh "/Books/My Book"


OCR a PDF:

  shakeeb-ocr.sh "/Books/My Book.pdf"


OCR only pages 101-200:

  shakeeb-ocr.sh "/Books/My Book" --range 101-200


OCR pages 101-200 from a PDF:

  shakeeb-ocr.sh "/Books/My Book.pdf" --range 101-200


Use 6 parallel OCR workers:

  shakeeb-ocr.sh "/Books/My Book" --workers 6


PDF at 400 DPI:

  shakeeb-ocr.sh "/Books/My Book.pdf" --dpi 400


Retry a range:

  shakeeb-ocr.sh "/Books/My Book.pdf" --range 401-500


Force re-OCR:

  shakeeb-ocr.sh "/Books/My Book" --range 401-500 --force


Rebuild combined TXT without OCR:

  shakeeb-ocr.sh "/Books/My Book" \
      --range 401-500 \
      --combine-only


Convert PDF to PNG only:

  shakeeb-ocr.sh "/Books/My Book.pdf" --convert-only


OPTIONS
=======

-r, --range START-END

  Process only the specified page range.

  Example:

    --range 101-200

  Page numbers are 1-based and refer to the naturally sorted
  image pages.

  If a PDF is supplied, the range controls OCR processing.
  The PDF is still converted first so that the complete image
  set is available for later/resumable processing.


-w, --workers N

  Number of pages processed simultaneously.

  Default: 4

  Example:

    --workers 6


-c, --ocr-concurrency N

  Value passed to lens_scan's --concurrency option.

  Default: 1

  Total OCR load is approximately:

    workers × OCR concurrency

  Start conservatively.

  Example:

    --ocr-concurrency 2


--retries N

  Number of OCR attempts for each failed page.

  Default: 3

  Example:

    --retries 5


--dpi N

  Resolution used when converting PDF pages to PNG.

  Default: 300

  Higher DPI can improve OCR quality but produces larger
  images and requires more processing.

  Example:

    --dpi 400


--force

  Re-OCR pages even if their TXT files already exist.

  Example:

    shakeeb-ocr.sh "/Books/My Book" \
        --range 101-200 \
        --force


--force-convert

  Force PDF → PNG conversion again even if the PDF was
  previously converted.

  Normally the script reuses an existing compatible
  conversion.


--combine-only

  Do not perform OCR.

  Rebuild the combined TXT from existing page TXT files.

  Example:

    shakeeb-ocr.sh "/Books/My Book" \
        --range 101-200 \
        --combine-only


--no-combine

  OCR pages but do not create/update the combined TXT.


--convert-only

  For PDF input: convert PDF to PNG but do not perform OCR.


--dry-run

  Show what would be processed without modifying anything.


-h, --help

  Show this help.


RESUMING INTERRUPTED OCR
========================

Shakeeb OCR is designed to resume safely.

For example:

  shakeeb-ocr.sh "/Books/My Book.pdf"

Suppose OCR successfully completes pages 1-437 and then
the network connection fails.

Simply run the same command again:

  shakeeb-ocr.sh "/Books/My Book.pdf"

Existing successful TXT files are skipped.

The remaining pages are processed.


RANGE RECOVERY
==============

You can also target a specific range:

  shakeeb-ocr.sh "/Books/My Book.pdf" \
      --range 401-500

If pages 401-450 are already complete, they are skipped and
the script continues with the missing pages.


FORCE RE-OCR
============

To deliberately redo pages:

  shakeeb-ocr.sh "/Books/My Book" \
      --range 401-500 \
      --force


COMBINING
=========

Individual OCR files are stored under:

  shakeeb-ocr/pages/


Combined files are stored under:

  shakeeb-ocr/combined/


For a complete 850-page book:

  My Book [p001-p850] (850 pages).txt


For pages 101-200:

  My Book [p101-p200] (100 pages).txt


If 97 of 100 pages succeeded:

  My Book [p101-p200] (97 of 100 pages).txt


After rerunning and completing all pages:

  My Book [p101-p200] (100 pages).txt


The combined TXT is generated from the individual page TXT
files. Therefore manually correcting a page is safe.

After editing a page TXT, rebuild the combined file with:

  --combine-only


PAGE ORDER
==========

Files are sorted naturally.

For example:

  page-1.png
  page-2.png
  page-3.png
  ...
  page-9.png
  page-10.png
  page-11.png

NOT:

  page-1.png
  page-10.png
  page-11.png
  page-2.png


OUTPUT STRUCTURE
================

For an existing image folder:

  My Book/
  ├── page-1.png
  ├── page-2.png
  ├── ...
  │
  └── shakeeb-ocr/
      ├── pages/
      │   ├── page-1.txt
      │   ├── page-2.txt
      │   └── ...
      │
      └── combined/
          └── My Book [p001-p850] (850 pages).txt


For a PDF:

  My Book.pdf
  │
  └── My Book/
      ├── page-1.png
      ├── page-2.png
      ├── ...
      │
      └── shakeeb-ocr/
          ├── pages/
          └── combined/


ORIGINAL FILES
==============

Original PDFs and existing images are never modified.

Generated PDF page images are kept because they are useful
for inspection and future OCR.


REQUIRED SOFTWARE
=================

The following must be available:

  • Bash
  • Python 3
  • lens_scan
  • Poppler / pdftoppm (required for PDF input)


CHECK INSTALLATION
==================

Check Bash:

  bash --version


Check Python:

  python3 --version

If python3 is unavailable, the script also looks for:

  python --version


Check lens_scan:

  lens_scan --help


Check Poppler:

  pdftoppm -v


INSTALLING POPPLER
==================

macOS:

  brew install poppler


Ubuntu/Debian:

  sudo apt install poppler-utils


Windows:

  Install a Poppler build and make sure pdftoppm.exe is in
  PATH.

Then restart Git Bash and run:

  pdftoppm -v


WINDOWS + GIT BASH
==================

The script is a Bash script and should be saved as:

  shakeeb-ocr.sh

It is intended to work directly from Git Bash.

Make executable:

  chmod +x shakeeb-ocr.sh


Run:

  ./shakeeb-ocr.sh "C:/Books/My Book.pdf"


You can also put it somewhere in your PATH and run:

  shakeeb-ocr.sh "C:/Books/My Book.pdf"


NOTE:

Git Bash works best with Windows paths written using forward
slashes:

  C:/Books/My Book.pdf

rather than:

  C:\Books\My Book.pdf


INSTALL AS A COMMAND
====================

For example, create:

  ~/bin/

Put shakeeb-ocr.sh there:

  ~/bin/shakeeb-ocr.sh

Then:

  chmod +x ~/bin/shakeeb-ocr.sh

Add ~/bin to PATH if necessary.

After that:

  shakeeb-ocr.sh "/path/to/book.pdf"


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

            [ "$RANGE_START" -ge 1 ] ||
                die "Range must start at 1 or higher."

            [ "$RANGE_END" -ge "$RANGE_START" ] ||
                die "Range end must be >= range start."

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
            [ "$#" -ge 2 ] ||
                die "--ocr-concurrency requires a number"

            OCR_CONCURRENCY="$2"

            [[ "$OCR_CONCURRENCY" =~ ^[1-9][0-9]*$ ]] ||
                die "OCR concurrency must be a positive integer."

            shift 2
            ;;

        --retries)
            [ "$#" -ge 2 ] ||
                die "--retries requires a number"

            RETRIES="$2"

            [[ "$RETRIES" =~ ^[1-9][0-9]*$ ]] ||
                die "Retries must be a positive integer."

            shift 2
            ;;

        --dpi)
            [ "$#" -ge 2 ] ||
                die "--dpi requires a number"

            DPI="$2"

            [[ "$DPI" =~ ^[1-9][0-9]*$ ]] ||
                die "DPI must be a positive integer."

            shift 2
            ;;

        --force)
            FORCE=1
            shift
            ;;

        --force-convert)
            FORCE_CONVERT=1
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

        --convert-only)
            CONVERT_ONLY=1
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
            if [ -n "$INPUT" ]; then
                die "Only one input file/folder may be specified."
            fi

            INPUT="$1"
            shift
            ;;

    esac

done

[ -n "$INPUT" ] || die "No input specified."

# ------------------------------------------------------------
# Windows/Git Bash path normalization
#
# Converts C:\Something\file.pdf → C:/Something/file.pdf
# when the input looks like a Windows drive path.
# ------------------------------------------------------------

if [[ "$INPUT" =~ ^[A-Za-z]:\\ ]]; then
    INPUT="${INPUT//\\//}"
fi

# ------------------------------------------------------------
# Find Python
# ------------------------------------------------------------

PYTHON_BIN=""

if command -v python3 >/dev/null 2>&1; then
    PYTHON_BIN="$(command -v python3)"
elif command -v python >/dev/null 2>&1; then
    PYTHON_BIN="$(command -v python)"
else
    die "Python 3 was not found. Install Python 3 and ensure it is in PATH."
fi

# ------------------------------------------------------------
# Determine input type
# ------------------------------------------------------------

if [ -d "$INPUT" ]; then

    INPUT_TYPE="folder"
    SOURCE_DIR="$(cd "$INPUT" && pwd)"
    SOURCE_NAME="$(basename "$SOURCE_DIR")"

elif [ -f "$INPUT" ]; then

    case "${INPUT,,}" in

        *.pdf)
            INPUT_TYPE="pdf"
            ;;

        *)
            die "Input file is not a PDF. Provide a folder or .pdf file."
            ;;

    esac

    INPUT="$(cd "$(dirname "$INPUT")" && pwd)/$(basename "$INPUT")"

    PDF_DIR="$(dirname "$INPUT")"
    PDF_FILE="$(basename "$INPUT")"
    PDF_BASE="${PDF_FILE%.*}"

    SOURCE_DIR="$PDF_DIR/$PDF_BASE"
    SOURCE_NAME="$PDF_BASE"

else

    die "Input not found: $INPUT"

fi

# ------------------------------------------------------------
# Dependency checks
# ------------------------------------------------------------

command -v xargs >/dev/null 2>&1 ||
    die "'xargs' was not found."

if [ "$INPUT_TYPE" = "pdf" ]; then

    command -v pdftoppm >/dev/null 2>&1 ||
        die "'pdftoppm' was not found. Install Poppler."

fi

if [ "$COMBINE_ONLY" -eq 0 ] && [ "$CONVERT_ONLY" -eq 0 ]; then

    command -v lens_scan >/dev/null 2>&1 ||
        die "'lens_scan' was not found in PATH."

fi

# ------------------------------------------------------------
# PDF → PNG
# ------------------------------------------------------------

if [ "$INPUT_TYPE" = "pdf" ]; then

    mkdir -p "$SOURCE_DIR"

    CONVERSION_MARKER="$SOURCE_DIR/.shakeeb-pdf-conversion"

    PDF_SIZE="$(wc -c < "$INPUT" | tr -d ' ')"

    # Windows/POSIX portability:
    PDF_MTIME="$(stat -c %Y "$INPUT" 2>/dev/null || stat -f %m "$INPUT" 2>/dev/null || echo 0)"

    CURRENT_SIGNATURE="${PDF_SIZE}:${PDF_MTIME}:${DPI}"

    NEED_CONVERSION=1

    if [ "$FORCE_CONVERT" -eq 0 ] &&
       [ -f "$CONVERSION_MARKER" ]; then

        STORED_SIGNATURE="$(cat "$CONVERSION_MARKER" 2>/dev/null || true)"

        if [ "$STORED_SIGNATURE" = "$CURRENT_SIGNATURE" ]; then

            if find "$SOURCE_DIR" \
                -maxdepth 1 \
                -type f \
                -iname '*.png' \
                -print -quit |
                grep -q .
            then
                NEED_CONVERSION=0
            fi

        fi

    fi

    echo
    echo "============================================================"
    echo " PDF INPUT"
    echo "============================================================"
    echo "PDF:                $INPUT"
    echo "Image directory:    $SOURCE_DIR"
    echo "DPI:                $DPI"
    echo "============================================================"
    echo

    if [ "$NEED_CONVERSION" -eq 1 ]; then

        if [ "$DRY_RUN" -eq 1 ]; then

            echo "DRY RUN: PDF would be converted to PNG."
            echo
            exit 0

        fi

        echo "Converting PDF to PNG..."
        echo

        TEMP_DIR="${SOURCE_DIR}.shakeeb-tmp-$$"

        rm -rf "$TEMP_DIR"
        mkdir -p "$TEMP_DIR"

        # pdftoppm creates:
        #
        #   page-1.png
        #   page-2.png
        #   ...
        #
        if ! pdftoppm \
            -png \
            -r "$DPI" \
            "$INPUT" \
            "$TEMP_DIR/page"
        then

            rm -rf "$TEMP_DIR"

            die "PDF → PNG conversion failed."

        fi

        # Remove old PNGs only after successful conversion.
        find "$SOURCE_DIR" \
            -maxdepth 1 \
            -type f \
            -iname '*.png' \
            -delete

        # Move newly generated PNGs into place.
        find "$TEMP_DIR" \
            -maxdepth 1 \
            -type f \
            -iname '*.png' \
            -exec mv -f {} "$SOURCE_DIR/" \;

        rm -rf "$TEMP_DIR"

        printf '%s\n' "$CURRENT_SIGNATURE" > "$CONVERSION_MARKER"

        echo
        echo "PDF conversion complete."

    else

        echo "Existing PDF → PNG conversion is compatible."
        echo "Reusing existing images."

    fi

    echo

fi

# ------------------------------------------------------------
# Convert-only mode
# ------------------------------------------------------------

if [ "$CONVERT_ONLY" -eq 1 ]; then

    echo "Conversion complete."
    echo
    echo "Images:"
    echo "  $SOURCE_DIR"
    echo

    exit 0

fi

# ------------------------------------------------------------
# OCR directories
# ------------------------------------------------------------

OC_DIR="$SOURCE_DIR/shakeeb-ocr"
PAGES_DIR="$OC_DIR/pages"
COMBINED_DIR="$OC_DIR/combined"

mkdir -p "$PAGES_DIR" "$COMBINED_DIR"

# ------------------------------------------------------------
# Collect images
#
# Supports PNG and JPG/JPEG.
# ------------------------------------------------------------

IMAGE_FILES=()

while IFS= read -r -d '' f; do
    IMAGE_FILES+=("$f")
done < <(

    find "$SOURCE_DIR" \
        -maxdepth 1 \
        -type f \
        \( \
            -iname '*.png' \
            -o -iname '*.jpg' \
            -o -iname '*.jpeg' \
        \) \
        -print0 |

    "$PYTHON_BIN" -c '
import sys
import re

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

TOTAL_PAGES="${#IMAGE_FILES[@]}"

[ "$TOTAL_PAGES" -gt 0 ] ||
    die "No PNG/JPG/JPEG images found in '$SOURCE_DIR'."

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
    die "Range starts at page $SELECT_START, but only $TOTAL_PAGES images exist."

if [ "$SELECT_END" -gt "$TOTAL_PAGES" ]; then

    echo "Warning: requested end page $SELECT_END exceeds"
    echo "available pages ($TOTAL_PAGES)."
    echo "Using page $TOTAL_PAGES instead."

    SELECT_END="$TOTAL_PAGES"

fi

REQUESTED_COUNT=$((SELECT_END - SELECT_START + 1))

# ------------------------------------------------------------
# Selected files
# ------------------------------------------------------------

SELECTED_FILES=()

for ((i=SELECT_START-1; i<SELECT_END; i++)); do
    SELECTED_FILES+=("${IMAGE_FILES[$i]}")
done

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

echo
echo "============================================================"
echo " Shakeeb OCR"
echo "============================================================"
echo "Input:              $INPUT"
echo "Input type:         $INPUT_TYPE"
echo "Image directory:    $SOURCE_DIR"
echo "Images found:       $TOTAL_PAGES"
echo "Selected range:     $SELECT_START-$SELECT_END"
echo "Pages selected:     $REQUESTED_COUNT"
echo "Workers:            $WORKERS"
echo "OCR concurrency:    $OCR_CONCURRENCY"
echo "Retries per page:   $RETRIES"
echo "Output directory:   $OC_DIR"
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
# OCR worker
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

    # Existing successful OCR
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

export PAGES_DIR
export RETRIES
export OCR_CONCURRENCY
export FORCE

# ------------------------------------------------------------
# OCR
# ------------------------------------------------------------

if [ "$COMBINE_ONLY" -eq 0 ]; then

    echo "Starting OCR..."
    echo

    printf '%s\0' "${SELECTED_FILES[@]}" |

        xargs \
            -0 \
            -P "$WORKERS" \
            -I {} \
            bash -c 'process_file "$1"' _ {}

    echo
    echo "OCR pass complete."
    echo

else

    echo "Combine-only mode: skipping OCR."
    echo

fi

# ------------------------------------------------------------
# Count successful/missing pages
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
# Combined filename
# ------------------------------------------------------------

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

COMBINED_FILE="$COMBINED_DIR/${SOURCE_NAME} [p${PAD_START}-p${PAD_END}] (${PAGE_DESCRIPTION}).txt"

# ------------------------------------------------------------
# Combine
# ------------------------------------------------------------

if [ "$NO_COMBINE" -eq 0 ]; then

    echo "Combining OCR text..."
    echo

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

# ------------------------------------------------------------
# Report failures
# ------------------------------------------------------------

if [ "$FAILED_COUNT" -gt 0 ]; then

    echo
    echo "Pages still needing OCR:"
    echo

    page_number=0

    for f in "${IMAGE_FILES[@]}"; do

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
    echo "Run the same command again to retry these pages."
    echo

fi

exit 0