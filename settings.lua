-- Disable OMacKey Emacs keys so global Vim navigation (Ctrl+H/J/K/L) has zero conflict.
return {
  emacs_keys = false,
  close_window_classes = { "omacalc", "zenity", "org.gnome.Zenity", "local.omarchy.TextTranslator" },
}
