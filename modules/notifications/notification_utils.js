const getFriendlyNotifTimeString = (timestamp) => {
    if (!timestamp) return '';
    const messageTime = new Date(timestamp);
    const now = new Date();
    const diffMs = now.getTime() - messageTime.getTime();

    // less than 1 minute
    if (diffMs < 60000)
        return 'Now';

    // same day
    if (messageTime.toDateString() === now.toDateString()) {
        const diffMinutes = Math.floor(diffMs / 60000);
        const diffHours = Math.floor(diffMs / 3600000);

        if (diffHours > 0) {
            return `${diffHours}h`;
        } else {
            return `${diffMinutes}m`;
        }
    }

    // multiple days
    const diffDays = Math.floor(diffMs / 86400000);
    if (diffDays > 0) {
        return `${diffDays}d`;
    }

    if (messageTime.toDateString() === new Date(now.getTime() - 86400000).toDateString())
        return 'Yesterday';

    return Qt.formatDateTime(messageTime, "MMMM dd");
};

const processNotificationBody = (body, appName) => {
    if (!body)
        return "";

    let processedBody = body;

    // clean browser notification header line
    if (appName) {
        const lowerApp = appName.toLowerCase();
        const browsers = ["helium", "chrome", "chromium", "brave", "vivaldi", "opera", "microsoft edge"];

        if (browsers.some(name => lowerApp.includes(name))) {
            const lines = body.split('\n\n');

            if (lines.length > 1 && lines[0].startsWith('<a')) {
                processedBody = lines.slice(1).join('\n\n');
            }
        }
    }

    return processedBody;
};

// Checker Plus sends both individual messages and multi-message digests as Ardia.
function mailActions(notif) {
    if (!notif) return null;
    const summary = notif.summary || "";
    const actions = notif.actions || [];
    const browserMail = /^(ardia|chromium|google chrome|chrome|brave)$/i.test(notif.appName)
        && (/@gmail\.com\b|\bnew emails?\b/i.test(summary)
            || actions.some(a => /^mark as read\b/i.test(a.text)));
    if (!browserMail && !/^(gmail|checker plus for gmail)$/i.test(notif.appName)) return null;

    const raw = summary + "\n" + (notif.body || "");
    const text = raw.replace(/<[^>]*>/g, " ").replace(/https?:\/\/\S+/gi, " ");
    const digest = /\bnew emails\b/i.test(summary) || actions.some(a => /\(all\)/i.test(a.text));
    const codes = new Set();
    const marker = /\b(?:otp|passcode|verification code|security code|login code|sign[- ]in code|one[- ]time (?:code|password)|your code|code is)\b|mã (?:xác (?:nhận|minh|thực)|đăng nhập|bảo mật)/i;
    // In a digest, never associate a code with the subject of a different message.
    for (const part of digest ? text.split("\n") : [text]) {
        if (!marker.test(part) && !/\b\d{4,8} is your\b/i.test(part)) continue;
        for (const token of part.match(/\b(?:\d{3}[ -]\d{3}|\d{4,8})\b/g) || [])
            codes.add(token.replace(/[ -]/g, ""));
    }
    const code = codes.size === 1 ? Array.from(codes)[0] : "";
    const confirm = /\b(?:verify|confirm|activate|verification|confirmation)\b|xác (?:nhận|minh|thực)|kích hoạt/i.test(text);
    const urls = raw.match(/https?:\/\/[^\s<>"']+/gi) || [];
    // Never guess a destination from a digest, multiple links or a truncated URL.
    if (confirm && !digest && urls.length === 1) {
        const url = urls[0].replace(/&amp;/g, "&");
        const host = /^https:\/\/((?:[a-z0-9-]+\.)+[a-z]{2,})\//i.exec(url)?.[1];
        const actionPath = /[/?&=_-](?:verify|verification|confirm|confirmation|activate|activation)\b/i;
        const actionLabel = /(?:\b(?:verify|confirm|activate)\b|xác nhận|xác minh|kích hoạt)[^<>\n]{0,32}\s*$/i;
        const before = raw.slice(0, raw.indexOf(urls[0]));
        const anchor = raw.match(/<a\b[^>]*\bhref=["']https:\/\/[^>]*>([^<]+)<\/a>/i);
        if (host && host.length <= 32 && !/[\\…]|\.\.\.|[\u202a-\u202e\u2066-\u2069]|unsubscribe/i.test(url)
            && (actionPath.test(url) || actionLabel.test(anchor ? anchor[1] : before)))
            return { code, url, host };
    }
    return { code, confirm };
}

const getWebsiteInfo = (body, summary, appName) => {
    const raw = (body || "") + " " + (summary || "");
    const lower = raw.toLowerCase();
    const lowerApp = (appName || "").toLowerCase();

    const browsers = ["helium", "chrome", "chromium", "brave", "firefox", "vivaldi", "opera", "edge", "zen", "browser"];
    const isBrowser = browsers.some(b => lowerApp.includes(b));
    if (!isBrowser) {
        return { name: appName || "System", domain: "", favicon: "" };
    }

    // extract domain from url or text
    let domain = "";
    const urlMatch = raw.match(/https?:\/\/([a-zA-Z0-9.-]+\.[a-zA-Z]{2,})/i);
    if (urlMatch) {
        domain = urlMatch[1].toLowerCase();
    } else {
        const domainMatch = raw.match(/\b([a-zA-Z0-9.-]+\.(?:com|org|net|io|edu|gov|co|app|vn|dev|me|ai|so|xyz|gg|tv))\b/i);
        if (domainMatch) {
            domain = domainMatch[1].toLowerCase();
            if (domain.includes("@")) domain = domain.split("@")[1];
        }
    }

    // known site patterns
    if (domain.includes("telegram") || lower.includes("telegram") || lower.includes("t.me")) {
        return { name: "Telegram", domain: "web.telegram.org", favicon: "https://www.google.com/s2/favicons?domain=web.telegram.org&sz=64" };
    }

    const isEmail = lower.includes("@gmail.com") || lower.includes("new email") || lower.includes("emails") || lower.includes("mail.google.com");
    if (isEmail) {
        return { name: "Gmail", domain: "mail.google.com", favicon: "https://www.google.com/s2/favicons?domain=mail.google.com&sz=64" };
    }

    if (domain.includes("claude.ai") || lower.includes("claude.ai") || lower.includes("anthropic")) {
        return { name: "Claude", domain: "claude.ai", favicon: "https://www.google.com/s2/favicons?domain=claude.ai&sz=64" };
    }

    if (domain.includes("github.com") || lower.includes("github.com")) {
        return { name: "GitHub", domain: "github.com", favicon: "https://www.google.com/s2/favicons?domain=github.com&sz=64" };
    }

    if (domain.includes("youtube.com") || lower.includes("youtube.com")) {
        return { name: "YouTube", domain: "youtube.com", favicon: "https://www.google.com/s2/favicons?domain=youtube.com&sz=64" };
    }

    if (domain.includes("chatgpt.com") || domain.includes("openai.com") || lower.includes("chatgpt")) {
        return { name: "ChatGPT", domain: "chatgpt.com", favicon: "https://www.google.com/s2/favicons?domain=chatgpt.com&sz=64" };
    }

    if (domain) {
        let clean = domain.replace(/^www\./, "").replace(/^web\./, "");
        let name = clean.split(".")[0];
        name = name.charAt(0).toUpperCase() + name.slice(1);
        return { name: name, domain: domain, favicon: "https://www.google.com/s2/favicons?domain=" + encodeURIComponent(domain) + "&sz=64" };
    }

    return { name: appName || "Browser", domain: "", favicon: "" };
};