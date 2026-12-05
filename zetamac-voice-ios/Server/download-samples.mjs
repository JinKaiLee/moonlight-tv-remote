import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { catalog, generateSpeech } from './openai-tts.mjs';

const apiKey = process.env.OPENAI_API_KEY;
if (!apiKey) {
    console.error('Set OPENAI_API_KEY before downloading speech samples.');
    process.exit(1);
}

const output = resolve(process.argv[2] || 'dist/openai-tts-samples');
await mkdir(output, { recursive: true });
const samples = [
    ...catalog.voices.map(voice => ({ name: `voice-${voice}`, voice, input: 'Today is a good day to practice. Two plus nine.' })),
    ...catalog.vibes.map(vibe => ({ name: `vibe-${vibe.id}`, voice: vibe.voice, vibe: vibe.id, input: vibe.input })),
];
for (const { name, ...request } of samples) {
    const file = resolve(output, `${name}.wav`);
    const existing = await readFile(file).catch(error => {
        if (error.code !== 'ENOENT') throw error;
        return null;
    });
    if (existing) continue;
    const audio = await generateSpeech(request, { apiKey });
    const temporary = `${file}.${process.pid}.tmp`;
    await writeFile(temporary, audio, { flag: 'wx' });
    await rename(temporary, file);
    console.log(`Saved ${name}.wav`);
}
console.log(`Samples are in ${output}`);
