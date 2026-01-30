#!/usr/bin/env node

/**
 * Setup Script for Chrome Lens OCR Web UI
 * 
 * This script:
 * 1. Checks Node.js version (requires >= 20.0.0)
 * 2. Installs npm dependencies if needed
 * 3. Starts the web server
 * 
 * Usage: node scripts/setup.js
 *    or: npm run setup
 */

import { execSync, spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const projectRoot = path.join(__dirname, '..');

// ANSI colors for terminal output
const colors = {
    reset: '\x1b[0m',
    bright: '\x1b[1m',
    red: '\x1b[31m',
    green: '\x1b[32m',
    yellow: '\x1b[33m',
    blue: '\x1b[34m',
    cyan: '\x1b[36m'
};

function log(msg, color = 'reset') {
    console.log(`${colors[color]}${msg}${colors.reset}`);
}

function logStep(step, msg) {
    console.log(`${colors.cyan}[${step}]${colors.reset} ${msg}`);
}

function logSuccess(msg) {
    console.log(`${colors.green}✓${colors.reset} ${msg}`);
}

function logError(msg) {
    console.log(`${colors.red}✗${colors.reset} ${msg}`);
}

function logWarning(msg) {
    console.log(`${colors.yellow}⚠${colors.reset} ${msg}`);
}

// Check Node.js version
function checkNodeVersion() {
    logStep('1/3', 'Checking Node.js version...');
    
    const nodeVersion = process.version;
    const versionMatch = nodeVersion.match(/^v(\d+)\.(\d+)\.(\d+)/);
    
    if (!versionMatch) {
        logError(`Could not parse Node.js version: ${nodeVersion}`);
        process.exit(1);
    }
    
    const major = parseInt(versionMatch[1], 10);
    const minor = parseInt(versionMatch[2], 10);
    const patch = parseInt(versionMatch[3], 10);
    
    const requiredMajor = 20;
    const requiredMinor = 0;
    const requiredPatch = 0;
    
    if (major < requiredMajor || 
        (major === requiredMajor && minor < requiredMinor) ||
        (major === requiredMajor && minor === requiredMinor && patch < requiredPatch)) {
        logError(`Node.js version ${nodeVersion} is not supported.`);
        logError(`Required: >= v${requiredMajor}.${requiredMinor}.${requiredPatch}`);
        log('');
        log('Please upgrade Node.js:', 'yellow');
        log('  - Download from: https://nodejs.org/', 'yellow');
        log('  - Or use nvm: nvm install 20 && nvm use 20', 'yellow');
        process.exit(1);
    }
    
    logSuccess(`Node.js ${nodeVersion} (meets requirement >= v20.0.0)`);
    return { major, minor, patch };
}

// Check if dependencies are installed
function checkDependencies() {
    logStep('2/3', 'Checking dependencies...');
    
    const nodeModulesPath = path.join(projectRoot, 'node_modules');
    const packageLockPath = path.join(projectRoot, 'package-lock.json');
    const packageJsonPath = path.join(projectRoot, 'package.json');
    
    // Check if node_modules exists
    if (!fs.existsSync(nodeModulesPath)) {
        logWarning('node_modules not found. Installing dependencies...');
        installDependencies();
        return;
    }
    
    // Check if package-lock.json exists and is newer than node_modules
    if (fs.existsSync(packageLockPath)) {
        const lockStat = fs.statSync(packageLockPath);
        const moduleStat = fs.statSync(nodeModulesPath);
        
        if (lockStat.mtime > moduleStat.mtime) {
            logWarning('package-lock.json is newer than node_modules. Updating dependencies...');
            installDependencies();
            return;
        }
    }
    
    // Quick check for critical dependencies
    const criticalDeps = ['express', 'sharp', 'pdf-to-img', 'multer'];
    const missingDeps = criticalDeps.filter(dep => 
        !fs.existsSync(path.join(nodeModulesPath, dep))
    );
    
    if (missingDeps.length > 0) {
        logWarning(`Missing dependencies: ${missingDeps.join(', ')}. Installing...`);
        installDependencies();
        return;
    }
    
    logSuccess('All dependencies are installed');
}

// Install dependencies
function installDependencies() {
    try {
        log('Running npm install...', 'cyan');
        execSync('npm install', { 
            cwd: projectRoot, 
            stdio: 'inherit' 
        });
        logSuccess('Dependencies installed successfully');
    } catch (error) {
        logError('Failed to install dependencies');
        logError(error.message);
        process.exit(1);
    }
}

// Start the web server
function startServer() {
    logStep('3/3', 'Starting web server...');
    
    const serverPath = path.join(projectRoot, 'web', 'server.js');
    
    if (!fs.existsSync(serverPath)) {
        logError(`Server file not found: ${serverPath}`);
        process.exit(1);
    }
    
    log('');
    log('═'.repeat(50), 'cyan');
    log('  Chrome Lens OCR - Web UI', 'bright');
    log('═'.repeat(50), 'cyan');
    log('');
    
    // Start server as child process
    const server = spawn('node', [serverPath], {
        cwd: projectRoot,
        stdio: 'inherit'
    });
    
    server.on('error', (error) => {
        logError(`Failed to start server: ${error.message}`);
        process.exit(1);
    });
    
    server.on('close', (code) => {
        if (code !== 0) {
            logError(`Server exited with code ${code}`);
        }
        process.exit(code);
    });
    
    // Handle SIGINT (Ctrl+C)
    process.on('SIGINT', () => {
        log('\nShutting down server...', 'yellow');
        server.kill('SIGINT');
    });
}

// Print system info
function printSystemInfo() {
    log('');
    log('═'.repeat(50), 'cyan');
    log('  System Information', 'bright');
    log('═'.repeat(50), 'cyan');
    log(`  Node.js: ${process.version}`);
    log(`  Platform: ${process.platform} ${process.arch}`);
    log(`  Project: ${projectRoot}`);
    log('═'.repeat(50), 'cyan');
    log('');
}

// Main
async function main() {
    printSystemInfo();
    checkNodeVersion();
    checkDependencies();
    startServer();
}

main().catch(error => {
    logError(`Setup failed: ${error.message}`);
    process.exit(1);
});

