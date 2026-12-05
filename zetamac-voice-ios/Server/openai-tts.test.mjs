import assert from 'node:assert/strict';
import { once } from 'node:events';
import { test } from 'node:test';
import { catalog, createSpeechServer } from './openai-tts.mjs';

const apiKey = 'test-only-openai-key';
const token = 'test-zetamac-tts-fixture-token';
const sample = Buffer.alloc(44 + 24_000 * 2 * 6);
sample.write('RIFF', 0);
sample.writeUInt32LE(sample.length - 8, 4);
sample.write('WAVEfmt ', 8);
sample.writeUInt32LE(16, 16);
sample.writeUInt16LE(1, 20);
sample.writeUInt16LE(1, 22);
sample.writeUInt32LE(24_000, 24);
sample.writeUInt32LE(48_000, 28);
sample.writeUInt16LE(2, 32);
sample.writeUInt16LE(16, 34);
sample.write('data', 36);
sample.writeUInt32LE(sample.length - 44, 40);
for (let index = 0; index < (sample.length - 44) / 2; index++) {
    sample.writeInt16LE(Math.round(600 * Math.sin(index * Math.PI * 2 * 440 / 24_000)), 44 + index * 2);
}

if (process.argv.includes('--serve')) {
    const server = createSpeechServer({ apiKey, token, fetchSpeech: async () => new Response(sample) });
    server.listen(8787, '127.0.0.1');
} else {
    test('catalog includes every published preset and supported built-in voice', () => {
        assert.equal(new Set(catalog.voices).size, 13);
        assert.equal(new Set(catalog.vibes.map(vibe => vibe.id)).size, 29);
        assert.ok(catalog.vibes.every(vibe => catalog.voices.includes(vibe.voice) && vibe.input && vibe.instructions));
    });

    test('speech endpoint authenticates, validates, forwards the OpenAI request and returns WAV', async t => {
        const upstream = [];
        const server = createSpeechServer({ apiKey, token, fetchSpeech: async (url, request) => {
            upstream.push({ url, headers: request.headers, body: JSON.parse(request.body) });
            if (upstream.at(-1).body.input === 'upstream limit') return new Response('private error', { status: 429 });
            return new Response(sample);
        } });
        t.after(() => server.close());
        server.listen(0, '127.0.0.1');
        await once(server, 'listening');
        const address = `http://127.0.0.1:${server.address().port}/speech`;
        const post = (payload, access = token) => fetch(address, {
            method: 'POST', headers: { Authorization: `Bearer ${access}`, 'Content-Type': 'application/json' },
            body: JSON.stringify(payload),
        });

        assert.equal((await post({ input: 'Two plus nine', voice: 'marin' }, 'wrong')).status, 401);
        for (const payload of [null, { input: '  ', voice: 'marin' }, { input: 'text', voice: 'unknown' },
            { input: 'text', voice: 'marin', vibe: 'unknown' }, { input: 'x'.repeat(1001), voice: 'cedar' }]) {
            assert.equal((await post(payload)).status, 400);
        }
        assert.equal((await post({ input: 'x'.repeat(13_000), voice: 'cedar' })).status, 413);
        assert.equal(upstream.length, 0);

        const response = await post({ input: ' Two plus nine ', voice: 'cedar', vibe: 'patient-teacher' });
        assert.equal(response.status, 200);
        assert.equal(response.headers.get('content-type'), 'audio/wav');
        assert.deepEqual(Buffer.from(await response.arrayBuffer()), sample);
        assert.deepEqual(upstream[0], {
            url: 'https://api.openai.com/v1/audio/speech',
            headers: { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' },
            body: {
                model: 'gpt-4o-mini-tts', input: 'Two plus nine', voice: 'cedar', response_format: 'wav',
                instructions: catalog.vibes.find(vibe => vibe.id === 'patient-teacher').instructions,
            },
        });
        const practice = await post({ input: '1 plus 1', voice: 'marin', vibe: 'patient-teacher', practice: true });
        assert.equal(practice.status, 200);
        assert.deepEqual(Buffer.from(await practice.arrayBuffer()), sample);
        const question = upstream.at(-1).body;
        assert.equal(question.voice, 'marin');
        assert.equal(question.input, '1 plus 1');
        assert.ok(question.instructions.startsWith(catalog.vibes.find(vibe => vibe.id === 'patient-teacher').instructions));
        assert.match(question.instructions, /Do not solve the question/);
        assert.equal((await post({ input: '1 plus 1', voice: 'marin', practice: 'true' })).status, 400);
        const limited = await post({ input: 'upstream limit', voice: 'marin' });
        assert.equal(limited.status, 429);
        assert.doesNotMatch(await limited.text(), /private error|test-only-openai-key/);
    });
}
