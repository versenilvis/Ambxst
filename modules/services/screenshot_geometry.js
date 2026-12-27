// Map both edges from the selector's logical space to the actual, already oriented frame.
function crop(screen, frame, x, y, w, h) {
    if (!(screen.width > 0 && screen.height > 0 && frame.width > 0 && frame.height > 0))
        return null;
    const px = v => Math.round(Math.max(0, Math.min(1, (v - screen.x) / screen.width)) * frame.width);
    const py = v => Math.round(Math.max(0, Math.min(1, (v - screen.y) / screen.height)) * frame.height);
    const left = px(x), top = py(y);
    const width = px(x + w) - left, height = py(y + h) - top;
    return width > 0 && height > 0 ? `${width}x${height}+${left}+${top}` : null;
}
