(() => {
    let current;
    let timer;
    let generation = 0;
    let retry;
    let lastKey = "";

    function candidates(media, metadata) {
        const sources = new Set();
        if (/(^|\.)youtube\.com$/.test(location.hostname)) {
            const id = new URL(location.href).searchParams.get("v")
                || location.pathname.match(/^\/(?:shorts|embed|live)\/([^/]+)/)?.[1];
            if (/^[\w-]{11}$/.test(id || ""))
                sources.add("https://i.ytimg.com/vi/" + id + "/maxresdefault.jpg");
        }
        const size = item => parseInt(item.sizes, 10) || 0;
        const artwork = [...(metadata?.artwork || [])].sort((a, b) => size(b) - size(a));
        if (media.poster && (!artwork.length || size(artwork[0]) < 600))
            sources.add(media.poster);
        for (const item of artwork.slice(0, 3))
            sources.add(item.src);
        if (media.poster)
            sources.add(media.poster);
        // On multi-video feeds the page's social image often belongs to another post.
        if (!sources.size && document.querySelectorAll("video").length <= 1) {
            const og = document.querySelector('meta[property="og:image"],meta[name="twitter:image"]');
            if (og?.content)
                sources.add(og.content);
        }
        return Array.from(sources);
    }

    async function load(url) {
        const image = new Image();
        image.crossOrigin = "anonymous";
        image.referrerPolicy = "no-referrer";
        image.src = url;
        const timeout = setTimeout(() => image.removeAttribute("src"), 3000);
        try {
            await image.decode();
            return image;
        } finally {
            clearTimeout(timeout);
        }
    }

    function encode(source) {
        const width = source.videoWidth || source.naturalWidth;
        const height = source.videoHeight || source.naturalHeight;
        if (!width || !height || Math.min(width, height) < 180)
            return "";
        const scale = Math.min(1, 1440 / Math.max(width, height));
        const canvas = document.createElement("canvas");
        canvas.width = Math.round(width * scale);
        canvas.height = Math.round(height * scale);
        if (Math.min(canvas.width, canvas.height) < 96)
            return "";
        canvas.getContext("2d").drawImage(source, 0, 0, canvas.width, canvas.height);
        return canvas.toDataURL("image/jpeg", 0.9).split(",")[1];
    }

    async function update(media, token) {
        if (!media.isConnected || media.paused || media.ended || media.srcObject)
            return;
        const metadata = navigator.mediaSession?.metadata;
        const titles = [...new Set([metadata?.title, document.title]
            .map(s => s?.trim().slice(0, 500)).filter(Boolean))];
        if (!titles.length && window === window.top)
            return;
        const artist = metadata?.artist?.slice(0, 500) || "";
        const sources = candidates(media, metadata);
        const key = JSON.stringify([titles, artist, sources, media.currentSrc]);
        if (key === lastKey)
            return;

        let jpeg;
        for (const url of sources) {
            if (token !== generation)
                return;
            try {
                jpeg = encode(await load(url));
                if (jpeg)
                    break;
            } catch {
                // Missing artwork or cross-origin pixel access denied.
            }
        }
        if (token !== generation || media.paused || media.ended || !media.isConnected)
            return;
        if (!jpeg && media instanceof HTMLVideoElement && !media.mediaKeys && !media.srcObject) {
            try {
                jpeg = encode(media);
            } catch {
                // Cross-origin streams without CORS cannot be read.
            }
        }
        if (jpeg && jpeg.length < 1900000 && chrome.runtime?.id) {
            const ok = await chrome.runtime.sendMessage({ titles, artist, jpeg }).catch(() => false);
            if (ok && token === generation)
                lastKey = key;
        }
    }

    const changes = new MutationObserver(() => schedule(current));
    function schedule(media) {
        clearTimeout(timer);
        const token = ++generation;
        timer = setTimeout(() => update(media, token), 550);
    }

    function start(media) {
        if (!(media instanceof HTMLMediaElement) || media.srcObject)
            return;
        current = media;
        changes.disconnect();
        changes.observe(media, { attributes: true, attributeFilter: ["poster", "src"] });
        const title = document.querySelector("title");
        if (title)
            changes.observe(title, { subtree: true, childList: true, characterData: true });
        schedule(media);
        // Some players set Media Session metadata after playback begins.
        clearTimeout(retry);
        retry = setTimeout(() => {
            if (current === media && !media.paused)
                schedule(media);
        }, 4500);
    }

    document.addEventListener("playing", event => start(event.target), true);
    document.addEventListener("pause", event => {
        if (event.target === current) {
            changes.disconnect();
            clearTimeout(retry);
            clearTimeout(timer);
            ++generation;
            current = null;
        }
    }, true);
    if (window === window.top) {
        chrome.runtime.onMessage.addListener((message, sender, respond) => {
            if (sender.id === chrome.runtime.id && message === "parent-title")
                respond(document.title.trim().slice(0, 500));
        });
    }
    const playing = [...document.querySelectorAll("audio,video")].find(m => !m.paused && !m.ended);
    if (playing)
        start(playing);
})();
