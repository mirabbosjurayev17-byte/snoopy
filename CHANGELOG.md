# Snoopy changelog

## Unreleased

- TinyASR context biasing olib tashlandi: lugʻat faqat aniq `notoʻgʻri = toʻgʻri` almashtirishlari bilan ishlaydi.
- Lokal AI tozalash (Qwen/llama.cpp) butunlay olib tashlandi.
- Batareya rejimi endi `beam 1` yoki `low_cpu` ga tushirmaydi; faqat threadlar soni kamayadi.
- Tarixda xom natijani koʻrish va yakuniy matnni tahrirlash qoʻshildi.

## 0.4.0 — 2026-12-22

- **Public versiyadan fayl transkripsiyasi va CLI olib tashlandi**: `snoopy transcribe`, «Open With → Snoopy», fayl drop zonasi, `snoopy` CLI symlink, `FileTranscriber`/`CLI` kodlari — yoʻq.
- **Yangi SFX variantlari**: 4 xil signal uslubi — «Yumshoq (marimba)», «Qoʻngʻiroq», «Minimal (tik)», «Pop»; Sozlamalarda «Signal turi» tanlash va «Tinglash» tugmasi.

## 0.3.1 — 2026-12-22

- CLI: `snoopy transcribe` va `snoopy version` symlink orqali boshqa papkadan chaqirilganda ham ishlaydi (real executable path orqali model/Info.plist topiladi)
- `release.sh`: boʻsh massiv xatosi tuzatildi (stable release)

## 0.3.0 — 2026-12-22

- **Mikrofon tanlash + sath indikatori**: CoreAudio (IOProc/AUHAL) orqali istalgan input qurilma; HUD'da mitti to'lqin (mikrofon ishlayaptimi darhol ko'rinadi)
- **Fayl transkripsiyasi**: audio/video faylni oynaga yoki menu bar popover'iga tashlash, «Open With → Snoopy», hamda CLI: `snoopy transcribe <fayl>` (m4a/mp3/ogg/opus/mp4/mov…; ffmpeg yoki AVFoundation fallback; tilni tinylid aniqlaydi; `--copy`, `--history`, `--json`)
- **AI tozalash (lokal, ixtiyoriy)**: Qwen2.5-0.5B-Instruct Q4 (~490 MB) + `llama-completion`; modelni sozlamalardan yuklab olish; natija xavfsizlik tekshiruvidan oʻtadi, aks holda asl matn qoladi
- **Ovozli buyruqlar va smart formatlash**: «vergul», «nuqta», «yangi qator», «yangi paragraf», «oʻchir», «scratch that», raqamlar («ikki yuz ellik ming» → 250 000), filler/takrorlarni tozalash
- **Interaktiv onboarding**: 3 qadam — hotkey tanlash, ruxsatlar (jonli holat), test maydoni
- **HUD**: joylashuv (pastda / tepada / kursor yonida), shaffoflik, shrift oʻlchami, mikrofon sathi, til badge, vaqt
- **Tebranish (haptic)** va yumshoq ovozli signal
- **Tarix v2**: sana/vaqt, sevimlilar, teglar, «Bugun/Hafta/Sevimlilar» filtrlari, qidiruv, `.txt`/`.md`/`.json` eksport, N kundan keyin avto-tozalash, xavfsiz (parol) maydonlardan yozmaslik
- **Menu bar popover**: oxirgi 3 matn, til almashtirish, «Yozish» tugmasi, fayl drop zonasi, sozlamalar/tarix/yangilanish
- **Diagnostika**: ruxsatlar, mikrofon qurilmalari, model versiyalari, oxirgi xatolar, «Diagnostikani nusxalash»; opt-in log `~/Library/Logs/Snoopy.log`
- **Yangilanish**: rollback (yangi nusxa 10 s ichida ishga tushmasa eski nusxaga qaytadi), beta kanal (pre-release), 6 soatlik silent auto-update
- **Quvvat rejimi**: batareyada `low_cpu` + `beam 1`; P-core'lar soniga qarab thread tanlash
- **Testlar va CI**: 71 logika check, 45 s engine testi, UI smoke; GitHub Actions CI + tag push'da avtomatik release workflow

## 0.2.1 — 2026-12-22

- **Silent auto-update**: avtomatik tekshiruvda yangi versiya topilsa dialog chiqarmasdan jimgina yuklab oladi, imzoni tekshiradi, almashtiradi va qayta ochadi (HUD: «Yangilanish yuklanmoqda…» → «Yangilanish oʻrnatildi — qayta ochilmoqda…»). Qoʻlda «Yangilanishni tekshirish…» dialogli qoladi.
- **Periodik tekshiruv**: ilova ochiq turganda har 30 daqiqada due-check; oxirgi tekshiruvdan 6 soat oʻtgach yangilanadi (avval: faqat ishga tushganda, 24 soatda bir marta).
- Yozuv paytida avtomatik tekshiruv/update kechiktiriladi (gap boʻlinmaydi).

## 0.2.0 — 2026-12-22

- **Lugʻat almashtirishlari**: `notoʻgʻri = toʻgʻri` qoidalari (masalan `odov = Odoo`, `snupi = Snoopy`) — butun soʻz, registrga sezgir emas, koʻp soʻzli qoidalar, `→`/`->` ajratgichlar
- **Paste ishonchliligi**: Cmd+V (AX orqali tekshiriladi) → Accessibility API bilan kiritish → Unicode yozib chiqish fallback'i (terminal/Electron)
- **Ovozli signal**: yozuv boshi/oxirida yumshoq chime (sozlamada oʻchirish mumkin)
- **Avtomatik til aniqlash**: tinylid (4 MB) har 1 s da tilni aniqlaydi; sof inglizcha jumlalar `en` modelida, qolganlari `uz-Latin-Russian` da; almashtirish faqat jumla tugagach (gap boʻlinmaydi); HUD'da til badge
- **Sozlamalar + Tarix bitta oynada**: tarixni qidirish, nusxalash, oʻchirish, tozalash, `.txt`/`.json` eksport; «Kompyuter ochilganda ishga tushish» (SMAppService); kamroq va sodda UI
- **Tez rejim** (`beam 1`) sekinroq Mac'lar uchun
- **Secure Input**: parol maydonlarida hotkey ishlamasligi HUD va menu bar (`lock.fill`) orqali bildiriladi; yozuv xavfsiz yakunlanadi
- **HUD optimizatsiyasi**: debounced layout, dublikat update yoʻq, til badge
- **Testlar**: logika (38 check) + 45 s engine long-audio testi (`./Tests/run_tests.sh`)

## 0.1.0 — 2026-12-21

Birinchi ommaviy versiya.

- Lokal macOS dictation (tinyasr, Uzbek model 32.6 MiB), 100% offline
- Push-to-talk / hands-free: Oʻng `⌥` (yoki Fn), `Esc` bekor qilish
- Minimal HUD (live matn + yozuv vaqti), menu bar ilovasi
- Til rejimlari: Aralash (oʻzbek + rus + ingliz), oʻzbekcha lotin/kirill, English
- Orfografiya normalizatori: `ş→sh, ç→ch, ğ→gʻ, ö→oʻ, ü→u`
- Lugʻat (tinyasr context biasing)
- Matn yoʻqolmaydi: jonli jurnal (`current.txt`), avtomatik tiklash, 50 talik tarix, clipboard zaxirasi
- Mikrofon uzilishiga chidamli audio dvigatel (config-change restart + watchdog)
- Universal binary: arm64 + x86_64
- Ilova ichidan yangilanish: GitHub Releases (imzo tekshiruvi bilan)
