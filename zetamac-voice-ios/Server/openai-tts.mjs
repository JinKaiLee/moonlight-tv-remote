import { timingSafeEqual } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';

export const catalog = JSON.parse(readFileSync(new URL('../App/OpenAITTSCatalog.json', import.meta.url), 'utf8'));
const speechURL = 'https://api.openai.com/v1/audio/speech';
const maxBodyBytes = 12_288;
const maxAudioBytes = 8 * 1024 * 1024;

function speechRequest({ input, voice, vibe = '', practice = false } = {}) {
    if (typeof input !== 'string' || !input.trim() || input.length > 1000) {
        throw new SpeechError(400, 'Enter between 1 and 1,000 characters.');
    }
    if (!catalog.voices.includes(voice)) {
        throw new SpeechError(400, 'Choose a supported voice.');
    }
    const preset = catalog.vibes.find(item => item.id === vibe);
    if (vibe !== '' && !preset) {
        throw new SpeechError(400, 'Choose a supported vibe.');
    }
    if (typeof practice !== 'boolean') throw new SpeechError(400, 'The practice flag must be a boolean.');
    const exactReading = 'Read the arithmetic question once in English. Read exactly the provided operands and operator. Do not solve the question, repeat words, add words, or say the answer.';
    const instructions = practice
        ? [preset?.instructions, exactReading].filter(Boolean).join('\n\n')
        : preset?.instructions;
    return {
        model: 'gpt-4o-mini-tts',
        input: input.trim(),
        voice,
        response_format: 'wav',
        ...(instructions && { instructions }),
    };
}

class SpeechError extends Error {
    constructor(status, message) {
        super(message);
        this.status = status;
    }
}

export async function generateSpeech(request, { apiKey, fetchSpeech = fetch }) {
    if (!apiKey) throw new SpeechError(503, 'The server needs an OpenAI API key.');
    const payload = speechRequest(request);
    const upstream = await fetchSpeech(speechURL, {
        method: 'POST',
        redirect: 'error',
        headers: { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
        signal: AbortSignal.timeout(55_000),
    });

    if (!upstream.ok) {
        await upstream.body?.cancel();
        if (upstream.status === 429) throw new SpeechError(429, 'OpenAI rate or usage limit reached. Check your API usage and try again.');
        if (upstream.status === 401 || upstream.status === 403) {
            throw new SpeechError(503, 'OpenAI rejected the server credentials. Check the API key and model access.');
        }
        throw new SpeechError(502, `OpenAI could not generate speech (HTTP ${upstream.status}).`);
    }
    const audio = Buffer.from(await upstream.arrayBuffer());
    if (audio.length < 44 || audio.length > maxAudioBytes ||
        audio.toString('ascii', 0, 4) !== 'RIFF' || audio.toString('ascii', 8, 12) !== 'WAVE') {
        throw new SpeechError(502, 'OpenAI returned invalid audio.');
    }
    return audio;
}

export function createSpeechServer({ apiKey, token, fetchSpeech = fetch }) {
    if (!apiKey || !token || token.length < 24) {
        throw new Error('Set OPENAI_API_KEY and a private ZETAMAC_TTS_TOKEN of at least 24 characters.');
    }
    const correctAuthorization = Buffer.from(`Bearer ${token}`);
    return createServer(async (request, response) => {
        response.setHeader('Cache-Control', 'no-store');
        try {
            if (request.method !== 'POST' || request.url !== '/speech') {
                throw new SpeechError(404, 'Use POST /speech.');
            }
            const authorization = Buffer.from(request.headers.authorization ?? '');
            if (authorization.length !== correctAuthorization.length || !timingSafeEqual(authorization, correctAuthorization)) {
                throw new SpeechError(401, 'Check the speech server access token.');
            }
            if (request.headers['content-type']?.split(';')[0].trim().toLowerCase() !== 'application/json') {
                throw new SpeechError(415, 'Send the speech request as JSON.');
            }
            let size = 0;
            const chunks = [];
            for await (const chunk of request.iterator({ destroyOnReturn: false })) {
                size += chunk.length;
                if (size > maxBodyBytes) throw new SpeechError(413, 'The speech request is too large.');
                chunks.push(chunk);
            }
            let payload;
            try { payload = JSON.parse(Buffer.concat(chunks).toString('utf8')); }
            catch { throw new SpeechError(400, 'The request contains invalid JSON.'); }
            if (!payload || typeof payload !== 'object' || Array.isArray(payload)) {
                throw new SpeechError(400, 'Send a JSON object.');
            }
            const audio = await generateSpeech(payload, { apiKey, fetchSpeech });
            response.writeHead(200, { 'Content-Type': 'audio/wav', 'Content-Length': audio.length });
            response.end(audio);
        } catch (error) {
            if (!request.complete) request.resume();
            const status = error instanceof SpeechError ? error.status : 502;
            const message = error instanceof SpeechError ? error.message : 'The speech server could not reach OpenAI. Try again.';
            response.writeHead(status, { 'Content-Type': 'application/json' });
            response.end(JSON.stringify({ error: message }));
        }
    });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
    const port = Number(process.env.ZETAMAC_TTS_PORT || 8787);
    const server = createSpeechServer({ apiKey: process.env.OPENAI_API_KEY, token: process.env.ZETAMAC_TTS_TOKEN });
    server.listen(port, '127.0.0.1', () => console.log(`Speech server listening on 127.0.0.1:${port}`));
}
