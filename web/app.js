const state = {
  documents: [],
  activeDocumentId: null,
  currentChunkIndex: 0,
  isSpeaking: false,
  currentUtterance: null,
  currentSegmentQueue: [],
  currentSegmentIndex: 0,
  playSessionId: 0,
  selectedVoiceName: "",
  rate: 1,
};

const STORAGE_KEY = "listen-web-library-v1";

const elements = {
  fileInput: document.querySelector("#file-input"),
  demoButton: document.querySelector("#demo-button"),
  clearButton: document.querySelector("#clear-button"),
  documentList: document.querySelector("#document-list"),
  statusText: document.querySelector("#status-text"),
  fileType: document.querySelector("#file-type"),
  chunkCount: document.querySelector("#chunk-count"),
  durationText: document.querySelector("#duration-text"),
  progressText: document.querySelector("#progress-text"),
  documentTitle: document.querySelector("#document-title"),
  playButton: document.querySelector("#play-button"),
  previousButton: document.querySelector("#previous-button"),
  nextButton: document.querySelector("#next-button"),
  chunkSlider: document.querySelector("#chunk-slider"),
  currentPosition: document.querySelector("#current-position"),
  currentHeading: document.querySelector("#current-heading"),
  readerOutput: document.querySelector("#reader-output"),
  outlineList: document.querySelector("#outline-list"),
  rateSelect: document.querySelector("#rate-select"),
  voiceSelect: document.querySelector("#voice-select"),
};

boot();

async function boot() {
  restoreLibrary();
  await ensureSpeechVoices();
  bindEvents();
  render();
}

function bindEvents() {
  elements.fileInput.addEventListener("change", async (event) => {
    const [file] = event.target.files || [];
    if (!file) return;
    await importFile(file);
    event.target.value = "";
  });

  elements.demoButton.addEventListener("click", () => {
    loadDemoDocument();
  });

  elements.clearButton.addEventListener("click", () => {
    stopSpeech();
    state.documents = [];
    state.activeDocumentId = null;
    state.currentChunkIndex = 0;
    persistLibrary();
    render();
  });

  elements.playButton.addEventListener("click", () => {
    togglePlayback();
  });

  elements.previousButton.addEventListener("click", () => {
    if (!activeDocument()) return;
    state.currentChunkIndex = Math.max(0, state.currentChunkIndex - 1);
    restartIfNeeded();
    render();
  });

  elements.nextButton.addEventListener("click", () => {
    const doc = activeDocument();
    if (!doc) return;
    state.currentChunkIndex = Math.min(doc.chunks.length - 1, state.currentChunkIndex + 1);
    restartIfNeeded();
    render();
  });

  elements.chunkSlider.addEventListener("input", (event) => {
    state.currentChunkIndex = Number(event.target.value);
    restartIfNeeded();
    render();
  });

  elements.rateSelect.addEventListener("change", (event) => {
    state.rate = Number(event.target.value);
    restartIfNeeded();
  });

  elements.voiceSelect.addEventListener("change", (event) => {
    state.selectedVoiceName = event.target.value;
    restartIfNeeded();
  });

  window.speechSynthesis.addEventListener?.("voiceschanged", populateVoiceSelect);
}

async function importFile(file) {
  updateStatus("正在解析文档...");

  try {
    const extension = file.name.split(".").pop()?.toLowerCase();
    let rawText = "";

    if (extension === "pdf") {
      rawText = await parsePdf(file);
    } else if (extension === "docx") {
      rawText = await parseDocx(file);
    } else {
      throw new Error("当前仅支持 PDF 和 DOCX。");
    }

    const normalized = normalizeText(rawText);
    const chunks = buildChunks(normalized);

    if (!chunks.length) {
      throw new Error("没有提取到可朗读文本，请尝试更清晰的文档。");
    }

    const documentRecord = {
      id: crypto.randomUUID(),
      title: file.name.replace(/\.[^.]+$/, ""),
      fileType: extension.toUpperCase(),
      rawText,
      normalizedText: normalized,
      chunks,
      outline: buildOutline(chunks),
    };

    state.documents.unshift(documentRecord);
    state.activeDocumentId = documentRecord.id;
    state.currentChunkIndex = 0;
    persistLibrary();
    updateStatus("文档已准备好");
    render();
  } catch (error) {
    console.error(error);
    updateStatus(error.message || "文档解析失败");
  }
}

async function parsePdf(file) {
  const pdfjsLib = await import("https://cdnjs.cloudflare.com/ajax/libs/pdf.js/4.3.136/pdf.min.mjs");
  pdfjsLib.GlobalWorkerOptions.workerSrc = "https://cdnjs.cloudflare.com/ajax/libs/pdf.js/4.3.136/pdf.worker.min.mjs";

  const arrayBuffer = await file.arrayBuffer();
  const pdf = await pdfjsLib.getDocument({ data: arrayBuffer }).promise;
  const pageTexts = [];

  for (let pageNumber = 1; pageNumber <= pdf.numPages; pageNumber += 1) {
    const page = await pdf.getPage(pageNumber);
    const content = await page.getTextContent();
    const text = content.items.map((item) => item.str).join(" ");
    pageTexts.push(text);
  }

  return pageTexts.join("\n\n");
}

async function parseDocx(file) {
  if (!window.mammoth) {
    throw new Error("DOCX 解析器还没准备好，请稍后重试。");
  }

  const arrayBuffer = await file.arrayBuffer();
  const result = await window.mammoth.extractRawText({ arrayBuffer });
  return result.value;
}

function normalizeText(input) {
  const unified = removeInlinePageArtifacts(input.replace(/\r\n/g, "\n").replace(/\r/g, "\n"));
  const lines = unified.split("\n").map((line) => line.trim());
  const frequencyMap = new Map();

  for (const line of lines) {
    if (!line) continue;
    frequencyMap.set(line, (frequencyMap.get(line) || 0) + 1);
  }

  const filtered = lines.filter((line) => {
    if (!line) return true;
    if (/^\d{1,4}$/.test(line)) return false;
    if (/[.·•]{4,}/.test(line)) return false;
    if (isLikelyPageFooter(line)) return false;
    if ((frequencyMap.get(line) || 0) >= 3 && line.length <= 60) return false;
    return true;
  });

  const paragraphs = [];
  let current = "";

  for (const line of filtered) {
    if (!line) {
      flushParagraph();
      continue;
    }

    if (!current) {
      current = line;
      continue;
    }

    if (isHeading(line) || /[。！？.!?:：]$/.test(current)) {
      flushParagraph();
      current = line;
      continue;
    }

    current += ` ${line}`;
  }

  flushParagraph();
  return paragraphs.join("\n\n");

  function flushParagraph() {
    const cleaned = current.replace(/\s+/g, " ").trim();
    if (cleaned) paragraphs.push(cleaned);
    current = "";
  }
}

function buildChunks(text) {
  const paragraphs = text.split("\n\n").map((item) => item.trim()).filter(Boolean);
  const chunks = [];
  let activeHeading = "";

  paragraphs.forEach((paragraph) => {
    if (isHeading(paragraph)) {
      activeHeading = paragraph;
      return;
    }

    chunks.push({
      heading: activeHeading,
      text: paragraph,
      durationSeconds: estimateDuration(paragraph),
    });
  });

  return chunks;
}

function isHeading(line) {
  if (line.length > 36) return false;
  return /^(第[一二三四五六七八九十百0-9]+[章节部分篇]|(\d+(\.\d+){0,2})\s)/.test(line) || (line.length <= 18 && !line.includes(" "));
}

function isLikelyPageFooter(line) {
  const compact = line.replace(/\s+/g, " ").trim();

  if (/^第\s*[A-Za-z0-9\-]+页$/.test(compact)) return true;
  if (/[-_]\s*第\s*[A-Za-z0-9\-]+页$/.test(compact)) return true;
  if (/第\s*[IVXLCDM0-9A-Za-z\-]+页$/.test(compact) && compact.length <= 80) return true;

  if (
    /(文集|全集|辑|册|卷)/.test(compact) &&
    /第\s*[IVXLCDM0-9A-Za-z\-]+页$/.test(compact)
  ) {
    return true;
  }

  if (
    /第\s*[一二三四五六七八九十百0-9]+\s*(辑|册|卷)/.test(compact) &&
    /第\s*[IVXLCDM0-9A-Za-z\-]+页$/.test(compact)
  ) {
    return true;
  }

  return false;
}

function removeInlinePageArtifacts(text) {
  const patterns = [
    /[^\n]{0,60}第\s*[IVXLCDM0-9A-Za-z]+(?:-[IVXLCDM0-9A-Za-z]+){0,4}\s*页/g,
    /[^\n]{0,80}(?:文集|全集)[^\n]{0,40}第\s*[一二三四五六七八九十百0-9]+\s*(?:辑|册|卷)[^\n]{0,20}第\s*[IVXLCDM0-9A-Za-z]+(?:-[IVXLCDM0-9A-Za-z]+){0,4}\s*页/g,
    /[^\n]{0,80}[-_]\s*第\s*[IVXLCDM0-9A-Za-z]+(?:-[IVXLCDM0-9A-Za-z]+){0,4}\s*页/g,
  ];

  let cleaned = text;
  for (const pattern of patterns) {
    cleaned = cleaned.replace(pattern, "\n");
  }

  return cleaned;
}

function estimateDuration(text) {
  return Math.max(10, Math.round(text.length / 5.5));
}

function activeDocument() {
  return state.documents.find((item) => item.id === state.activeDocumentId) || null;
}

function selectDocument(documentId) {
  stopSpeech();
  state.activeDocumentId = documentId;
  state.currentChunkIndex = 0;
  persistLibrary();
  render();
}

function togglePlayback() {
  if (!activeDocument()) return;

  if (state.isSpeaking) {
    stopSpeech();
    render();
    return;
  }

  speakCurrentChunk();
}

function speakCurrentChunk() {
  const doc = activeDocument();
  if (!doc) return;

  const chunk = doc.chunks[state.currentChunkIndex];
  if (!chunk) return;

  stopSpeech(false);
  state.playSessionId += 1;
  state.currentSegmentQueue = splitTextForSpeech(chunk.text);
  state.currentSegmentIndex = 0;
  renderReader(chunk, true);
  speakSegment(chunk, state.playSessionId);
}

function speakSegment(chunk, sessionId) {
  if (sessionId !== state.playSessionId) return;

  const segment = state.currentSegmentQueue[state.currentSegmentIndex];
  if (!segment) {
    finishChunkPlayback(sessionId);
    return;
  }

  const utterance = new SpeechSynthesisUtterance(segment.text);
  utterance.rate = state.rate;
  utterance.pitch = 1.02;
  utterance.lang = "zh-CN";

  const selectedVoice = speechSynthesis.getVoices().find((voice) => voice.name === state.selectedVoiceName);
  if (selectedVoice) {
    utterance.voice = selectedVoice;
    utterance.lang = selectedVoice.lang;
  }

  utterance.onstart = () => {
    if (sessionId !== state.playSessionId) return;
    state.isSpeaking = true;
    updateStatus("正在朗读");
    renderReader(chunk, true, { start: segment.start, end: segment.end });
    render();
  };

  utterance.onend = () => {
    if (sessionId !== state.playSessionId) return;
    state.currentSegmentIndex += 1;
    const pauseAfterMs = segment.pauseAfterMs ?? 140;
    window.setTimeout(() => {
      speakSegment(chunk, sessionId);
    }, pauseAfterMs);
  };

  utterance.onerror = () => {
    if (sessionId !== state.playSessionId) return;
    state.isSpeaking = false;
    updateStatus("朗读失败，请尝试切换浏览器或语音");
    render();
  };

  state.currentUtterance = utterance;
  speechSynthesis.speak(utterance);
}

function stopSpeech(clearUtterance = true) {
  state.playSessionId += 1;
  speechSynthesis.cancel();
  state.isSpeaking = false;
  state.currentSegmentQueue = [];
  state.currentSegmentIndex = 0;
  if (clearUtterance) {
    state.currentUtterance = null;
  }
}

function restartIfNeeded() {
  if (state.isSpeaking) {
    speakCurrentChunk();
  } else {
    renderReader(activeDocument()?.chunks[state.currentChunkIndex] || null, false);
    render();
  }
}

function render() {
  populateVoiceSelect();
  renderLibrary();
  renderActiveDocument();
  renderOutline();
}

function renderLibrary() {
  if (!state.documents.length) {
    elements.documentList.innerHTML = `
      <div class="empty-card">
        <p>还没有导入文档。</p>
        <span>你可以选择本地 PDF / DOCX，或者先加载演示内容体验播放。</span>
      </div>
    `;
    return;
  }

  elements.documentList.innerHTML = state.documents
    .map((doc) => {
      const isActive = doc.id === state.activeDocumentId;
      return `
        <article class="document-card ${isActive ? "active" : ""}" data-id="${doc.id}">
          <h3>${escapeHtml(doc.title)}</h3>
          <div class="document-meta">
            <span>${doc.fileType}</span>
            <span>${doc.chunks.length} 段</span>
            <span>${formatDuration(totalDuration(doc))}</span>
          </div>
        </article>
      `;
    })
    .join("");

  elements.documentList.querySelectorAll(".document-card").forEach((card) => {
    card.addEventListener("click", () => {
      selectDocument(card.dataset.id);
    });
  });
}

function renderActiveDocument() {
  const doc = activeDocument();

  if (!doc) {
    elements.documentTitle.textContent = "未选择文档";
    elements.fileType.textContent = "-";
    elements.chunkCount.textContent = "0";
    elements.durationText.textContent = "0 分钟";
    elements.progressText.textContent = "0 / 0";
    elements.chunkSlider.max = 0;
    elements.chunkSlider.value = 0;
    elements.currentPosition.textContent = "第 0 段";
    elements.currentHeading.textContent = "等待内容";
    elements.playButton.textContent = "开始朗读";
    renderReader(null, false);
    return;
  }

  const chunk = doc.chunks[state.currentChunkIndex];
  elements.documentTitle.textContent = doc.title;
  elements.fileType.textContent = doc.fileType;
  elements.chunkCount.textContent = String(doc.chunks.length);
  elements.durationText.textContent = formatDuration(totalDuration(doc));
  elements.progressText.textContent = `${state.currentChunkIndex + 1} / ${doc.chunks.length}`;
  elements.chunkSlider.max = Math.max(0, doc.chunks.length - 1);
  elements.chunkSlider.value = state.currentChunkIndex;
  elements.currentPosition.textContent = `第 ${state.currentChunkIndex + 1} 段`;
  elements.currentHeading.textContent = chunk?.heading || "正文段落";
  elements.playButton.textContent = state.isSpeaking ? "暂停朗读" : "开始朗读";
  renderReader(chunk || null, state.isSpeaking);
}

function renderOutline() {
  const doc = activeDocument();

  if (!doc || !doc.outline?.length) {
    elements.outlineList.innerHTML = `
      <div class="empty-card">
        <p>导入文档后，这里会显示识别出的目录和段落。</p>
        <span>你可以从任意标题或段落开始朗读。</span>
      </div>
    `;
    return;
  }

  elements.outlineList.innerHTML = doc.outline
    .map((item) => {
      const isActive = item.chunkIndex === state.currentChunkIndex;
      return `
        <article class="outline-card outline-depth-${Math.min(item.depth, 3)} ${isActive ? "active" : ""}" data-chunk-index="${item.chunkIndex}">
          <p class="outline-title">${escapeHtml(item.title)}</p>
          <div class="outline-meta">
            <span>${item.kind === "heading" ? "目录" : "段落"}</span>
            <span>从第 ${item.chunkIndex + 1} 段开始</span>
          </div>
        </article>
      `;
    })
    .join("");

  elements.outlineList.querySelectorAll(".outline-card").forEach((card) => {
    card.addEventListener("click", () => {
      startFromChunk(Number(card.dataset.chunkIndex));
    });
  });
}

function renderReader(chunk, isSpeaking, activeRange = null) {
  if (!chunk) {
    elements.readerOutput.innerHTML = `
      <div class="empty-reading">
        <h3>先导入一个文档</h3>
        <p>网页版会尝试提取文档正文，然后通过浏览器自带语音朗读。</p>
      </div>
    `;
    return;
  }

  const renderedText = isSpeaking && activeRange
    ? highlightRange(chunk.text, activeRange.start, activeRange.end)
    : escapeHtml(chunk.text);

  elements.readerOutput.innerHTML = `
    ${chunk.heading ? `<p class="chunk-heading">${escapeHtml(chunk.heading)}</p>` : ""}
    <p class="chunk-text">${renderedText}</p>
  `;
}

function populateVoiceSelect() {
  const rankedVoices = speechSynthesis
    .getVoices()
    .filter((voice) => voice.lang.startsWith("zh") || voice.lang.startsWith("en"))
    .filter((voice) => !/tingting|婷婷/i.test(`${voice.name} ${voice.voiceURI}`))
    .sort((left, right) => scoreVoice(right) - scoreVoice(left));

  const chineseVoices = rankedVoices.filter((voice) => voice.lang.startsWith("zh"));
  const englishVoice = rankedVoices.find((voice) => voice.lang.startsWith("en"));
  const voices = englishVoice ? [...chineseVoices, englishVoice] : chineseVoices;

  if (!voices.length) {
    elements.voiceSelect.innerHTML = `<option value="">系统默认</option>`;
    return;
  }

  if (!state.selectedVoiceName || !voices.some((voice) => voice.name === state.selectedVoiceName)) {
    state.selectedVoiceName = voices.find((voice) => voice.lang.startsWith("zh"))?.name || voices[0].name;
  }

  elements.voiceSelect.innerHTML = [
    `<option value="">系统默认</option>`,
    ...voices.map((voice) => {
      const selected = voice.name === state.selectedVoiceName ? "selected" : "";
      return `<option value="${escapeHtml(voice.name)}" ${selected}>${escapeHtml(`${voiceDisplayName(voice)} (${voice.lang})`)}</option>`;
    }),
  ].join("");
}

function ensureSpeechVoices() {
  return new Promise((resolve) => {
    const voices = speechSynthesis.getVoices();
    if (voices.length) {
      populateVoiceSelect();
      resolve();
      return;
    }

    const timer = window.setTimeout(() => {
      populateVoiceSelect();
      resolve();
    }, 1000);

    speechSynthesis.onvoiceschanged = () => {
      window.clearTimeout(timer);
      populateVoiceSelect();
      resolve();
    };
  });
}

function totalDuration(doc) {
  return doc.chunks.reduce((sum, chunk) => sum + chunk.durationSeconds, 0);
}

function formatDuration(seconds) {
  const minutes = Math.max(1, Math.round(seconds / 60));
  if (minutes >= 60) {
    const hours = Math.floor(minutes / 60);
    const remainingMinutes = minutes % 60;
    return remainingMinutes ? `${hours} 小时 ${remainingMinutes} 分钟` : `${hours} 小时`;
  }
  return `${minutes} 分钟`;
}

function updateStatus(text) {
  elements.statusText.textContent = text;
}

function loadDemoDocument() {
  stopSpeech();

  const rawText = `
第一章 产品愿景

Listen Web 是一个把文档转成声音体验的原型。用户上传 PDF 或 Word 文件后，系统先提取正文，再按自然段切分，最后通过浏览器内置语音朗读出来。

第二章 核心体验

第一步，导入文件。第二步，查看清洗后的正文。第三步，点击开始朗读，在通勤、走路或做家务时继续吸收内容。

第三章 后续方向

未来可以加入摘要先听、重点提取、账号同步、移动端安装包，以及与 iPhone 原生 App 共用的文档处理逻辑。
  `;

  const normalized = normalizeText(rawText);
  const chunks = buildChunks(normalized);

  const doc = {
    id: crypto.randomUUID(),
    title: "Listen 演示文档",
    fileType: "DEMO",
    rawText,
    normalizedText: normalized,
    chunks,
    outline: buildOutline(chunks),
  };

  state.documents = [doc, ...state.documents];
  state.activeDocumentId = doc.id;
  state.currentChunkIndex = 0;
  persistLibrary();
  updateStatus("演示内容已加载");
  render();
}

function splitTextForSpeech(text) {
  const sentences = [];
  const regex = /[^。！？!?]+[。！？!?]?/g;
  let match;

  while ((match = regex.exec(text)) !== null) {
    const segmentText = match[0].trim();
    if (!segmentText) continue;
    sentences.push({
      text: segmentText,
      start: match.index,
      end: match.index + match[0].length,
      pauseAfterMs: /[。！？!?]$/.test(segmentText) ? 440 : 140,
    });
  }

  if (!sentences.length && text.trim()) {
    sentences.push({
      text: text.trim(),
      start: 0,
      end: text.trim().length,
      pauseAfterMs: 440,
    });
  }

  const refined = [];
  for (const sentence of sentences) {
    if (sentence.text.length <= 42) {
      refined.push(sentence);
      continue;
    }

    refined.push(...splitLongSentence(sentence));
  }

  return refined;
}

function startFromChunk(chunkIndex) {
  const doc = activeDocument();
  if (!doc) return;

  state.currentChunkIndex = Math.max(0, Math.min(chunkIndex, doc.chunks.length - 1));
  persistLibrary();
  restartIfNeeded();
  render();
}

function buildOutline(chunks) {
  const outline = [];
  let lastHeading = null;

  chunks.forEach((chunk, index) => {
    const heading = chunk.heading?.trim();

    if (heading && heading !== lastHeading) {
      outline.push({
        kind: "heading",
        title: heading,
        chunkIndex: index,
        depth: inferHeadingDepth(heading),
      });
      lastHeading = heading;
    }

    outline.push({
      kind: "chunk",
      title: summarizeChunk(chunk.text),
      chunkIndex: index,
      depth: heading ? Math.min(inferHeadingDepth(heading) + 1, 3) : 0,
    });
  });

  return dedupeOutline(outline);
}

function inferHeadingDepth(heading) {
  const trimmed = heading.trim();

  if (/^\d+\.\d+\.\d+/.test(trimmed)) return 2;
  if (/^\d+\.\d+/.test(trimmed)) return 1;
  if (/^\d+\s/.test(trimmed)) return 0;
  if (/^第[一二三四五六七八九十百0-9]+章/.test(trimmed)) return 0;
  if (/^第[一二三四五六七八九十百0-9]+节/.test(trimmed)) return 1;
  if (/^第[一二三四五六七八九十百0-9]+部分/.test(trimmed)) return 0;
  return 0;
}

function summarizeChunk(text) {
  const trimmed = text.trim();
  return trimmed.length <= 34 ? trimmed : `${trimmed.slice(0, 34)}...`;
}

function dedupeOutline(items) {
  const seen = new Set();
  return items.filter((item) => {
    const key = `${item.kind}-${item.title}-${item.chunkIndex}`;
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

function splitLongSentence(sentence) {
  const pieces = [];
  let cursor = 0;
  const compactText = sentence.text;
  const softBreakRegex = /(.{18,36})([，,、；;：:])/g;
  let match;

  while ((match = softBreakRegex.exec(compactText)) !== null) {
    const endIndex = match.index + match[1].length + 1;
    pieces.push({
      text: compactText.slice(cursor, endIndex).trim(),
      start: sentence.start + cursor,
      end: sentence.start + endIndex,
      pauseAfterMs: 120,
    });
    cursor = endIndex;
  }

  const remaining = compactText.slice(cursor).trim();
  if (remaining) {
    if (remaining.length > 40) {
      pieces.push(...splitByLength(remaining, sentence.start + cursor));
    } else {
      pieces.push({
        text: remaining,
        start: sentence.start + cursor,
        end: sentence.start + cursor + remaining.length,
        pauseAfterMs: sentence.pauseAfterMs ?? 440,
      });
    }
  }

  return pieces.filter((piece) => piece.text);
}

function splitByLength(text, absoluteStart) {
  const pieces = [];
  let index = 0;

  while (index < text.length) {
    const slice = text.slice(index, index + 34).trim();
    if (slice) {
      pieces.push({
        text: slice,
        start: absoluteStart + index,
        end: absoluteStart + index + slice.length,
        pauseAfterMs: index + 34 < text.length ? 90 : 440,
      });
    }
    index += 34;
  }

  return pieces;
}

function finishChunkPlayback(sessionId) {
  if (sessionId !== state.playSessionId) return;

  const currentDoc = activeDocument();
  if (!currentDoc) return;

  if (state.currentChunkIndex < currentDoc.chunks.length - 1) {
    state.currentChunkIndex += 1;
    speakCurrentChunk();
  } else {
    state.isSpeaking = false;
    state.currentSegmentQueue = [];
    state.currentSegmentIndex = 0;
    updateStatus("朗读完成");
    render();
  }
}

function highlightRange(text, start, end) {
  const safeStart = Math.max(0, Math.min(start, text.length));
  const safeEnd = Math.max(safeStart, Math.min(end, text.length));
  const before = escapeHtml(text.slice(0, safeStart));
  const current = escapeHtml(text.slice(safeStart, safeEnd));
  const after = escapeHtml(text.slice(safeEnd));
  return `${before}<mark>${current}</mark>${after}`;
}

function scoreVoice(voice) {
  const name = `${voice.name} ${voice.voiceURI}`.toLowerCase();
  let score = 0;

  if (voice.lang.startsWith("zh")) score += 20;
  if (/premium|enhanced|natural|neural|online/.test(name)) score += 18;
  if (/tingting|xiaoxiao|yunxi|meijia|sin-ji|siri/.test(name)) score += 12;
  if (/compact|default/.test(name)) score -= 6;
  return score;
}

function voiceDisplayName(voice) {
  const score = scoreVoice(voice);
  const languageLabel = voice.lang.startsWith("zh") ? "中文" : "英文";
  if (score >= 30) return `${voice.name} · ${languageLabel} · 更自然`;
  return `${voice.name} · ${languageLabel}`;
}

function escapeHtml(value) {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

function persistLibrary() {
  try {
    localStorage.setItem(
      STORAGE_KEY,
      JSON.stringify({
        documents: state.documents,
        activeDocumentId: state.activeDocumentId,
        currentChunkIndex: state.currentChunkIndex,
      })
    );
  } catch (error) {
    console.warn("Failed to persist library", error);
  }
}

function restoreLibrary() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return;

    const payload = JSON.parse(raw);
    state.documents = Array.isArray(payload.documents) ? payload.documents : [];
    state.activeDocumentId = payload.activeDocumentId || state.documents[0]?.id || null;
    state.currentChunkIndex = Number.isInteger(payload.currentChunkIndex) ? payload.currentChunkIndex : 0;
  } catch (error) {
    console.warn("Failed to restore library", error);
  }
}
