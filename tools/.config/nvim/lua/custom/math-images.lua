local M = {}

local uv = vim.uv or vim.loop
local namespace = vim.api.nvim_create_namespace 'math-images'
local states = {}
local config = {
  debounce_ms = 400,
  dpi = 180,
  display_font_size = 14,
  display_scale = 2,
  max_width_window_percentage = 80,
}

local function state_for(bufnr)
  if not states[bufnr] then
    states[bufnr] = { enabled = true, generation = 0, images = {} }
  end
  return states[bufnr]
end

local function clear_visuals(bufnr)
  local state = state_for(bufnr)
  for _, image in ipairs(state.images) do
    pcall(image.clear, image)
  end
  state.images = {}
  if vim.api.nvim_buf_is_valid(bufnr) then
    vim.api.nvim_buf_clear_namespace(bufnr, namespace, 0, -1)
  end
end

local function cache_dir()
  local path = vim.fn.stdpath 'cache' .. '/math-images'
  vim.fn.mkdir(path, 'p')
  return path
end

local function foreground()
  local ok, highlight = pcall(vim.api.nvim_get_hl, 0, { name = 'Normal' })
  if ok and highlight.fg then
    return string.format('#%06x', highlight.fg)
  end
  return '#ffffff'
end

local function background()
  local ok, highlight = pcall(vim.api.nvim_get_hl, 0, { name = 'Normal' })
  if ok and highlight.bg then
    return string.format('#%06x', highlight.bg)
  end
  return '#000000'
end

local function prepare(entries)
  local color = foreground()
  local background_color = background()
  local directory = cache_dir()
  local prepared = {}

  for _, entry in ipairs(entries) do
    local font_size = config.display_font_size
    local hash = vim.fn.sha256(table.concat({ 'mitex-0.2.7', entry.math, font_size, config.dpi, color, background_color }, '|'))
    local path = directory .. '/' .. hash .. '.png'
    prepared[#prepared + 1] = vim.tbl_extend('force', entry, {
      font_size = font_size,
      color = color,
      background = background_color,
      hash = hash,
      path = path,
      cached = uv.fs_stat(path) ~= nil,
    })
  end

  return prepared
end

local function conceal(bufnr, entry)
  local lines = vim.api.nvim_buf_get_lines(bufnr, entry.lnum, entry.end_lnum + 1, false)
  for offset, line in ipairs(lines) do
    if #line > 0 then
      vim.api.nvim_buf_set_extmark(bufnr, namespace, entry.lnum + offset - 1, 0, {
        end_col = #line,
        conceal = '',
      })
    end
  end
end

local function place(bufnr, entries, generation)
  local state = state_for(bufnr)
  if generation ~= state.generation or not state.enabled or not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end

  clear_visuals(bufnr)
  local image_api = require 'image'
  local term_size = require('image/utils/term').get_size()
  local windows = vim.fn.win_findbuf(bufnr)

  for _, entry in ipairs(entries) do
    if uv.fs_stat(entry.path) then
      local concealed = false

      for _, window in ipairs(windows) do
        if vim.api.nvim_win_is_valid(window) then
          local image = image_api.from_file(entry.path, {
            id = string.format('math-image-%d-%d-%d-%d-%s', bufnr, window, entry.lnum, entry.col or 0, entry.hash),
            window = window,
            buffer = bufnr,
            namespace = 'math-images',
            inline = true,
            with_virtual_padding = true,
            overlap = entry.end_lnum - entry.lnum + 1,
            x = 0,
            y = entry.lnum,
            max_width_window_percentage = config.max_width_window_percentage,
          })
          if image then
            local width = nil
            if term_size then
              width = math.max(1, math.ceil(image.image_width / term_size.cell_width * config.display_scale))
            end

            if not concealed then
              conceal(bufnr, entry)
              concealed = true
            end
            image:render { width = width }
            state.images[#state.images + 1] = image
          end
        end
      end
    end
  end
end

local function compile(bufnr, entries, uncached, generation)
  if #uncached == 0 then
    place(bufnr, entries, generation)
    return
  end

  local directory = cache_dir()
  local batch = string.format('%s/batch-%d-%d', directory, bufnr, generation)
  local source_path = batch .. '.typ'
  local output_path = batch .. '-{p}.png'
  local source = {}

  for index, entry in ipairs(uncached) do
    if index > 1 then
      source[#source + 1] = '#pagebreak()\n'
    end
    source[#source + 1] = string.format(
      [[
#import "@preview/mitex:0.2.7": *
#set page(width: auto, height: auto, margin: (x: 0.3em, y: 0.2em), fill: rgb("%s"))
#set text(size: %spt, fill: rgb("%s"))
#mitex(`%s`)
]],
      entry.background,
      entry.font_size,
      entry.color,
      entry.math
    )
  end

  vim.fn.writefile(vim.split(table.concat(source), '\n', { plain = true }), source_path)
  vim.system({ 'typst', 'compile', source_path, output_path, '--format', 'png', '--ppi', tostring(config.dpi) }, {}, function(result)
    vim.schedule(function()
      uv.fs_unlink(source_path)
      if result.code ~= 0 then
        vim.notify('[math-images] Typst failed: ' .. (result.stderr or 'unknown error'), vim.log.levels.WARN)
        return
      end

      for index, entry in ipairs(uncached) do
        local generated = string.format('%s-%d.png', batch, index)
        if uv.fs_stat(generated) then
          uv.fs_unlink(entry.path)
          uv.fs_rename(generated, entry.path)
        end
      end
      place(bufnr, entries, generation)
    end)
  end)
end

function M.render(bufnr)
  if not bufnr or bufnr == 0 then
    bufnr = vim.api.nvim_get_current_buf()
  end
  if not vim.api.nvim_buf_is_valid(bufnr) or vim.bo[bufnr].filetype ~= 'markdown' then
    return
  end
  if vim.fn.executable 'typst' ~= 1 then
    vim.notify('[math-images] Typst is not installed', vim.log.levels.WARN)
    return
  end

  local state = state_for(bufnr)
  if not state.enabled then
    return
  end
  state.generation = state.generation + 1
  local generation = state.generation
  clear_visuals(bufnr)

  local entries = prepare(vim.tbl_filter(function(entry)
    return entry.display
  end, require('mathpng.parser').scan_buffer(bufnr)))
  local uncached = vim.tbl_filter(function(entry)
    return not entry.cached
  end, entries)
  compile(bufnr, entries, uncached, generation)
end

function M.toggle()
  local bufnr = vim.api.nvim_get_current_buf()
  local state = state_for(bufnr)
  state.enabled = not state.enabled
  state.generation = state.generation + 1
  clear_visuals(bufnr)
  if state.enabled then
    M.render(bufnr)
  end
  vim.notify('[math-images] ' .. (state.enabled and 'Enabled' or 'Disabled'))
end

function M.setup(opts)
  config = vim.tbl_deep_extend('force', config, opts or {})
  local group = vim.api.nvim_create_augroup('math_images', { clear = true })

  vim.api.nvim_create_autocmd('FileType', {
    group = group,
    pattern = 'markdown',
    callback = function(event)
      vim.schedule(function()
        M.render(event.buf)
      end)
    end,
  })
  vim.api.nvim_create_autocmd({ 'TextChanged', 'TextChangedI' }, {
    group = group,
    callback = function(event)
      if vim.bo[event.buf].filetype ~= 'markdown' then
        return
      end
      local state = state_for(event.buf)
      if state.timer then
        state.timer:stop()
      else
        state.timer = uv.new_timer()
      end
      state.timer:start(
        config.debounce_ms,
        0,
        vim.schedule_wrap(function()
          M.render(event.buf)
        end)
      )
    end,
  })
  vim.api.nvim_create_autocmd({ 'BufWinEnter', 'ColorScheme' }, {
    group = group,
    callback = function(event)
      local bufnr = event.buf or vim.api.nvim_get_current_buf()
      if vim.api.nvim_buf_is_valid(bufnr) and vim.bo[bufnr].filetype == 'markdown' then
        vim.schedule(function()
          M.render(bufnr)
        end)
      end
    end,
  })
  vim.api.nvim_create_autocmd('BufUnload', {
    group = group,
    callback = function(event)
      local state = states[event.buf]
      if state then
        state.generation = state.generation + 1
        if state.timer then
          state.timer:stop()
          state.timer:close()
        end
        clear_visuals(event.buf)
        states[event.buf] = nil
      end
    end,
  })

  if vim.bo.filetype == 'markdown' then
    vim.schedule(function()
      M.render(0)
    end)
  end
end

return M
