# Shakeeb OCR

A Bash-based OCR utility for processing scanned books and documents
using `lens_scan`.

Shakeeb OCR can:

- OCR PNG/JPG/JPEG page images
- Accept PDF files directly
- Convert PDFs to PNG pages using Poppler's `pdftoppm`
- Process an entire document or a specific page range
- Resume interrupted OCR jobs
- Automatically skip pages already successfully OCR'd
- Retry failed OCR requests
- Run multiple pages in parallel
- Keep individual page OCR results
- Generate combined TXT files
- Rebuild combined TXT without running OCR again
- Safely handle filenames containing spaces
- Work from Windows Git Bash, Linux, and macOS


# Quick Start

## 1. Install the requirements

### Required

You need:

- Bash
- `lens_scan`
- Poppler (`pdftoppm`) — only required when processing PDFs

The current version of Shakeeb OCR does **not** require Python.

### Windows

Shakeeb OCR is designed to work with **Git Bash** on Windows.

Install:

1. Git for Windows / Git Bash
2. `lens_scan`
3. Poppler and make sure `pdftoppm.exe` is in `PATH`

Then restart Git Bash.

Check:

```bash
lens_scan --help
pdftoppm -v