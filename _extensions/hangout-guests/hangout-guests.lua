--[[
  hangout-guests: render the featured guest(s) of an R/Pharma Hangout recording.

  Usage (in a recording page):

    {{< hangout-guests >}}

  Guests are read from the page's `guests` front matter field, where each
  entry is the folder name (slug) of a guest page under the guests directory:

    guests:
    - dsjoberg

  Each guest's title, subtitle and image are read from the front matter of
  `<guests-dir>/<slug>/index.qmd`, so the guest page remains the single
  source of truth for a guest's details.

  Optional arguments:
    - positional slugs override the `guests` field:
        {{< hangout-guests dsjoberg riannone >}}
    - heading="..."  custom heading text; "none" to omit the heading.
                     Defaults to "Featured Guest" / "Featured Guests".
    - level=N        heading level (default 2).

  The guests directory (relative to the project root) defaults to
  docs/hangout/guests and can be changed with the `hangout-guests-dir`
  metadata field.
]]

local DEFAULT_GUESTS_DIR = "docs/hangout/guests"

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

-- Parse only the YAML front matter of a Quarto document.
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

local function guest_card(slug, guests_dir, doc_dir)
  local guest_dir = pandoc.path.join({ guests_dir, slug })
  local guest_file = pandoc.path.join({ guest_dir, "index.qmd" })
  local meta = read_front_matter(guest_file)

  if meta == nil then
    quarto.log.warning(
      "hangout-guests: no guest page found for '" .. slug .. "' (expected " .. guest_file .. ")"
    )
    return pandoc.Div(
      { pandoc.Plain({ pandoc.Span(pandoc.Str(slug), pandoc.Attr("", { "hangout-guest-name" })) }) },
      pandoc.Attr("", { "hangout-guest", "hangout-guest-missing" })
    )
  end

  local name = str(meta.title) or slug
  local subtitle = str(meta.subtitle)
  local image = (meta.about and str(meta.about.image)) or str(meta.image)

  local content = pandoc.Inlines({})
  if image then
    local image_path = to_url(
      pandoc.path.make_relative(pandoc.path.join({ guest_dir, image }), doc_dir, true)
    )
    content:insert(pandoc.Image(
      pandoc.Inlines("Photo of " .. name),
      image_path,
      "",
      pandoc.Attr("", { "hangout-guest-img" })
    ))
  end
  content:insert(pandoc.Span(pandoc.Str(name), pandoc.Attr("", { "hangout-guest-name" })))
  if subtitle then
    content:insert(pandoc.Span(pandoc.Str(subtitle), pandoc.Attr("", { "hangout-guest-subtitle" })))
  end

  local inner
  if meta.draft == true then
    -- Draft guest pages are not published, so do not link to them.
    quarto.log.warning("hangout-guests: guest page for '" .. slug .. "' is a draft; not linking to it")
    inner = pandoc.Span(content, pandoc.Attr("", { "hangout-guest-link" }))
  else
    local href = to_url(pandoc.path.make_relative(guest_file, doc_dir, true))
    inner = pandoc.Link(content, href, "", pandoc.Attr("", { "hangout-guest-link" }))
  end

  return pandoc.Div({ pandoc.Plain({ inner }) }, pandoc.Attr("", { "hangout-guest" }))
end

return {
  ["hangout-guests"] = function(args, kwargs, meta)
    local slugs = as_string_list(args)
    if #slugs == 0 then
      slugs = as_string_list(meta.guests)
    end
    if #slugs == 0 then
      quarto.log.warning("hangout-guests: no guests given and no `guests` field in front matter")
      return pandoc.Blocks({})
    end

    if quarto.doc.is_format("html") then
      quarto.doc.add_html_dependency({
        name = "hangout-guests",
        version = "0.1.0",
        stylesheets = { "hangout-guests.css" },
      })
    end

    local project_dir = quarto.project.directory or pandoc.system.get_working_directory()
    local guests_dir = pandoc.path.join({
      project_dir,
      str(meta["hangout-guests-dir"]) or DEFAULT_GUESTS_DIR,
    })
    local doc_dir = pandoc.path.directory(quarto.doc.input_file)

    local blocks = pandoc.Blocks({})

    local heading = str(kwargs["heading"])
    if heading == nil then
      heading = #slugs == 1 and "Featured Guest" or "Featured Guests"
    end
    if heading ~= "none" then
      local level = tonumber(str(kwargs["level"]) or "2") or 2
      blocks:insert(pandoc.Header(level, pandoc.Inlines(heading), pandoc.Attr("featured-guests")))
    end

    local cards = {}
    for _, slug in ipairs(slugs) do
      table.insert(cards, guest_card(slug, guests_dir, doc_dir))
    end
    blocks:insert(pandoc.Div(cards, pandoc.Attr("", { "hangout-guests" })))

    return blocks
  end,
}
