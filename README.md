# Project Hail Mary (`holkimanyus`)

[![Release](https://img.shields.io/badge/Release-v1.0.1-brightgreen?style=flat-square)](https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/tag/v1.0.1)
[![Flutter](https://img.shields.io/badge/Flutter-3.27.0-blue?style=flat-square)](https://flutter.dev)
[![Platform](https://img.shields.io/badge/Platform-Android-green?style=flat-square)](#build--development)

**Project Hail Mary (`holkimanyus`)** is an open-source, offline-first Android document, book, subtitle, and manga/comic translation studio built with Flutter & Dart.

[**Download Official v1.0.1 APK / AAB**](https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/tag/v1.0.1)

---

## معرفی کوتاه (Persian Overview)

**پروژه هیل مری (`holkimanyus`)** یک استودیوی کامل ترجمه کتاب، سند، زیرنویس و مانگا برای اندروید است که متن، چیدمان، تصاویر و پاورقی‌ها را حفظ کرده و خروجی استاندارد چاپی و دیجیتال تولید می‌کند.

- **استودیو اسناد و زیرنویس:** پشتیبانی از ورودی‌های `PDF`، `EPUB`، `DOCX`، `TXT`، `MD`، `SRT` و `VTT` و خروجی در **۸ فرمت** (`PDF (RTL)`، `EPUB`، `DOCX`، `HTML`، `TXT`، `MD`، `SRT`، `VTT`).
- **صفحه‌آرایی استاندارد کتاب (`v1.0.0`):** تولید خودکار جلد تایپوگرافیک (در صورت نبود تصویر جلد)، صفحه عنوان، شناسنامه کتاب، درباره نویسنده، یادداشت مترجم اختیاری، **فهرست مطالب دوگذری دقیق (Auto-TOC)**، سرصفحه ترجمه‌شده، شماره‌صفحه بومی، پاورقی واقعی در پایین همان صفحه و نشانگر پایان کتاب.
- **OCR هوشمند برای PDFهای اسکن‌شده:** تشخیص خودکار صفحات بدون لایه متن و استخراج متن چندزبانه با مدل‌های Vision AI همراه با حفظ تصاویر و نقاشی‌های درون کتاب (`[[IMAGE_N]]`).
- **ترجمه پایدار در پس‌زمینه:** اجرای سرویس پس‌زمینه اندروید (Foreground Service) همراه با ذخیره نقطه‌ای هر بخش و اعلان‌های تعاملی **«تلاش دوباره»** و **«تغییر مدل»**.
- **استودیو مانگا و کمیک:** تشخیص کادرهای گفتگو و افکت‌های صوتی، پاکسازی هوشمند حباب‌ها و پس‌زمینه، پشتیبانی از Inpainting اختیاری و حروف‌چینی خوانا.
- **حریم خصوصی کامل (BYOK):** تمام کلیدهای API و مشخصات اختیاری کتاب فقط روی دستگاه شما ذخیره می‌شوند و هیچ نام یا نشانی پیش‌فرضی در برنامه قرار ندارد.

---

## Key Features (`v1.0.0`)

### 📄 Document & Subtitle Translation Studio
- **8 Supported Export Formats:**
  - `PDF (RTL)` · `EPUB` · `DOCX` · `HTML` · `TXT` · `MD` · `SRT` · `VTT`
- **Print-Grade Book Builder:**
  - Minimalist typographic auto-cover when no source cover image exists, or preserved source cover illustration.
  - Internal Title Page, structured Book Info / Copyright table, About the Author, and conditional Translator's Note (omitted cleanly if blank/disabled).
  - Accurate **two-pass Auto-TOC** mapping universal chapter/section headings directly to final page numbers.
  - Universal chapter breaks across `PDF`, `EPUB`, `DOCX`, `HTML`, `MD`, and `TXT`.
  - Clean A5 RTL proportions, localized running headers and page numbers, bottom-of-page footnotes separated by a thin horizontal rule, and an end-of-book ending marker (`پایان` / localized equivalent).
- **Persian & Multilingual Typography:**
  - Strict RTL directionality and bidi alignment with isolated LTR runs.
  - Clean ZWNJ (`\u200C`) rendering without vertical bar artifacts.
  - Automatic cleanup of misplaced Persian short-vowel diacritics (`\u064E`, `\u064F`, `\u0650`, `\u0652`) while preserving `ک`, `ی`, `آ`, ZWNJ, and essential Shadda (`ّ`).
  - Target-language grammar and punctuation normalization across all target languages (`Persian`, `French`, `German`, `Japanese`, etc.), plus tightly anchored superscript footnote markers (`¹`, `²`, `³`).
  - Content-aware **Duplicate-TOC Filter** that skips redundant source TOC and mirror boilerplate pages while preserving genuine prose introductions and forewords.
- **Smart Vision OCR Fallback:**
  - Automatically detects scanned or non-extractable PDF pages (`< 20` readable characters), renders pages natively via Android `PdfRenderer`, transcribes paragraphs/headings/captions/footnotes via your configured Vision AI engine in any language, and keeps genuine illustrations anchored as `[[IMAGE_N]]` while discarding redundant text-only page scans.
- **Background Translation & Checkpoints:**
  - Android Foreground Service + WakeLock keep-alive ensures long books do not reset when switching apps.
  - Saves progress after every translated chunk and surfaces actionable error notifications (`Retry` / `Switch Model`).

### 🎨 Manga & Comic Translation Studio
- Supports individual images, `CBZ`, `ZIP`, `PDF`, and `EPUB` inputs with RTL/LTR reading directions.
- Structured Vision detection distinguishing `bubble`, `narrationBox`, `sfx`, `floating`, and `title` regions.
- Local enclosed-bubble flood-fill + feathered backdrop SFX/title cleaner, plus optional Cloud AI Inpainting with customizable Model ID and live API key tester.
- Arabic-to-Persian character normalization and adaptive multi-line typesetting.

### 🔑 Bring Your Own Key (BYOK) & Free Mode
- **Free Mode:** Direct Google Translate integration requiring no API key.
- **AI BYOK Presets:** `OpenRouter`, `Google AI Studio (Gemini)`, `Groq`, `Cerebras`, `HuggingFace`, `GitHub Models`, `NVIDIA NIM`, `Together AI`, `Mistral AI`, `Cohere`, `DeepSeek`, and `Custom (OpenAI-Compatible)`.

---

## Privacy & Credits Disclaimer

- **Local-Only Storage:** All API keys, custom prompts, and translation checkpoints stay strictly on your device and are transmitted only to the endpoints you explicitly select.
- **Optional Book Credits:** Fields such as Translator / Editor Name, Channel / Website Handle, and Translator's Note are **blank by default** and never contain hardcoded personal names, handles, or external channels.

---

## Build & Development

### Requirements
- Flutter SDK `3.27.0` (Dart `^3.5.0`)
- Android SDK / Java 17 (for Android builds)

### Commands
```bash
git clone https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary.git
cd Project-Hail-Mary

flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
flutter build apk --release
```

Prebuilt release binaries (`app-release.apk` and `app-release.aab`) are published on the [**v1.0.1 Release Page**](https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/tag/v1.0.1).
