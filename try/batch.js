import fs from 'fs';
import postImage from './ocr.js';
/**
 * Example usage for one image
 * 
 * const imagePath = './../004_resized.jpg';
 * const endpointUrl = 'https://lens.google.com/v3/upload';
 * postImage(imagePath, endpointUrl);
*/
const endpointUrl = 'https://lens.google.com/v3/upload';
async function processImages(folderPath) {
    const files = await fs.promises.readdir(folderPath);
    console.log(files.length);
    await Promise.all(files.map(async file => {
        if (file.endsWith('.jpg') || file.endsWith('.png') || file.endsWith('.jpeg')) {
            const imagePath = `${folderPath}/${file}`;
            await postImage(imagePath, endpointUrl);
        }
    }))
}

// processImages('C:\\Shakeeb\\Home\\Node\\rekhta-scraper-android\\DRekhta\\be-gunah-mujrim-shafiqur-rahman-ebooks');
processImages('C:\\Shakeeb\\Home\\Node\\rekhta-scraper-android\\DRekhta\\nili-small');
// processImages('C:\\Users\\sanje\\Downloads\\nili-small');

// const folderPath = process.argv[2].replace(/\\/g, '\\\\');
// processImages(folderPath);

