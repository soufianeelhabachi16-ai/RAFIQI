# إعداد الأفاتار البشري الحي — رفيقي

هذه المرحلة تضيف إلى تطبيق Flutter شاشة اتصال حقيقية بمزود LiveAvatar، مع عرض فيديو الشخصية والصوت الحي عبر LiveKit. لا يظهر أفاتار حيّ قبل تفعيل حساب المزود وإضافة بياناته إلى الخادم.

## 1) إعداد الشخصية ومفتاح الخدمة

1. أنشئ حساباً في LiveAvatar واختر شخصية Avatar جاهزة أو شخصية مرخصة تملك حق استخدامها.
2. انسخ **Avatar ID** ومفتاح **LiveAvatar API Key** من حسابك.
3. في LiveAvatar أضف مفتاح OpenAI الخاص بمشروعك كـ Secret من النوع `OPENAI_API_KEY`. لا تضع مفتاح OpenAI في GitHub أو APK.
4. انسخ معرّف الـ Secret الذي أنشأته.
5. أنشئ Context باسم `RAFIQI` عبر واجهة LiveAvatar أو API. مثال API:

```bash
curl --request POST \
  --url https://api.liveavatar.com/v1/contexts \
  --header "X-API-KEY: $LIVEAVATAR_API_KEY" \
  --header "Content-Type: application/json" \
  --data '{
    "name": "RAFIQI multilingual companion",
    "prompt": "You are RAFIQI, a warm, respectful, practical human-like AI companion. Speak naturally in the language the user uses: Moroccan Darija when they speak Darija, Modern Standard Arabic, French, or English. Keep spoken answers clear and concise. Be emotionally expressive in a natural, respectful way, but never claim to be a real human or to have literal human feelings. The user may send you a text description generated from a camera snapshot. Treat that description as the only visual evidence; never claim that you see a live camera feed. Do not invent objects, colors, text, distances, or hazards. State uncertainty clearly. Never identify people, infer sensitive traits, diagnose, or give definitive medication, dosage, currency-authenticity, or safety-critical judgments. For urgent danger, tell the user to seek direct human assistance.",
    "opening_text": "مرحباً، أنا رفيقي. تحدث معي، ويمكنك أن تطلب مني وصف صورة من الكاميرا الأمامية أو الخلفية."
  }'
```

انسخ القيمة `data.id` من النتيجة؛ هذه هي `LIVEAVATAR_CONTEXT_ID`.

## 2) متغيرات الخادم

أضف المتغيرات التالية في منصة استضافة Node.js التي ستنشر عليها مجلد `server`:

- `LIVEAVATAR_API_KEY`: مفتاح LiveAvatar API.
- `LIVEAVATAR_AVATAR_ID`: معرّف الشخصية المختارة.
- `LIVEAVATAR_OPENAI_SECRET_ID`: معرّف OpenAI Secret داخل LiveAvatar، وليس مفتاح OpenAI نفسه.
- `LIVEAVATAR_CONTEXT_ID`: معرّف Context الذي أنشأته.
- `RAFIQI_AVATAR_ACCESS_CODE`: رمز خاص من اختيارك، بطول 8 أحرف على الأقل. أدخله في التطبيق عند بدء الجلسة.
- `OPENAI_API_KEY`: مفتاح OpenAI لخدمة تحليل صور الكاميرا الحالية.
- `LIVEAVATAR_REALTIME_VOICE`: اختياري؛ قيمة افتراضية `alloy`.
- `LIVEAVATAR_REALTIME_MODEL`: اختياري؛ افتراضياً `gpt-realtime`.
- `LIVEAVATAR_IS_SANDBOX`: اجعله `true` للاختبار في وضع Sandbox إذا كان حسابك يدعمه، وإلا `false`.

شغّل الخادم عبر `npm install` ثم `npm start`. اختبر `GET /health`.

## 3) ربط APK بالخادم

في مستودع GitHub أضف Secret باسم `RAFIQI_API_BASE_URL` وضع فيه عنوان الخادم العام الذي يبدأ بـ `https://` من دون مسار `/api`. أعد تشغيل Workflow بناء Android.

## 4) ما الذي يعمل في هذا التنفيذ؟

- يطلب التطبيق جلسة LITE من الخادم؛ مفتاح LiveAvatar لا يصل إلى الهاتف.
- يتصل التطبيق بغرفة LiveKit ويعرض مسار فيديو الأفاتار والصوت.
- ينشر ميكروفون الهاتف للمحادثة الصوتية المباشرة، مع زر لكتمه.
- يعرض معاينة محلية للكاميرا الأمامية أو الخلفية.
- لا يرفع صورة إلى خدمة الرؤية إلا بعد الضغط على زر تحليل الكاميرا.
- يرسل الوصف الناتج إلى محادثة الأفاتار عبر رسالة نصية ليجيب عنه بصوته.

## 5) حدود واختبارات مطلوبة

- هذه النسخة ترسل **لقطة يختارها المستخدم** إلى خدمة الرؤية؛ لا تدّعي إرسال فيديو الكاميرا المستمر إلى نموذج Realtime.
- عرض فيديو الأفاتار وحركة الشفاه يعتمد على الشخصية والجلسة وخدمة LiveAvatar والاتصال الفعلي؛ لا يمكن تأكيده دون بيانات الحساب واختبار هاتف حقيقي.
- كل دقيقة جلسة قد تستهلك رصيد LiveAvatar، كما تُحاسب OpenAI على استخدام Realtime وخدمة الرؤية بشكل منفصل. افحص الأسعار والرصيد في حسابك قبل تشغيل الجلسة.
- رمز الوصول حماية أولية لتطبيق شخصي، وليس نظام حسابات متعدد المستخدمين للإطلاق العام. قبل النشر العام أضف مصادقة مستخدمين وحصص استخدام ومراقبة إساءة الاستعمال وسياسة احتفاظ بالصور.
- لا تعتمد على الأفاتار وحده لتجنب مخاطر الطريق أو قراءة جرعات الأدوية أو تأكيد أصالة النقود.
