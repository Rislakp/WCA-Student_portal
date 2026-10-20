// Protected Canvas-based PDF Viewer
// White Coat Academy Student Portal - Frontend Protection

(function () {
  'use strict';

  function sendParentMessage(msgObj) {
    try {
      if (window.parent && window.parent !== window) {
        window.parent.postMessage(msgObj, '*');
        // Also send as JSON string for maximum cross-browser compatibility with Dart web listeners
        try {
          window.parent.postMessage(JSON.stringify(msgObj), '*');
        } catch (_) {}
      }
    } catch (_) {}
  }

  function notifyParentCopyRestricted() {
    sendParentMessage({ type: 'WCA_COPY_RESTRICTED' });
  }

  // 1. Strict anti-copy, anti-selection, anti-drag, anti-contextmenu hooks
  function preventEvent(e) {
    if (e.target && (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA')) {
      return;
    }
    e.preventDefault();
    e.stopPropagation();
  }

  document.addEventListener('contextmenu', preventEvent, true);
  document.addEventListener('selectstart', preventEvent, true);
  document.addEventListener('dragstart', preventEvent, true);

  document.addEventListener('copy', function (e) {
    if (e.target && (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA')) {
      return;
    }
    e.preventDefault();
    e.stopPropagation();
    if (e.clipboardData) {
      e.clipboardData.setData('text/plain', '');
    }
    notifyParentCopyRestricted();
  }, true);

  document.addEventListener('cut', function (e) {
    if (e.target && (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA')) {
      return;
    }
    e.preventDefault();
    e.stopPropagation();
    if (e.clipboardData) {
      e.clipboardData.setData('text/plain', '');
    }
    notifyParentCopyRestricted();
  }, true);

  document.addEventListener('keydown', function (e) {
    if (e.target && (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA')) {
      return;
    }
    const isCtrlOrCmd = e.ctrlKey || e.metaKey;
    if (isCtrlOrCmd) {
      const key = (e.key || '').toLowerCase();
      const code = e.keyCode;
      // c (Copy), x (Cut), a (Select all), p (Print), s (Save), u (View source)
      if (key === 'c' || code === 67 ||
          key === 'x' || code === 88 ||
          key === 'a' || code === 65 ||
          key === 'p' || code === 80 ||
          key === 's' || code === 83 ||
          key === 'u' || code === 85) {
        e.preventDefault();
        e.stopPropagation();
        if (key === 'c' || code === 67 || key === 'x' || code === 88) {
          notifyParentCopyRestricted();
        }
      }
    }
  }, true);

  // 2. DOM Elements
  const viewerContainer = document.getElementById('viewerContainer');
  const loadingOverlay = document.getElementById('loadingOverlay');
  const errorOverlay = document.getElementById('errorOverlay');
  const errorMessage = document.getElementById('errorMessage');
  const retryBtn = document.getElementById('retryBtn');

  const prevPageBtn = document.getElementById('prevPageBtn');
  const nextPageBtn = document.getElementById('nextPageBtn');
  const pageNumberInput = document.getElementById('pageNumberInput');
  const numPagesText = document.getElementById('numPagesText');

  const zoomInBtn = document.getElementById('zoomInBtn');
  const zoomOutBtn = document.getElementById('zoomOutBtn');
  const zoomLevelText = document.getElementById('zoomLevelText');
  const fitWidthBtn = document.getElementById('fitWidthBtn');

  // 3. State
  let pdfDoc = null;
  let totalPages = 0;
  let currentScale = 1.0;
  let pageRenderingTasks = new Map();
  let renderedPages = new Set();
  let pageObserver = null;
  let naturalPageWidth = 0;
  let savedPageNum = 1;
  let currentDocumentUrl = '';

  // Listen for refresh messages from parent Flutter modal
  window.addEventListener('message', function (event) {
    if (!event.data) return;
    let data = event.data;
    if (typeof data === 'string') {
      try {
        data = JSON.parse(data);
      } catch (_) {}
    }
    if (data && data.type === 'WCA_URL_REFRESHED' && data.url) {
      console.log('[ProtectedViewer] Received refreshed URL from parent');
      const targetPage = parseInt(data.page, 10) || parseInt(pageNumberInput.value, 10) || savedPageNum || 1;
      savedPageNum = targetPage;
      currentDocumentUrl = data.url;
      loadDocument(data.url);
    }
  });

  // 4. Extract PDF URL
  function getRawHash() {
    try {
      const href = window.location.href;
      const hashIndex = href.indexOf('#');
      if (hashIndex !== -1) {
        return href.substring(hashIndex + 1);
      }
    } catch (_) {}
    return '';
  }

  function getPdfUrl() {
    // 1. Extract raw hash from window.location.href
    // Modern browsers (Chrome, Safari) automatically decode window.location.hash,
    // which un-escapes %26 to & and %252F to %2F, breaking AWS SigV4 signed URLs.
    // Reading directly from window.location.href preserves the raw percent-encoding.
    let rawHash = getRawHash();
    if (!rawHash && window.location.hash && window.location.hash.length > 1) {
      rawHash = window.location.hash.substring(1);
    }

    if (rawHash) {
      // Extract page parameter if present
      const pageMatch = rawHash.match(/(?:^|&)page=(\d+)/);
      if (pageMatch) {
        const p = parseInt(pageMatch[1], 10);
        if (p > 0) savedPageNum = p;
      }

      // Extract file parameter
      const filePrefix = 'file=';
      const fileIdx = rawHash.indexOf(filePrefix);
      if (fileIdx !== -1) {
        let filePortion = rawHash.substring(fileIdx + filePrefix.length);
        const pageSuffixMatch = filePortion.match(/&page=\d+.*$/);
        if (pageSuffixMatch) {
          filePortion = filePortion.substring(0, pageSuffixMatch.index);
        }
        try {
          return decodeURIComponent(filePortion);
        } catch (_) {
          return filePortion;
        }
      }

      // Fallback: direct hash (#https://...)
      let direct = rawHash;
      const pageSuffixMatch = direct.match(/&page=\d+.*$/);
      if (pageSuffixMatch) {
        direct = direct.substring(0, pageSuffixMatch.index);
      }
      try {
        return decodeURIComponent(direct);
      } catch (_) {
        return direct;
      }
    }

    // 2. Fallback to query parameter (?file=...)
    try {
      const search = window.location.search;
      if (search) {
        const params = new URLSearchParams(search);
        const pageParam = params.get('page');
        if (pageParam) {
          const p = parseInt(pageParam, 10);
          if (p > 0) savedPageNum = p;
        }
        const file = params.get('file');
        if (file) {
          try {
            return decodeURIComponent(file);
          } catch (_) {
            return file;
          }
        }
      }
    } catch (_) {}

    return '';
  }

  // 5. Initialize PDF.js
  if (typeof pdfjsLib !== 'undefined') {
    try {
      pdfjsLib.GlobalWorkerOptions.workerSrc = new URL('pdf.worker.min.js', window.location.href).href;
    } catch (_) {
      pdfjsLib.GlobalWorkerOptions.workerSrc = 'pdf.worker.min.js';
    }
  }

  function sanitizeUrl(rawUrl) {
    try {
      const u = new URL(rawUrl);
      return u.origin + u.pathname;
    } catch (_) {
      return (rawUrl || '').split('?')[0];
    }
  }

  function stripHash(rawUrl) {
    if (!rawUrl) return '';
    const hashIndex = rawUrl.indexOf('#');
    return hashIndex !== -1 ? rawUrl.substring(0, hashIndex) : rawUrl;
  }

  async function loadDocument(url, targetPage) {
    if (!url) {
      showError('No document URL specified.');
      return;
    }
    if (targetPage && targetPage > 0) {
      savedPageNum = targetPage;
    }
    currentDocumentUrl = url;

    loadingOverlay.style.display = 'flex';
    errorOverlay.style.display = 'none';
    viewerContainer.innerHTML = '';
    renderedPages.clear();
    pageRenderingTasks.clear();

    try {
      const cleanUrl = stripHash(url);
      const loadingTask = pdfjsLib.getDocument({
        url: cleanUrl,
        withCredentials: false,
        cMapUrl: 'https://cdnjs.cloudflare.com/ajax/libs/pdf.js/3.11.174/cmaps/',
        cMapPacked: true,
      });

      pdfDoc = await loadingTask.promise;
      totalPages = pdfDoc.numPages;
      numPagesText.textContent = totalPages;
      pageNumberInput.max = totalPages;

      // Sample first page for natural dimension
      const firstPage = await pdfDoc.getPage(1);
      const unscaledViewport = firstPage.getViewport({ scale: 1.0 });
      naturalPageWidth = unscaledViewport.width;

      // Auto-calculate Fit Width for initial display
      calculateFitWidthScale();

      // Build placeholders for all pages
      createPagePlaceholders();

      // Initialize intersection observer for lazy rendering
      initIntersectionObserver();

      loadingOverlay.style.display = 'none';
      updateControls();

      // Restore saved page if valid
      if (savedPageNum && savedPageNum > 1 && savedPageNum <= totalPages) {
        setTimeout(() => {
          scrollToPage(savedPageNum);
        }, 150);
      }

      // Notify parent Flutter modal that document is ready
      sendParentMessage({ type: 'WCA_VIEWER_READY' });
    } catch (err) {
      console.error('[ProtectedViewer] Failed to load PDF:', sanitizeUrl(url), err && err.message ? err.message : err);
      const isAuthOrExpiry = err && (
        err.status === 403 ||
        (err.message && (
          err.message.includes('403') ||
          err.message.toLowerCase().includes('expired') ||
          err.message.toLowerCase().includes('signature') ||
          err.message.toLowerCase().includes('access denied')
        ))
      );
      if (isAuthOrExpiry) {
        sendParentMessage({ type: 'WCA_REQUEST_URL_REFRESH' });
      }

      let msg = 'Failed to load PDF document.';
      if (err && (err.name === 'SecurityError' || (err.message && err.message.toLowerCase().includes('cors')))) {
        msg = 'The document could not be loaded in protected canvas mode due to cross-origin security restrictions. You can switch to the Alternate Viewer using the toolbar button above.';
      } else if (err && err.message) {
        msg = err.message;
      }
      showError(msg);
      sendParentMessage({ type: 'WCA_VIEWER_ERROR', error: msg });
    }
  }

  function calculateFitWidthScale() {
    if (!naturalPageWidth) return;
    const availableWidth = viewerContainer.clientWidth - 40; // padding
    if (availableWidth > 200) {
      const targetScale = Math.min(Math.max(availableWidth / naturalPageWidth, 0.5), 2.5);
      currentScale = Math.round(targetScale * 100) / 100;
    }
  }

  function createPagePlaceholders() {
    viewerContainer.innerHTML = '';
    for (let pageNum = 1; pageNum <= totalPages; pageNum++) {
      const wrapper = document.createElement('div');
      wrapper.className = 'pdf-page-wrapper';
      wrapper.id = 'page-wrapper-' + pageNum;
      wrapper.dataset.pageNum = pageNum;

      // Placeholder sizing
      const estimatedWidth = naturalPageWidth ? naturalPageWidth * currentScale : 600;
      const estimatedHeight = naturalPageWidth ? estimatedWidth * 1.414 : 850;
      wrapper.style.width = Math.floor(estimatedWidth) + 'px';
      wrapper.style.minHeight = Math.floor(estimatedHeight) + 'px';

      const canvas = document.createElement('canvas');
      canvas.id = 'page-canvas-' + pageNum;
      wrapper.appendChild(canvas);

      viewerContainer.appendChild(wrapper);
    }
  }

  function initIntersectionObserver() {
    if (pageObserver) {
      pageObserver.disconnect();
    }

    pageObserver = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            const pageNum = parseInt(entry.target.dataset.pageNum, 10);
            renderPage(pageNum);
            updateCurrentPageNumber(pageNum);
          }
        });
      },
      {
        root: viewerContainer,
        rootMargin: '200px 0px 200px 0px',
        threshold: 0.1,
      }
    );

    const wrappers = viewerContainer.querySelectorAll('.pdf-page-wrapper');
    wrappers.forEach((el) => pageObserver.observe(el));
  }

  // Memory protection for mobile devices: evict distant rendered canvas surfaces
  // to avoid exceeding mobile browser GPU canvas memory limits (300 MB)
  function evictDistantPages(currentPage) {
    if (renderedPages.size <= 8) return;
    const sorted = Array.from(renderedPages).sort((a, b) => Math.abs(b - currentPage) - Math.abs(a - currentPage));
    while (renderedPages.size > 8 && sorted.length > 0) {
      const evictPage = sorted.shift();
      if (Math.abs(evictPage - currentPage) > 3) {
        const canvas = document.getElementById('page-canvas-' + evictPage);
        if (canvas) {
          canvas.width = 1;
          canvas.height = 1;
          const ctx = canvas.getContext('2d');
          if (ctx) ctx.clearRect(0, 0, 1, 1);
        }
        renderedPages.delete(evictPage);
      }
    }
  }

  async function renderPage(pageNum) {
    if (renderedPages.has(pageNum)) return;
    if (pageRenderingTasks.has(pageNum)) return;

    const wrapper = document.getElementById('page-wrapper-' + pageNum);
    const canvas = document.getElementById('page-canvas-' + pageNum);
    if (!wrapper || !canvas || !pdfDoc) return;

    try {
      const page = await pdfDoc.getPage(pageNum);
      const viewport = page.getViewport({ scale: currentScale });

      // Cap devicePixelRatio on mobile devices to prevent canvas memory exhaustion
      const isMobile = /Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini/i.test(navigator.userAgent) || (window.innerWidth && window.innerWidth < 768);
      const maxDpr = isMobile ? 1.75 : 2.5;
      const outputScale = Math.min(window.devicePixelRatio || 1, maxDpr);

      canvas.width = Math.floor(viewport.width * outputScale);
      canvas.height = Math.floor(viewport.height * outputScale);
      canvas.style.width = Math.floor(viewport.width) + 'px';
      canvas.style.height = Math.floor(viewport.height) + 'px';

      wrapper.style.width = Math.floor(viewport.width) + 'px';
      wrapper.style.minHeight = Math.floor(viewport.height) + 'px';

      const ctx = canvas.getContext('2d', { alpha: false });
      const transform = outputScale !== 1 ? [outputScale, 0, 0, outputScale, 0, 0] : null;

      const renderContext = {
        canvasContext: ctx,
        transform: transform,
        viewport: viewport,
      };

      const renderTask = page.render(renderContext);
      pageRenderingTasks.set(pageNum, renderTask);

      await renderTask.promise;
      pageRenderingTasks.delete(pageNum);
      renderedPages.add(pageNum);

      // Evict distant canvases on mobile to keep memory usage low
      if (isMobile) {
        evictDistantPages(pageNum);
      }
    } catch (err) {
      pageRenderingTasks.delete(pageNum);
      if (err && err.name !== 'RenderingCancelledException') {
        console.error('[ProtectedViewer] Error rendering page ' + pageNum + ':', err);
        const isAuthOrExpiry = err && (
          err.status === 403 ||
          (err.message && (
            err.message.includes('403') ||
            err.message.toLowerCase().includes('expired') ||
            err.message.toLowerCase().includes('signature') ||
            err.message.toLowerCase().includes('access denied')
          ))
        );
        if (isAuthOrExpiry) {
          sendParentMessage({ type: 'WCA_REQUEST_URL_REFRESH' });
        }
      }
    }
  }

  function reRenderAllPages() {
    if (!pdfDoc) return;

    // Cancel in-flight render tasks
    pageRenderingTasks.forEach((task) => {
      try {
        task.cancel();
      } catch (_) {}
    });
    pageRenderingTasks.clear();
    renderedPages.clear();

    // Resize wrappers
    for (let pageNum = 1; pageNum <= totalPages; pageNum++) {
      const wrapper = document.getElementById('page-wrapper-' + pageNum);
      if (wrapper) {
        const estimatedWidth = naturalPageWidth * currentScale;
        const estimatedHeight = estimatedWidth * 1.414;
        wrapper.style.width = Math.floor(estimatedWidth) + 'px';
        wrapper.style.minHeight = Math.floor(estimatedHeight) + 'px';
      }
    }

    // Trigger re-render of currently visible pages
    if (pageObserver) {
      const wrappers = viewerContainer.querySelectorAll('.pdf-page-wrapper');
      wrappers.forEach((el) => pageObserver.observe(el));
    }

    updateControls();
  }

  function updateCurrentPageNumber(pageNum) {
    pageNumberInput.value = pageNum;
    savedPageNum = pageNum;
    sendParentMessage({ type: 'WCA_PAGE_CHANGED', page: pageNum });
  }

  function updateControls() {
    zoomLevelText.textContent = Math.round(currentScale * 100) + '%';
    zoomInBtn.disabled = currentScale >= 3.0;
    zoomOutBtn.disabled = currentScale <= 0.5;
  }

  function scrollToPage(pageNum) {
    if (pageNum < 1 || pageNum > totalPages) return;
    const wrapper = document.getElementById('page-wrapper-' + pageNum);
    if (wrapper) {
      wrapper.scrollIntoView({ behavior: 'smooth', block: 'start' });
      renderPage(pageNum);
      updateCurrentPageNumber(pageNum);
    }
  }

  function showError(msg) {
    loadingOverlay.style.display = 'none';
    errorOverlay.style.display = 'flex';
    errorMessage.textContent = msg || 'Failed to render document.';
  }

  // 6. Event listeners for controls
  prevPageBtn.addEventListener('click', () => {
    const cur = parseInt(pageNumberInput.value, 10) || 1;
    scrollToPage(cur - 1);
  });

  nextPageBtn.addEventListener('click', () => {
    const cur = parseInt(pageNumberInput.value, 10) || 1;
    scrollToPage(cur + 1);
  });

  pageNumberInput.addEventListener('change', () => {
    const cur = parseInt(pageNumberInput.value, 10) || 1;
    scrollToPage(cur);
  });

  zoomInBtn.addEventListener('click', () => {
    if (currentScale < 3.0) {
      currentScale = Math.min(Math.round((currentScale + 0.25) * 100) / 100, 3.0);
      reRenderAllPages();
    }
  });

  zoomOutBtn.addEventListener('click', () => {
    if (currentScale > 0.5) {
      currentScale = Math.max(Math.round((currentScale - 0.25) * 100) / 100, 0.5);
      reRenderAllPages();
    }
  });

  fitWidthBtn.addEventListener('click', () => {
    calculateFitWidthScale();
    reRenderAllPages();
  });

  retryBtn.addEventListener('click', () => {
    loadDocument(getPdfUrl());
  });

  // Track scrolling to update current page indicator
  let scrollThrottle = null;
  viewerContainer.addEventListener('scroll', () => {
    if (scrollThrottle) return;
    scrollThrottle = setTimeout(() => {
      scrollThrottle = null;
      const wrappers = viewerContainer.querySelectorAll('.pdf-page-wrapper');
      const containerTop = viewerContainer.scrollTop;
      const containerHeight = viewerContainer.clientHeight;
      const midPoint = containerTop + containerHeight / 3;

      for (let i = 0; i < wrappers.length; i++) {
        const w = wrappers[i];
        if (w.offsetTop <= midPoint && (w.offsetTop + w.offsetHeight) > midPoint) {
          const num = parseInt(w.dataset.pageNum, 10);
          if (num && pageNumberInput.value != num) {
            pageNumberInput.value = num;
          }
          break;
        }
      }
    }, 100);
  });

  // Window resize handler
  let resizeThrottle = null;
  window.addEventListener('resize', () => {
    if (resizeThrottle) return;
    resizeThrottle = setTimeout(() => {
      resizeThrottle = null;
      // Maintain scale on resize
    }, 200);
  });

  // 7. Message listener from parent Flutter window
  window.addEventListener('message', function (e) {
    if (!e || !e.data) return;
    let data = e.data;
    if (typeof data === 'string') {
      try {
        data = JSON.parse(data);
      } catch (_) {}
    }
    if (data && data.type === 'WCA_URL_REFRESHED' && data.pdfUrl) {
      console.log('[ProtectedViewer] Received refreshed PDF URL from parent');
      const targetPage = data.page || savedPageNum || 1;
      loadDocument(data.pdfUrl, targetPage);
    }
  });

  // 8. Initial load
  const documentUrl = getPdfUrl();
  loadDocument(documentUrl);

})();
