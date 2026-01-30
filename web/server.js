#!/usr/bin/env node

import express from 'express';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { ProxyAgent } from 'undici';
import multer from 'multer';
import { pdf } from 'pdf-to-img';
import Lens from '../src/index.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const app = express();
const PORT = process.env.PORT || 3847;

// Create uploads directory
const uploadsDir = path.join(__dirname, 'uploads');
if (!fs.existsSync(uploadsDir)) {
    fs.mkdirSync(uploadsDir, { recursive: true });
}

// Configure multer for PDF uploads
const storage = multer.diskStorage({
    destination: (req, file, cb) => {
        const uploadId = Date.now().toString();
        const uploadPath = path.join(uploadsDir, uploadId);
        fs.mkdirSync(uploadPath, { recursive: true });
        req.uploadPath = uploadPath;
        req.uploadId = uploadId;
        cb(null, uploadPath);
    },
    filename: (req, file, cb) => {
        cb(null, file.originalname);
    }
});

const upload = multer({
    storage,
    fileFilter: (req, file, cb) => {
        if (file.mimetype === 'application/pdf') {
            cb(null, true);
        } else {
            cb(new Error('Only PDF files are allowed'), false);
        }
    },
    limits: { fileSize: 100 * 1024 * 1024 } // 100MB limit
});

// Middleware
app.use(express.json());
app.use(express.static(path.join(__dirname, 'public')));

// Cookie management
function getCookiesPath() {
    return path.join(__dirname, '..', 'cookies.json');
}

function loadCookies() {
    const cookiesPath = getCookiesPath();
    if (fs.existsSync(cookiesPath)) {
        return JSON.parse(fs.readFileSync(cookiesPath, 'utf8'));
    }
    return null;
}

function saveCookies(cookies) {
    fs.writeFileSync(getCookiesPath(), JSON.stringify(cookies, null, 4), { encoding: 'utf8' });
}

// Delay helper to avoid rate limiting
function delay(ms) {
    return new Promise(resolve => setTimeout(resolve, ms));
}

// OCR function for a single image with retry logic and progress callback
async function ocrImageWithProgress(imagePath, proxyUrl = null, maxRetries = 3, onRetry = null) {
    let lastError = null;
    
    for (let attempt = 1; attempt <= maxRetries; attempt++) {
        try {
            const cookie = loadCookies();
            const lensOptions = cookie ? { headers: { cookie } } : {};
            
            // Add proxy support if provided
            if (proxyUrl) {
                lensOptions.fetchOptions = {
                    dispatcher: new ProxyAgent(proxyUrl)
                };
            }
            
            const lens = new Lens(lensOptions);

            let text;
            if (URL.canParse(imagePath.replace(/^\w{1}:/, ''))) {
                text = await lens.scanByURL(imagePath);
            } else {
                text = await lens.scanByFile(imagePath);
            }

            const result = text.segments.map(s => s.text).join('\n');

            // Save cookies
            saveCookies(lens.cookies);

            // Write individual text file
            const outputFileName = imagePath.replace(/\.[^/.]+$/, '.txt');
            fs.writeFileSync(outputFileName, result, { encoding: 'utf-8' });

            return { imagePath, outputFileName, text: result };
        } catch (err) {
            lastError = err;
            const isRateLimit = err.message?.includes('non-200') || err.code === 429;
            
            if (attempt < maxRetries && isRateLimit) {
                // Exponential backoff: 5s, 15s, 45s
                const backoffMs = 5000 * Math.pow(3, attempt - 1);
                console.log(`Rate limited on ${path.basename(imagePath)}, retrying in ${backoffMs/1000}s (attempt ${attempt}/${maxRetries})`);
                
                if (onRetry) {
                    onRetry({ attempt, maxRetries, waitSeconds: backoffMs / 1000 });
                }
                
                await delay(backoffMs);
            } else if (!isRateLimit) {
                // Non-rate-limit error, don't retry
                throw err;
            }
        }
    }
    
    // All retries exhausted
    throw lastError;
}

// SSE endpoint for OCR processing
app.get('/api/ocr', async (req, res) => {
    const folderPath = req.query.folder;
    const proxyUrl = req.query.proxy || null;
    const delayMs = parseInt(req.query.delay) || 1000; // Default 1 second delay between requests

    if (!folderPath) {
        return res.status(400).json({ error: 'Please provide a folder path' });
    }

    // Check if folder exists
    if (!fs.existsSync(folderPath)) {
        return res.status(400).json({ error: 'Folder does not exist' });
    }

    // Set up SSE
    res.setHeader('Content-Type', 'text/event-stream');
    res.setHeader('Cache-Control', 'no-cache');
    res.setHeader('Connection', 'keep-alive');
    res.flushHeaders();

    try {
        const files = await fs.promises.readdir(folderPath);
        const imageFiles = files.filter(file => /\.(jpg|jpeg|png|gif|webp)$/i.test(file));

        if (imageFiles.length === 0) {
            res.write(`data: ${JSON.stringify({ type: 'error', message: 'No image files found in folder' })}\n\n`);
            res.end();
            return;
        }

        // Sort files alphabetically for consistent ordering
        imageFiles.sort((a, b) => a.localeCompare(b, undefined, { numeric: true }));

        res.write(`data: ${JSON.stringify({ type: 'start', total: imageFiles.length, usingProxy: !!proxyUrl, delayMs })}\n\n`);

        const results = [];
        const errors = [];

        for (let i = 0; i < imageFiles.length; i++) {
            const file = imageFiles[i];
            const imagePath = path.join(folderPath, file);

            try {
                res.write(`data: ${JSON.stringify({ type: 'processing', current: i + 1, total: imageFiles.length, file })}\n\n`);

                const result = await ocrImageWithProgress(imagePath, proxyUrl, 3, (retryInfo) => {
                    res.write(`data: ${JSON.stringify({ type: 'retry', file, ...retryInfo })}\n\n`);
                });
                results.push({
                    file,
                    outputFile: path.basename(result.outputFileName),
                    text: result.text
                });

                res.write(`data: ${JSON.stringify({ type: 'completed', current: i + 1, total: imageFiles.length, file, outputFile: path.basename(result.outputFileName) })}\n\n`);
                
                // Add delay between requests to avoid rate limiting (except for last image)
                if (i < imageFiles.length - 1 && delayMs > 0) {
                    await delay(delayMs);
                }
            } catch (err) {
                console.error(`Error processing ${file}:`, err);
                const errorMsg = err.code ? `${err.message} (Status: ${err.code})` : err.message;
                errors.push({ file, error: errorMsg });
                res.write(`data: ${JSON.stringify({ type: 'error', file, message: errorMsg })}\n\n`);
                
                // If rate limited, add extra delay before next file
                if (err.message?.includes('non-200')) {
                    await delay(10000); // 10 second cooldown after error
                }
            }
        }

        // Create consolidated file
        if (results.length > 0) {
            const consolidatedPath = path.join(folderPath, 'consolidated.txt');
            const consolidatedContent = results.map(r => {
                return `=== ${r.file} ===\n${r.text}\n`;
            }).join('\n');

            fs.writeFileSync(consolidatedPath, consolidatedContent, { encoding: 'utf-8' });

            res.write(`data: ${JSON.stringify({ 
                type: 'done', 
                totalProcessed: results.length, 
                totalErrors: errors.length,
                consolidatedFile: 'consolidated.txt',
                results: results.map(r => ({ file: r.file, outputFile: r.outputFile })),
                errors
            })}\n\n`);
        } else {
            res.write(`data: ${JSON.stringify({ type: 'done', totalProcessed: 0, totalErrors: errors.length, errors })}\n\n`);
        }

    } catch (err) {
        console.error('Error:', err);
        res.write(`data: ${JSON.stringify({ type: 'error', message: err.message })}\n\n`);
    }

    res.end();
});

// PDF upload and OCR endpoint
app.post('/api/pdf', upload.single('pdf'), async (req, res) => {
    if (!req.file) {
        return res.status(400).json({ error: 'No PDF file uploaded' });
    }

    const proxyUrl = req.body.proxy || null;
    const delayMs = parseInt(req.body.delay) || 1000;
    const pdfPath = path.join(req.uploadPath, req.file.filename);
    const imagesDir = path.join(req.uploadPath, 'images');
    
    fs.mkdirSync(imagesDir, { recursive: true });

    // Set up SSE
    res.setHeader('Content-Type', 'text/event-stream');
    res.setHeader('Cache-Control', 'no-cache');
    res.setHeader('Connection', 'keep-alive');
    res.flushHeaders();

    try {
        res.write(`data: ${JSON.stringify({ type: 'converting', message: 'Analyzing PDF...' })}\n\n`);

        // Convert PDF to images
        const pdfDocument = await pdf(pdfPath, { scale: 2.0 }); // scale 2.0 for good quality
        
        // Get total page count first
        const totalPdfPages = pdfDocument.length || 0;
        res.write(`data: ${JSON.stringify({ type: 'converting', message: `Converting ${totalPdfPages} pages to images...`, totalPages: totalPdfPages })}\n\n`);
        
        const imageFiles = [];
        let pageNum = 1;

        for await (const image of pdfDocument) {
            const imageName = `page_${String(pageNum).padStart(4, '0')}.png`;
            const imagePath = path.join(imagesDir, imageName);
            fs.writeFileSync(imagePath, image);
            imageFiles.push({ name: imageName, path: imagePath });
            
            const percent = totalPdfPages > 0 ? Math.round((pageNum / totalPdfPages) * 100) : 0;
            res.write(`data: ${JSON.stringify({ type: 'converted', page: pageNum, totalPages: totalPdfPages, percent, message: `Converting: ${pageNum}/${totalPdfPages} (${percent}%)` })}\n\n`);
            pageNum++;
        }

        const totalPages = imageFiles.length;
        res.write(`data: ${JSON.stringify({ type: 'start', total: totalPages, message: `PDF has ${totalPages} pages. Starting OCR...` })}\n\n`);

        const results = [];
        const errors = [];

        for (let i = 0; i < imageFiles.length; i++) {
            const { name, path: imagePath } = imageFiles[i];

            try {
                res.write(`data: ${JSON.stringify({ type: 'processing', current: i + 1, total: totalPages, file: name })}\n\n`);

                const result = await ocrImageWithProgress(imagePath, proxyUrl, 3, (retryInfo) => {
                    res.write(`data: ${JSON.stringify({ type: 'retry', file: name, ...retryInfo })}\n\n`);
                });
                
                results.push({
                    file: name,
                    page: i + 1,
                    outputFile: path.basename(result.outputFileName),
                    text: result.text
                });

                res.write(`data: ${JSON.stringify({ type: 'completed', current: i + 1, total: totalPages, file: name })}\n\n`);
                
                if (i < imageFiles.length - 1 && delayMs > 0) {
                    await delay(delayMs);
                }
            } catch (err) {
                console.error(`Error processing ${name}:`, err);
                const errorMsg = err.code ? `${err.message} (Status: ${err.code})` : err.message;
                errors.push({ file: name, page: i + 1, error: errorMsg });
                res.write(`data: ${JSON.stringify({ type: 'error', file: name, message: errorMsg })}\n\n`);
                
                if (err.message?.includes('non-200')) {
                    await delay(10000);
                }
            }
        }

        // Create consolidated file
        if (results.length > 0) {
            const consolidatedPath = path.join(req.uploadPath, 'consolidated.txt');
            const consolidatedContent = results
                .sort((a, b) => a.page - b.page)
                .map(r => `=== Page ${r.page} ===\n${r.text}\n`)
                .join('\n');

            fs.writeFileSync(consolidatedPath, consolidatedContent, { encoding: 'utf-8' });

            res.write(`data: ${JSON.stringify({ 
                type: 'done', 
                totalProcessed: results.length, 
                totalErrors: errors.length,
                consolidatedFile: consolidatedPath,
                outputFolder: req.uploadPath,
                results: results.map(r => ({ file: r.file, page: r.page })),
                errors
            })}\n\n`);
        } else {
            res.write(`data: ${JSON.stringify({ type: 'done', totalProcessed: 0, totalErrors: errors.length, errors })}\n\n`);
        }

    } catch (err) {
        console.error('PDF processing error:', err);
        res.write(`data: ${JSON.stringify({ type: 'error', message: `PDF processing failed: ${err.message}` })}\n\n`);
    }

    res.end();
});

// Health check
app.get('/api/health', (req, res) => {
    res.json({ status: 'ok' });
});

app.listen(PORT, () => {
    console.log(`🔍 Lens OCR Web UI running at http://localhost:${PORT}`);
});

