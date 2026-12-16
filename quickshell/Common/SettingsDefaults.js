.pragma library

var LEVELS = ["spacious", "comfortable", "compact", "dense"];

// Indexed in LEVELS order. Comfortable must match the JsonAdapter defaults in SettingsData.
var DEFAULTS = {
    radiusStrength: [50, 50, 50, 50],
    fontWeight: [400, 400, 400, 400],
    fontScale: [1.0, 1.0, 1.0, 1.0],
    floatingWindowTransparency: [1.0, 1.0, 1.0, 1.0],
    floatingWindowForegroundTransparency: [1.0, 1.0, 1.0, 1.0],
    motionDuration: [2, 2, 2, 2],
    focusRingWidth: [1.5, 1.5, 1.5, 1.5],
    hostSurfaceColor: ["default", "default", "default", "default"],
    hostSurfaceCustomColor: ["", "", "", ""],
    cardSurfaceColor: ["default", "default", "default", "default"],
    cardSurfaceCustomColor: ["", "", "", ""],
    chipSurfaceColor: ["default", "default", "default", "default"],
    chipSurfaceCustomColor: ["", "", "", ""],
    chipSurfaceNestedColor: ["default", "default", "default", "default"],
    chipSurfaceNestedCustomColor: ["", "", "", ""],
    tooltipSurfaceColor: ["default", "default", "default", "default"],
    tooltipSurfaceCustomColor: ["", "", "", ""]
};

// Density-independent defaults; must match the JsonAdapter defaults in SettingsData.
var STATIC_DEFAULTS = {
    viewMode: "advanced",
    useMonospace: true,
    fontFamily: "",
    fontSize: 14,
    showLineNumbers: true,
    highlightCurrentLine: true,
    showMinimap: false,
    wrapMode: "auto",
    tabWidth: 4,
    insertSpaces: false,
    autoSave: false,
    restoreSession: true,
    closeBehavior: "quit",
    vimKeys: false,
    highlightEnabled: true,
    spellcheckEnabled: true,
    spellcheckLanguage: "auto",
    spellcheckStrings: false,
    markdownPreviewMode: "off",
    formatToolbar: "toolbar",
    formatToolbarAdvanced: true,
    formatToolbarSimple: false,
    formatToolbarSearch: true,
    themeMode: "auto",
    colorSource: "auto",
    presetTheme: "purple",
    interfaceStyle: "expressive",
    density: "comfortable",
    fontSource: "auto",
    windowLayout: "integrated",
    windowTitleBars: true,
    settingsWindow: "inline",
    actionBarAdvanced: true,
    actionBarSimple: false,
    floatingWindowForegroundLayers: true,
    blurEnabled: false,
    reduceMotion: false,
    springBounce: 1,
    enableRippleEffects: true,
    switchStateIcons: false,
    focusRingEnabled: true,
    focusRingColor: "primary",
    scrollbarsEnabled: true,
    scrollShadowsEnabled: true,
    textRenderType: 0,
    textRenderQuality: 0
};

// The DMS motion ladder in ms, to map the old animationDuration setting onto a step.
var MOTION_STEP_MS = [250, 375, 500, 750, 1000];

function motionStep(durationMs) {
    if (durationMs <= 0)
        return -1;
    return MOTION_STEP_MS.reduce((nearest, ms, step) => Math.abs(ms - durationMs) < Math.abs(MOTION_STEP_MS[nearest] - durationMs) ? step : nearest, 0);
}

// A settings surface role left on "default"; dark settings sit on Surface Container.
function surfaceFallback(role, palette, light) {
    switch (role) {
    case "hostSurface":
        return light ? palette.surfaceLadder.host : palette.surfaceContainer;
    case "cardSurface":
        return palette.surfaceLadder.card;
    case "chipSurface":
        return palette.surfaceLadder.chip;
    case "chipSurfaceNested":
        return palette.surfaceLadder.nested;
    default:
        return palette.inverseSurface;
    }
}

function has(key) {
    return key in DEFAULTS || key in STATIC_DEFAULTS;
}

function value(key, density) {
    if (key in STATIC_DEFAULTS)
        return STATIC_DEFAULTS[key];
    var index = LEVELS.indexOf(density);
    return DEFAULTS[key]?.[index >= 0 ? index : LEVELS.indexOf("comfortable")];
}

function allKeys() {
    return Object.keys(STATIC_DEFAULTS).concat(Object.keys(DEFAULTS));
}

// Only settings still on the outgoing density's default move; anything else is user-set.
function transition(settings, from, to) {
    var out = {};
    if (from === to)
        return out;
    for (var key in DEFAULTS) {
        if (settings[key] === value(key, from))
            out[key] = value(key, to);
    }
    return out;
}
