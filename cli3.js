#!/usr/bin/env node

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import clipboardy from 'clipboardy';
import Lens from './src/index.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const COOKIE_PATH = path.join(__dirname, 'cookies.json');
const DELAY_BETWEEN_IMAGES = 2000; // ms
const MAX_RETRIES = 3;

let shouldCopy = true;
let lens;

/* -------------------- utils -------------------- */

function delay(ms) {
    return new Promise(resolve => setTimeout(resolve, ms));
}

function loadCookies() {
    if (fs.existsSync(COOKIE_PATH)) {
        try {
            return JSON.parse(fs.readFileSync(COOKIE_PATH, 'utf8'));
        } catch {
            return null;
        }
    }
    return null;
}

function saveCookies() {
    if (lens?.cookies) {
        fs.writeFileSync(COOKIE_PATH, JSON.stringify(lens.cookies, null, 2));
    }
}

/* -------------------- OCR -------------------- */

async function ocr(imagePath, attempt = 1) {
    try {
        let text;

        if (URL.canParse(imagePath.replace(/^\w{1}:/, ''))) {
            text = await lens.scanByURL(imagePath);
        } else {
            text = await lens.scanByFile(imagePath);
        }

        const result = text.segments.map(s => s.text).join('\n');

        // write txt next to image
        const outputFile = imagePath.replace(/\.[^/.]+$/, '.txt');
        fs.writeFileSync(outputFile, result, 'utf8');

        if (shouldCopy) {
            clipboardy.writeSync(result);
        }

        return result;

    } catch (err) {
        if (err.code === 303 && attempt <= MAX_RETRIES) {
            const wait = attempt * 5000;
            console.warn(`⚠️ Redirect detected (attempt ${attempt}/${MAX_RETRIES}). Waiting ${wait}ms...`);
            await delay(wait);
            return ocr(imagePath, attempt + 1);
        }
        throw err;
    }
}

/* -------------------- Folder processing -------------------- */

async function processFolder(folderPath) {
    const files = await fs.promises.readdir(folderPath);
    const images = files
        .filter(f => /\.(png|jpg|jpeg)$/i.test(f))
        .map(f => path.join(folderPath, f));

    if (!images.length) {
        console.log('No images found.');
        return;
    }

    console.log(`Found ${images.length} images.\n`);

    for (let i = 0; i < images.length; i++) {
        const img = images[i];
        console.log(`📄 ${i + 1} / ${images.length}: ${path.basename(img)}`);

        try {
            await ocr(img);
        } catch (e) {
            console.error(`❌ Failed: ${img}`);
            console.error(e.message || e);
        }

        await delay(DELAY_BETWEEN_IMAGES);
    }

    saveCookies();
    console.log('\n✅ Processing complete.');
}

/* -------------------- CLI -------------------- */

async function cli(args) {
    if (args.includes('--folder')) {
        shouldCopy = false;

        const folder = args[args.indexOf('--folder') + 1];
        if (!folder) {
            console.error('Missing folder path.');
            return;
        }

        const cookies = loadCookies();
        lens = new Lens(cookies ? { headers: { cookie: cookies } } : {});
        await processFolder(folder);
        return;
    }

    if (!args.length || args.includes('-h') || args.includes('--help')) {
        console.log(`
Scan text from image using Google Lens

USAGE:
  chrome-lens-ocr image.png
  chrome-lens-ocr --folder ./images

FLAGS:
  -d           Do not copy text to clipboard
  -h, --help   Show help
`);
        return;
    }

    if (args.includes('-d')) {
        shouldCopy = false;
        args.splice(args.indexOf('-d'), 1);
    }

    const image = args[0];
    const cookies = loadCookies();
    lens = new Lens(cookies ? { headers: { cookie: cookies } } : {});

    const result = await ocr(image);
    saveCookies();
    console.log(result);
}

if (fileURLToPath(import.meta.url) === process.argv[1]) {
    cli(process.argv.slice(2)).catch(console.error);
}

export default cli;
