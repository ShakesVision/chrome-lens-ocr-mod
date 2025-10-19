import fs from 'fs';
import cli from './cli.js';

async function processImages(folderPath) {
    const files = await fs.promises.readdir(folderPath);
    console.log(files.length);
    await Promise.all(files.map(async file => {
        if (file.endsWith('.jpg') || file.endsWith('.png') || file.endsWith('.jpeg')) {
            const imagePath = `${folderPath}/${file}`;
            console.log(imagePath);
            await cli("004.jpg");
        }
    }))
}

processImages('./');
// processImages('C:\\Shakeeb\\Home\\Node\\rekhta-scraper-android\\DRekhta\\be-gunah-mujrim-shafiqur-rahman-ebooks');
// processImages('C:\\Shakeeb\\Home\\Node\\rekhta-scraper-android\\DRekhta\\nili-small');
// processImages('C:\\Users\\sanje\\Downloads\\nili-small');

// const folderPath = process.argv[2].replace(/\\/g, '\\\\');
// processImages(folderPath);

