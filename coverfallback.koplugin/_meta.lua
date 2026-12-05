-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Dylan Cairns

local _ = require("gettext")

return {
    fullname = _("Cover Fallback"),
    description = _("Draws a typographic screensaver cover for books with no cover image, "
        .. "instead of leaving the previous book's cover on screen. Books with a real cover are "
        .. "left to the stock Cover image plugin."),
}
