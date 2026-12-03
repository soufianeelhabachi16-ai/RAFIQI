import express from 'express';
import helmet from 'helmet';
import { rateLimit } from 'express-rate-limit';

const app = express();
const port = Number(process.env.PORT || 8080);
const apiKey = process.env.OPENAI_API_KEY;
const model = process.env.OPENAI_VISION_MODEL || 'gpt-6.1-terra';

app.disable('x-powered-by');
app.use(helmet());
app.use(express.json({ limit: '12mb' }));
app.use(rateLimit({ windowMs: 60_000, limit: 12, standardHeaders: 'draft-8', legacyHeaders: false }));

app.get('/health', (_req, res) => res.json({ ok: true, service: 'rafiqi-vision' }));

const languageInstructions = {
  moroccanDarija: 'جاوب بالدارجة المغربية الطبيعية والواضحة.',
  arabic: 'أجب بالعربية الفصحى الواضحة.',
  french: 'Répondez en français clair et naturel.',
  english: 'Reply in clear, natural English.',
};

app.post('/api/vision', async (req, res) => {
  try {
    if (!apiKey) return res.status(503).json({ error: 'Vision service is not configured on the server.' });

    const { imageBase64, question, language, camera } = req.body ?? {};
    if (typeof imageBase64 !== 'string' || imageBase64.length < 100) {
      return res.status(400).json({ error: 'A valid imageBase64 value is required.' });
    }
    if (imageBase64.length > 10_000_000) {
      return res.status(413).json({ error: 'Image is too large. Capture a smaller image and retry.' });
    }

    const lang = languageInstructions[language] || languageInstructions.arabic;
    const cameraContext = camera === 'front'
      ? 'The image comes from the user-facing camera. Describe only visible clothing and appearance details without identifying the person.'
      : 'The image comes from the rear camera. Describe only visible objects and scene details.';
    const prompt = [
      'You are RAFIQI, an accessible visual companion for blind and low-vision users.',
      lang,
      cameraContext,
      'Describe only what is actually visible. Never invent objects, text, colors, people, distances, or hazards.',
      'If the image is blurry, dark, occluded, or ambiguous, say so clearly and ask the user to reposition the camera.',
      'Use short, practical spoken sentences. Start with the most useful information.',
      'Do not identify a person, infer sensitive traits, diagnose health, or claim certainty about medicine, dosage, money authenticity, or safety-critical objects.',
      'For medicine or currency, read visible details cautiously and say when verification is needed.',
      'User question: ' + String(question || 'Describe what is visible.').slice(0, 1200),
    ].join('\n');

    const imageUrl = 'data:image/jpeg;base64,' + imageBase64;
    const response = await fetch('https://api.openai.com/v1/responses', {
      method: 'POST',
      headers: {
        Authorization: 'Bearer ' + apiKey,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        model,
        input: [{
          role: 'user',
          content: [
            { type: 'input_text', text: prompt },
            { type: 'input_image', image_url: imageUrl, detail: 'high' },
          ],
        }],
        max_output_tokens: 500,
      }),
      signal: AbortSignal.timeout(40_000),
    });

    const payload = await response.json().catch(() => ({}));
    if (!response.ok) {
      return res.status(502).json({ error: payload.error?.message || 'Vision provider request failed.' });
    }

    const answer = typeof payload.output_text === 'string'
      ? payload.output_text.trim()
      : (payload.output || [])
          .flatMap((item) => item.content || [])
          .filter((part) => part.type === 'output_text' && typeof part.text === 'string')
          .map((part) => part.text)
          .join('\n')
          .trim();

    if (!answer) return res.status(502).json({ error: 'The vision model returned no readable answer.' });
    return res.json({ answer, model });
  } catch (error) {
    return res.status(500).json({ error: error instanceof Error ? error.message : 'Unexpected server error.' });
  }
});

app.listen(port, () => {
  console.log('RAFIQI vision service listening on port ' + port);
});
