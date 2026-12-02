import crypto from 'node:crypto';
import express from 'express';
import helmet from 'helmet';
import { rateLimit } from 'express-rate-limit';

const app = express();
const port = Number(process.env.PORT || 8080);
const apiKey = process.env.OPENAI_API_KEY;
const visionModel = process.env.OPENAI_VISION_MODEL || 'gpt-6.1-terra';
const liveAvatarApiKey = process.env.LIVEAVATAR_API_KEY;
const liveAvatarId = process.env.LIVEAVATAR_AVATAR_ID;
const openAiSecretId = process.env.LIVEAVATAR_OPENAI_SECRET_ID;
const contextId = process.env.LIVEAVATAR_CONTEXT_ID;
const avatarAccessCode = process.env.RAFIQI_AVATAR_ACCESS_CODE;

app.disable('x-powered-by');
app.use(helmet());
app.use(express.json({ limit: '12mb' }));
app.use(rateLimit({
  windowMs: 60_000,
  limit: 12,
  standardHeaders: 'draft-8',
  legacyHeaders: false,
}));

const languageInstructions = {
  moroccanDarija: 'جاوب بالدارجة المغربية الطبيعية والواضحة.',
  arabic: 'أجب بالعربية الفصحى الواضحة.',
  french: 'Répondez en français clair et naturel.',
  english: 'Reply in clear, natural English.',
};

function safeAvatarAccess(req, res, next) {
  if (!avatarAccessCode || avatarAccessCode.length < 8) {
    return res.status(503).json({
      error: 'خدمة الأفاتار غير مهيأة بعد: يجب إعداد رمز وصول آمن على الخادم.',
    });
  }

  const supplied = String(req.get('X-RAFIQI-ACCESS-CODE') || '');
  const expectedBytes = Buffer.from(avatarAccessCode);
  const suppliedBytes = Buffer.from(supplied);
  const valid = suppliedBytes.length === expectedBytes.length &&
    crypto.timingSafeEqual(suppliedBytes, expectedBytes);

  if (!valid) {
    return res.status(401).json({ error: 'رمز الوصول غير صحيح.' });
  }
  return next();
}

function getAvatarConfigurationError() {
  const missing = [];
  if (!liveAvatarApiKey) missing.push('LIVEAVATAR_API_KEY');
  if (!liveAvatarId) missing.push('LIVEAVATAR_AVATAR_ID');
  if (!openAiSecretId) missing.push('LIVEAVATAR_OPENAI_SECRET_ID');
  if (!contextId) missing.push('LIVEAVATAR_CONTEXT_ID');
  return missing;
}

async function parseProviderResponse(response) {
  const payload = await response.json().catch(() => ({}));
  if (!response.ok) {
    const message = payload?.message || payload?.detail || payload?.error?.message;
    const error = new Error(typeof message === 'string' ? message : 'Provider request failed');
    error.status = response.status;
    throw error;
  }
  return payload;
}

app.get('/health', (_req, res) =>
  res.json({ ok: true, service: 'rafiqi-vision-and-avatar' }),
);

app.get('/api/avatar/status', (_req, res) => {
  const missing = getAvatarConfigurationError();
  res.json({
    configured: missing.length === 0 && Boolean(avatarAccessCode),
    accessCodeConfigured: Boolean(avatarAccessCode && avatarAccessCode.length >= 8),
    missingConfiguration: missing,
  });
});

app.post('/api/avatar/session/start', safeAvatarAccess, async (req, res) => {
  try {
    const missing = getAvatarConfigurationError();
    if (missing.length) {
      return res.status(503).json({
        error: 'إعدادات الأفاتار غير مكتملة على الخادم.',
        missingConfiguration: missing,
      });
    }

    const voice = String(process.env.LIVEAVATAR_REALTIME_VOICE || 'alloy');
    const allowedVoices = new Set([
      'alloy', 'ash', 'ballad', 'coral', 'echo', 'fable', 'onyx',
      'nova', 'shimmer', 'sage', 'verse', 'marin', 'cedar',
    ]);
    const selectedVoice = allowedVoices.has(voice) ? voice : 'alloy';

    const tokenPayload = await parseProviderResponse(await fetch(
      'https://api.liveavatar.com/v1/sessions/token',
      {
        method: 'POST',
        headers: {
          'X-API-KEY': liveAvatarApiKey,
          'Content-Type': 'application/json',
          Accept: 'application/json',
        },
        body: JSON.stringify({
          mode: 'LITE',
          avatar_id: liveAvatarId,
          is_sandbox: process.env.LIVEAVATAR_IS_SANDBOX === 'true',
          interactivity_type: 'CONVERSATIONAL',
          openai_realtime_config: {
            secret_id: openAiSecretId,
            context_id: contextId,
            voice: selectedVoice,
            model: process.env.LIVEAVATAR_REALTIME_MODEL || 'gpt-realtime',
            temperature: 0.8,
          },
        }),
        signal: AbortSignal.timeout(25_000),
      },
    ));

    const sessionToken = tokenPayload?.data?.session_token;
    const sessionId = tokenPayload?.data?.session_id;
    if (typeof sessionToken !== 'string' || typeof sessionId !== 'string') {
      return res.status(502).json({
        error: 'أعاد مزود الأفاتار بيانات جلسة غير مكتملة.',
      });
    }

    let startPayload;
    try {
      startPayload = await parseProviderResponse(await fetch(
        'https://api.liveavatar.com/v1/sessions/start',
        {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${sessionToken}`,
            Accept: 'application/json',
          },
          signal: AbortSignal.timeout(40_000),
        },
      ));
    } catch (error) {
      // Stop a session that failed during startup to avoid leaving a billable orphan.
      await fetch('https://api.liveavatar.com/v1/sessions/stop', {
        method: 'POST',
        headers: {
          'X-API-KEY': liveAvatarApiKey,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ session_id: sessionId }),
        signal: AbortSignal.timeout(10_000),
      }).catch(() => {});
      throw error;
    }

    const data = startPayload?.data || {};
    if (
      typeof data.livekit_url !== 'string' ||
      typeof data.livekit_client_token !== 'string'
    ) {
      return res.status(502).json({
        error: 'لم يرجع مزود الأفاتار بيانات الاتصال بالفيديو والصوت.',
      });
    }

    return res.json({
      sessionId,
      liveKitUrl: data.livekit_url,
      liveKitClientToken: data.livekit_client_token,
      maxSessionDuration: Number.isInteger(data.max_session_duration)
        ? data.max_session_duration
        : null,
    });
  } catch (error) {
    // Never expose provider response bodies, API keys, or session tokens to the app.
    console.error('RAFIQI avatar session start failed:', error?.status || 'provider/network');
    return res.status(502).json({
      error: 'تعذر بدء الأفاتار. تحقق من رصيد الحساب ومعرّف الشخصية وإعدادات Realtime.',
    });
  }
});

app.post('/api/avatar/session/stop', safeAvatarAccess, async (req, res) => {
  try {
    const sessionId = String(req.body?.sessionId || '');
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(sessionId)) {
      return res.status(400).json({ error: 'معرّف الجلسة غير صالح.' });
    }
    if (!liveAvatarApiKey) {
      return res.status(503).json({ error: 'مفتاح LiveAvatar غير مضبوط على الخادم.' });
    }

    await parseProviderResponse(await fetch(
      'https://api.liveavatar.com/v1/sessions/stop',
      {
        method: 'POST',
        headers: {
          'X-API-KEY': liveAvatarApiKey,
          'Content-Type': 'application/json',
          Accept: 'application/json',
        },
        body: JSON.stringify({ session_id: sessionId }),
        signal: AbortSignal.timeout(20_000),
      },
    ));
    return res.json({ stopped: true });
  } catch (_) {
    return res.status(502).json({
      error: 'تعذر تأكيد إنهاء الجلسة لدى مزود الأفاتار.',
    });
  }
});

app.post('/api/vision', async (req, res) => {
  try {
    if (!apiKey) {
      return res.status(503).json({
        error: 'Vision service is not configured on the server.',
      });
    }

    const { imageBase64, question, language, camera } = req.body ?? {};
    if (typeof imageBase64 !== 'string' || imageBase64.length < 100) {
      return res.status(400).json({
        error: 'A valid imageBase64 value is required.',
      });
    }
    if (imageBase64.length > 10_000_000) {
      return res.status(413).json({
        error: 'Image is too large. Capture a smaller image and retry.',
      });
    }

    const lang = languageInstructions[language] || languageInstructions.arabic;
    const cameraContext = camera === 'front'
      ? 'The image comes from the user-facing camera. Answer appearance and clothing questions respectfully, only about visible details.'
      : 'The image comes from the rear camera. Describe the visible scene and objects, and give practical orientation only when it is clearly supported.';

    const prompt = [
      'You are RAFIQI, an accessible visual companion for blind and low-vision users.',
      lang,
      cameraContext,
      'Describe only what is actually visible. Never invent objects, text, colors, people, distances, or hazards.',
      'If the image is blurry, dark, occluded, or ambiguous, say so clearly and ask the user to reposition the camera.',
      'Use short, practical spoken sentences. Start with the most useful information. Avoid long lists unless needed.',
      'Do not identify a person, infer sensitive traits, diagnose health, or claim certainty about medicine, dosage, money authenticity, or safety-critical objects.',
      'For medicine or currency, read visible text/details cautiously and tell the user when verification is needed.',
      `User question: ${String(question || 'Describe what is visible.').slice(0, 1200)}`,
    ].join('\n');

    const imageUrl = `data:image/jpeg;base64,${imageBase64}`;
    const response = await fetch('https://api.openai.com/v1/responses', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        model: visionModel,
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
      return res.status(502).json({
        error: payload.error?.message || 'Vision provider request failed.',
      });
    }

    const answer = typeof payload.output_text === 'string'
      ? payload.output_text.trim()
      : (payload.output || [])
          .flatMap((item) => item.content || [])
          .filter((part) => part.type === 'output_text' && typeof part.text === 'string')
          .map((part) => part.text)
          .join('\n')
          .trim();

    if (!answer) {
      return res.status(502).json({
        error: 'The vision model returned no readable answer.',
      });
    }
    return res.json({ answer, model: visionModel });
  } catch (error) {
    return res.status(500).json({
      error: error instanceof Error ? error.message : 'Unexpected server error.',
    });
  }
});

app.listen(port, () => {
  console.log(`RAFIQI service listening on port ${port}`);
});
