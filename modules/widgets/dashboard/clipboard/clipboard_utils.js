// Clipboard utility functions for icon handling

// Get icon for mimetype
function getIconForMime(mimeType, content) {
    if (!mimeType) return "";
    
    // Check if it's a URL (for favicon support)
    if (mimeType === "text/plain" && content) {
        var urlMatch = content.match(/^https?:\/\/[^\s]+/);
        if (urlMatch) {
            // Extract domain for favicon
            try {
                var url = new URL(content.trim());
                return url.origin + "/favicon.ico";
            } catch (e) {
                // Invalid URL, fall through to default handling
            }
        }
    }
    
    // Image types
    if (mimeType.startsWith("image/")) {
        return "image";
    }
    
    // Text types
    if (mimeType.startsWith("text/") || mimeType === "application/json" || 
        mimeType === "application/xml" || mimeType === "application/javascript") {
        return "text";
    }
    
    // File/URI list
    if (mimeType === "text/uri-list") {
        return "file";
    }
    
    // Video types
    if (mimeType.startsWith("video/")) {
        return "video";
    }
    
    // Audio types
    if (mimeType.startsWith("audio/")) {
        return "audio";
    }
    
    // Archive types
    if (mimeType.match(/zip|tar|gz|bz2|xz|7z|rar/)) {
        return "archive";
    }
    
    // PDF
    if (mimeType === "application/pdf") {
        return "pdf";
    }
    
    // Default
    return "file";
}

// Check if content is a URL
function isUrl(text) {
    if (!text || text.length > 2048) return false;
    var trimmed = text.trim();
    return /^https?:\/\/[^\s]+/.test(trimmed);
}

// Get Google Favicon service URL (fallback for when direct favicon fails)
function getGoogleFaviconUrl(domain) {
    if (!domain) return "";
    return "https://www.google.com/s2/favicons?domain=" + encodeURIComponent(domain) + "&sz=64";
}

// Extract basic favicon URL from content (tries /favicon.ico first)
function getFaviconUrl(text) {
    if (!text) return "";
    try {
        var trimmed = text.trim();
        var url = new URL(trimmed);
        return url.origin + "/favicon.ico";
    } catch (e) {
        return "";
    }
}

// Get fallback favicon URL using Google service
function getFaviconFallbackUrl(text) {
    if (!text) return "";
    try {
        var trimmed = text.trim();
        var url = new URL(trimmed);
        return getGoogleFaviconUrl(url.hostname);
    } catch (e) {
        return "";
    }
}

// Get Nerd Font icon for file extension
function getNerdFontIconForExtension(filePath) {
    if (!filePath) return "";
    
    var ext = filePath.split('.').pop().toLowerCase();
    
    // Programming languages
    if (ext === "js" || ext === "mjs") return "󰌞"; // JavaScript
    if (ext === "ts") return "󰛦"; // TypeScript
    if (ext === "py") return "󰌠"; // Python
    if (ext === "java") return "󰬷"; // Java
    if (ext === "cpp" || ext === "cc" || ext === "cxx") return "󰙲"; // C++
    if (ext === "c") return "󰙱"; // C
    if (ext === "rs") return "󱘗"; // Rust
    if (ext === "go") return "󰟓"; // Go
    if (ext === "php") return "󰌟"; // PHP
    if (ext === "rb") return "󰴭"; // Ruby
    
    // Web
    if (ext === "html" || ext === "htm") return "󰌝"; // HTML
    if (ext === "css") return "󰌜"; // CSS
    if (ext === "json") return "󰘦"; // JSON
    if (ext === "xml") return "󰗀"; // XML
    
    // Documents
    if (ext === "pdf") return "󰈦"; // PDF
    if (ext === "doc" || ext === "docx") return "󰈬"; // Word
    if (ext === "xls" || ext === "xlsx") return "󰈛"; // Excel
    if (ext === "ppt" || ext === "pptx") return "󰈧"; // PowerPoint
    if (ext === "txt") return "󰈙"; // Text
    if (ext === "md") return "󰍔"; // Markdown
    
    // Images
    if (ext === "png" || ext === "jpg" || ext === "jpeg" || ext === "gif" || 
        ext === "bmp" || ext === "webp" || ext === "svg" || ext === "ico") return "󰈟"; // Image
    
    // Video
    if (ext === "mp4" || ext === "mkv" || ext === "avi" || ext === "mov" || 
        ext === "wmv" || ext === "flv" || ext === "webm") return "󰈫"; // Video
    
    // Audio
    if (ext === "mp3" || ext === "wav" || ext === "flac" || ext === "ogg" || 
        ext === "m4a" || ext === "wma") return "󰈣"; // Audio
    
    // Archives
    if (ext === "zip" || ext === "tar" || ext === "gz" || ext === "bz2" || 
        ext === "xz" || ext === "7z" || ext === "rar") return "󰛫"; // Archive
    
    // Default file icon
    return "󰈔";
}

// CSS hex uses trailing alpha, while QML expects alpha first.
function colorValue(text) {
    const value = (text || "").trim().toLowerCase();
    if (/^#(?:[\da-f]{3,4}|[\da-f]{6}|[\da-f]{8})$/.test(value)) {
        const hex = value.length <= 5 ? value.slice(1).replace(/./g, "$&$&") : value.slice(1);
        return "#" + hex.slice(6) + hex.slice(0, 6);
    }

    const match = /^(rgb|hsl)a?\(([^()]+)\)$/.exec(value);
    if (!match) return null;
    const body = match[2].trim();
    const parts = body.includes(",") ? body.split(/\s*,\s*/) : body.replace(/\s*\/\s*/, " ").split(/\s+/);
    if (parts.length < 3 || parts.length > 4) return null;

    function fraction(token, max) {
        if (!/^(?:\d+\.?\d*|\.\d+)%?$/.test(token)) return NaN;
        return parseFloat(token) / (token.endsWith("%") ? 100 : max);
    }
    const alpha = parts.length === 4 ? fraction(parts[3], 1) : 1;
    if (!(alpha >= 0 && alpha <= 1)) return null;
    if (match[1] === "rgb") {
        const rgb = parts.slice(0, 3).map(token => fraction(token, 255));
        if (!rgb.every(n => n >= 0 && n <= 1)) return null;
        return Qt.rgba(rgb[0], rgb[1], rgb[2], alpha);
    }
    if (!/^[+-]?(?:\d+\.?\d*|\.\d+)(?:deg)?$/.test(parts[0])
            || !parts[1].endsWith("%") || !parts[2].endsWith("%")) return null;
    const hue = ((parseFloat(parts[0]) % 360) + 360) % 360;
    const sat = fraction(parts[1], 100);
    const light = fraction(parts[2], 100);
    return sat >= 0 && sat <= 1 && light >= 0 && light <= 1
        ? Qt.hsla(hue / 360, sat, light, alpha) : null;
}

function isImageFile(path) {
    return /\.(?:jpe?g|png|gif|bmp|webp|svg|ico|avif|heic|tiff?)$/i.test((path || "").trim());
}

function matchesFilter(item, filter, query) {
    const preview = item.preview || "";
    const text = !item.isImage && !item.isFile;
    if (filter === "Links" && !(text && isUrl(preview))) return false;
    if (filter === "Color" && !(text && colorValue(preview) !== null)) return false;
    if (filter === "Image" && !(item.isImage || (item.isFile && isImageFile(preview)))) return false;
    return !query || (preview + " " + (item.alias || "")).toLowerCase().includes(query);
}

function replaceHistory(view, entries) {
    view.model.clear();
    // Flush removals before inserting rows so ListView drops its old scroll origin.
    view.forceLayout();
    for (const entry of entries)
        view.model.append({itemId: entry.id, itemData: entry});
}
