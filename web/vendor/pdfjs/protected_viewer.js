// Protected Canvas-based PDF Viewer
// White Coat Academy Student Portal - Frontend Protection

(function () {
  'use strict';

  function sendParentMessage(payload) {
    try {
      if (window.parent && window.parent !== window) {
        // Post stringified JSON first for guaranteed cross-realm Dart Web deserialization
        window.parent.postMessage(JSON.stringify(payload), '*');
        // Also post raw object for backward compatibility
        window.parent.postMessage(payload, '*');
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

  // 4. Extract PDF URL
  function getPdfUrl() {
    // 1. Check hash fragment first (#file=... or #https://...)
    // Passing the URL in the hash ensures the browser never transmits presigned S3 URLs
    // or long query strings to CloudFront / WAF over HTTP, preventing 403 blocks.
    if (window.location.hash && window.location.hash.length > 1) {
      const hashStr = window.location.hash.substring(1);
      let target = hashStr;
      if (hashStr.startsWith('file=')) {
        target = hashStr.substring(5);
      }
      try {
        return decodeURIComponent(target);
      } catch (_) {
        return target;
      }
    }

    // 2. Fallback to query parameter (?file=...)
    const params = new URLSearchParams(window.location.search);
    const file = params.get('file');
    if (file) return file;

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

  async function loadDocument(url) {
    if (!url) {
      showError('No document URL specified.');
      return;
    }

    loadingOverlay.style.display = 'flex';
    errorOverlay.style.display = 'none';
    viewerContainer.innerHTML = '';
    renderedPages.clear();
    pageRenderingTasks.clear();

    try {
      const cleanUrl = stripHash(url);
      let urlPath = cleanUrl.split('?')[0].split('#')[0].toLowerCase();
      try {
        urlPath = decodeURIComponent(urlPath);
      } catch (_) {}
      const isWordExt = urlPath.endsWith('.docx') || urlPath.endsWith('.doc');
      const isPdfExt = urlPath.endsWith('.pdf');
      if (isWordExt && !isPdfExt) {
        showError('This is a Microsoft Word document (.docx/.doc) and cannot be parsed by the PDF engine.');
        sendParentMessage({ type: 'WCA_VIEWER_ERROR', error: 'Word document passed to PDF viewer.' });
        return;
      }
      const loadingTask = pdfjsLib.getDocument({
        url: cleanUrl,
        withCredentials: false,
        cMapUrl: 'https://cdnjs.cloudflare.com/ajax/libs/pdf.js/3.11.174/cmaps/',
        cMapPacked: true,
        disableAutoFetch: false,
        disableStream: false,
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

      // Prioritize rendering first page with non-fatal catch
      try {
        await renderPage(1);
      } catch (renderErr) {
        console.warn('[ProtectedViewer] First page render non-fatal warning:', renderErr);
      }

      // Hide loading overlay now that document structure and first page are prepared
      loadingOverlay.style.display = 'none';

      // Initialize intersection observer for remaining lazy rendering
      initIntersectionObserver();

      updateControls();

      // Notify parent Flutter modal that document is ready
      sendParentMessage({ type: 'WCA_VIEWER_READY' });
    } catch (err) {
      console.error('[ProtectedViewer] Failed to load PDF:', sanitizeUrl(url), err && err.message ? err.message : err);
      let msg = 'Failed to load PDF document.';
      if (err && (err.name === 'SecurityError' || (err.message && err.message.toLowerCase().includes('cors')))) {
        msg = 'The document could not be loaded in protected canvas mode due to cross-origin security restrictions.';
      } else if (err && err.message) {
        msg = err.message;
      }
      showError(msg);
      sendParentMessage({ type: 'WCA_VIEWER_ERROR', error: msg });
    }
  }

  function calculateFitWidthScale() {
    if (!naturalPageWidth) return;
    const containerWidth = viewerContainer.clientWidth || window.innerWidth;
    const availableWidth = containerWidth - 32; // padding
    if (availableWidth > 100) {
      const targetScale = Math.min(Math.max(availableWidth / naturalPageWidth, 0.4), 3.0);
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

  async function renderPage(pageNum) {
    if (renderedPages.has(pageNum)) return;
    if (pageRenderingTasks.has(pageNum)) return;

    const wrapper = document.getElementById('page-wrapper-' + pageNum);
    const canvas = document.getElementById('page-canvas-' + pageNum);
    if (!wrapper || !canvas || !pdfDoc) return;

    try {
      const page = await pdfDoc.getPage(pageNum);
      const viewport = page.getViewport({ scale: currentScale });

      // Cap devicePixelRatio at 2.0 to avoid excessive memory allocation and render lag on 3x Retina displays
      const rawDpr = window.devicePixelRatio || 1;
      const outputScale = Math.min(rawDpr, 2.0);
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
    } catch (err) {
      pageRenderingTasks.delete(pageNum);
      if (err && err.name !== 'RenderingCancelledException') {
        console.error('[ProtectedViewer] Error rendering page ' + pageNum + ':', err);
      }
    }
  }

  function renderVisiblePages() {
    if (!pdfDoc) return;
    const containerTop = viewerContainer.scrollTop;
    const containerHeight = viewerContainer.clientHeight;
    const containerBottom = containerTop + containerHeight;

    const wrappers = viewerContainer.querySelectorAll('.pdf-page-wrapper');
    wrappers.forEach((wrapper) => {
      const pageNum = parseInt(wrapper.dataset.pageNum, 10);
      const top = wrapper.offsetTop;
      const bottom = top + wrapper.offsetHeight;
      if (bottom >= containerTop - 300 && top <= containerBottom + 300) {
        renderPage(pageNum);
      }
    });
  }

  function reRenderAllPages(renderNow = true) {
    if (!pdfDoc) return;

    const currentPage = parseInt(pageNumberInput.value, 10) || 1;

    // Cancel in-flight render tasks
    pageRenderingTasks.forEach((task) => {
      try {
        task.cancel();
      } catch (_) {}
    });
    pageRenderingTasks.clear();
    renderedPages.clear();

    // Resize wrappers and canvases
    for (let pageNum = 1; pageNum <= totalPages; pageNum++) {
      const wrapper = document.getElementById('page-wrapper-' + pageNum);
      const canvas = document.getElementById('page-canvas-' + pageNum);
      if (wrapper) {
        const estimatedWidth = naturalPageWidth * currentScale;
        const estimatedHeight = estimatedWidth * 1.414;
        wrapper.style.width = Math.floor(estimatedWidth) + 'px';
        wrapper.style.minHeight = Math.floor(estimatedHeight) + 'px';
        if (canvas) {
          canvas.style.width = Math.floor(estimatedWidth) + 'px';
          canvas.style.height = Math.floor(estimatedHeight) + 'px';
        }
      }
    }

    // Trigger re-render of currently visible pages
    initIntersectionObserver();

    if (renderNow) {
      if (currentPage > 1) {
        const currentWrapper = document.getElementById('page-wrapper-' + currentPage);
        if (currentWrapper) {
          currentWrapper.scrollIntoView({ behavior: 'auto', block: 'start' });
        }
      }
      renderVisiblePages();
    }

    updateControls();
  }

  function pruneOffscreenCanvases(currentPage) {
    if (totalPages <= 8) return;
    const renderedList = Array.from(renderedPages);
    for (let i = 0; i < renderedList.length; i++) {
      const p = renderedList[i];
      if (Math.abs(p - currentPage) > 6) {
        const c = document.getElementById('page-canvas-' + p);
        if (c) {
          c.width = 1;
          c.height = 1;
        }
        renderedPages.delete(p);
      }
    }
  }

  function updateCurrentPageNumber(pageNum) {
    pageNumberInput.value = pageNum;
    pruneOffscreenCanvases(pageNum);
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
      reRenderAllPages(true);
    }
  });

  zoomOutBtn.addEventListener('click', () => {
    if (currentScale > 0.5) {
      currentScale = Math.max(Math.round((currentScale - 0.25) * 100) / 100, 0.5);
      reRenderAllPages(true);
    }
  });

  fitWidthBtn.addEventListener('click', () => {
    calculateFitWidthScale();
    reRenderAllPages(true);
  });

  retryBtn.addEventListener('click', () => {
    sendParentMessage({ type: 'WCA_VIEWER_RETRY' });
    loadDocument(getPdfUrl());
  });

  // Desktop manual zoom: Ctrl + mouse wheel or trackpad pinch gesture
  viewerContainer.addEventListener('wheel', (e) => {
    if (e.ctrlKey || e.metaKey) {
      e.preventDefault();
      e.stopPropagation();

      const delta = -e.deltaY;
      const step = delta > 0 ? 0.15 : -0.15;
      const newScale = Math.min(Math.max(Math.round((currentScale + step) * 100) / 100, 0.5), 3.0);

      if (newScale !== currentScale) {
        const rect = viewerContainer.getBoundingClientRect();
        const mouseX = e.clientX - rect.left;
        const mouseY = e.clientY - rect.top;

        const scrollLeft = viewerContainer.scrollLeft;
        const scrollTop = viewerContainer.scrollTop;
        const ratio = newScale / currentScale;

        currentScale = newScale;
        reRenderAllPages(true);

        viewerContainer.scrollLeft = (scrollLeft + mouseX) * ratio - mouseX;
        viewerContainer.scrollTop = (scrollTop + mouseY) * ratio - mouseY;
      }
    }
  }, { passive: false });

  // Desktop mouse drag-to-pan when zoomed in
  let isMousePanning = false;
  let panStartX = 0;
  let panStartY = 0;
  let panScrollLeft = 0;
  let panScrollTop = 0;

  viewerContainer.addEventListener('mousedown', (e) => {
    if (e.button !== 0) return;
    if (e.target && (e.target.tagName === 'INPUT' || e.target.tagName === 'BUTTON')) return;
    if (viewerContainer.scrollWidth > viewerContainer.clientWidth || viewerContainer.scrollHeight > viewerContainer.clientHeight) {
      isMousePanning = true;
      panStartX = e.pageX;
      panStartY = e.pageY;
      panScrollLeft = viewerContainer.scrollLeft;
      panScrollTop = viewerContainer.scrollTop;
      viewerContainer.style.cursor = 'grab';
    }
  });

  window.addEventListener('mousemove', (e) => {
    if (!isMousePanning) return;
    e.preventDefault();
    const dx = e.pageX - panStartX;
    const dy = e.pageY - panStartY;
    viewerContainer.scrollLeft = panScrollLeft - dx;
    viewerContainer.scrollTop = panScrollTop - dy;
    viewerContainer.style.cursor = 'grabbing';
  });

  window.addEventListener('mouseup', () => {
    if (isMousePanning) {
      isMousePanning = false;
      viewerContainer.style.cursor = 'default';
    }
  });

  // Mobile pinch-to-zoom and touch pan
  let initialPinchDistance = 0;
  let initialPinchScale = 1.0;
  let pinchCenterPoint = { x: 0, y: 0 };
  let initialPinchScroll = { left: 0, top: 0 };
  let isPinching = false;
  let pinchDebounceTimer = null;

  function getDistance(t1, t2) {
    return Math.hypot(t1.clientX - t2.clientX, t1.clientY - t2.clientY);
  }

  function getMidpoint(t1, t2) {
    return {
      x: (t1.clientX + t2.clientX) / 2,
      y: (t1.clientY + t2.clientY) / 2,
    };
  }

  viewerContainer.addEventListener('touchstart', (e) => {
    if (e.touches.length === 2) {
      isPinching = true;
      initialPinchDistance = getDistance(e.touches[0], e.touches[1]);
      initialPinchScale = currentScale;
      pinchCenterPoint = getMidpoint(e.touches[0], e.touches[1]);
      initialPinchScroll = {
        left: viewerContainer.scrollLeft,
        top: viewerContainer.scrollTop,
      };
      e.preventDefault();
    }
  }, { passive: false });

  viewerContainer.addEventListener('touchmove', (e) => {
    if (isPinching && e.touches.length === 2) {
      e.preventDefault();
      const currentDistance = getDistance(e.touches[0], e.touches[1]);
      if (initialPinchDistance > 0) {
        const factor = currentDistance / initialPinchDistance;
        const targetScale = Math.min(Math.max(Math.round(initialPinchScale * factor * 100) / 100, 0.5), 3.0);

        if (Math.abs(targetScale - currentScale) >= 0.05) {
          const rect = viewerContainer.getBoundingClientRect();
          const midX = pinchCenterPoint.x - rect.left;
          const midY = pinchCenterPoint.y - rect.top;
          const ratio = targetScale / currentScale;

          currentScale = targetScale;
          reRenderAllPages(false);

          viewerContainer.scrollLeft = (initialPinchScroll.left + midX) * ratio - midX;
          viewerContainer.scrollTop = (initialPinchScroll.top + midY) * ratio - midY;
        }
      }
    }
  }, { passive: false });

  viewerContainer.addEventListener('touchend', (e) => {
    if (isPinching && e.touches.length < 2) {
      isPinching = false;
      initialPinchDistance = 0;
      clearTimeout(pinchDebounceTimer);
      pinchDebounceTimer = setTimeout(() => {
        reRenderAllPages(true);
      }, 100);
    }
  });

  viewerContainer.addEventListener('touchcancel', () => {
    isPinching = false;
    initialPinchDistance = 0;
  });

  // Notify parent modal if back action reaches iframe window
  window.addEventListener('popstate', () => {
    sendParentMessage({ type: 'WCA_CLOSE_MODAL' });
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

  // Window resize and mobile orientation change handler
  let resizeThrottle = null;
  function handleLayoutResize() {
    if (resizeThrottle) clearTimeout(resizeThrottle);
    resizeThrottle = setTimeout(() => {
      resizeThrottle = null;
      if (pdfDoc && naturalPageWidth && !isPinching) {
        calculateFitWidthScale();
        zoomLevelText.textContent = Math.round(currentScale * 100) + '%';
        reRenderAllPages(true);
      }
    }, 150);
  }

  window.addEventListener('resize', handleLayoutResize);
  window.addEventListener('orientationchange', () => {
    handleLayoutResize();
    setTimeout(handleLayoutResize, 350);
  });
  if (window.visualViewport) {
    window.visualViewport.addEventListener('resize', handleLayoutResize);
  }

  // Handle viewport resize notifications dispatched by parent Flutter frame
  window.addEventListener('message', (event) => {
    try {
      let data = event.data;
      if (typeof data === 'string') {
        try { data = JSON.parse(data); } catch (_) {}
      }
      if (data && data.type === 'WCA_VIEWPORT_RESIZE') {
        handleLayoutResize();
        setTimeout(handleLayoutResize, 350);
      }
    } catch (_) {}
  });

  // Clean up PDF.js worker, canvases, and rendering tasks on iframe unload
  function cleanupViewer() {
    try {
      if (pageObserver) {
        pageObserver.disconnect();
        pageObserver = null;
      }
      pageRenderingTasks.forEach((task) => {
        try { task.cancel(); } catch (_) {}
      });
      pageRenderingTasks.clear();
      renderedPages.clear();
      if (pdfDoc) {
        pdfDoc.destroy();
        pdfDoc = null;
      }
    } catch (_) {}
  }
  window.addEventListener('beforeunload', cleanupViewer);
  window.addEventListener('unload', cleanupViewer);

  // 7. Initial load
  const documentUrl = getPdfUrl();
  loadDocument(documentUrl);

})();
