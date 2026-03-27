# Listen

`Listen` now includes two tracks:

- `web/`: a browser MVP you can run immediately
- `Listen.xcodeproj`: the iOS native prototype we started earlier

## Web MVP

The web version is a static app with no build step. It supports:

- importing `.pdf` and `.docx`
- extracting PDF text in the browser
- extracting DOCX text in the browser
- cleaning and chunking text for listening
- reading content with the browser Speech Synthesis API
- switching voice, speed, and chunk position

### Run locally

From the project root:

```bash
python3 -m http.server 4173
```

Then open:

```text
http://127.0.0.1:4173/web/
```

## Publish with GitHub Pages

The repo is now prepared for GitHub Pages using the `docs/` folder.

### What is ready

- `docs/index.html`
- `docs/styles.css`
- `docs/app.js`
- `docs/.nojekyll`

### Publish steps

1. Create a GitHub repository and push this project.
2. Open the repository on GitHub.
3. Go to `Settings` -> `Pages`.
4. In `Build and deployment`, choose:
   - `Source`: `Deploy from a branch`
   - `Branch`: `main`
   - `Folder`: `/docs`
5. Save.
6. Wait about 1-3 minutes for GitHub Pages to finish publishing.

Your public URL will usually look like:

```text
https://YOUR_GITHUB_USERNAME.github.io/YOUR_REPOSITORY_NAME/
```

### After publishing

- Open the GitHub Pages URL on your iPhone directly, even outside your home Wi-Fi.
- For best speech playback, use Safari on iPhone.
- If you update the web app later, copy the latest `web/` files into `docs/` again before pushing.

### Web notes

- PDF parsing uses `pdf.js` from CDN at runtime.
- DOCX parsing uses `mammoth` from CDN at runtime.
- Speech playback uses the browser's built-in TTS, so available voices depend on your device and browser.
- Safari and Chrome on iPhone both work better after the page has received a direct tap before playback.

## iOS prototype

The native iOS prototype is still in the repo and includes:

- document import for `.pdf` and `.docx`
- PDF text extraction and OCR fallback
- text chunking
- `AVSpeechSynthesizer` playback
- background audio setup

### Run on iPhone

1. Open `Listen.xcodeproj` in Xcode on a Mac with the full Xcode app installed.
2. Change the bundle identifier from `com.example.Listen` to your own identifier.
3. Select your Apple Development team in Signing & Capabilities.
4. Connect your iPhone, trust the developer certificate, and run the app on device.
