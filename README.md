# Snoopy

Minimal macOS dictation: bosing, gapiring, matn kursor turgan joyga yoziladi. 100% lokal — ovoz hech qayerga yuborilmaydi.

Dvigatel: [tinyasr](https://github.com/dkaraush/tinyasr) (fork: `mirabbosjurayev17-byte/tinyasr`, commit `27a9038`) — INT4 Zipformer2 + Silero VAD + tinypar, o'zbekcha model **32.6 MiB**.

## Imkoniyatlar

- **Push-to-talk / hands-free**: oʻng `⌥` (yoki Fn) ni ushlab gapiring → qoʻyib yuboring; bir marta bosish (tap) = hands-free, keyingi bosish toʻxtatadi. `Esc` bekor qiladi.
- **Interaktiv onboarding**: birinchi ishga tushirishda 3 qadam — hotkey, ruxsatlar (jonli holat), test maydoni.
- **Live matn**: suzuvchi minimal pill (HUD) matnni, yozuv vaqtini (0:12, 1:45…), aniqlangan tilni (`UZ/RU`, `EN`) va mikrofon sathini koʻrsatadi. Joylashuv (past/tepa/kursor yonida), shaffoflik va shrift sozlanadi; toʻliq ekran ilovalarda ham koʻrinadi.
- **Mikrofon tanlash**: CoreAudio (AUHAL/IOProc) orqali tizim default yoki aniq qurilma (MacBook mikrofoni / Bluetooth naushnik); 8 kHz BT mikrofon muammosi hal.
- **Fayl transkripsiyasi**: audio/video faylni oynaga yoki popover'ga tashlash, «Open With → Snoopy», yoki CLI: `snoopy transcribe <fayl> [--lang auto] [--copy] [--history] [--json]`. ffmpeg boʻlsa u orqali (ogg/opus ham), boʻlmasa AVFoundation bilan; tilni tinylid aniqlaydi; natija clipboard va Tarixga tushadi.
- **Matn yoʻqolmaydi**: har bir yangilanish `~/Library/Application Support/Snoopy/current.txt` jurnaliga yozib boriladi (≤0.35 s kechikish). Ilova yiqilsa, mikrofon uzilsa yoki yozuv uzilsa — keyingi ishga tushishda matn avtomatik tiklanadi va Tarixga qoʻshiladi. `Esc` bilan bekor qilinganda ham matn tarixda qoladi.
- **Tarix oynasi (v2)**: oxirgi 50 ta matn — sana/vaqt, sevimlilar, teglar, «Bugun/Hafta/Sevimlilar» filtrlari, qidiruv, nusxalash, oʻchirish, `.txt`/`.md`/`.json` eksport, N kundan keyin avto-tozalash. Xavfsiz (parol) maydonlardan matn saqlanmaydi.
- **Paste ishonchliligi**: Cmd+V (AX orqali tekshiriladi) → Accessibility API bilan toʻgʻridan-toʻgʻri kiritish → Unicode yozib chiqish fallback'i (terminal/Electron uchun). Matn clipboard'da ham qoladi.
- **Avtomatik til**: `tinylid` (4 MB) nutq tilini aniqlaydi; sof inglizcha jumlalar `en` modelida, oʻzbekcha/ruscha `uz-Latin-Russian` modelida yoziladi. Til almashtirish faqat jumla tugagach boʻladi (gap boʻlinmaydi).
- **Aralash nutq**: `uz-Latin-Russian` — oʻzbekcha lotin + ruscha soʻzlar kirillcha + inglizcha soʻzlar lotincha, asl holida. Yana: sof oʻzbekcha (lotin), oʻzbekcha (kirill), English.
- **Orfografiya**: `ş ç ğ ö ü` → `sh ch gʻ oʻ u`.
- **Lugʻat**: context biasing uchun soʻzlar + aniq almashtirish qoidalari (`odov = Odoo`, `snupi = Snoopy`, har bir qatorda `notoʻgʻri = toʻgʻri`).
- **Ovozli buyruqlar va smart formatlash**: «vergul», «nuqta», «yangi qator», «yangi paragraf», «oʻchir» (oxirgi soʻz), «scratch that» (oxirgi gap), raqamlar («ikki yuz ellik ming» → 250 000, «двести пятьдесят тысяч» → 250 000), filler/takrorlarni tozalash.
- **AI tozalash (lokal, ixtiyoriy)**: kichik Qwen2.5-0.5B-Instruct Q4 (~490 MB) + `llama-completion`; modelni sozlamalardan yuklab olish mumkin. Xavfsizlik tekshiruvi natijani rad etsa, asl matn qoladi.
- **Ovoz va tebranish**: yozuv boshi/oxirida yumshoq chime va trackpad tebranishi (sozlamada oʻchirish mumkin).
- **Menu bar popover**: ikonkaga bossang — «Yozish» tugmasi, til almashtirish, oxirgi 3 matn, fayl drop zonasi, sozlamalar/tarix/yangilanish.
- **Uzluksizlik**: mikrofon uzilishi/qurilma almashishida audio dvigatel avtomatik qayta ishga tushadi (watchdog); 6 daqiqadan oshsa yozuv xavfsiz yakunlanadi.
- **Secure Input**: parol maydoni kabi xavfsiz maydonlarda global hotkey ishlamasligi HUD va menu bar (`lock.fill`) orqali bildiriladi; yozuv xavfsiz yakunlanadi, matn saqlanmaydi.
- **Sozlamalar**: minimal oyna — klaviatura, til, mikrofon, HUD, ovoz/tebranish/formatlash, tezlik/quvvat, lugʻat, AI tozalash, tizim (Launch at Login, tarix saqlash muddati, ruxsatlar), yangilanish kanali.
- **Diagnostika**: ruxsatlar, mikrofon qurilmalari, model versiyalari, quvvat rejimi, oxirgi xatolar, «Diagnostikani nusxalash»; opt-in log `~/Library/Logs/Snoopy.log` (matn mazmunisiz).
- **Yangilanish**: 6 soatda bir marta jimgina avtomatik (ilova ochiq turganda ham), beta kanal, rollback (yangi nusxa ishga tushmasa eski nusxaga qaytish).
- **Minimal UI**: menu bar ikonkasi + bitta oyna (Sozlamalar / Tarix / Diagnostika). Dock'da koʻrinmaydi.

## Talablar

- macOS 15+ (universal: Apple Silicon + Intel)
- Mikrofon ruxsati (birinchi yozuvda soʻraladi)
- Accessibility ruxsati (matn paste qilish uchun; boʻlmasa matn clipboard'ga tushadi)

## Build

```bash
./build.sh              # universal Snoopy.app (arm64 + x86_64) yig'adi
./build.sh --install    # + /Applications/Snoopy.app ga o'rnatadi
./build.sh --icon       # ikonkani qayta generatsiya qiladi
./release.sh 0.1.1 "Oʻzgarishlar tavsifi"   # versiyani ko'tarib GitHub Release chiqaradi
```

`build.sh` nima qiladi:
1. `engine/tinyasr` ni `aarch64-apple-darwin` va `x86_64-apple-darwin` uchun yigʻib `lipo` bilan universal `libtinyasr.a` qiladi (`rustup target add x86_64-apple-darwin` kerak)
2. Modellar yoʻq boʻlsa `scripts/fetch_models.sh` orqali yuklab oladi (`Resources/models/`)
3. Swift ilovani ikkala arxitektura uchun kompilyatsiya qilib `lipo` bilan birlashtiradi
4. `~/.loomfree-signing/LoomFree.keychain-db` dagi barqaror self-signed identity bilan imzolaydi (TCC ruxsatlari rebuildlarda saqlanadi; keychain boʻlmasa ad-hoc)

## Tarqatish va yangilanishlar

- **Repo:** https://github.com/mirabbosjurayev17-byte/snoopy (GPL-3.0-or-later, tinyasr litsenziyasi sababli)
- **Release:** har bir versiya — `v0.1.x` tegi va GitHub Release'dagi `Snoopy.zip` (+ `Snoopy.zip.sha256`) asseti. `Snoopy.zip` nomi doimiy, shuning uchun `releases/latest/download/Snoopy.zip` har doim oxirgi versiyaga ishora qiladi.
- **Ilova ichidan yangilanish:** avtomatik tekshiruv — ilova ishga tushganda va ochiq turganda har 30 daqiqada (oxirgi tekshiruvdan 6 soat oʻtgach). Yangi versiya boʻlsa **jimgina oʻrnatiladi** (dialog chiqmaydi): HUD «Yangilanish yuklanmoqda…» → «Yangilanish oʻrnatildi — qayta ochilmoqda…» → ilova qayta ochiladi. Yozuv paytida tekshirilmaydi/almashtirilmaydi. Qoʻlda tekshirish (menu bar → **«Yangilanishni tekshirish…»**) dialog koʻrsatadi: «Oʻrnatish» / «Keyinroq» / «GitHub'da ochish». Oʻrnatishdan oldin yangi bundle imzosi joriy ilovaning designated requirement'i (oʻsha sertifikat root'i + `com.abbos.snoopy`) bilan tekshiriladi. URLSession bilan yuklangan fayl quarantine olmaydi, shuning uchun self-signed yangilanishlar Gatekeeper ogohlantirishisiz oʻrnatiladi.
- **Yangi versiya chiqarish:** `./release.sh <version> "notes"` — Info.plist versiyasini koʻtaradi, universal build qiladi, `dist/Snoopy.zip` yasaydi, commit+tag+push qiladi va `gh release create` bilan eʼlon qiladi.
- **Maxfiy kalitlar repo'ga tushmaydi:** `~/.loomfree-signing` faqat lokal; `.gitignore` modellar, build va `dist/` ni chiqarib tashlaydi.

### Doʻstingizga birinchi oʻrnatish

Eng oson yoʻl — Terminal (Gatekeeper ogohlantirishisiz, quarantine qoʻyilmaydi):

```bash
curl -L https://github.com/mirabbosjurayev17-byte/snoopy/releases/latest/download/Snoopy.zip -o /tmp/Snoopy.zip && rm -rf /Applications/Snoopy.app && ditto -x -k /tmp/Snoopy.zip /Applications && open /Applications/Snoopy.app
```

Yoki brauzerda `Snoopy.zip` ni yuklab oling → oching → `Snoopy.app` ni Applications'ga tashlang → ikki marta bosing → System Settings → Privacy & Security → **Open Anyway** → keyin Mikrofon va Accessibility ruxsatlarini bering. Keyingi yangilanishlar ilovaning oʻzidan keladi.

tinyasr yangilanishini olish:

```bash
./scripts/sync_tinyasr.sh   # fork main dan src/include/Cargo.toml/LICENSE ni sinxronlaydi va qayta build qiladi
```

## Ishlatish

1. `open Snoopy.app` (birinchi ishga tushishda sozlamalar oynasi ochiladi).
2. Mikrofon va Accessibility ruxsatlarini bering (sozlamalar oynasidagi yashil/orange nuqtalar va «Ochish» tugmasi).
3. Istalgan matn maydonida kursorni qoʻying.
4. Oʻng `⌥` ni ushlab turing, gapiring, qoʻyib yuboring — matn shu yerga yoziladi.
5. Yoki `⌥` ni bir marta bosing (hands-free), gapiring, tugatgach yana bir marta bosing.

Fn tugmasini tanlasangiz: System Settings → Keyboard → «Press 🌐 key to» → **Do Nothing** qilib qoʻyish **shart** (aks holda Globe tugmasi emoji oynasini ochadi, fokusni oladi va matn paste boʻlmaydi). Sozlamalarda bu holat haqida ogohlantirish chiqadi. Ishonchli variant — Oʻng `⌥` (default).

### Fayl transkripsiyasi va CLI

- Audio/video faylni **oynaga** yoki **menu bar popover'iga** tashlang → matn clipboard va Tarixga tushadi.
- Yoki Finder'da faylni «Open With → Snoopy» qiling.
- Yoki terminalda (oʻrnatishdan keyin `/opt/homebrew/bin/snoopy` yoki `~/.local/bin/snoopy` symlink yaratiladi):

```bash
snoopy transcribe voice.ogg --lang auto --copy --history
snoopy transcribe meeting.m4a --json > meeting.json
```

Formatlar: ffmpeg mavjud boʻlsa deyarli hamma narsa (m4a, mp3, wav, ogg/opus, mp4, mov…); boʻlmasa AVFoundation (m4a/mp3/wav/mp4/mov/aiff…). Til `auto` boʻlsa tinylid aniqlaydi.

### AI tozalash (lokal, ixtiyoriy)

Sozlamalar → «AI tozalash» toggle'i + «Modelni yuklab olish (~490 MB)» (Qwen2.5-0.5B-Instruct Q4, `llama-completion` orqali). Model `~/Library/Application Support/Snoopy/models/` da saqlanadi; internet faqat yuklab olishda kerak. Natija xavfsizlik tekshiruvidan oʻtmasa (juda qisqa/uzun yoki soʻzlar mos kelmasa), asl matn qoladi.

### Ruxsatlarni tiklash

```bash
tccutil reset Microphone com.abbos.snoopy
tccutil reset Accessibility com.abbos.snoopy
```

## Sozlamalar

- **Klaviatura**: Oʻng ⌥ (default) yoki Fn (🌐)
- **Til**: Avtomatik (default, tinylid) / Aralash (oʻzbek + rus + ingliz) / Oʻzbekcha (lotin) / Oʻzbekcha (kirill) / English
- **Mikrofon**: Tizim default yoki aniq qurilma (MacBook mikrofoni, Bluetooth naushnik…)
- **HUD**: joylashuv (pastda / tepada / kursor yonida), shaffoflik, shrift oʻlchami
- **Ovoz, tebranish va formatlash**: ovozli signal, trackpad tebranishi, ovozli buyruqlar + smart formatlash
- **Tezlik va quvvat**: Tez rejim (`beam 1`), batareyada tejamkor rejim (`low_cpu` + `beam 1`)
- **Lugʻat**: kontekst soʻzlari (vergul bilan) + almashtirish qoidalari (har bir qatorda `notoʻgʻri = toʻgʻri`)
- **AI tozalash**: lokal Qwen 0.5B modelini yuklab olish/oʻchirish
- **Tizim**: «Kompyuter ochilganda ishga tushish», tarixni saqlash muddati (Doim/7/30/90 kun), onboardingni qayta ochish, Mikrofon/Accessibility holati
- **Yangilanishlar**: kanal (Barqaror / Beta) + tekshirish
- **Tarix** tab: qidiruv, «Bugun/Hafta/Sevimlilar» filtrlari, teglar, sevimlilar, nusxalash, oʻchirish, `.txt`/`.md`/`.json` eksport
- **Diagnostika** tab: tizim/mikrofon/model maʼlumotlari, oxirgi xatolar, «Diagnostikani nusxalash», log toggle

### CI / avtomatik release

- `.github/workflows/ci.yml` — har push/PR'da universal build + `Tests/run_tests.sh` (logika, engine, UI smoke).
- `.github/workflows/release.yml` — `v*` tegi push qilinganda build + test + (release hali yoʻq boʻlsa) GitHub Release yaratadi. Imzolash uchun repo secrets: `SNOOPY_SIGNING_KEYCHAIN_B64` (keychain fayli base64) va `SNOOPY_KEYCHAIN_PASS`.
- Beta release: `./release.sh 0.4.0-beta.1 "notes" --beta` (prerelease; beta kanalidagi ilovalar oladi).

## Arxitektura

```
Snoopy/
├── build.sh                    # universal Rust + Swift + bundle + codesign
├── release.sh                  # versiya + zip + git tag + GitHub Release
├── scripts/
│   ├── fetch_models.sh         # uz.tzf, silero_vad.onnx, tinypar.tpar, tinylid.bin
│   └── sync_tinyasr.sh         # tinyasr fork bilan sinxronlash
├── engine/tinyasr/             # vendored tinyasr (GPL-3.0-or-later, 27a9038)
├── Resources/
│   ├── Info.plist              # com.abbos.snoopy, LSUIElement, mic izohi
│   ├── AppIcon.icns
│   ├── sounds/                 # start.wav, stop.wav (tools/make_sounds.py)
│   └── models/                 # (gitignored) uz.tzf + vad + tinypar + tinylid
├── Sources/
│   ├── App.swift               # @main, AppDelegate
│   ├── AppState.swift          # hotkey state machine, recording → transcribe → paste, secure input
│   ├── AudioRecorder.swift     # AVAudioEngine → 16 kHz mono f32, config-change restart + watchdog
│   ├── Transcriber.swift       # tinyasr C API, JSON events, tinypar, tinylid auto til
│   ├── TextNormalizer.swift    # ş→sh, ç→ch, ğ→gʻ, ö→oʻ, ü→u
│   ├── Dictionary.swift        # almashtirish qoidalari (odov = Odoo)
│   ├── TextInserter.swift      # Cmd+V → AX insert → Unicode typing fallback
│   ├── SoundPlayer.swift       # yumshoq start/stop chime
│   ├── LaunchAtLogin.swift     # SMAppService
│   ├── HotKeyMonitor.swift     # global flagsChanged monitor (⌥ / Fn) + Esc
│   ├── HUD.swift               # suzuvchi pill: matn, vaqt, til badge, debounced layout
│   ├── StatusBar.swift         # menu bar ikonkasi va menyu (lock.fill secure input)
│   ├── SettingsView.swift      # Sozlamalar + Tarix oynasi
│   ├── Settings.swift          # UserDefaults sozlamalari
│   ├── TranscriptStore.swift   # tarix (history.json) + jonli jurnal (current.txt)
│   ├── ReleaseInfo.swift       # release JSON parser + versiya taqqoslash
│   └── UpdateChecker.swift     # GitHub Releases yangilanishi (imzo tekshiruvi bilan)
├── Tests/
│   ├── run_tests.sh            # logika + engine long-audio testlari
│   ├── logic/main.swift        # normalizator, lugʻat, release, jurnal/tarix
│   └── engine/main.swift       # 45 s+ audio live session testi
└── tools/
    ├── make_icon.swift         # AppIcon.icns generatori
    ├── make_sounds.py          # start/stop chime generatori
    ├── keytest.swift           # hotkey sinovi uchun yordamchi (dev)
    └── langtest.swift          # tinyasr til rejimlari sinovi (dev)
```

Engine sozlamalari: `beam = 4` (Tez rejimda 1), `threads = 4` (M1 Pro'da eng tez), `tinypar` yoqilgan. Avtomatik rejimda `tinylid` har 1 s da soʻnggi 5 s nutqni tekshiradi va jumla tugagach tilni almashtiradi.

### Oʻlchovlar (M1 Pro 10 yadro, 12 ta Common Voice oʻzbek namunasi, 72.5 s audio)

| Rejim | Threads | Tezlik |
|---|---|---|
| File (full-context, beam 4) | 1 | 36.5× realtime |
| | 2 | 54.4× |
| | 4 | **64.7×** |
| | 8 | 51.4× |
| Live Session (beam 4) | 4 | 5.4–7.3× realtime |

Model yuklanishi ~0.12 s, RSS ~158 MiB. Aniqlik: 11/12 namunada yaxshi (CER 3.9%, WER ~12.7%); 1/12 namunada model xato qildi (ehtimoliy sabab: namuna sifati/nutq).

### Til rejimlari (tekshirilgan)

| Nutq | `uz-Latn` | `uz-Latin-Russian` | `uz-Cyrl` | `en` |
|---|---|---|---|---|
| Ruscha | lotin transliteratsiya | **kirill ruscha** | kirill | xato |
| Inglizcha | yaxshi | yaxshi | yaxshi | **aniq** |
| Oʻzbekcha | yaxshi | yaxshi | — | — |

## Testlar

```bash
./Tests/run_tests.sh
```

- **Logika testlari** (71 check): normalizator (`ş/ç/ğ/ö/ü`, rus/ingliz matni tegmasligi), lugʻat qoidalari, SmartText (raqamlar uz/ru, ovozli buyruqlar, «scratch that», filler/takrorlar, boʻshliq), release JSON parser + semver/prerelease taqqoslash, TranscriptStore (dedupe, sana/sevimli/teg, 50 cap, jurnal yozish/tiklash, retention, `.txt`/`.md`/`.json` eksport, throttle/flush).
- **Engine long-audio testi**: 45+ s nutqni live session orqali oʻtkazadi, soʻzlar soni va real vaqtdan tezligini tekshiradi (M1 Pro'da ~6× realtime, 120+ soʻz).
- **UI smoke testi**: ilovani `SNOOPY_SMOKE=1` bilan ishga tushirib, Sozlamalar → Tarix → Diagnostika oynalarini ochadi va `SNOOPY_SMOKE_OK` bilan chiqadi.

## Dev selftest

```bash
# 16 kHz mono f32 faylni engine orqali o'tkazish (mikrofon/paste kerak emas)
SNOOPY_SELFTEST_AUDIO=/path/sample.f32 SNOOPY_SELFTEST_LANG=auto \
  ./Snoopy.app/Contents/MacOS/Snoopy

# + paste ni tekshirish (Accessibility kerak; SNOOPY_PASTE_MODE=ax|type bilan fallback sinovi)
SNOOPY_SELFTEST_AUDIO=... SNOOPY_SELFTEST_PASTE=1 ./Snoopy.app/Contents/MacOS/Snoopy

# Real mikrofon bilan N soniya yozish
SNOOPY_SELFTEST_RECORD=5 ./Snoopy.app/Contents/MacOS/Snoopy

# Oynalarni ochib ko'rish: SNOOPY_OPEN_WINDOW=settings|history|diagnostics|popover
# Yangilanish testi: SNOOPY_UPDATE_CHECK=1 / SNOOPY_UPDATE_AUTO=1
# Login item testi: SNOOPY_LOGIN_TEST=1
# Fayl transkripsiyasi selftest: SNOOPY_SELFTEST_FILE=/path/file
# AI tozalash selftest: SNOOPY_SELFTEST_AI=1 (aiCleanupEnabled yoniq bo'lsin)
# Rollback helper testi: SNOOPY_ROLLBACK_TEST=1
```

## Litsenziya

Snoopy `engine/tinyasr` (GPL-3.0-or-later) ni ishlatadi; tarqatilsa, manba kod ham GPL-3.0-or-later ostida ochiq boʻlishi kerak.
