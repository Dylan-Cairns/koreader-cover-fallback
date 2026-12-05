local _ = require("gettext")

return {
    fullname = _("Cover Fallback"),
    description = _("Draws a typographic screensaver cover for books without embedded cover art, "
        .. "instead of leaving the previous book's cover on screen. Books with a real cover are "
        .. "left to the stock Cover image plugin."),
}
