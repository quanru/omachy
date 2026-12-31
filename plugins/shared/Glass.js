.pragma library

// Hyprland blurs the backing layer. Keep fills above each layer's alpha cutoff.
// Colors use Qt's #AARRGGBB order.
var radius = 24
function palette(light) { return light ? "#bdfafafd" : "#c3212228" }
function rim(light) { return light ? "#70ffffff" : "#33ffffff" }
function shadow(light) { return light ? "#350a1222" : "#59000000" }
function shelf(light) { return light ? "#80edf2fa" : "#91232830" }
function scrim(light) { return light ? "#30283a50" : "#50101521" }
