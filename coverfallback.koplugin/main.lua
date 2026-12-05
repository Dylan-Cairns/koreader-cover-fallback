-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Dylan Cairns

--[[--
Fallback screensaver cover for books with no cover image.

The stock coverimage plugin returns early when FileManagerBookInfo:getCoverImage()
finds nothing, which leaves the previous book's cover on screen. This plugin
draws a plain typographic jacket for the current book and writes it to the same
configured screensaver path, honouring the stock cover-image settings. Books
with a real cover are left entirely to the stock plugin.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local FileManagerBookInfo = require("apps/filemanager/filemanagerbookinfo")
local Font = require("ui/font")
local RenderText = require("ui/rendertext")
local Screen = require("device").screen
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local _ = require("gettext")

-- Typographic jacket: warm cream, dark ink, a hairline frame and a rule under
-- the title. Screensaver covers are 8-bit grayscale, so the colours here are
-- luminances of that palette.
local C_BG = Blitbuffer.Color8(0xEE)    -- cream paper (near-white)
local C_INK = Blitbuffer.Color8(0x2C)   -- title
local C_SOFT = Blitbuffer.Color8(0x4A)  -- author
local C_FAINT = Blitbuffer.Color8(0x6D) -- series line
local C_FRAME = Blitbuffer.Color8(0xC9)
local C_RULE = Blitbuffer.Color8(0xA4)

-- EBGaramond ships with this install; Noto Serif and the UI defaults cover the
-- rest. Font:getFace() resolves a filename by substring against the font list.
local FONT_NAMES = { "EBGaramond-Regular.ttf", "NotoSerif-Regular.ttf", "tfont", "cfont" }

local REF_WIDTH = 1072
local COLUMN_FRACTION = 0.72
local MAX_TITLE_LINES = 4
local TITLE_SIZES = { 86, 78, 70, 62, 56 }

local function round(value)
    return math.floor(value + 0.5)
end

local function clean_text(value)
    if type(value) ~= "string" then return nil end
    value = util.trim(value)
    if value == "" then return nil end
    return (value:gsub("%s+", " "))
end

local function pcall_face(name, size)
    local ok, face = pcall(Font.getFace, Font, name, size)
    if ok and face then return face end
    return nil
end

local function dpi_scale()
    local scaled = Screen:scaleBySize(100) / 100
    return scaled > 0 and scaled or 1
end

-- Font sizes are given in screen pixels, but Font:getFace() multiplies by the
-- device DPI factor, so undo that to keep the layout resolution-independent.
local function face_at(pixel_size)
    local size = math.max(1, round(pixel_size / dpi_scale()))
    for i = 1, #FONT_NAMES do
        local face = pcall_face(FONT_NAMES[i], size)
        if face then return face end
    end
    return nil
end

local function measure(face, text)
    return RenderText:sizeUtf8Text(0, nil, face, text, true, false).x
end

local function truncate(face, text, max_width)
    if measure(face, text) <= max_width then return text end
    return RenderText:truncateTextByWidth(text, face, max_width, true, false)
end

local function wrap(face, text, max_width)
    local lines = {}
    for paragraph in text:gmatch("[^\r\n]+") do
        local line = ""
        for word in paragraph:gmatch("%S+") do
            local candidate = line == "" and word or line .. " " .. word
            if line == "" then
                if measure(face, word) > max_width then
                    lines[#lines + 1] = truncate(face, word, max_width)
                else
                    line = word
                end
            elseif measure(face, candidate) <= max_width then
                line = candidate
            else
                lines[#lines + 1] = truncate(face, line, max_width)
                line = word
            end
        end
        if line ~= "" then
            lines[#lines + 1] = truncate(face, line, max_width)
        end
    end
    return lines
end

-- Pick the largest title size that fits the column in MAX_TITLE_LINES lines.
-- Longer titles shrink to the minimum and then ellipsize the last line.
local function fit_title(text, max_width)
    local best_face, best_lines
    for i = 1, #TITLE_SIZES do
        local face = face_at(TITLE_SIZES[i])
        if face then
            local lines = wrap(face, text, max_width)
            best_face, best_lines = face, lines
            if #lines <= MAX_TITLE_LINES then
                return face, lines
            end
        end
    end
    if best_face and best_lines and #best_lines > MAX_TITLE_LINES then
        local kept = {}
        for i = 1, MAX_TITLE_LINES do
            kept[i] = best_lines[i]
        end
        kept[MAX_TITLE_LINES] = truncate(best_face, kept[MAX_TITLE_LINES] .. "…", max_width)
        return best_face, kept
    end
    return best_face, best_lines
end

local CoverFallback = WidgetContainer:extend{
    name = "coverfallback",
    is_doc_only = true,
}

function CoverFallback:readSettings()
    return {
        enabled = G_reader_settings:isTrue("cover_image_enabled"),
        path = G_reader_settings:readSetting("cover_image_path") or Device:getDefaultCoverPath(),
        format = G_reader_settings:readSetting("cover_image_format", "auto"),
        quality = G_reader_settings:readSetting("cover_image_quality", 75),
        grayscale = G_reader_settings:isTrue("cover_image_grayscale"),
        rotate = G_reader_settings:readSetting("cover_image_rotate", true),
    }
end

function CoverFallback:titleText(props)
    local title = clean_text(props.display_title) or clean_text(props.title)
    if title then return title end
    local path = self.ui.document and self.ui.document.file or ""
    local name = path:match("([^/]+)$") or path
    local stem = util.splitFileNameSuffix(name)
    return clean_text((stem or ""):gsub("_", " ")) or _("Untitled")
end

function CoverFallback:seriesText(props)
    local series = clean_text(props.series)
    if not series then return nil end
    local index = props.series_index
    if index and tostring(index) ~= "" then
        return series .. " · " .. tostring(index)
    end
    return series
end

function CoverFallback:authorText(props)
    local author = clean_text(props.authors)
    if author then
        return clean_text((author:gsub("[\r\n]+", " & ")))
    end
    local path = self.ui.document and self.ui.document.file or ""
    -- Fall back to the author folder name under Sources/ when metadata has none.
    local author_dir = path:match("/Sources/([^/]+)/[^/]+$") or path:match("^Sources/([^/]+)/[^/]+$")
    if author_dir then
        return clean_text((author_dir:gsub("_", " ")))
    end
    return nil
end

function CoverFallback:drawCentered(bb, cx, baseline, face, text, color)
    local width = measure(face, text)
    local x = math.floor(cx - width / 2)
    if x < 0 then x = 0 end
    RenderText:renderUtf8Text(bb, x, baseline, face, text, true, false, color)
end

function CoverFallback:renderCover(props)
    local w, h = Screen:getWidth(), Screen:getHeight()
    if not w or not h or w <= 0 or h <= 0 then return nil end

    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    if not bb then return nil end
    bb:fill(C_BG)

    local function px(value)
        return math.max(1, round(value * w / REF_WIDTH))
    end

    local inset = px(64)
    local line = px(2)
    bb:paintRect(inset, inset, w - 2 * inset, line, C_FRAME)
    bb:paintRect(inset, h - inset - line, w - 2 * inset, line, C_FRAME)
    bb:paintRect(inset, inset, line, h - 2 * inset, C_FRAME)
    bb:paintRect(w - inset - line, inset, line, h - 2 * inset, C_FRAME)

    local cx = math.floor(w / 2)
    local column = math.floor(w * COLUMN_FRACTION)

    local title = self:titleText(props)
    local main_title, subtitle = title:match("^(.-)%s*:%s*(.+)$")
    if not main_title or #main_title < 2 or #subtitle < 4 then
        main_title, subtitle = title, nil
    end

    local face, lines = fit_title(main_title, column)
    if not face or not lines or #lines == 0 then
        bb:free()
        return nil
    end

    local line_height = math.floor(face.size * 1.16)
    local block_height = #lines * line_height
    local top = math.floor(h * 0.40) - math.floor(block_height / 2)
    local ascender = select(2, face.ftsize:getHeightAndAscender())

    local series = self:seriesText(props)
    if series then
        local series_face = face_at(px(30))
        if series_face then
            self:drawCentered(bb, cx, top - px(26), series_face,
                truncate(series_face, series, column), C_FAINT)
        end
    end

    for i, text in ipairs(lines) do
        local baseline = top + (i - 1) * line_height + ascender
        self:drawCentered(bb, cx, baseline, face, text, C_INK)
    end
    local cursor = top + block_height

    if subtitle then
        local subtitle_face = face_at(math.max(px(34), math.floor(face.size * 0.55)))
        if subtitle_face then
            local subtitle_lines = wrap(subtitle_face, subtitle, column)
            if #subtitle_lines > 2 then
                subtitle_lines = {
                    subtitle_lines[1],
                    truncate(subtitle_face, subtitle_lines[2] .. "…", column),
                }
            end
            local subtitle_lh = math.floor(subtitle_face.size * 1.2)
            local subtitle_ascender = select(2, subtitle_face.ftsize:getHeightAndAscender())
            cursor = cursor + px(16)
            for i, text in ipairs(subtitle_lines) do
                self:drawCentered(bb, cx, cursor + (i - 1) * subtitle_lh + subtitle_ascender,
                    subtitle_face, text, C_SOFT)
            end
            cursor = cursor + #subtitle_lines * subtitle_lh
        end
    end

    -- The rule belongs to the author block; a title-only jacket stays clean.
    local author = self:authorText(props)
    if author then
        local rule_width = px(200)
        local rule_y = cursor + px(64)
        bb:paintRect(cx - math.floor(rule_width / 2), rule_y, rule_width, line, C_RULE)

        local author_face = face_at(px(49))
        if author_face then
            local author_lines = wrap(author_face, author, column)
            if #author_lines > 2 then
                author_lines = {
                    author_lines[1],
                    truncate(author_face, author_lines[2] .. "…", column),
                }
            end
            local author_lh = math.floor(author_face.size * 1.2)
            local author_ascender = select(2, author_face.ftsize:getHeightAndAscender())
            local author_top = rule_y + px(56)
            for i, text in ipairs(author_lines) do
                self:drawCentered(bb, cx, author_top + (i - 1) * author_lh + author_ascender,
                    author_face, text, C_SOFT)
            end
        end
    end

    return bb
end

function CoverFallback:createCoverImage(doc_settings)
    local settings = self:readSettings()
    if not settings.enabled then return end
    if not settings.path or settings.path == "" then return end
    if doc_settings and doc_settings:isTrue("exclude_cover_image") then return end

    local dir = util.splitFilePathName(settings.path)
    if lfs.attributes(dir, "mode") ~= "directory" then
        logger.dbg("CoverFallback: screensaver folder missing:", dir)
        return
    end

    -- A real cover means the stock plugin already handled this book.
    local cover = FileManagerBookInfo:getCoverImage(self.ui.document)
    if cover then
        cover:free()
        return
    end

    local bb = self:renderCover(self.ui.doc_props or {})
    if not bb then
        logger.warn("CoverFallback: could not render cover")
        return
    end

    if settings.rotate then
        local rotation = Screen:getRotationMode()
        if rotation == Screen.DEVICE_ROTATED_UPSIDE_DOWN
            or rotation == Screen.DEVICE_ROTATED_CLOCKWISE then
            local rotated = bb:rotatedCopy(180)
            if rotated then
                bb:free()
                bb = rotated
            end
        end
    end

    local format = settings.format
    if not format or format == "" or format == "auto" then
        local name = settings.path:match("([^/]+)$") or settings.path
        format = (util.getFileNameSuffix(name) or ""):lower()
    end

    local ok = bb:writeToFile(settings.path, format, settings.quality, settings.grayscale)
    bb:free()
    if ok then
        logger.dbg("CoverFallback: wrote", settings.path)
    else
        logger.warn("CoverFallback: failed to write", settings.path)
    end
end

function CoverFallback:onReaderReady(doc_settings)
    logger.dbg("CoverFallback: onReaderReady")
    self:createCoverImage(doc_settings)
end

function CoverFallback:onSetRotationMode()
    logger.dbg("CoverFallback: onSetRotationMode")
    if G_reader_settings:readSetting("cover_image_rotate", true) then
        self:createCoverImage(self.ui.doc_settings)
    end
end

return CoverFallback
