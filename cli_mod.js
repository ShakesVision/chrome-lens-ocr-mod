#!/usr/bin/env node

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import clipboardy from 'clipboardy';
import Lens from './src/index.js';

let shouldCopy = true;

async function processImage(lens, imagePath) {
    try {
        const result = await lens.scanByFile(imagePath);
        const text = result?.description?.trim() || '';
        if (text) {
            const outputFilePath = `${imagePath}.txt`;
            await fs.promises.writeFile(outputFilePath, text, 'utf-8');
            console.log(`OCR result saved to: ${outputFilePath}`);
        } else {
            console.log(`No text detected in image: ${imagePath}`);
        }
    } catch (error) {
        console.error(`Error processing image ${imagePath}:`, error);
    }
}

async function processFolder(folderPath) {
    try {
        // get path to cookies file (should be in the same directory as this script)
        const moduleUrl = fileURLToPath(import.meta.url);
        const __dirname = path.dirname(moduleUrl);
        const pathToCookies = path.join(__dirname, 'cookies.json');
        // read cookies from file
        let cookie;

        if (fs.existsSync(pathToCookies)) {
            cookie = JSON.parse(fs.readFileSync(pathToCookies, 'utf8'));
        }

        // create lens instance, with cookie if exists
        const lensOptions = cookie ? { headers: { cookie } } : {}
        const lens = new Lens(lensOptions);
        const files = await fs.promises.readdir(folderPath);
        const imageFiles = files.filter(file => /\.(jpg|png)$/i.test(file));
        if (imageFiles.length === 0) {
            console.log('No .jpg or .png images found in the specified folder.');
            return;
        }
        const imagePaths = imageFiles.map(file => path.join(folderPath, file));
        await Promise.all(imagePaths.map(imagePath => processImage(lens, imagePath)));
        console.log('Processing complete.');
    } catch (error) {
        console.error('Error processing folder:', error);
    }
}

async function cli(args) {
    if (args.includes('--folder')) {
        const folderIndex = args.indexOf('--folder');
        const folderPath = args[folderIndex + 1];
        if (!folderPath) {
            console.log('Please specify a folder path after --folder.');
            return;
        }
        shouldCopy = false;
        await processFolder(folderPath);
        return;
    }

    if (args.includes('-d')) {
        args.splice(args.indexOf('-d'), 1);
        shouldCopy = false;
    }

    const image = args[0];
    if (!image || args.includes('-h') || args.includes('--help')) {
        console.log('Scan text from image using Google Lens and copy to clipboard.');
        console.log('');
        console.log('USAGE:');
        console.log(' chrome-lens-ocr [-d] ./path/to/image.png');
        console.log(' chrome-lens-ocr [-d] https://domain.tld/image.png');
        console.log(' chrome-lens-ocr --folder ./path/to/folder');
        console.log(' chrome-lens-ocr --help');
        console.log('ARGS:');
        console.log(' -d Do not copy text to clipboard');
        console.log(' --folder Process all .jpg and .png images in the specified folder');
        console.log(' -h, --help Show this message');
        return;
    }

    const lens = new Lens();
    let result;
    if (/^https?:\/\//.test(image)) {
        result = await lens.scanByURL(image);
    } else {
        result = await lens.scanByFile(image);
    }

    const text = result?.description?.trim() || '';
    if (text) {
        console.log(text);
        if (shouldCopy) {
            clipboardy.writeSync(text);
            console.log('Text copied to clipboard.');
        }
    } else {
        console.log('No text detected in image.');
    }
}

cli(process.argv.slice(2));
