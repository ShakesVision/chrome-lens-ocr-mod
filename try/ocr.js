import fs from 'fs';
import axios from 'axios';
import FormData from 'form-data';

// Function to read the image file as a buffer
export const readImageFile = (filePath) => {
    return new Promise((resolve, reject) => {
        fs.readFile(filePath, (err, data) => {
            if (err) {
                reject(err);
            } else {
                resolve(data);
            }
        });
    });
};

// Function to post image as form data
const postImage = async (imagePath, endpointUrl) => {
    try {
        // Read the image file as a buffer
        const imageBuffer = await readImageFile(imagePath);

        // Create form data
        const formData = new FormData();
        formData.append('encoded_image', imageBuffer, {
            filename: 'image.jpg', // Set the filename (adjust as needed)
            contentType: 'image/jpeg', // Set the content type (adjust as needed)
        });

        // Make a POST request using axios with form data
        const response = await axios.post(endpointUrl, formData, {
            headers: {
                ...formData.getHeaders(),
            },
        });
        // Extract data using regex
        const regexPattern = /",\[\[(\[".*?"\])\],"/;
        const match = response.data.match(regexPattern);

        if (match && match[1]) {
            const extractedData = match[1];
            // Determine the output filename with .txt extension
            const outputFileName = imagePath.replace(/\.[^/.]+$/, '.txt');

            // Create a write stream for the output file
            const writeStream = fs.createWriteStream(outputFileName, { encoding: 'utf-8' });

            // Write the extracted data to the file
            writeStream.write(JSON.parse(extractedData).join('\n\n'), (err) => {
                if (err) {
                    console.error('Error writing to file:', err);
                } else {
                    console.log('Extracted data written to file:', outputFileName);
                }
            });

            // Close the stream
            writeStream.end();

            // console.log('Extracted data:', extractedData);
        } else {
            console.log('No data matched the regex pattern.');
        }

        // console.log('Image posted successfully:', response.data);
    } catch (error) {
        console.error('Error posting image:', error.message);
    }
};

// Example usage
// const imagePath = './../004_resized.jpg';
// const endpointUrl = 'https://lens.google.com/v3/upload';

// postImage(imagePath, endpointUrl);

export default postImage;