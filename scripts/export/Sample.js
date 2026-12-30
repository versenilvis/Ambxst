var theme = {font: "Sans Serif", fontSize: 14}
var animDuration = 300
var font = "Phosphor-Bold"
var timer = "\ue492"
var speakerHigh = "\ue44a"
var background = "#000000"
var overBackground = "#ffffff"
var surface = "#1c1c1e"
var surfaceBright = "#333333"
var active = false
var resting = false
var paused = false
var stopwatch = false
var audible = true
var accent = "#eacf73"
var minutes = 25
var label = "25:00"
function fontSize(offset) { return 14 + offset }
var loaded = true
var primary = "#c6b4ff"
var overSurface = overBackground
var overSurfaceVariant = "#ababaf"
var roundness = 16
var fontFill = "Phosphor-Fill"
function radius(offset) { return Math.max(0, roundness + offset) }
function resolveColor(color) { return color }
function getStyledRectConfig() {
    return {
        gradient: [[surface, 0], [surface, 1]], gradientType: "linear",
        gradientAngle: 0, gradientCenterX: 0.5, gradientCenterY: 0.5,
        halftoneDotMin: 0, halftoneDotMax: 0, halftoneStart: 0, halftoneEnd: 1,
        halftoneDotColor: surface, halftoneBackgroundColor: surface,
        border: ["transparent", 0], itemColor: overBackground, opacity: 1
    }
}
