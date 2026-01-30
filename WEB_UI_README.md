# Chrome Lens OCR - Web UI

A web interface for batch OCR processing using Google Lens API. Extract text from image folders or PDF files with ease.

## Requirements

| Requirement | Version | Notes |
|-------------|---------|-------|
| Node.js | >= 20.0.0 | Required for `sharp` and `pdf-to-img` |
| npm | >= 9.0.0 | Comes with Node.js |
| OS | Windows, macOS, Linux | Tested on Windows 10/11 |

### Exact Versions Tested

```
Node.js: v20.19.6
npm: 10.8.2
```

## Quick Start

### Windows

1. **Double-click `start.bat`** - This will:
   - Check your Node.js version
   - Install dependencies if needed
   - Start the web server

2. **Open http://localhost:3847** in your browser

### All Platforms (Command Line)

```bash
# Clone the repository
git clone https://github.com/your-repo/chrome-lens-ocr-mod.git
cd chrome-lens-ocr-mod

# Option 1: Use the setup script (recommended)
npm run setup

# Option 2: Manual setup
npm install
npm run web
```

Then open **http://localhost:3847** in your browser.

## Usage

### Mode 1: Folder Processing

Process a folder containing image files (JPG, PNG, GIF, WebP).

1. Click the **Folder** tab
2. Enter the **full path** to your images folder:
   - Windows: `C:\Users\YourName\Pictures\scanned_pages`
   - Mac/Linux: `/home/user/pictures/scanned_pages`
3. (Optional) Expand **Advanced Options** to adjust delay
4. Click **Process**

**Output:**
- Individual `.txt` files next to each image
- `consolidated.txt` with all text combined

### Mode 2: PDF Processing

Upload a PDF and extract text from all pages.

1. Click the **PDF Upload** tab
2. Drag & drop a PDF file, or click to browse
3. (Optional) Adjust delay in **Advanced Options**
4. Click **Process PDF**

**Output (in `web/uploads/<timestamp>/`):**
- `images/` - PNG images of each page
- `page_0001.txt`, `page_0002.txt`, etc.
- `consolidated.txt` - All pages combined

## Configuration

### Delay Between Requests

Default delays are set to avoid rate limiting:
- **Folder mode:** 1000ms (1 second)
- **PDF mode:** 1500ms (1.5 seconds)

If you get rate limited, increase the delay to 2000-3000ms.

### Proxy (Optional)

For high-volume usage, you can route requests through a proxy:
- Enter proxy URL: `http://user:pass@host:port`
- Leave empty for direct connection (recommended for most users)

## Troubleshooting

### "Lens returned a non-200 status code"

This means Google rate-limited your requests. The app will:
1. Automatically retry up to 3 times
2. Use exponential backoff (5s → 15s → 45s)

**To reduce rate limiting:**
- Increase delay to 2000-3000ms
- Process smaller batches (30-50 images at a time)
- Delete `cookies.json` and try again

### "Node.js version not supported"

The `sharp` library requires Node.js 20+. Upgrade using:
- **nvm (recommended):** `nvm install 20 && nvm use 20`
- **Direct download:** https://nodejs.org/

### PDF conversion fails

Make sure the PDF isn't password-protected or corrupted. The `pdf-to-img` library handles most standard PDFs.

## Dependencies

| Package | Version | Purpose |
|---------|---------|---------|
| express | ^4.22.1 | Web server |
| sharp | ^0.33.2 | Image processing |
| pdf-to-img | ^4.2.0 | PDF to image conversion |
| multer | ^1.4.5-lts.1 | File upload handling |
| undici | ^5.28.3 | HTTP client with proxy support |
| file-type | ^19.0.0 | File type detection |
| image-dimensions | ^2.3.0 | Image dimension reading |
| set-cookie-parser | ^2.6.0 | Cookie handling |

## API Endpoints

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/` | GET | Web UI |
| `/api/ocr?folder=...&delay=...` | GET (SSE) | Process folder |
| `/api/pdf` | POST (SSE) | Upload and process PDF |
| `/api/health` | GET | Health check |

## License

ISC

## Credits

- Original library: [dimdenGD/chrome-lens-ocr](https://github.com/dimdenGD/chrome-lens-ocr)
- Web UI and batch processing: Custom modifications

