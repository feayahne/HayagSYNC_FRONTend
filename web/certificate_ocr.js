// Client-side Certificate of Enrollment text extraction (PDF.js + Tesseract.js)
// Runs 100% locally in the browser; never uses or inspects the filename.
(function () {
  function loadScript(src) {
    return new Promise((resolve, reject) => {
      const existing = document.querySelector(`script[src="${src}"]`);
      if (existing) {
        if (existing.dataset.loaded === 'true') {
          resolve();
          return;
        }
        existing.addEventListener('load', () => resolve());
        existing.addEventListener('error', () => reject(new Error(`Failed to load ${src}`)));
        return;
      }
      const script = document.createElement('script');
      script.src = src;
      script.async = true;
      script.crossOrigin = 'anonymous';
      script.onload = () => {
        script.dataset.loaded = 'true';
        resolve();
      };
      script.onerror = () => reject(new Error(`Failed to load ${src}`));
      document.head.appendChild(script);
    });
  }

  async function ensurePdfJs() {
    if (!window.pdfjsLib) {
      await loadScript('https://cdnjs.cloudflare.com/ajax/libs/pdf.js/3.11.174/pdf.min.js');
    }
    if (window.pdfjsLib && window.pdfjsLib.GlobalWorkerOptions) {
      window.pdfjsLib.GlobalWorkerOptions.workerSrc =
        'https://cdnjs.cloudflare.com/ajax/libs/pdf.js/3.11.174/pdf.worker.min.js';
    }
    return window.pdfjsLib;
  }

  async function ensureTesseract() {
    if (!window.Tesseract) {
      await loadScript('https://cdn.jsdelivr.net/npm/tesseract.js@5/dist/tesseract.min.js');
    }
    return window.Tesseract;
  }

  function base64ToUint8Array(base64) {
    const binary = atob(base64);
    const len = binary.length;
    const bytes = new Uint8Array(len);
    for (let i = 0; i < len; i++) {
      bytes[i] = binary.charCodeAt(i);
    }
    return bytes;
  }

  function isPdfBytes(bytes, mimeType, ext) {
    if (mimeType && mimeType.toLowerCase().includes('pdf')) return true;
    if (ext && ext.toLowerCase() === 'pdf') return true;
    return (
      bytes.length >= 4 &&
      bytes[0] === 0x25 && // %
      bytes[1] === 0x50 && // P
      bytes[2] === 0x44 && // D
      bytes[3] === 0x46    // F
    );
  }

  function isImageBytes(bytes, mimeType, ext) {
    if (mimeType && mimeType.toLowerCase().startsWith('image/')) return true;
    const e = (ext || '').toLowerCase();
    if (['png', 'jpg', 'jpeg', 'webp', 'bmp', 'gif', 'tif', 'tiff'].includes(e)) return true;
    if (bytes.length >= 4) {
      // PNG
      if (bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) return true;
      // JPEG
      if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return true;
      // BMP
      if (bytes[0] === 0x42 && bytes[1] === 0x4d) return true;
    }
    return false;
  }

  async function extractTextFromPdf(bytes) {
    const pdfjsLib = await ensurePdfJs();
    const loadingTask = pdfjsLib.getDocument({ data: bytes });
    const pdf = await loadingTask.promise;
    const maxPages = Math.min(pdf.numPages, 3);
    let combinedText = '';

    // 1. Try embedded text layer first (fast & exact for digital PDFs)
    for (let pageNum = 1; pageNum <= maxPages; pageNum++) {
      const page = await pdf.getPage(pageNum);
      const textContent = await page.getTextContent();
      // Preserve rough visual line breaks using Y coordinate
      let lastY = null;
      const pageLines = [];
      let currentLine = [];
      for (const item of textContent.items) {
        if (!item || typeof item.str !== 'string') continue;
        const y = item.transform ? Math.round(item.transform[5]) : null;
        if (lastY !== null && y !== null && Math.abs(y - lastY) > 4) {
          pageLines.push(currentLine.join(' ').replace(/\s+/g, ' ').trim());
          currentLine = [];
        }
        if (item.str.trim().length > 0) {
          currentLine.push(item.str.trim());
        }
        if (y !== null) lastY = y;
      }
      if (currentLine.length > 0) {
        pageLines.push(currentLine.join(' ').replace(/\s+/g, ' ').trim());
      }
      const pageText = pageLines.filter(Boolean).join('\n');
      if (pageText) combinedText += (combinedText ? '\n' : '') + pageText;
    }

    if (combinedText.replace(/\s+/g, '').length >= 30) {
      return {
        text: combinedText,
        confidence: 95,
        source: 'pdf-text',
        error: null,
      };
    }

    // 2. Fallback to rendering PDF pages to canvas + Tesseract OCR (for scanned PDFs)
    const Tesseract = await ensureTesseract();
    let ocrText = '';
    let totalConfidence = 0;
    let countedPages = 0;

    for (let pageNum = 1; pageNum <= Math.min(pdf.numPages, 2); pageNum++) {
      const page = await pdf.getPage(pageNum);
      const viewport = page.getViewport({ scale: 2.2 });
      const canvas = document.createElement('canvas');
      canvas.width = viewport.width;
      canvas.height = viewport.height;
      const ctx = canvas.getContext('2d');
      ctx.fillStyle = '#FFFFFF';
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      await page.render({ canvasContext: ctx, viewport }).promise;

      const result = await Tesseract.recognize(canvas, 'eng');
      const text = (result && result.data && result.data.text) ? result.data.text.trim() : '';
      const conf = (result && result.data && typeof result.data.confidence === 'number')
        ? result.data.confidence
        : 0;
      if (text) {
        ocrText += (ocrText ? '\n' : '') + text;
        totalConfidence += conf;
        countedPages++;
      }
    }

    return {
      text: ocrText,
      confidence: countedPages > 0 ? totalConfidence / countedPages : 0,
      source: 'pdf-ocr',
      error: ocrText ? null : 'Could not extract readable text from the PDF document.',
    };
  }

  async function extractTextFromImage(bytes, mimeType) {
    const Tesseract = await ensureTesseract();
    const blob = new Blob([bytes], { type: mimeType || 'image/png' });
    const result = await Tesseract.recognize(blob, 'eng');
    const text = (result && result.data && result.data.text) ? result.data.text.trim() : '';
    const conf = (result && result.data && typeof result.data.confidence === 'number')
      ? result.data.confidence
      : 0;
    return {
      text,
      confidence: conf,
      source: 'image-ocr',
      error: text ? null : 'Could not extract readable text from the uploaded image.',
    };
  }

  window.hayagExtractCertificateText = async function (base64Data, mimeType, extension) {
    try {
      if (!base64Data) {
        return JSON.stringify({
          text: '',
          confidence: 0,
          source: 'none',
          error: 'No file contents were provided for scanning.',
        });
      }
      const bytes = base64ToUint8Array(base64Data);

      // Plain text file
      if (
        (mimeType && mimeType.toLowerCase().startsWith('text/')) ||
        (extension && ['txt', 'csv', 'md'].includes(extension.toLowerCase()))
      ) {
        const decoder = new TextDecoder('utf-8', { fatal: false });
        const text = decoder.decode(bytes).trim();
        return JSON.stringify({
          text,
          confidence: text ? 95 : 0,
          source: 'plain-text',
          error: text ? null : 'The uploaded text file is empty.',
        });
      }

      if (isPdfBytes(bytes, mimeType, extension)) {
        const res = await extractTextFromPdf(bytes);
        return JSON.stringify(res);
      }

      if (isImageBytes(bytes, mimeType, extension)) {
        const res = await extractTextFromImage(bytes, mimeType);
        return JSON.stringify(res);
      }

      return JSON.stringify({
        text: '',
        confidence: 0,
        source: 'unsupported',
        error: 'Unsupported document format. Please upload a clear image (JPG/PNG) or PDF of the Certificate of Enrollment.',
      });
    } catch (err) {
      return JSON.stringify({
        text: '',
        confidence: 0,
        source: 'error',
        error: (err && err.message) ? err.message : String(err),
      });
    }
  };
})();
