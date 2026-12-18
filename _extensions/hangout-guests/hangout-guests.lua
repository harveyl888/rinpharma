--[[
  Shortcodes that cross-link R/Pharma Hangout recordings and guests.

  The `guests` front matter field of each recording page is the single source
  of truth for who appeared in which session. Each entry is the folder name
  (slug) of a guest page under the guests directory:

    guests:
    - dsjoberg

  ---------------------------------------------------------------------------
  {{< hangout-guests >}}       (use in a recording page)
  ---------------------------------------------------------------------------
  Renders a card for each guest listed in the page's `guests` field, linking
  to the guest page. Title, subtitle and image are read from the front matter
  of `<guests-dir>/<slug>/index.qmd`.

    - positional slugs override the `guests` field:
        {{< hangout-guests dsjoberg riannone >}}
    - heading="..."  custom heading text; "none" to omit the heading.
                     Defaults to "Featured Guest" / "Featured Guests".
    - level=N        heading level (default 2).

  ---------------------------------------------------------------------------
  {{< hangout-recordings >}}   (use in a guest page)
  ---------------------------------------------------------------------------
  Scans `<recordings-dir>/*/index.qmd` and renders a card for every
  non-draft recording whose `guests` field includes this guest, newest first.
  The guest slug is the name of the folder containing the guest page.

    - a positional slug overrides the folder name:
        {{< hangout-recordings dsjoberg >}}
    - heading="..."  custom heading text; "none" to omit the heading.
                     Defaults to "Hangout Recording" / "Hangout Recordings".
    - level=N        heading level (default 2).

  ---------------------------------------------------------------------------
  Directories are relative to the project root and can be changed with the
  `hangout-guests-dir` (default docs/hangout/guests) and
  `hangout-recordings-dir` (default docs/hangout/recordings) metadata fields.
]]

local DEFAULT_GUESTS_DIR = "docs/hangout/guests"
local DEFAULT_RECORDINGS_DIR = "docs/hangout/recordings"
local IMAGE_CANDIDATES = { "featured.png", "featured.jpg", "featured.jpeg", "featured.webp" }
local MONTHS = {
  "January", "February", "March", "April", "May", "June",
  "July", "August", "September", "October", "November", "December",
}

-- Helpers ------------------------------------------------------------------

local function str(value)
  if value == nil then
    return nil
  end
  local s = pandoc.utils.stringify(value)
  if s == "" then
    return nil
  end
  return s
end

-- Return the value(s) of a metadata field as a plain list of strings.
local function as_string_list(value)
  local out = {}
  if value == nil then
    return out
  end
  if pandoc.utils.type(value) == "List" then
    for _, item in ipairs(value) do
      local s = str(item)
      if s then
        table.insert(out, s)
      end
    end
  else
    local s = str(value)
    if s then
      table.insert(out, s)
    end
  end
  return out
end

local function file_exists(path)
  local fh = io.open(path, "r")
  if fh then
    fh:close()
    return true
  end
  return false
end

-- Parse only the YAML front matter of a Quarto document.
-- Returns nil if the file does not exist.
local function read_front_matter(path)
  local fh = io.open(path, "r")
  if not fh then
    return nil
  end
  local content = fh:read("a")
  fh:close()

  local yaml = content:match("^%-%-%-[ \t]*\r?\n(.-)\r?\n%-%-%-")
  if not yaml then
    return {}
  end
  return pandoc.read("---\n" .. yaml .. "\n---\n", "markdown").meta
end

local function to_url(path)
  return (path:gsub("\\", "/"))
end

-- Path of `target` relative to the directory of the document being rendered.
local function relative_url(target, doc_dir)
  return to_url(pandoc.path.make_relative(target, doc_dir, true))
end

-- "2026-08-18" -> "August 18, 2026" (locale independent).
local function format_date(iso)
  local y, m, d = (iso or ""):match("^(%d%d%d%d)-(%d%d)-(%d%d)")
  if not y then
    return iso
  end
  return MONTHS[tonumber(m)] .. " " .. tonumber(d) .. ", " .. y
end

local function project_path(meta, key, default)
  local project_dir = quarto.project.directory or pandoc.system.get_working_directory()
  return pandoc.path.join({ project_dir, str(meta[key]) or default })
end

local function add_css()
  if quarto.doc.is_format("html") then
    quarto.doc.add_html_dependency({
      name = "hangout-guests",
      version = "0.2.0",
      stylesheets = { "hangout-guests.css" },
    })
  end
end

local function heading_block(kwargs, count, singular, plural, id)
  local heading = str(kwargs["heading"])
  if heading == nil then
    heading = count == 1 and singular or plural
  end
  if heading == "none" then
    return nil
  end
  local level = tonumber(str(kwargs["level"]) or "2") or 2
  return pandoc.Header(level, pandoc.Inlines(heading), pandoc.Attr(id))
end

local function span(text, class)
  return pandoc.Span(pandoc.Inlines(text), pandoc.Attr("", { class }))
end

-- hangout-guests -----------------------------------------------------------

local function guest_card(slug, guests_dir, doc_dir)
  local guest_dir = pandoc.path.join({ guests_dir, slug })
  local guest_file = pandoc.path.join({ guest_dir, "index.qmd" })
  local meta = read_front_matter(guest_file)

  if meta == nil then
    quarto.log.warning(
      "hangout-guests: no guest page found for '" .. slug .. "' (expected " .. guest_file .. ")"
    )
    return pandoc.Div(
      { pandoc.Plain({ span(slug, "hangout-guest-name") }) },
      pandoc.Attr("", { "hangout-guest", "hangout-guest-missing" })
    )
  end

  local name = str(meta.title) or slug
  local subtitle = str(meta.subtitle)
  local image = (meta.about and str(meta.about.image)) or str(meta.image)

  local content = pandoc.Inlines({})
  if image then
    content:insert(pandoc.Image(
      pandoc.Inlines("Photo of " .. name),
      relative_url(pandoc.path.join({ guest_dir, image }), doc_dir),
      "",
      pandoc.Attr("", { "hangout-guest-img" })
    ))
  end
  content:insert(span(name, "hangout-guest-name"))
  if subtitle then
    content:insert(span(subtitle, "hangout-guest-subtitle"))
  end

  local inner
  if meta.draft == true then
    -- Draft guest pages are not published, so do not link to them.
    quarto.log.warning("hangout-guests: guest page for '" .. slug .. "' is a draft; not linking to it")
    inner = pandoc.Span(content, pandoc.Attr("", { "hangout-guest-link" }))
  else
    inner = pandoc.Link(content, relative_url(guest_file, doc_dir), "", pandoc.Attr("", { "hangout-guest-link" }))
  end

  return pandoc.Div({ pandoc.Plain({ inner }) }, pandoc.Attr("", { "hangout-guest" }))
end

local function hangout_guests(args, kwargs, meta)
  local slugs = as_string_list(args)
  if #slugs == 0 then
    slugs = as_string_list(meta.guests)
  end
  if #slugs == 0 then
    quarto.log.warning("hangout-guests: no guests given and no `guests` field in front matter")
    return pandoc.Blocks({})
  end

  add_css()

  local guests_dir = project_path(meta, "hangout-guests-dir", DEFAULT_GUESTS_DIR)
  local doc_dir = pandoc.path.directory(quarto.doc.input_file)

  local blocks = pandoc.Blocks({})
  local header = heading_block(kwargs, #slugs, "Featured Guest", "Featured Guests", "featured-guests")
  if header then
    blocks:insert(header)
  end

  local cards = {}
  for _, slug in ipairs(slugs) do
    table.insert(cards, guest_card(slug, guests_dir, doc_dir))
  end
  blocks:insert(pandoc.Div(cards, pandoc.Attr("", { "hangout-guests" })))

  return blocks
end

-- hangout-recordings -------------------------------------------------------

-- Collect the published recordings that feature `slug`, newest first.
local function find_recordings(slug, recordings_dir)
  local ok, entries = pcall(pandoc.system.list_directory, recordings_dir)
  if not ok then
    quarto.log.warning("hangout-recordings: cannot read recordings directory " .. recordings_dir)
    return {}
  end

  local found = {}
  for _, entry in ipairs(entries) do
    local first = entry:sub(1, 1)
    local dir = pandoc.path.join({ recordings_dir, entry })
    local file = pandoc.path.join({ dir, "index.qmd" })
    if first ~= "_" and first ~= "." then
      local meta = read_front_matter(file)
      if meta and meta.draft ~= true then
        for _, guest in ipairs(as_string_list(meta.guests)) do
          if guest == slug then
            table.insert(found, { dir = dir, file = file, meta = meta })
            break
          end
        end
      end
    end
  end

  table.sort(found, function(a, b)
    local da, db = str(a.meta.date) or "", str(b.meta.date) or ""
    if da ~= db then
      return da > db
    end
    return (str(a.meta.title) or "") < (str(b.meta.title) or "")
  end)
  return found
end

local function recording_image(rec)
  local image = str(rec.meta.image)
  if image then
    return pandoc.path.join({ rec.dir, image })
  end
  for _, candidate in ipairs(IMAGE_CANDIDATES) do
    local path = pandoc.path.join({ rec.dir, candidate })
    if file_exists(path) then
      return path
    end
  end
  return nil
end

local function recording_card(rec, doc_dir)
  local title = str(rec.meta.title) or pandoc.path.filename(rec.dir)
  local subtitle = str(rec.meta.subtitle)
  local date = str(rec.meta.date)

  local content = pandoc.Inlines({})
  local image = recording_image(rec)
  if image then
    content:insert(pandoc.Image(
      pandoc.Inlines("Thumbnail for " .. title),
      relative_url(image, doc_dir),
      "",
      pandoc.Attr("", { "hangout-recording-img" })
    ))
  end

  local text = pandoc.Inlines({ span(title, "hangout-recording-title") })
  if subtitle then
    text:insert(span(subtitle, "hangout-recording-subtitle"))
  end
  if date then
    text:insert(span(format_date(date), "hangout-recording-date"))
  end
  content:insert(pandoc.Span(text, pandoc.Attr("", { "hangout-recording-text" })))

  local link = pandoc.Link(content, relative_url(rec.file, doc_dir), "", pandoc.Attr("", { "hangout-recording-link" }))
  return pandoc.Div({ pandoc.Plain({ link }) }, pandoc.Attr("", { "hangout-recording" }))
end

local function hangout_recordings(args, kwargs, meta)
  local doc_dir = pandoc.path.directory(quarto.doc.input_file)
  local slug = as_string_list(args)[1] or pandoc.path.filename(doc_dir)

  local recordings = find_recordings(slug, project_path(meta, "hangout-recordings-dir", DEFAULT_RECORDINGS_DIR))
  if #recordings == 0 then
    quarto.log.warning("hangout-recordings: no published recordings list '" .. slug .. "' as a guest")
    return pandoc.Blocks({})
  end

  add_css()

  local blocks = pandoc.Blocks({})
  local header = heading_block(kwargs, #recordings, "Hangout Recording", "Hangout Recordings", "hangout-recordings")
  if header then
    blocks:insert(header)
  end

  local cards = {}
  for _, rec in ipairs(recordings) do
    table.insert(cards, recording_card(rec, doc_dir))
  end
  blocks:insert(pandoc.Div(cards, pandoc.Attr("", { "hangout-recordings" })))

  return blocks
end

return {
  ["hangout-guests"] = hangout_guests,
  ["hangout-recordings"] = hangout_recordings,
}
