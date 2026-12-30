async function publish(message, sender) {
    // Embedded players may inherit the top-level page title in MPRIS.
    if (sender.frameId !== 0) {
        const title = await chrome.tabs.sendMessage(sender.tab.id, "parent-title", { frameId: 0 })
            .catch(() => "");
        if (title && !message.titles.includes(title))
            message.titles.push(title);
    }
    if (!message.titles.length)
        return false;
    const reply = await chrome.runtime.sendNativeMessage("org.ambxst.artwork", message);
    return reply?.ok === true;
}

chrome.runtime.onMessage.addListener((message, sender, respond) => {
    if (!sender.tab || sender.tab.incognito || sender.id !== chrome.runtime.id)
        return;
    publish(message, sender).then(respond).catch(error => {
        console.warn("Ambxst artwork host:", error.message);
        respond(false);
    });
    return true;
});
